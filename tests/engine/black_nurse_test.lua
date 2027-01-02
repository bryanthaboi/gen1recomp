-- The healing machine of a Pokémon Center (issue 3283).
package.path="./?.lua;./?/init.lua;"..package.path
local T=require("tests.harness").suite("Black healing machine")
local Nurse=require("src.core.game5.field.Nurse")
local log={}
local p={map="zone:398",party={{},{},{egg=true},{}}}
local g={time=0,player=p,field={},audio={}}
local function note(...) log[#log+1]=table.concat({math.floor(g.time*30+0.5),...}," ") end
function g.audio:effect(id) note("effect",id) end
function g.audio:fanfare(id) note("jingle",id) self.playing=true end
function g.audio:fanfarePlaying() return self.playing end
local nurse={id=4,x=7,y=10}
local co=coroutine.create(function() Nurse.heal(g,nurse) end)
T.check(coroutine.resume(co),"starts")
local record=p.services.objects[p.map]
T.eq(record[4].dir,"up","the nurse turns to the machine")
local most,lit=0,0
while g.mode~="fanfare" do
  most=math.max(most,#Nurse.balls(g.field,p))
  g.time=g.time+g.duration
  if g.field.healing.started then lit=Nurse.frame(g.field,p,g.time,68) end
  assert(coroutine.resume(co))
end
T.eq(table.concat(log,", "),"0 effect 1384, 15 effect 1384, 30 effect 1384, 41 jingle 1300","a Ball every 15 ticks")
T.eq(most,3,"no Ball for an Egg")
T.eq(lit,67,"the clip stops on its last frame")
T.eq(#Nurse.balls(g.field,p),3,"the Balls stay until the jingle ends")
T.eq(#Nurse.balls(g.field,{map="zone:8"}),0,"no Balls in another Pokémon Center")
g.audio.playing=false
T.check(coroutine.resume(co) and coroutine.status(co)=="dead","ends with the jingle")
T.eq(#Nurse.balls(g.field,p),0,"the Balls are handed back")
T.eq(record[4],nil,"the nurse turns around")
T.finish()
