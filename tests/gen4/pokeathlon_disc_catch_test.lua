-- Disc Catch without a window: won and lost with a finger and with the pad, and
-- its rules one by one.
package.path="./?.lua;"..package.path
local Support=require("tests.gen4.support.pokeathlon")
local cart=Support.cart()
if not cart then print("SKIP pokeathlon_disc_catch_test: HEARTGOLD_ROM is not set");return end
local Run=require("tests.gen4.support.pokeathlon_run")
local Course=require("src.core.game4.pokeathlon.Course")
local Data=require("src.core.game4.pokeathlon.Data")
local Event=require("src.core.game4.pokeathlon.events.DiscCatch")
local Save=require("src.core.game4.pokeathlon.Save")
local Fixed=Run.Fixed
local one=Fixed.one
local checks=0
local function eq(got,want,what)
  checks=checks+1
  if got~=want then error(("%s: got %s, wanted %s"):format(what,tostring(got),tostring(want)),2) end
end
local function best(result) for t=2,4 do if result[t]>=result[1] then return false end end;return true end
local function sum(run,name) return Run.total(run.course,name) end

-- ------- whole games

local idle=Run.start(cart,Event,1)
eq(Support.play(idle.ui,4000),2118,"how long it takes")
eq(idle.result[1],0,"nobody jumps alone");eq(best(idle.result),false,"idling loses")
local all=0
for team=2,4 do all=all+idle.result[team] end
eq(all>5,true,"the computer catches some")
eq(idle.game.sounds[2243]>20,true,"discs were launched")

local won=Run.start(cart,Event,4)
Support.play(won.ui,4000,Run.each(4))
eq(best(won.result),true,"a good hand wins")
eq(sum(won,"points")>5 and sum(won,"jumps")>=sum(won,"points"),true,"catches and jumps were counted")
eq(won.result[1]>sum(won,"points"),true,"most catches are worth more than one")
eq(sum(won,"falls"),sum(won,"failures"),"a fall is a failure")
for _,id in ipairs{2189,2206,2230,2243,2244,2245} do eq((won.game.sounds[id] or 0)>0,true,"sound "..id) end
eq(won.scene.board[1],won.result[1],"the board shows it")
local again=Run.start(cart,Event,4)
Support.play(again.ui,4000,Run.each(4))
eq(table.concat(again.result,","),table.concat(won.result,","),"the same numbers, the same game")
local pad=Run.start(cart,Event,4)
Support.play(pad.ui,4000,Run.each(4,{pad=true}))
eq(best(pad.result),true,"the pad can win")
local lost=Run.start(cart,Event,7)
Support.play(lost.ui,4000,Run.each(4,{pad=true}))
eq(lost.result[1]>0 and not best(lost.result),true,"and lose")

-- ------- rules

-- What a place is worth, with the corners of each band.
for _,v in ipairs{{128,20,1},{128,64,1},{128,72,2},{128,119,2},{128,120,3},{128,159,3},{128,160,5},
  {16,64,2},{200,64,2},{64,64,1},{16,56,2},{48,56,1},{8,48,2},{24,48,1},{8,112,3},{8,152,5},{240,152,5}} do
  eq(Event.worth(v[1],v[2]),v[3],"a disc at "..v[1]..","..v[2])
end

local function ready(opts)
  local run=Run.start(cart,Event,1,opts)
  while run.scene.phase~="race" do run.ui:update(1/30) end
  run.scene.computers,run.scene.launch=function() end,function() end
  return run,run.scene,run.scene.teams[1]
end
local function go(run,n) for _=1,n do run.ui:update(1/30) end end
local function on(run,v) Run.finger(run.ui,math.floor(v.place.x/one),math.floor(v.place.y/one)) end
local stats={4,4,4,4,4}

-- A tap jumps, a long touch does not, a drag moves.
local run,scene,own=ready({stats=stats})
local first=own.mons[1]
on(run,first);go(run,2);Run.finger(run.ui);go(run,2)
eq(first.state,"jump","a tap jumps");eq(sum(run,"jumps"),1,"and counts")
go(run,2*first.half);eq(first.state,"field","and it lands")
on(run,first);go(run,8);Run.finger(run.ui);go(run,2)
eq(first.state,"field","a long touch does nothing")
on(run,first);go(run,1);Run.finger(run.ui,100,90);go(run,60);Run.finger(run.ui);go(run,2)
eq(math.abs(first.place.x-100*one)<=8*one and math.abs(first.place.y-90*one)<=8*one,true,"a drag moves it")

