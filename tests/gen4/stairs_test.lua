-- Exercise transitions through Game4's normal update loop. Simulation state
-- stays on either landing while cast() gives the renderer the path between.
local T=require("tests.harness").suite("HeartGold stair and cutscene integration")
local Game=require("src.core.Game4")
local Profile=require("src.core.game4.Profile")
local Stairs=require("src.core.game4.field.Stairs")
local World=require("src.core.game4.World")
local function noop() end
local game=Game.new()
game.input:init(true)
local effects={}
game.audio={play=noop,cry=noop,update=noop,stopEffect=function(_,id) effects[id]=0 end,
  effect=function(_,id) effects[id]=(effects[id] or 0)+1 end}
local p=Profile.new(0,"Ethan")
game.player=p
game.scene={lifting=noop,update=noop,height=function() return 16 end,world={player=p}}
local function ticks(n)
  for _=1,n do game:update(1/30) end
end

-- A self-contained transition also runs in CI without a cartridge.
local d={stairs=95,fromX=3,fromZ=4,toX=3,toZ=3,map=63,x=3,z=3,dir="right"}
p.x,p.z,p.dir=3,4,"left"
game.place=function(self) self.motion=nil end
game.world={step=function(_,map,x,z,dir)
  assert(map==63 and x==3 and z==3 and dir=="left")
  return {warp=true,fromX=3,fromZ=3}
end}
game.motion=Stairs.new(game,d,1,8)
game:updateMotion(9.5/30)
game:updateMotion(8/30)
local h=game:cast()[1]
T.check(h.x==2.5 and h.frame==1 and p.x==3 and p.map==64,"half-step into the stairwell")
game:action("z")
game:action("left")
T.check(not game.buffer,"input during stairs cannot leak into the arrival")
game:updateMotion(11/30)
T.check(effects.stairs==1 and p.map==64 and game.motion.opacity==0.5,"fade out after walking in")
game:updateMotion(3/30)
T.check(p.map==63 and game.motion.opacity==1 and game:cast()[1].x==2,"switch floors at black")
game:updateMotion(41/30)
T.check(game.motion.opacity==1,"83 display frames fully black")
game:updateMotion(0.5/30)
T.check(game.motion.opacity<1,"reveal after black")
game:updateMotion(7/30)
h=game:cast()[1]
T.check(h.x==2.5 and h.dir=="right" and h.frame==1 and game.motion.opacity==0,"animated step out")
game:updateMotion(22/30)
T.check(not game.motion and game.blockedDir=="left" and p.x==3 and p.z==3,"stop on the arrival mat")

local rom=os.getenv("HEARTGOLD_ROM")
if not rom then T.finish();return end
local file=assert(io.open(rom,"rb"))
local cart=require("src.import.gen4.Cart").open(file:read("*a"))
file:close()
game.place=nil
game.cart,game.world,game.strict=cart,World.new(cart,function() return 100 end),true
game.dialogue=require("src.core.game4.Dialogue").new(cart)
game.font=require("src.core.game4.Font").new(cart)
game.hud=require("src.core.game4.Hud").new(cart,game.font)
p.map,p.x,p.z=64,3,5
game:place()
ticks(1)
game:walk("up")
ticks(8)
T.check(p.map==64 and p.z==4 and not game.motion,"walking onto mat does not warp")
game:walk("left")
ticks(101)
T.check(game.motion and not game.events.thread and not game.dialog,"Mom waits for exit step")
ticks(1)
T.check(p.x==3 and p.z==3 and p.map==63 and not game.motion,"correct downstairs landing")
local mom=game.world:object(63,0)
T.check(mom.x==6 and mom.z==7,"Mom starts in the kitchen")
local sawStride,sawTurn
for _=1,120 do
  ticks(1)
  if p.dir=="down" and mom.dir=="up" and mom.z==7 then sawTurn=true end
  if mom.x%1~=0 and mom.frame and mom.frame>0 then sawStride=true end
  if game.dialog then break end
end
T.check(sawTurn and sawStride,"parallel turns followed by animated approach")
T.check(game.dialog and not p.bag and p.x==mom.x and p.z+1==mom.z
  and mom.dir=="up" and p.dir=="down","face each other before the first unlock")
