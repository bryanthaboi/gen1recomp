-- Snow Throw by itself: how the field lies on the screens, taps and flicks,
-- what a hit does, snowballs that meet, the computer's choices, a match won
-- and one lost with a fixed seed, and both screens.
package.path="./?.lua;"..package.path
if not os.getenv("HEARTGOLD_ROM") then print("SKIP pokeathlon_snow_throw_test: HEARTGOLD_ROM is not set");return end
local Throw=require("tests.gen4.support.pokeathlon_throw")
local Paint=Throw.Paint
local Save=require("src.core.game4.pokeathlon.Save")
local Math=require("src.core.game4.pokeathlon.events.RingDropMath")
local Field=require("src.core.game4.pokeathlon.events.SnowThrowField")
local Event=require("src.core.game4.pokeathlon.events.SnowThrow")
local one=4096
local checks=0
local function eq(got,want,what)
  checks=checks+1
  if got~=want then error(("%s: got %s, wanted %s"):format(what,tostring(got),tostring(want)),2) end
end
local function wait(run,n) for _=1,n do run.ui:update(1/30) end end
-- A field on which the computer does nothing.
local function quiet(stats,seed)
  local run=Throw.start("SnowThrow",seed or 1,stats)
  local scene=Throw.to(run,"play")
  scene.field.decide=function() end
  return run,scene,scene.field
end

-- Where each of the player's three can be touched, and that a place on the
-- screen and its place on the field belong together.
do
  eq(Field.find(26,112),0,"the first");eq(Field.find(75,112),1,"the second");eq(Field.find(122,112),2,"the third")
  eq(Field.find(200,112),nil,"nobody");eq(Field.find(26,50),nil,"nobody up there")
  for x=10,55,9 do for z=8,60,13 do
    local sx,sy=Field.seen(x,z)
    eq(sy>0 and sy<480,true,"on one of the screens or between them")
    if sy>288 then
      local fx,fz=Field.at(sx,sy)
      eq(Math.length(fx-x*one,fz-z*one)<3*one,true,"back again from "..x..","..z)
    end
  end end
  -- The other nine stand on the upper screen, near where they are drawn.
  local _,scene=quiet()
  for i=3,11 do
    local sx,sy=Field.seen(Field.homes[i][1],Field.homes[i][2])
    local look=scene.others[i-2]
    eq(math.abs(sx-look.x)<24 and math.abs(sy-look.y)<24,true,"number "..i.." is drawn where it is hit")
  end
end

-- What the stars do, as the table of the cartridge has it.
do
  local _,_,field=quiet({0,1,2,3,4})
  local m=field.mons[0]
  eq(m.weight,1,"weight of a throw");eq(m.power,1,"power");eq(m.spread,0,"how far it strays")
  eq(m.harm,2,"what a hit takes");eq(m.energy,120,"energy")
  local x,z=field:stray(0,123,456);eq(x..","..z,"123,456","straight")
  local worst=0
  for _=1,300 do
    x,z=field:stray(6,0,-one)
    worst=math.max(worst,math.abs(math.deg(math.atan2(x,-z))))
  end
  eq(worst>5 and worst<6.1,true,"six degrees at most: "..worst)
end

-- Taps make it bigger, four times; a flick up throws it, one down does not.
do
  local run,scene,field=quiet({4,4,4,4,4})
  local ui,ball=run.ui,field.balls[1]
  Throw.hold(ui,75,112);wait(run,1);eq(ball.state,"held","a snowball");eq(ball.size,0,"a small one")
  for n=1,5 do
    Throw.hold(ui);wait(run,1);eq(ball.taps,math.min(4,n),"taps");eq(ball.size,math.min(3,n-1),"size")
    Throw.hold(ui,75,112);wait(run,1)
  end
  Throw.hold(ui,75,185);wait(run,1);Throw.hold(ui);wait(run,1);eq(ball.state,"held","down is no throw")
  Throw.hold(ui,75,112);wait(run,1);Throw.hold(ui,97,40);wait(run,1);Throw.hold(ui)
  local z=ball.z;wait(run,1)
  eq(ball.state,"flies","off it goes");eq(ball.z<z,true,"up the field")
  eq(ball.vz<-one,true,"two units in a tick")
  Throw.hold(ui,75,112);wait(run,1);eq(scene.held,nil,"none to hold while it flies");Throw.hold(ui)
  for _=1,60 do wait(run,1);if ball.state~="flies" then break end end
  eq(ball.state,"splash","it hits the one across");eq(field.mons[7].wasHit or field.mons[7].stun>0,true,"")
  eq(field:score(1),1,"a point");eq(run.course.deeds[1][2].points,1,"for who threw it")
  eq(run.course.deeds[3][2].failures,1,"and against who was hit")
  eq(field.mons[7].stun>100,true,"that was a big one");eq(run.game.sounds[2225],3,"growing is heard")
  wait(run,8);eq(ball.state,nil,"gone");eq(run.course.instructions,8,"told eight times")
end

