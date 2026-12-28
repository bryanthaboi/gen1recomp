-- Ring Drop by itself: the edge, dashes and jumps, who gets the points for a
-- fall, strength and changing places, the computer's choices, a match won and
-- one lost with a fixed seed, and both screens.
package.path="./?.lua;"..package.path
if not os.getenv("HEARTGOLD_ROM") then print("SKIP pokeathlon_ring_drop_test: HEARTGOLD_ROM is not set");return end
local Throw=require("tests.gen4.support.pokeathlon_throw")
local Paint=Throw.Paint
local Save=require("src.core.game4.pokeathlon.Save")
local Math=require("src.core.game4.pokeathlon.events.RingDropMath")
local Mon=require("src.core.game4.pokeathlon.events.RingDropMon")
local Event=require("src.core.game4.pokeathlon.events.RingDrop")
local one=4096
local checks=0
local function eq(got,want,what)
  checks=checks+1
  if got~=want then error(("%s: got %s, wanted %s"):format(what,tostring(got),tostring(want)),2) end
end
local function wait(run,n) for _=1,n do run.ui:update(1/30) end end

-- The cartridge's numbers.
do
  local x,y=Math.normal(3*one,-4*one)
  eq(x,2458,"three fifths");eq(y,-3277,"four fifths back")
  eq(Math.length(3*one,-4*one),5*one,"a length");eq(Math.normal(0,0),0,"nowhere")
  eq(Math.mul(one/2,one/2),one/4,"a quarter");eq(Math.div(one,3*one),1365,"a third")
  eq(Math.int(-1.5),-1,"whole numbers lose what is behind the point")
  local a,b=Math.scale(2048,-one,1);eq(a,-2048,"half a step back");eq(b,0,"rounded down")
end

-- A ring in which nobody of the computer moves.
local function quiet(stats,seed)
  local run=Throw.start("RingDrop",seed or 1,stats)
  local scene=Throw.to(run,"play")
  scene.minds={}
  return run,scene
end
local function put(mon,x,y)
  mon.x,mon.y=x*one,math.floor(mon:now().mon:middle(y))*one
  mon.tx,mon.ty=mon.x,mon.y
end
local function middle(mon) return math.floor(mon.x/one),math.floor(mon.y/one) end

-- What the stars do, as the table of the cartridge has it.
do
  local _,scene=quiet({0,1,2,3,4})
  local m=scene.mons[1]:now()
  eq(m.power,6144,"power of a dash");eq(m.damage,6*one,"what it costs");eq(m.stamina,100*one,"strength")
  eq(m.speed,10240,"speed");eq(m.press,15*one,"power of a jump");eq(m.jump,2,"how high")
end

-- The edge.
do
  local _,scene=quiet()
  local mon=scene.mons[1]
  local function out(x,y) put(mon,x,y);return mon:outside() end
  eq(out(128,112),false,"the middle");eq(out(128,64),false,"the upper edge");eq(out(128,63),true,"behind it")
  eq(out(128,160),false,"the lower edge");eq(out(128,161),true,"before it")
  eq(out(48,64),false,"the upper left corner");eq(out(46,64),true,"beside it")
  eq(out(32,160),false,"the lower left one");eq(out(224,160),false,"the lower right one");eq(out(226,160),true,"beside that")
end

-- A flick dashes, a tap jumps, a drag walks.
do
  local run,scene=quiet({2,2,2,2,2})
  local mon,ui=scene.mons[1],run.ui
  local x,y=middle(mon)
  Throw.hold(ui,x,y);wait(run,2);Throw.hold(ui,x+30,y+10);wait(run,2);Throw.hold(ui);wait(run,2)
  eq(mon.state,"dashStart","a flick");eq(mon.dir,4,"to the right")
  wait(run,4);eq(mon.state,"dash","off it goes");wait(run,6);eq(mon.state,"dashEnd","and stops")
  eq(mon.x>(x+20)*one,true,"farther on");wait(run,16);eq(mon.state,"stand","it stands")
  x,y=middle(mon)
  Throw.hold(ui,x+3,y);wait(run,3);Throw.hold(ui);wait(run,2)
  eq(mon.state,"jumpStart","a tap");wait(run,15);eq(mon.height,32*one,"up")
  wait(run,30);eq(mon.height,0,"and down");eq(run.course.deeds[1][1].jumps,1,"counted")
  x,y=middle(mon)
  Throw.hold(ui,x,y);wait(run,2);Throw.hold(ui,x+40,y);wait(run,20)
  eq(math.floor(mon.x/one),x+40,"it walks to the stylus");eq(mon.state,"stand","")
  Throw.hold(ui);wait(run,3);eq(mon.state,"stand","long after, lifting it does nothing")
  eq(run.course.instructions,3,"told three times")