local slots,previous,returned={},nil,false
for _=1,600 do
  if game.unlock~=previous then
    previous=game.unlock
    if previous then
      slots[#slots+1]=previous.slot
      T.check(previous.message and effects[1418]==#slots,"fanfare follows the message")
    end
  end
  if game.dialog then game.textTime=1e7; game:advance("z") end
  if mom.x%1~=0 then returned=true end
  if not game.events.thread then break end
  ticks(1)
end
T.eq(table.concat(slots,","),"3,5,6,7","Bag, Trainer Card, Save, Options")
T.check(not game.unlock and not game.events.thread and returned and mom.x==6 and mom.z==7,
  "walk back to kitchen and release the controls")
game:walk("left")
ticks(103)
T.check(p.map==64 and p.x==3 and p.z==4 and not game.motion,"return upstairs")

p.map,p.x,p.z=110,10,15
game:place()
game:walk("up")
ticks(8)
h=game:cast()[1]
T.check(h.sprite==248 and h.y==32 and h.frame==8,"rise with ladder sprite")
ticks(14)
T.check(p.map==155 and game:cast()[1].y==-16,"emerge from below")
ticks(24)
T.check(not game.motion and p.x==11 and p.z==13,"step north off ladder")
game:walk("down")
ticks(16)
T.eq(game:cast()[1].y,0,"descend into floor after approach")
ticks(38)
T.check(not game.motion and p.map==110 and p.x==10 and p.z==16,"step south off ladder")

p.map,p.x,p.z=69,13,17
p.flags["403"]=true -- The Wi-Fi Club attendant otherwise blocks this landing.
game:place()
for _,map in ipairs({144,69}) do
  game:walk("right")
  ticks(8)
  local first=game.motion:escalatorFrame()
  ticks(5)
  T.check(first~=game.motion:escalatorFrame() and game:cast()[1].frame==0,
    "escalator moves while feet are still")
  ticks(17)
  T.check(p.map==map and game.motion.opacity==1,"escalator floor switch")
  ticks(32)
  T.check(p.x==13 and p.dir=="left" and not game.motion and effects.escalator==0,
    "step off and end escalator sound")
end

-- The same ladder can be approached from either side. Holding up
-- continues north on the new floor. Holding down would immediately
-- climb back through the very same hole.
local function hold(map,x,z,dir)
  p.map,p.x,p.z,p.dir=map,x,z,dir
  game:place()
  ticks(1)
  game:keypressed(dir)
end
hold(110,10,15,"up")
ticks(49)
T.check(p.map==155 and game.motion and game.motion.dest.z==12,"continue past the ladder")
game:keyreleased("up")
ticks(12)
T.check(not game.motion and p.z==12,"stop after releasing on the next floor")
hold(35,518,271,"up")
ticks(36)
T.check(p.map==35 and p.x==518 and p.z<269,"walk past the mouth of a gate")
game:keyreleased("up")
ticks(12)
-- As in the original, the Pokémon only shows once the player has stepped on.
local starter,party=p.starter,p.party
p.starter,p.party=155,{{species=155,level=12,hp=30,maxHp=30,moves={33}}}
for _,gate in ipairs({{10,"right",35,518},{1,"left",73,511}}) do
  local x,dir,map,mouth=unpack(gate)
  local on=mouth+(dir=="right" and 1 or -1)
  hold(97,x,7,dir)
  game:keyreleased(dir)
  ticks(60)
  T.check(p.map==map and p.x==mouth and p.z==269 and p.dir==dir and not game.motion,"out in the gate's mouth "..map)
  T.check(not game:followerVisible(),"alone at first "..map)
  game:walk(dir)
  ticks(9)
  T.check(p.x==on and game:followerVisible() and game.follower.x==mouth and game.follower.z==269,"followed out of the gate "..map)
end
p.starter,p.party,game.follower=starter,party,nil
hold(110,10,14,"down")
ticks(80)
T.check(p.map==155 and p.z==13 and not game.motion,"do not climb straight back down")
game:keyreleased("down")
ticks(1)
game:keypressed("down")
ticks(1)
game:keyreleased("down")
T.check(p.map==155 and p.z==13 and p.dir=="down" and not game.motion,"first press from standstill turns down")
game:keypressed("down")
game:keyreleased("down")
ticks(60)
T.check(p.map==110 and p.z==16 and not game.motion,"a second press can return downstairs")
hold(69,13,17,"right")
ticks(85)
T.check(p.map==144 and p.x==13 and not game.motion,"do not retrigger the Center escalator")
game:keyreleased("right")
T.finish()
