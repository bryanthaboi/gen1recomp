-- Pennant Capture without a window: won and lost with a finger and with the
-- pad, its rules one by one, and all of the Speed Course.
package.path="./?.lua;"..package.path
local Support=require("tests.gen4.support.pokeathlon")
local cart=Support.cart()
if not cart then print("SKIP pokeathlon_pennant_capture_test: HEARTGOLD_ROM is not set");return end
local Run=require("tests.gen4.support.pokeathlon_run")
local Course=require("src.core.game4.pokeathlon.Course")
local Event=require("src.core.game4.pokeathlon.events.PennantCapture")
local Save=require("src.core.game4.pokeathlon.Save")
local one=Run.Fixed.one
local checks=0
local function eq(got,want,what)
  checks=checks+1
  if got~=want then error(("%s: got %s, wanted %s"):format(what,tostring(got),tostring(want)),2) end
end
local function best(result) for t=2,4 do if result[t]>=result[1] then return false end end;return true end
local function sum(run,name) return Run.total(run.course,name) end

-- ------- whole games

-- 60 seconds, the count before them and "Finish" after them.
local idle=Run.start(cart,Event,1)
eq(Support.play(idle.ui,4000),2124,"how long it takes")
eq(idle.result[1],0,"nothing comes by itself");eq(idle.course.instructions,0,"nothing was told")
for team=2,4 do eq(idle.result[team]>=10 and idle.result[team]<=60,true,"computer team "..team) end
eq(best(idle.result),false,"idling loses")