-- Energy: small hits add up, it stuns below 80, and comes back by one a tick.
do
  local run,_,field=quiet({0,0,0,0,0})
  local function strike(i,j)
    local b=field.balls[i]
    b.state,b.size,b.vx,b.vz="flies",0,0,-one
    field:strike(i,j)
  end
  field.mons[0].power,field.mons[6].harm=1,1
  strike(0,6);eq(field.mons[6].energy,89,"a small one");eq(field.mons[6].stun,0,"it can take that")
  wait(run,1);eq(field.mons[6].condition,"tired","but tires")
  strike(0,6);eq(field.mons[6].stun,120-59,"the second stuns it")
  strike(0,6);eq(field.mons[6].stun,61+92,"and the third for longer")
  wait(run,1);eq(field.mons[6].condition,"stunned","");eq(field:hold(6),false,"it can do nothing")
  field.mons[6].stun=250;strike(0,6);eq(field.mons[6].stun<250,true,"a byte has an end")
  eq(field.mons[0].hits,4,"every hit counts")
  field.mons[0].hits,field.mons[1].hits=700,700;eq(field:score(1),999,"up to 999")
end

-- Two that meet both burst, and nobody hits its own team.
do
  local run,_,field=quiet()
  local a,b=field.balls[0],field.balls[7]
  a.state,a.x,a.z,a.vx,a.vz="flies",33*one,40*one,0,-one
  b.state,b.x,b.z,b.vx,b.vz="flies",33*one,30*one,0,one
  wait(run,3);eq(a.state,"flies","not yet");wait(run,2);eq(a.state=="splash" and b.state=="splash",true,"both")
  a.state,a.x,a.z,a.vx,a.vz="flies",28*one,61*one,one,0
  wait(run,6);eq(a.state,"flies","past its own");eq(field:score(1),0,"no point for that")
  a.x=64*one;wait(run,1);eq(a.state,nil,"off the field")
end

-- The computer: one of each team every 40 ticks. The best to hit is who has
-- hit most, and a tired one makes its snowball bigger first.
do
  local run=Throw.start("SnowThrow",3)
  local field=Throw.to(run,"play").field
  local asked={}
  local think=field.think
  field.think=function(self,i) asked[#asked+1]=i.."@"..(1800-self.timer);return think(self,i) end
  wait(run,85)
  eq(table.concat(asked," "),"3@1 6@2 9@3 4@41 7@42 10@43 5@81 8@82 11@83","who has a turn when")
  field=select(3,quiet())
  field.mons[1].hits=999
  for _=1,100 do eq(field:pick(1),1,"the best one") end
  local seen={}
  field.mons[1].hits=0
  for _=1,500 do seen[field:pick(1)]=true end
  for i=0,11 do eq(seen[i] or false,i<3 or i>5,"anybody but its own: "..i) end
  field.mons[4].energy=60;field:think(4);eq(field.balls[4].state,"held","tired: snow first")
  for _=1,3 do field:think(4) end;eq(field.balls[4].size,3,"as big as it gets")
  field:think(4);eq(field.balls[4].state,"flies","and then")
end

-- The pad: the hand is on the first; A taps, A with up throws.
do
  local run,scene,field=quiet()
  local down={}
  run.ui.down=function(_,key) return down[key] end
  eq(Field.find(scene.stylus.x,scene.stylus.y),0,"the hand begins there")
  down.z=true;wait(run,2);down.z=nil;wait(run,1);eq(field.balls[0].taps,1,"a tap")
  down.z=true;wait(run,1);down.up=true;wait(run,6);down.z,down.up=nil,nil;wait(run,1)
  eq(field.balls[0].state,"flies","a throw");eq(scene.stylus.pad,true,"the hand is to be seen")
  down.right=true;wait(run,10);down.right=nil;down.down=true;wait(run,13);down.down=nil
  eq(Field.find(scene.stylus.x,scene.stylus.y),1,"and on to the next")
end

-- Won and lost, the record, the board, and both screens on one and on two.
do
  local run=Throw.finish(Throw.start("SnowThrow",1),Throw.players.SnowThrow)
  local r=run.result
  eq(r[1]>math.max(r[2],r[3],r[4]),true,"it can be won: "..table.concat(r," "))
  eq(run.ticks<2300,true,"after its minute");eq(run.game.sounds[2200],1,"a new record is announced")
  for _,id in ipairs{2191,2220,2225,2227,2192} do eq((run.game.sounds[id] or 0)>0,true,"sound "..id) end
  eq(Event.words(run.ui,r[1]):find(tostring(r[1]),1,true)~=nil,true,"the board names the hits")
  local again=Throw.finish(Throw.start("SnowThrow",1),function(ui,scene,n)
    Throw.players.SnowThrow(ui,scene,n)
    if n%173~=0 or next(ui.fades) then return end
    for _,dual in ipairs{true,false} do
      Paint.panel(ui,dual)
      eq(Paint.colors(dual and 0 or 64,0,128,dual and 192 or 96)>16,true,"the upper screen at "..n)
      eq(Paint.colors(dual and 0 or 64,dual and 192 or 96,128,dual and 192 or 96)>16,true,"the touch screen at "..n)
    end
    Paint.stop()
  end)
  eq(table.concat(again.result," "),table.concat(r," "),"the same seed, the same event")
  for seed=1,3 do
    local lost=Throw.start("SnowThrow",seed)
    Save.addResult(lost.game.player,8,100,{})
    Throw.finish(lost,Throw.idle)
    eq(lost.result[1],0,"no hits without the player");eq(lost.game.sounds[2200],nil,"no record")
    eq(math.min(lost.result[2],lost.result[3],lost.result[4])>10,true,"the others have theirs")
  end
end
print("pokeathlon_snow_throw_test: "..checks.." checks passed")