end

-- A dash costs the other strength and pushes it; over the edge it is worth ten more.
do
  local run,scene=quiet({4,2,2,2,2})
  local a,b=scene.mons[1],scene.mons[2]
  put(a,175,100);put(b,200,100)
  local full=b:now().left
  a.target={210,select(2,middle(b))}
  for _=1,14 do wait(run,1);if a.score>0 then break end end
  eq(a.score>=1,true,"a point for the hit");eq(b:now().left<full,true,"it hurts")
  eq(run.course.deeds[1][1].tackles>=1,true,"counted")
  local before=a.score
  for _=1,60 do wait(run,1);if b.state=="fallOut" then break end end
  eq(b.state,"fallOut","out it goes");eq(a.score,before+10,"ten points")
  eq(run.course.deeds[2][1].falls,1,"its fall");eq(run.course.deeds[2][1].selfImpedes,0,"not its own fault")
  wait(run,60);eq(b.member,2,"the next one comes");eq(b.state,"return","and can't be touched yet")
  eq(b:now().left,b:now().stamina,"with all its strength");wait(run,60);eq(b.state,"stand","ready")
end

-- One that was pushed onto a third: whoever began it gets the points.
do
  local _,scene=quiet()
  local a,b,c=scene.mons[2],scene.mons[3],scene.mons[4]
  a.state="dash";b:push(a,one,0);a.state="stand"
  c:push(b,one,0)
  eq(c.attacker,a,"the one behind it");eq(b.attacker,a,"");eq(a.score,1,"a hit");eq(b.score,0,"a bump is none")
  a.state="fall";b:push(a,one,0);eq(a.score,3,"two for a jump on it")
  a.score=199;b:push(a,one,0);eq(a.score,200,"never more than 200")
  c:fallOut();eq(a.score,200,"not then either")
  eq(b.vx,12*one,"nor faster than twelve pixels")
end

-- Out by itself costs ten, but nothing below zero.
do
  local run,scene=quiet()
  local mon=scene.mons[1]
  mon.score=4;put(mon,128,170);wait(run,1)
  eq(mon.state,"fallOut","out");eq(mon.score,0,"nothing left");eq(run.course.deeds[1][1].selfImpedes,1,"its own fault")
end

-- Changing places: only in its corner, by the button or by B; the others rest.
do
  local run,scene=quiet()
  local mon,ui=scene.mons[1],run.ui
  wait(run,1);eq(mon.status,0,"ready in its corner")
  put(mon,128,120);wait(run,1);eq(mon.status,3,"not over there")
  Throw.hold(ui,128,16);wait(run,2);eq(mon.status,4,"the button refuses");eq(mon.switching,nil,"")
  Throw.hold(ui);wait(run,2);eq(run.game.sounds[2204],1,"and is heard")
  put(mon,72,96);mon:now().left=20*one;wait(run,1);eq(mon.status,1,"high time")
  Throw.hold(ui,128,16);wait(run,2);Throw.hold(ui);eq(mon.switching,true,"off")
  local n=0
  while mon.switching and n<200 do wait(run,1);n=n+1 end
  eq(mon.member,2,"the next one");eq(mon.state,"return","back");eq(n<60,true,"soon")
  eq(mon.members[1].left>20*one,true,"the first one rests")
  wait(run,80)
  ui:keypressed("x");wait(run,3);eq(mon.switching,true,"B is the button")
  while mon.switching and n<300 do wait(run,1);n=n+1 end
  eq(mon.member,3,"the third");eq(run.course.deeds[1][1].switches,1,"counted")
  eq(run.course.deeds[1][2].switches,1,"for whoever left")
end

-- Worn out it rests for two seconds.
do
  local run,scene=quiet()
  local mon=scene.mons[1]
  mon:now().left=0;wait(run,1);eq(mon.exhausted,true,"worn out");eq(mon:canAct(),false,"it can do nothing")
  wait(run,59);eq(mon.exhausted,true,"still");wait(run,1);eq(mon.exhausted,false,"up again")
  eq(mon:now().left,20*one,"with a little")
end

