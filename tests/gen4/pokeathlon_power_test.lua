-- The whole Power course as it really is, Block Smash, Circle Push and Goal
-- Roll: chosen at the desk, played well and not at all, on two screens and on
-- one, and what is saved of it.
package.path="./?.lua;"..package.path
local Paint=require("tests.gen4.support.pokeathlon_paint")
local Support=require("tests.gen4.support.pokeathlon")
local cart=Support.cart()
if not cart then print("SKIP pokeathlon_power_test: HEARTGOLD_ROM is not set");return end
local Players=require("tests.gen4.support.pokeathlon_players")
local Course=require("src.core.game4.pokeathlon.Course")
local Data=require("src.core.game4.pokeathlon.Data")
local Save=require("src.core.game4.pokeathlon.Save")
local names={[2]="CirclePush",[3]="BlockSmash",[9]="GoalRoll"}
local checks=0
local function eq(got,want,what)
  checks=checks+1
  if got~=want then error(("%s: got %s, wanted %s"):format(what,tostring(got),tostring(want)),2) end
end

eq(table.concat(Data.course(cart,1),","),"3,2,9","the three events")
eq(Course.ready(cart,1),true,"are all there")

-- A press of the mouse or a finger gets to each event, on one screen and two.
for _,name in pairs(names) do
  for _,dual in ipairs{false,true} do
    local run=Players.start(cart,name,1)
    local ui=run.ui
    run.game.dualScreen=dual
    for _=1,400 do if ui.scene.phase=="play" then break end;ui:update(1/30) end
    local x,y=80,80
    ui:mousepressed(dual and x*2 or x+128,dual and y*2 or y+192,1)
    ui:update(1/30)
    eq(run.course.instructions,1,name.." is told")
    eq(ui.scene.stylus.x..","..ui.scene.stylus.y,"80,80","where it was pressed")
  end
end

-- good is whether anybody plays; look draws the events now and then.
local function course(seed,good,look)
  math.randomseed(seed)
  require("src.core.game4.Rng").seed(seed)
  local game,out=Support.game(cart,seed),{seen={},scores={}}
  local ui=Course.open(game,{number=1,supreme=false},function(r) out.result=r end)
  Players.aim=1
  out.ticks=Support.play(ui,60000,function(_,n)
    local scene=ui.scene
    local name=scene and scene.hud and names[scene.hud.event]
    if name then
      out.seen[name]=true
      if good then Players[name](ui,scene,n) end
      if scene.result then out.scores[name]=scene.result end
    else
      Players.hold(ui)
      Support.autoplay(ui,n)
    end
    if look and name and n%97==0 and not next(ui.fades) then
      Paint.panel(ui,n%2==0)
      if ui.light.bottom==1 then eq(Paint.colors(0,n%2==0 and 192 or 96,256,96)>8,true,name.." is to be seen") end
    end
  end)
  Paint.stop()
  out.game=game
  return out
end

local won=0
for seed=1,3 do
  local out=course(seed,true,seed==1)
  local p,r=out.game.player,out.result
  eq(out.game.menu,nil,"the panel closed");eq(Save.valid(p.pokeathlon),true,"what is saved is valid")
  eq(out.seen.CirclePush and out.seen.BlockSmash and out.seen.GoalRoll,true,"all three were played")
  eq(Save.points(p),r.total,"points as announced");eq(Save.count(p,"joined"),1,"one course")
  for event,name in pairs(names) do
    eq(Save.event(p,event).times,1,name.." once")
    eq(Save.event(p,event).top[1].score>0,true,"with a result")
  end
  if r.rank==0 then won=won+1 end
  eq(Save.hasMedal(p,155,1),r.rank==0,"medals for winners only")
  eq(Save.count(p,"tackles")>0 and Save.count(p,"dashes")>0,true,"hits and dashes were counted")
end
eq(won>=2,true,"it can be won")
for seed=1,2 do
  local out=course(seed,false)
  eq(out.result.rank>0,true,"nobody wins by standing about")
  eq(Save.valid(out.game.player.pokeathlon),true,"valid all the same")
end
print("pokeathlon_power_test: "..checks.." checks passed")
