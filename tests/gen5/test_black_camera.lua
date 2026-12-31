local T=require("tests.harness")
local Camera=require("src.core.game5.battle.Camera")
local Motion=require("src.core.game5.battle.Motion")
local Timing=require("src.core.game5.battle.Timing")
local Capture=require("src.core.game5.battle.Capture")

local hero,foe={id=498},{id=495}
local battle={hero=hero,foe=foe,p={},mode="message",appeared={}}
local function sample(e,tick,mon)
  battle.effect,battle.elapsed,battle.age=e,tick/60,10+tick/60
  local camera=Motion.camera(battle)
  if mon then return Motion.actor(battle,mon,mon==hero,camera,false) end
  return camera
end
local function near(a,b,epsilon,message)
  T.check(math.abs(a-b)<=epsilon,message.." ("..a.." vs "..b..")")
end

-- A 16-step pan with easeCount 8 runs at full speed for seven ticks.
local function pan(tick)
  return Camera.pan(Camera.action,Camera.foe,tick,16,8).eye.z
end
near(pan(8)-pan(7),(pan(7)-pan(6))/2,1e-8,"easing halves the current step")
T.check(pan(24)~=Camera.foe.eye.z,"pan does not finish early")
T.eq(pan(25),Camera.foe.eye.z,"pan arrives on tick 25")

local intro={kind="challenge"}
T.check(sample(intro,0).trainerX<0,"trainer begins outside the viewport")
T.check(sample(intro,30).trainerScale>2,"intro passes close to the trainer")
local settled=sample(intro,55)
T.eq(settled.trainerY,92,"rival settles on the upper platform")
local x,y,scale=settled.at(1229/4096,1638/4096,-10)
T.same({x,y,scale},{settled.foeX,settled.foeY,settled.foeW},"particles and sprites share projection")
T.eq(select(3,settled.at(settled.eye.x,settled.eye.y,settled.eye.z)),0,"clip behind near plane")
local wild={kind="enter",target=foe,wild=true}
T.check(sample(wild,1,foe).light<0.5,"wild Pokémon start in silhouette")
T.eq(sample(wild,60,foe).light,1,"wild introduction restores the palette")

-- Bianca scene in the Black cartridge. At the wide view the opposing
-- gauge remains in place while the two creatures are half their usual size.
local send={kind="enter",firstThrow=true,target=hero}
local open=Motion.release(send)*60
local land=Motion.landing(send)*60
T.check(Motion.throw(send)<Motion.release(send),"flight precedes opening")
T.eq(sample(send,open-1,hero).scale,0,"hidden in Ball until release")
T.eq(sample(send,open).heroY,129,"partner platform in the pullback")
T.eq(sample(send,open,foe).scale,0.5,"opponent sprite halves on pullback")
local burst=sample(send,open+20,hero)
T.eq(burst.color[4],1,"white palette while growing")
T.check(burst.y<burst.ground and burst.noShadow,"suspended above stage")
local landed=sample(send,land,hero)
T.eq(landed.y,landed.ground,"feet reach stage at landing cue")
T.eq(landed.scale,1,"back sprite at half normal scale")
T.eq(landed.color[4],0,"palette restored by landing")
T.eq(sample(send,land+2).heroY,132,"light landing shifts the platform three pixels")
T.eq(sample(send,land+6).heroY,129,"camera returns after landing")
T.eq(sample(send,Motion.duration(send)*60,hero).scale,2,"action size restored")
local rival={kind="enter",target=foe,lead=152/60}
local enemy=sample(rival,Motion.landing(rival)*60,foe)
T.eq(enemy.y,enemy.ground,"trainer and player releases use separate landing times")

-- Pan to the target, squash it, then pan back.
battle.stages={[hero]={},[foe]={}}
battle.cart=require("tests.gen5._black_move_script")({[33]={{{0,1,11,16,0,8},{56,0},
  {21,16,2,1229,-1229,4,0,1},{56,0},{0,1,8,16,0,8},{56,0},{77}}}})
