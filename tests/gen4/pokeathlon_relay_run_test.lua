-- Relay Run without a window: won and lost with a finger and with the pad, and
-- its rules one by one. The course with it is in pokeathlon_pennant_capture_test.
package.path="./?.lua;"..package.path
local Support=require("tests.gen4.support.pokeathlon")
local cart=Support.cart()
if not cart then print("SKIP pokeathlon_relay_run_test: HEARTGOLD_ROM is not set");return end
local Run=require("tests.gen4.support.pokeathlon_run")
local Event=require("src.core.game4.pokeathlon.events.RelayRun")
local Data=require("src.core.game4.pokeathlon.Data")
local one,lap=Run.Fixed.one,1024
local checks=0
local function eq(got,want,what)
  checks=checks+1
  if got~=want then error(("%s: got %s, wanted %s"):format(what,tostring(got),tostring(want)),2) end
end
local function best(result) for t=2,4 do if result[t]>=result[1] then return false end end;return true end
local function sum(run,name) return Run.total(run.course,name) end

-- ------- whole games

local idle=Run.start(cart,Event,1)
eq(Support.play(idle.ui,5000),3024,"how long it takes")
eq(idle.result[1],0,"nobody runs alone");eq(best(idle.result),false,"idling loses")
for team=2,4 do eq(idle.result[team]>=5*lap and idle.result[team]<=16*lap,true,"computer team "..team) end
eq(Run.total(idle.course,"switches",2)>2,true,"the computer changes runners")

local won=Run.start(cart,Event,1)
Support.play(won.ui,5000,Run.each(6))
eq(best(won.result),true,"a good hand wins")
eq(sum(won,"switches")>=4 and sum(won,"dashes")>100,true,"changes and dashes were counted")
eq(math.abs(sum(won,"points")-math.floor(won.result[1]/lap))<=3,true,"each has its share of the laps")
for _,id in ipairs{2191,2203,2215,2228,2229,2230} do eq((won.game.sounds[id] or 0)>0,true,"sound "..id) end
eq(Event.words(won.ui,3*lap+512):find("3") and Event.words(won.ui,3*lap+512):find("5") and true,true,"3.5 laps in words")
local again=Run.start(cart,Event,1)
Support.play(again.ui,5000,Run.each(6))
eq(table.concat(again.result,","),table.concat(won.result,","),"the same numbers, the same game")

local pad=Run.start(cart,Event,1)
Support.play(pad.ui,5000,Run.each(6,{pad=true}))
eq(best(pad.result),true,"the pad can win");eq(sum(pad,"switches")>0,true,"B changes the runner")
local lost=Run.start(cart,Event,2)
Support.play(lost.ui,5000,Run.each(6,{pad=true}))
eq(lost.result[1]>5*lap and not best(lost.result),true,"and lose")

-- ------- rules

local function ready(opts)
  local run=Run.start(cart,Event,1,opts)
  while run.scene.phase~="race" do run.ui:update(1/30) end
  run.scene.computers,run.scene.obstacles=function() end,{}
  return run,run.scene,run.scene.teams[1]
end
local function at(team,x,y,vx,vy)
  team.place,team.speed={x=x*one,y=y*one},{x=(vx or 0)*one,y=(vy or 0)*one}
end
local function away(scene) for t=2,4 do at(scene.teams[t],400+60*t,150) end end
local function go(run,n) for _=1,n do run.ui:update(1/30) end end
local function drag(run,x,y,dx,ticks)
  Run.finger(run.ui,x,y);go(run,1)
  Run.finger(run.ui,x+dx,y);go(run,ticks or 2)
  Run.finger(run.ui);go(run,2)
end

