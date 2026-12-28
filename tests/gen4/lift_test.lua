-- HEARTGOLD_ROM=/path/to/your.nds luajit tests/gen4/lift_test.lua
-- What lift scripts ask for (ops 240 to 242, 488 and 852), one at a time. The
-- Lighthouse's own lift is played in olivine_story_test.lua.
local T=require("tests.harness").suite("HeartGold lifts")
local Lift=require("src.core.game4.field.ops.Lift")
local vars={}
local function get(_,x) return x>=0x4000 and (vars[x] or 0) or x end
local function set(_,x,v) vars[x]=v end
local heard,playing={},{}
local audio={effectPlaying=function(_,id) return playing[id]==true end,
  stopEffect=function(_,id) playing[id]=nil;heard[#heard+1]="stop"..id end}
local game={audio=audio,world={},dualScreen=true,effect=function(_,id) playing[id]=true;heard[#heard+1]=id end}
local s={p={map=441,vars={}},game=game,buffers={},get=get,set=set,flush=function() end}
local ops=Lift.ops

-- The way out, as numbers or variables.
ops[241].run(s,0x4001)
T.eq(vars[0x4001],0,"no way out yet")
vars[0x4002]=195
ops[240].run(s,0x4002,1,5,3,1)
T.same(s.p.dynamicWarp,{map=195,warp=1,x=5,z=3,dir="down"},"the warp a script chooses")
ops[241].run(s,0x4001)
T.eq(vars[0x4001],5,"Department Store 5F")
for map,floor in pairs({[115]=0,[225]=1,[189]=0,[190]=1,[200]=0,[191]=1,[375]=5,[379]=3,[60]=0}) do
  s.p.dynamicWarp.map=map
  ops[241].run(s,0x4001)
  T.eq(vars[0x4001],floor,"floor of map "..map)
end

-- One tick to load, the lights, the bell, and one tick more.
local ride=coroutine.wrap(ops[488].run)
local kind,task=ride(s,1,2)
T.eq(kind,"task","the script waits")
local ticks,shown=0,{}
playing[1521]=nil
while not task:update(1/30) do
  ticks=ticks+1
  local now=game.world.playing
  if now then shown[#shown+1]=now.tick;T.check(now.id==208 and now.clip==2,"the panel's second clip") end
  if ticks==30 then playing[1553]=nil end -- the motor's clip runs out
  if ticks==70 then playing[1521]=nil end
  assert(ticks<200)
end
T.check(#shown==60 and shown[1]==0 and shown[60]==59,"two turns of thirty ticks")
T.same(heard,{1553,1553,"stop1553",1521},"the motor goes on until the bell")
T.eq(ticks,71,"and the script goes on after the bell")

local rom=os.getenv("HEARTGOLD_ROM")
if not rom then T.finish();return end
local file=assert(io.open(rom,"rb"))
local cart=require("src.import.gen4.Cart").open(file:read("*a"))
file:close()
game.dialogue=require("src.core.game4.Dialogue").new(cart)
for floor,name in pairs({[0]="B1F",[1]="1F",[6]="6F"}) do
  ops[852].run(s,0,floor)
  T.eq(s.buffers[1],name,"name of floor "..floor)
end
-- The window with the floor, and where its two lines go.
local drawn
local hud={window=function(_,...) drawn={{...}} end,
  regular={draw=function(_,...) drawn[#drawn+1]={...} end}}
game.player=s.p
local function box(map,floor)
  s.p.map,s.p.vars["16385"],drawn=map,floor,nil
  ops[242].run(s,20,1,16385,floor)
  Lift.draw(hud,game)
  return drawn
end
T.same(box(441,6),{{160,8,88,32},{"Current Floor",160,8},{"6F",192,24}},"Goldenrod Department Store")
T.eq(box(441,0)[3][1],"B1F","its basement")
T.same(box(443,3)[3],{"ROOF",176,24},"the roof in Celadon City")
s.p.vars["16385"],drawn=0xffff,nil
Lift.draw(hud,game)
T.check(not drawn and not game.floorBox,"the script takes it away")
T.finish()
