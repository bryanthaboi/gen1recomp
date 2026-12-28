-- Circle Push by itself: the circles, the pushing, the computer's choices, a
-- match won and one lost with a fixed seed, the counters, and both screens.
package.path="./?.lua;"..package.path
local Paint=require("tests.gen4.support.pokeathlon_paint")
local Support=require("tests.gen4.support.pokeathlon")
local cart=Support.cart()
if not cart then print("SKIP pokeathlon_circle_push_test: HEARTGOLD_ROM is not set");return end
local Players=require("tests.gen4.support.pokeathlon_players")
local Field=require("src.core.game4.pokeathlon.events.CirclePushField")
local Fx=require("src.core.game4.pokeathlon.events.CirclePushMath")
local Save=require("src.core.game4.pokeathlon.Save")
local checks=0
local function eq(got,want,what)
  checks=checks+1
  if got~=want then error(("%s: got %s, wanted %s"):format(what,tostring(got),tostring(want)),2) end
end

-- The cartridge's numbers.
do
  local x,y=Fx.normal(3*4096,4*4096)
  eq(x,2458,"three fifths");eq(y,3277,"four fifths")
  x,y=Fx.normal(-3*4096,0)
  eq(x,-4096,"a whole step back");eq(y,0,"and straight")
  eq(Fx.mag(3*4096,-4*4096),5*4096,"a length");eq(Fx.pixel(-4097),-1,"pixels lose what is behind the point")
  eq(Fx.scaled(2048,-4096,1),-2048,"half a step")
end