-- Over the edge: 90 ticks in the water, then back where it began.
local second=own.mons[2]
on(run,second);go(run,1);Run.finger(run.ui,0,90)
local ticks=0
while second.state~="fallen" and ticks<200 do go(run,1);ticks=ticks+1 end
eq(second.state,"fallen","it fell");eq(sum(run,"falls"),1,"which counts");eq(sum(run,"selfImpedes"),1,"as the player's fault")
Run.finger(run.ui)
go(run,10);eq(second.look.hidden,true,"it is gone")
go(run,79);eq(second.state,"fallen","for three seconds")
go(run,2);eq(second.state,"field","and is back");eq(second.place,second.home,"where it began")
eq(second.look.hidden,false,"to be seen")

-- Only somebody in the air catches.
local disc=scene.discs[1]
local third=own.mons[3]
local function throw()
  local x,y=math.floor(third.place.x/one),Fixed.toGround(third.sprite,math.floor(third.place.y/one))
  disc.state,disc.progress,disc.x,disc.path,disc.speed,disc.timer=
    "fly",288+y,x,0,4,0
  return Event.worth(x,y)
end
throw();scene:flyDisc(disc);eq(disc.state,"fly","it passes over")
scene:jump(third)
local worth=throw()
scene:flyDisc(disc)
eq(disc.state,"caught","caught in the air");eq(own.score,worth,"and paid");eq(run.course.deeds[1][3].points,1,"one catch")
for _=1,20 do scene:flyDisc(disc) end
eq(disc.state,nil,"then there is room for another")
own.score=199;throw();disc.points=nil
if third.state~="jump" then scene:jump(third) end
scene:flyDisc(disc);eq(own.score,200,"200 points at most")

-- Without a star it only ducks.
run,scene,own=ready({stats={0,0,0,0,0}})
first=own.mons[1]
on(run,first);go(run,2);Run.finger(run.ui);go(run,2)
eq(first.jump,0,"no star");eq(first.state,"field","no jump");eq(sum(run,"jumps"),0,"none counted")
eq(run.game.sounds[1523],1,"but it can be heard");eq(run.game.sounds[2245],nil,"not like a jump")

-- Two that meet fly apart.
run,scene,own=ready()
local a,b=own.mons[1],scene.teams[2].mons[1]
b.place={x=a.place.x+6*one,y=a.place.y};b.target=b.place
scene:bump()
eq(a.velocity.x<0 and b.velocity.x>0,true,"apart");eq(a.knocked and b.knocked,true,"both")
eq(math.abs(b.velocity.x)<=8*one,true,"not faster than eight")

-- When discs come: one at a time, later two, at last some of them faster.
for _,v in ipairs{{60,1,30,4},{50,2,0,4},{30,2,30,4},{10,2,0,8}} do
  local scene=Run.start(cart,Event,1).scene
  local fastest=0
  for _=1,40 do
    scene.discs={{index=1},{index=2}}
    local function flying() local n=0;for _,d in ipairs(scene.discs) do if d.state then n=n+1;fastest=math.max(fastest,d.speed) end end;return n end
    for _=1,3 do scene:launch(v[1]) end
    eq(flying(),v[2],"discs with "..v[1].." seconds left")
    eq(scene.delay,v[3],"wait with "..v[1].." seconds left")
  end
  eq(fastest,v[4],"their speed")
end

-- ------- a course

-- The Jump Course has two events of others, so three of these make one.
local course=Data.course
Data.course=function() return {4,4,4} end
local game,result=Support.game(cart),nil
local ui=Course.open(game,{number=4,supreme=false},function(r) result=r end)
Support.play(ui,60000,Run.course())
Data.course=course
eq(Save.valid(game.player.pokeathlon),true,"saved data is valid");eq(Save.event(game.player,4).times,3,"three times")
eq(Save.points(game.player),result.total,"points as announced")
eq(Save.record(game.player,4)>0,true,"a record");eq(Save.count(game.player,"falls")>=0,true,"falls are kept")
print(("pokeathlon_disc_catch_test: %d checks passed"):format(checks))