local won,lost
for seed=4,5 do
  local run=Run.start(cart,Event,seed)
  Support.play(run.ui,4000,Run.each(1))
  won=won or best(run.result) and run
  eq(run.result[1],sum(run,"points"),"every pennant was brought by somebody")
  eq(sum(run,"switches")>=3,true,"everybody had a turn");eq(run.course.instructions>100,true,"flicks were counted")
  eq(sum(run,"tackles")>0,true,"bumps were counted")
  eq((run.game.sounds[2253] or 0)>100 and run.game.sounds[1506]>0 and run.game.sounds[2191]>0,true,"it can be heard")
  eq(#run.game.music,1,"the music began")
end
eq(won~=nil,true,"a good hand wins")
lost=Run.start(cart,Event,2)
Support.play(lost.ui,4000,Run.each(1))
eq(lost.result[1]>0 and not best(lost.result),true,"the same hand can lose")
local again=Run.start(cart,Event,2)
Support.play(again.ui,4000,Run.each(1))
eq(table.concat(again.result,","),table.concat(lost.result,","),"the same numbers, the same game")

local pad=Run.start(cart,Event,1)
Support.play(pad.ui,4000,Run.each(1,{pad=true}))
eq(pad.result[1]>=10,true,"the pad brings pennants too")
eq(pad.scene.stylus.pad,true,"and nothing touched the screen")

-- ------- rules

local function ready(seed,opts)
  local run=Run.start(cart,Event,seed or 1,opts)
  while run.scene.phase~="race" do run.ui:update(1/30) end
  -- Nobody else moves.
  run.scene.computers=function() end
  return run,run.scene
end
local function at(team,x,y,vx,vy)
  team.place,team.speed={x=x*one,y=y*one},{x=(vx or 0)*one,y=(vy or 0)*one}
end
local function away(scene) for t=2,4 do at(scene.teams[t],144+(t-2)*60,110) end end

-- A flick: only near the Pokémon, no longer than a second, up to its top speed.
local run,scene=ready()
away(scene)
local own=scene.teams[1]
at(own,256,250)
scene.blocks={}
local function drag(ticks,x,dy)
  Run.finger(run.ui,x or 128,96);run.ui:update(1/30)
  for _=1,ticks do Run.finger(run.ui,x or 128,96+(dy or -40));run.ui:update(1/30) end
  Run.finger(run.ui);run.ui:update(1/30);run.ui:update(1/30)
end
drag(1,10);eq(own.speed.y,0,"too far away to flick")
drag(35);eq(own.speed.y,0,"too slow for a flick")
drag(3);eq(own.speed.y<0,true,"a flick up")
eq(Run.Fixed.mag(own.speed)<=own.stats[1].top*one,true,"not over its top speed")
eq(own.direction,1,"it looks up")
drag(3,nil,40)
eq(own.speed.y>=0,true,"and back down");eq(own.direction,2,"it looks down")

-- Pennants: nine at most. A knock over takes two of them.
run,scene=ready()
own=scene.teams[1]
away(scene)
scene.blocks={}
own.pennants=8
local function onto(n) local spot=scene.spots[scene.pennants[n].spot];at(own,spot.x,spot.y) end
onto(1);scene:pickUp(own);eq(own.pennants,9,"nine fit")
onto(2);scene:pickUp(own);eq(own.pennants,9,"a tenth does not");eq(own.full,true,"and is refused aloud")
eq(scene.pennants[2].active,true,"it stays there");eq(scene.pennants[1].active,false,"the other is gone")
scene:refill();eq(scene.pennants[1].active,true,"until a new one is put up")
local rival=scene.teams[2]
at(own,256,250,0,-2);at(rival,256,256,0,-6)
own.direction,rival.direction=1,1
scene:bump()
eq(own.pennants,7,"it lost two");eq(rival.pennants,2,"to the faster one")
eq(own.down>0,true,"and lies there");eq(sum(run,"failures"),1,"which counts");eq(own.freeze,6,"a moment of shock")
eq(sum(run,"tackles"),1,"one bump")
scene:bump();eq(sum(run,"tackles"),1,"one contact is one bump")
-- Head on nobody falls.
run,scene=ready()
own,rival=scene.teams[1],scene.teams[2]
away(scene)
own.pennants=5
at(own,256,250,0,-2);at(rival,256,244,0,6)
own.direction,rival.direction=1,2
scene:bump();eq(own.pennants,5,"head on nothing is lost");eq(own.down,nil,"and nobody falls")

-- The goal: one point after the other, then the next one takes over.
own.pennants=3
at(own,256,412);at(rival,144,110)
own.freeze,own.contacts=0,{}
for _=1,8 do run.ui:update(1/30) end
eq(own.depositing,true,"it hands them over");eq(own.score<3 and own.score>0,true,"one by one")
eq(scene:total(own),3,"all of them count at once")
for _=1,140 do run.ui:update(1/30) end
eq(own.member,2,"the second one is on");eq(own.swapping,false,"and may run");eq(own.score,3,"three points")
eq(run.course.deeds[1][1].points,3,"by the first one");eq(run.course.deeds[1][1].switches,1,"who changed")
-- A block stops and throws back.
scene.blocks={{x=256,y=200}}
at(own,256,236,0,-20);own.wall=nil
scene:run(own)
eq(own.speed.y>0,true,"it bounces off a block");eq(own.place.y>=(200+16)*one,true,"and stays outside")

-- ------- the Speed Course

eq(Course.ready(cart,0),true,"the Speed Course is open")
for seed,opts in ipairs{{},{pad=true}} do
  local game,result=Support.game(cart,seed),nil
  local p=game.player
  local ui=Course.open(game,{number=0,supreme=false},function(r) result=r end)
  Support.play(ui,60000,Run.course(opts))
  eq(game.menu,nil,"the course is over");eq(Save.valid(p.pokeathlon),true,"saved data is valid")
  eq(Save.points(p),result.total,"points as announced")
  for _,event in ipairs{0,1,6} do
    eq(Save.event(p,event).times,1,"event "..event.." was played");eq(Save.record(p,event)~=nil,true,"and has a record")
  end
  eq(Save.count(p,"instructions")>50,true,"flicks were saved");eq(Save.count(p,"switches")>0,true,"changes were saved")
  eq(game.music[#game.music]~=1137,true,"the music of the last round is another")
end
print(("pokeathlon_pennant_capture_test: %d checks passed"):format(checks))