local run,scene,own=ready()
away(scene)
drag(run,80,90,30);eq(own.speed.x>0 and own.place.x>0,true,"a flick runs")
eq(own.speed.x<=own.members[1].top*one,true,"not over its top speed")
own.speed.x=0
drag(run,80,90,40,35);eq(own.speed.x,0,"held too long")
drag(run,200,90,30);eq(own.speed.x,0,"too far from the runner")
drag(run,80,90,-10);eq(own.swapping,nil,"a little back does nothing")
drag(run,80,90,-40);eq(own.swapping,true,"pulled back it changes")
go(run,100);eq(own.member,2,"the second one is on");eq(own.swapping,false,"and may run")
Run.finger(run.ui,20,20);go(run,2);eq(own.swapping,true,"so does the button");eq(scene.sign,2,"which goes down")
Run.finger(run.ui);go(run,2);eq(scene.sign,3,"nobody can take over now")
go(run,100)
run.ui:keypressed("x");go(run,3);eq(own.swapping,true,"and so does B")
eq(sum(run,"switches"),3,"three changes")

-- Laps, also backwards over the line.
run,scene,own=ready()
away(scene)
at(own,1020,60,8);scene:run(own);eq(own.laps,1,"a lap");eq(own.place.x,4*one,"and on")
at(own,2,60,-8);scene:run(own);eq(own.laps,0,"back over the line")
at(own,2,60,-8);scene:run(own);eq(own.behind,true,"behind the start")
at(own,1020,60,8);scene:run(own);eq(own.laps,0,"which has to be made good first")
own.laps=60;at(own,1020,60,8);scene:run(own);eq(own.laps,60,"60 laps at most")

-- Energy: 40 is tired, nothing is exhausted.
own.laps=0
at(own,100,60,5);own.members[1].energy=40.5;own.members[2].energy=50
scene:run(own)
eq(own.members[1].state,1,"tired");eq(own.members[2].energy,50.5,"the others rest")
own.members[1].energy=.5;at(own,100,60,5);scene:run(own)
eq(own.members[1].state,2,"exhausted");eq(sum(run,"failures"),1,"which counts")
go(run,1);drag(run,80,90,30);eq(own.speed.x<=5*one,true,"no flick gets it going")
Run.finger(run.ui,20,20);go(run,2);Run.finger(run.ui);eq(own.swapping,nil,"and it can't change")
for _=1,own.members[1].rest do scene:run(own) end
eq(own.members[1].state,1,"until it has got its breath back")

-- Who bumps stops, who is bumped flies.
run,scene,own=ready()
away(scene)
local rival=scene.teams[2]
at(own,100,60,8);at(rival,106,60)
eq(scene:bump()~=nil,true,"they meet")
eq(own.speed.x,0,"one stops");eq(rival.speed.x>0 and rival.speed.x<=11*one,true,"the other goes on")
eq(own.stun,18,"the first is stunned");eq(rival.stun,6,"the second only a little")
eq(sum(run,"tackles"),1,"it counts for both");eq(Run.total(run.course,"tackles",2),1,"the other too")
-- Also over the line.
own.stun,rival.stun=0,0
at(own,1021,60,8);at(rival,3,60);eq(scene:bump()~=nil,true,"across the line")

-- A wall throws back, a patch slows down.
run,scene,own=ready()
away(scene)
scene.obstacles={{kind=1,x=200,y=100,size=48}}
at(own,160,100,12);scene:run(own)
eq(own.speed.x<0,true,"back from a wall");eq(own.place.x<=(200-24)*one,true,"it stays before it")
scene.obstacles={{kind=3,x=200,y=100,size=64}}
at(own,200,100,8);own.wall=nil;scene:run(own)
eq(own.speed.x<=own.members[1].patch*one,true,"slow on a patch")

-- The stars.
for star=0,4 do
  local stats={};for i=1,5 do stats[i]=star end
  local run=Run.start(cart,Event,1,{stats=stats})
  local v=run.scene.teams[1].members[1]
  eq(v.top>=v.tired and v.energy==v.most and v.rest>0 and v.accel>0,true,"numbers for "..star.." stars")
end
eq(Data.lowest(6),false,"the most laps win")
print(("pokeathlon_relay_run_test: %d checks passed"):format(checks))