local function scripted(e)
  e.scene=require("src.core.game5.battle.MoveScene").open(battle,e)
  return e
end
local tackle=scripted({kind="hit",move={id=33,target=0},source=foe,target=hero,lead=126/60})
local contact=28
local impact=Timing.impact(tackle)*60
T.eq(sample(tackle,-1).heroX,62,"announcement remains at the action camera")
T.eq(sample(tackle,contact).heroX,119,"opponent Tackle focuses the hero")
local contactPose=sample(tackle,contact+4,hero)
T.check(contactPose.sx>1 and contactPose.sy<1,"impact compresses the target")
T.eq(sample(tackle,impact).heroX,62,"camera returns before the damage blink")
for i=0,2 do
  local tick=impact+i*12
  T.check(sample(tackle,tick,hero).light<0.1,"incoming damage silhouette")
  T.eq(sample(tackle,tick+4,hero).alpha,0,"invisible blink phase")
  T.eq(sample(tackle,tick+8,hero).alpha,1,"visible blink phase")
end
tackle=scripted({kind="hit",move={id=33,target=0},source=hero,target=foe,lead=126/60})
T.eq(sample(tackle,contact).foeX,132,"player Tackle focuses the opponent")
battle.p.noScene=true
scripted(tackle)
T.eq(sample(tackle,contact).foeX,184,"disabling scenes skips the pan")
T.eq(sample(tackle,impact+4,foe).alpha,1,"disabling scenes skips the blink")
battle.p.noScene=false

-- Fly: gone at the end of the first turn, and until the second lands.
battle.cart=require("tests.gen5._black_move_script")({[19]={{{57,5},{28,14,3},{57,5},{77}},{{57,10},{28,14,4},{57,5},{77}}}})
local fly={id=19,target=0}
battle.stages[hero].hidden="air"
local up=scripted({kind="move",move=fly,source=hero,target=foe,lead=1,charge=true})
T.eq(sample(up,-10,hero).alpha,1,"visible while the move is announced")
T.eq(sample(up,2,hero).alpha,1,"visible before the leap")
T.eq(sample(up,9,hero).alpha,0,"gone after it")
T.eq(sample(nil,0,hero).alpha,0,"and between the turns")
battle.stages[hero].hidden=nil
local down=scripted({kind="hit",move=fly,source=hero,target=foe,lead=1})
T.eq(sample(down,-10,hero).alpha,0,"still away as the attack is announced")
T.eq(sample(down,5,hero).alpha,0,"until it comes down")
T.eq(sample(down,14,hero).alpha,1,"back for the hit")

local ball={kind="throw",shakes=3,target=foe,lead=90/60}
battle.cameraStart=Camera.command
T.eq(sample(ball,-90).heroX,90,"capture starts at bag framing")
T.eq(sample(ball,-60).heroX,62,"capture settles before the Ball flies")
T.eq(sample(ball,0).heroX,62,"no jump when the throw starts")
battle.cameraStart=nil
T.eq(sample(ball,Capture.open).foeX,128,"camera and Ball share the capture centre")
T.eq(sample(ball,Capture.close,foe).scale,0,"absorption finishes before the bounce")
battle.caught=true
T.eq(sample(nil,0).foeY,133,"capture stays framed through the Pokédex message")
battle.caught=false
local faint={kind="faint",target=foe}
local sink=Motion.sink(faint)*60
T.eq(sample(faint,sink-1,foe).sink,0,"hold pose through faint cry")
T.eq(sample(faint,sink+10,foe).sink,1,"sprite disappears below the stage")

battle.mode="commands"
battle.cameraStart=Camera.action
T.eq(sample(nil,7).heroY,171,"seven-tick transition to the command menu")
T.check(sample(nil,640).heroX>150,"idle camera sweeps across the field")
T.eq(sample(nil,1200).heroY,171,"idle camera restores command framing")
T.check(Motion.camera(battle,true).heroY<140,"single-screen controls leave room for the actor")
T.finish("Black battle camera")