-- The circles.
do
  local layouts,counts=Field.layouts(cart),""
  for i=0,14 do counts=counts..#layouts[i] end
  eq(counts,"122222333333333","circles of each layout")
  local c=layouts[0][1]
  eq(c.x..","..c.y..","..c.radius..","..c.points,"128,96,56,1","the first circle")
  eq(Field.circle(layouts,0,128,96+55).points,1,"inside");eq(Field.circle(layouts,0,128,96+56),nil,"on the edge")
  eq(Field.circle(layouts,10,208,48).points,5,"a small one")
  local random=Support.game(cart,5).random
  local seen={}
  local last=0
  for n=1,400 do
    local round=n<=100 and 1 or n<=200 and 3 or 4
    local layout=Field.next(random,last,round)
    if layout==last then error("the same circles twice") end
    seen[layout],last=(seen[layout] or 0)+1,layout
    eq(#layouts[layout],round==1 and 2 or 3,"circles in round "..round)
  end
  for i=1,14 do eq((seen[i] or 0)>0,true,"layout "..i.." comes up") end
end

local function start(seed) return Players.start(cart,"CirclePush",seed) end
local function toPlay(run,limit)
  for _=1,limit or 400 do
    if run.ui.scene.phase=="play" then return run.ui.scene end
    run.ui:update(1/30)
  end
  error("it never began")
end

-- One pushes another: it goes along until the pusher is worn out, then rests.
do
  local run=start(1)
  local scene=toPlay(run)
  for i=0,11 do scene.pushers[i].state="out" end
  scene.mind.tick=function() end
  local a,b=scene.pushers[0],scene.pushers[3]
  a.state,b.state="in","in"
  a.x,a.y=60*4096,96*4096
  b.x,b.y=(60+a.radius+b.radius)*4096,(96+a.size-a.middle-a.offset-(b.size-b.middle-b.offset))*4096
  a:stop();b:stop()
  scene:touching()
  eq(scene.contacts[0][3],b,"they touch")
  a.tx=230*4096
  local from,stamina=b.x,a.stamina
  scene:move();scene:touching()
  eq(a.pushing,true,"it pushes");eq(b.x-from,a.x-60*4096,"both go the same way")
  eq(b.x-from,Fx.scaled(math.floor(4096*Fx.single(a.push/10)),4096,0),"as fast as its power")
  eq(a.stamina,stamina-1,"it costs stamina")
  for _=1,stamina-1 do scene:move();scene:touching() end
  eq(a.tired,true,"worn out");eq(a.tx,a.x,"and gives up")
  for _=1,59 do scene:move();scene:touching() end
  eq(a.tired,true,"still tired");scene:move()
  eq(a.tired,false,"rested");eq(a.stamina,a.most,"with all its stamina")
  -- Out of the ring.
  b.x=241*4096;b:stop()
  scene:move()
  eq(b.state,"out","pushed out");eq(run.course.deeds[2][1].falls,1,"a fall");eq(run.course.deeds[2][1].failures,1,"a failure")
  scene:respawn()
  eq(b.state,"back","it waits at its place");scene:move();eq(b.state,"in","and comes in when there is room")
end

-- Whole matches.
local wins,losses=0,0
for seed=1,6 do
  for _,play in ipairs(seed<=4 and {true,false} or {true}) do
    local run=Players.finish(start(seed),play and Players.CirclePush,4000)
    local r=run.result
    local best=math.max(r[2],r[3],r[4])
    if play and r[1]>best then wins=wins+1 elseif r[1]<best then losses=losses+1 end
    for team=1,4 do
      local points=0
      for member=1,3 do points=points+run.course.deeds[team][member].points end
      eq(points<=18 and (points==0)==(r[team]==0) and r[team]<=5*points,true,"points of team "..team.." for its goals")
    end
    if play then
      eq(run.course.instructions>50,true,"touches are counted")
    else
      eq(r[1],0,"nobody goes anywhere alone");eq(run.course.instructions,0,"and none was told to")
    end
    eq(run.game.sounds[2255],6,"six times the time was up");eq(run.game.sounds[1751],6,"with a warning")
    eq(run.game.sounds[2207],5,"five new layouts")
  end
end
eq(wins>=1,true,"it can be won");eq(losses>=4,true,"and lost")

-- With the pad: the hand goes to one, A holds it and it follows.
do
  local run=start(2)
  local scene=toPlay(run)
  local keys={}
  run.ui.down=function(_,key) return keys[key] end
  scene.mind.tick=function() end
  scene.stylus.x,scene.stylus.y=40,40
  local p=scene.pushers[0]
  local x=p.x
  keys.z=true
  for _=1,3 do run.ui:update(1/30) end
  eq(scene.hand,p,"A takes the nearest");eq(run.course.instructions,1,"one order")
  keys.right=true
  for _=1,8 do run.ui:update(1/30) end
  eq(p.x>x+8*4096,true,"it follows the hand")
  keys.z,keys.right=nil,nil
  for _=1,3 do run.ui:update(1/30) end
  eq(scene.hand,nil,"and is let go")
  -- A tap between two frames is not lost.
  scene:touch(math.floor(p.x/4096),math.floor(p.y/4096))
  run.ui:update(1/30)
  eq(run.course.instructions,2,"a short tap counts")
end

-- Every kind of picture on both screens, and on one.
do
  local run,kinds=start(3),{}
  Players.finish(run,function(ui,scene,n)
    Players.CirclePush(ui,scene,n)
    if n%37==0 then
      local dual=n%2==0
      Paint.panel(ui,dual)
      kinds[tostring(scene.screen.kind)..(scene.shown.scoring and " counting" or "")]=true
      if n>60 and scene.phase~="out" then
        eq(Paint.colors(0,0,256,dual and 192 or 96)>8,true,"something is on the upper screen")
        eq(Paint.colors(0,dual and 192 or 96,256,dual and 192 or 96)>16,true,"and on the lower one")
      end
    end
  end,4000)
  Paint.stop()
  eq(kinds.zoom and kinds.match and kinds["board counting"],true,"films and board were seen")
  eq(Save.record(run.game.player,2),nil,"an event alone saves nothing")
end
print("pokeathlon_circle_push_test: "..checks.." checks passed")
