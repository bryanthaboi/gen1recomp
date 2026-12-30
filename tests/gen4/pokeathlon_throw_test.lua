-- Lamp Jump, Ring Drop and Snow Throw as one course, chosen at the desk and
-- played well and not at all. On the cartridge each belongs to a course of its
-- own (2, 3 and 4), so the list of events is replaced here.
package.path="./?.lua;"..package.path
if not os.getenv("HEARTGOLD_ROM") then print("SKIP pokeathlon_throw_test: HEARTGOLD_ROM is not set");return end
local Throw=require("tests.gen4.support.pokeathlon_throw")
local Support=require("tests.gen4.support.pokeathlon")
local Course=require("src.core.game4.pokeathlon.Course")
local Data=require("src.core.game4.pokeathlon.Data")
local Save=require("src.core.game4.pokeathlon.Save")
local cart=Throw.cart
local names={[5]="LampJump",[7]="RingDrop",[8]="SnowThrow"}
local checks=0
local function eq(got,want,what)
  checks=checks+1
  if got~=want then error(("%s: got %s, wanted %s"):format(what,tostring(got),tostring(want)),2) end
end

eq(Data.course(cart,2)[1],8,"Snow Throw opens the third course");eq(Data.course(cart,3)[1],7,"Ring Drop the fourth")
eq(Data.course(cart,4)[1],5,"Lamp Jump the last")
local real=Data.course
Data.course=function() return {5,7,8} end
eq(Course.ready(cart,2),true,"all three are there")

-- A press of the mouse or a finger gets to each event, on one screen and two.
for _,name in pairs(names) do
  for _,dual in ipairs{false,true} do
    local run=Throw.start(name,1)
    local ui=run.ui
    run.game.dualScreen=dual
    Throw.to(run,"play")
    ui:mousepressed(dual and 160 or 208,dual and 160 or 272,1)
    ui:update(1/30)
    eq(run.course.instructions,1,name.." is told")
    eq(ui.scene.stylus.x..","..ui.scene.stylus.y,"80,80","where it was pressed")
  end
end

local function course(seed,good)
  math.randomseed(seed)
  local game,out=Support.game(cart,seed),{seen={}}
  local ui=Course.open(game,{number=2,supreme=false},function(r) out.result=r end)
  Support.play(ui,60000,function(_,n)
    local scene=ui.scene
    local name=scene and scene.hud and names[scene.hud.event]
    if name then
      out.seen[name]=true
      if good then Throw.players[name](ui,scene,n) end
    else
      Throw.hold(ui)
      Support.autoplay(ui,n)
    end
  end)
  out.game=game
  return out
end

local won=0
for seed=1,3 do
  local out=course(seed,true)
  local p,r=out.game.player,out.result
  eq(out.game.menu,nil,"the panel closed");eq(Save.valid(p.pokeathlon),true,"what is saved is valid")
  eq(out.seen.LampJump and out.seen.RingDrop and out.seen.SnowThrow,true,"all three were played")
  eq(Save.points(p),r.total,"points as announced");eq(Save.count(p,"joined"),1,"one course")
  for event,name in pairs(names) do
    eq(Save.event(p,event).times,1,name.." once")
    eq(Save.event(p,event).top[1].score>0,true,"with a result")
  end
  if r.rank==0 then won=won+1 end
  eq(Save.hasMedal(p,155,2),r.rank==0,"medals for winners only")
  for _,name in ipairs{"tackles","jumps","points","instructions","failures"} do
    eq(Save.count(p,name)>0,true,name.." were counted")
  end
end
eq(won>=2,true,"it can be won")
for seed=1,2 do
  local out=course(seed,false)
  eq(out.result.rank>0,true,"nobody wins by standing about")
  eq(Save.valid(out.game.player.pokeathlon),true,"valid all the same")
end
Data.course=real
print("pokeathlon_throw_test: "..checks.." checks passed")