-- The computer: it rams what stands before it more often than not, changes
-- for sure when it has nothing left, and never while it is strong.
do
  local _,scene=quiet()
  local Mind=require("src.core.game4.pokeathlon.events.RingDropMind")
  local mind=Mind.new(scene,scene.mons[2])
  put(scene.mons[2],120,110);put(scene.mons[1],140,110);put(scene.mons[3],40,150);put(scene.mons[4],220,150)
  scene.mons[2].dir=4
  local rams,jumps=0,0
  for _=1,1000 do
    mind.mon.target,mind.mon.wantsJump,mind.chasing=nil,false,false
    mind:decide()
    if mind.mon.target then rams=rams+1 elseif mind.mon.wantsJump then jumps=jumps+1 end
  end
  eq(rams>760 and rams<840,true,"four in five: "..rams);eq(jumps<30,true,"a few jumps: "..jumps)
  scene.mons[1].x=200*one;rams=0
  for _=1,300 do mind.mon.target=nil;mind:decide();if mind.mon.target then rams=rams+1 end end
  eq(rams,0,"nobody near, nobody rammed")
  local m=mind.mon:now()
  m.left=0;for _=1,50 do eq(mind:tires(),true,"has to go") end
  m.left=m.stamina;for _=1,50 do eq(mind:tires(),false,"stays") end
  -- Strength decides whom it follows.
  mind.chasing=false
  scene.mons[3]:now().left=one
  local seen={}
  for _=1,200 do mind.chasing=false;mind.chased=nil;mind:decide();if mind.chased then seen[mind.chased.team]=(seen[mind.chased.team] or 0)+1 end end
  eq((seen[3] or 0)>(seen[1] or 0) and (seen[4] or 0)==0,true,"mostly the weakest")
end

-- The pad: the hand walks, A holds; a short push while it is held dashes.
do
  local run,scene=quiet()
  local down={}
  run.ui.down=function(_,key) return down[key] end
  local mon=scene.mons[1]
  local x,y=middle(mon)
  eq(Math.length(scene.stylus.x-x,scene.stylus.y-y)<=80,true,"the hand begins at it")
  down.z=true;wait(run,2);down.right=true;wait(run,4);down.z,down.right=nil,nil;wait(run,2)
  eq(mon.state,"dashStart","a flick with the pad");eq(scene.stylus.pad,true,"the hand is to be seen")
  wait(run,40)
  down.z=true;wait(run,2);down.z=nil;wait(run,2);eq(mon.state,"jumpStart","a tap with the pad")
end

-- Won and lost, the record, the board, and both screens on one and on two.
do
  local run=Throw.finish(Throw.start("RingDrop",2),Throw.players.RingDrop)
  local r=run.result
  eq(r[1]>math.max(r[2],r[3],r[4]),true,"it can be won: "..table.concat(r," "))
  eq(run.ticks<2300,true,"after its minute");eq(run.game.sounds[2200],1,"a new record is announced")
  for _,id in ipairs{2256,2257,2261,2206,2230,2229} do eq((run.game.sounds[id] or 0)>0,true,"sound "..id) end
  eq(run.game.levels[2261],64,"the dashes of the others at half volume");eq(run.game.levels[2257],nil,"the player's own not")
  eq(Event.words(run.ui,r[1]):find(tostring(r[1]),1,true)~=nil,true,"the board names the points")
  local again=Throw.finish(Throw.start("RingDrop",2),function(ui,scene,n)
    Throw.players.RingDrop(ui,scene,n)
    if n%173~=0 or next(ui.fades) then return end
    for _,dual in ipairs{true,false} do
      Paint.panel(ui,dual)
      eq(Paint.colors(dual and 0 or 64,0,128,dual and 192 or 96)>16,true,"the upper screen at "..n)
      eq(Paint.colors(dual and 0 or 64,dual and 192 or 96,128,dual and 192 or 96)>10,true,"the touch screen at "..n)
    end
    Paint.stop()
  end)
  eq(table.concat(again.result," "),table.concat(r," "),"the same seed, the same event")
  local lost=0
  for seed=1,3 do
    local other=Throw.start("RingDrop",seed)
    Save.addResult(other.game.player,7,100,{})
    Throw.finish(other,Throw.idle)
    if other.result[1]<math.max(other.result[2],other.result[3],other.result[4]) then lost=lost+1 end
    eq(other.game.sounds[2200],nil,"no record");eq(other.course.instructions,0,"nothing was said")
  end
  eq(lost,3,"nobody wins by standing about")
end
print("pokeathlon_ring_drop_test: "..checks.." checks passed")
