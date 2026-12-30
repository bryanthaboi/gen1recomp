-- Lamp Jump by itself: pulling and letting go, the trampoline, the lamps, two
-- that meet, a match won and one lost with a fixed seed, and both screens.
package.path="./?.lua;"..package.path
local cart=os.getenv("HEARTGOLD_ROM")
if not cart then print("SKIP pokeathlon_lamp_jump_test: HEARTGOLD_ROM is not set");return end
local Throw=require("tests.gen4.support.pokeathlon_throw")
local Paint=Throw.Paint
local Save=require("src.core.game4.pokeathlon.Save")
local Event=require("src.core.game4.pokeathlon.events.LampJump")
local checks=0
local function eq(got,want,what)
  checks=checks+1
  if got~=want then error(("%s: got %s, wanted %s"):format(what,tostring(got),tostring(want)),2) end
end
local function wait(run,n,each) for i=1,n do if each then each(i) end;run.ui:update(1/30) end end
local function centre(v) return math.floor(v.x/4096),math.floor(v.mon:middle(96)) end

-- The start: three in a row, all lamps dark until the game begins.
do
  local run=Throw.start("LampJump",1)
  local scene=run.ui.scene
  for i=1,3 do eq(scene.mons[i].x,64*i*4096,"where number "..i.." stands") end
  eq(#scene.lamps,29,"lamps")
  Throw.to(run,"play")
  eq(run.course.instructions,0,"nothing was said yet");wait(run,1)
  local lit=0;for _,l in ipairs(scene.lamps) do if l.lit then lit=lit+1 end end
  eq(lit,25,"are lit at once")
end

-- Pulled straight down it goes up and comes back to the same place, and the
-- cloth hangs lowest where it stands.
local function pull(stats,dx,dy)
  local run=Throw.start("LampJump",2,stats)
  local scene=Throw.to(run,"play")
  local v=scene.mons[2]
  local x,y=centre(v)
  Throw.hold(run.ui,x,y);wait(run,1)
  Throw.hold(run.ui,x+dx,y+dy);wait(run,1)
  Throw.hold(run.ui)
  local top,low,jumps=0,0,0
  wait(run,1)
  eq(v.jumping,true,"it is off")
  local ticks=0
  while v.jumping and ticks<300 do
    wait(run,1);ticks=ticks+1
    top,low=math.max(top,v.height),math.min(low,v.height)
    if v.height<-600 and not v.airborne then eq(scene.surface[v.column+1],v.height,"the cloth is under it") end
  end
  return run,v,top,low,ticks
end
do
  local run,v,top,low=pull({2,2,2,2,2},0,60)
  eq(top>4096,true,"up to the other screen");eq(low>=-6144,true,"not through the floor")
  eq(v.x,128*4096,"straight up and down");eq(run.course.instructions,1,"told once")
  eq(run.course.deeds[1][2].jumps>=1,true,"jumps are counted")
  local _,_,higher=pull({4,4,4,4,4},0,60)
  eq(higher>top,true,"a better jumper goes higher")
  local _,_,lower=pull({2,2,2,2,2},0,20)
  eq(lower<top,true,"a short pull is a low jump")
  local _,aside=pull({2,2,2,2,2},40,60)
  eq(aside.x<128*4096,true,"pulled to the right it flies to the left")
end
-- Without a star for jumping it stays on the cloth.
do local _,_,top=pull({0,0,0,0,0},0,60);eq(top<=0,true,"no jump at all") end

-- Pushed up is no pull, and held for long it goes by itself.
do
  local run=Throw.start("LampJump",3)
  local scene=Throw.to(run,"play")
  local v=scene.mons[1]
  local x,y=centre(v)
  Throw.hold(run.ui,x,y);wait(run,1);Throw.hold(run.ui,x,y-30);wait(run,1);Throw.hold(run.ui);wait(run,1)
  eq(v.jumping,nil,"nothing from pushing it up")
  Throw.hold(run.ui,x,y);wait(run,1);Throw.hold(run.ui,x,y+50);wait(run,7)
  eq(v.jumping or false,false,"still held");wait(run,1)
  eq(v.jumping,true,"let go by itself")
end

-- Lamps of one jump are worth one more each, up to five.
do
  local run=Throw.start("LampJump",4)
  local scene=Throw.to(run,"play")
  local v=scene.mons[1]
  local x=math.floor(v.x/4096)
  for i=1,7 do scene.lamps[i].x,scene.lamps[i].y,scene.lamps[i].lit=x,288-20,true end
  for i=8,29 do scene.lamps[i].lit=false end
  v.height=0;scene:hitLamps(v,1)
  eq(v.score,1+2+3+4+5+5+5,"points of seven at once");eq(run.course.deeds[1][1].points,7,"counted by lamp")
  scene:hitLamps(v,1);eq(v.score,25,"only lit ones count")
end

-- Two that meet are dazed, pushed apart, and it counts for both.
do
  local run=Throw.start("LampJump",5)
  local scene=Throw.to(run,"play")
  local a,b=scene.mons[1],scene.mons[2]
  a.x,b.x=100*4096,104*4096
  scene:collide()
  eq(a.stun==a.stunTicks and b.stun==b.stunTicks,true,"both are dazed")
  eq(a.x<b.x-20*4096,true,"and apart")
  eq(run.course.deeds[1][1].tackles>0 and run.course.deeds[1][2].failures>0,true,"counted")
  local x,y=centre(a)
  local other=scene:at(x,y)
  eq(other~=a and other~=b,true,"a dazed one can't be pulled")
end

-- The pad does the same: the hand goes there, A holds, down pulls.
do
  local run=Throw.start("LampJump",6)
  local scene=Throw.to(run,"play")
  local down={}
  run.ui.down=function(_,key) return down[key] end
  eq(scene:at(scene.stylus.x,scene.stylus.y),scene.mons[2],"the hand begins at the middle one")
  down.z=true;wait(run,1);down.down=true;wait(run,4);down.z,down.down=nil,nil;wait(run,1)
  eq(scene.mons[2].jumping,true,"it jumps");eq(scene.stylus.pad,true,"with the hand to be seen")
end

-- Won and lost, the record, and what the board says.
do
  local run=Throw.finish(Throw.start("LampJump",1),Throw.players.LampJump)
  local r=run.result
  eq(r[1]>math.max(r[2],r[3],r[4]),true,"it can be won: "..table.concat(r," "))
  eq(run.ticks<2300,true,"after its minute");eq(run.game.sounds[2200],1,"a new record is announced")
  eq(run.game.sounds[2189]>50,true,"lamps are heard")
  for team=2,4 do eq(run.course.deeds[team][1].points>0,true,"the others hit lamps too") end
  eq(Event.words(run.ui,r[1]):find(tostring(r[1]),1,true)~=nil,true,"the board names the points")
  -- Again, and now it is looked at, on one screen and on two.
  local again=Throw.finish(Throw.start("LampJump",1),function(ui,scene,n)
    Throw.players.LampJump(ui,scene,n)
    if n%211~=0 or next(ui.fades) then return end
    for _,dual in ipairs{true,false} do
      Paint.panel(ui,dual)
      eq(Paint.colors(dual and 0 or 64,0,128,dual and 192 or 96)>16,true,"the upper screen at "..n)
      eq(Paint.colors(dual and 0 or 64,dual and 192 or 96,128,dual and 192 or 96)>8,true,"the touch screen at "..n)
    end
    Paint.stop()
  end)
  eq(table.concat(again.result," "),table.concat(r," "),"the same seed, the same event")
  local lost=Throw.start("LampJump",1)
  Save.addResult(lost.game.player,5,100,{})
  Throw.finish(lost,Throw.idle)
  eq(lost.result[1],0,"nothing without the player");eq(lost.game.sounds[2200],nil,"and no record")
  eq(math.min(lost.result[2],lost.result[3],lost.result[4])>200,true,"the others have theirs")
end
print("pokeathlon_lamp_jump_test: "..checks.." checks passed")
