-- BLACK_ROM=/path/to/your.nds luajit tests/gen5/test_black_evolution.lua
-- The evolution scene: its length, its sounds, B, a stone, and a new move.
love=require("tests.love_stub")
love.audio=nil
require("src.core.GameVersion").set("black")
local T=require("tests.harness")
local path=os.getenv("BLACK_ROM")
if not path or path=="" then print("Set BLACK_ROM to check the evolution scene") T.finish("Black evolution") return end
local file=assert(io.open(path,"rb"))
local cart=require("src.import.gen5.Cart").open(file:read("*a"))
file:close()
require("src.core.Input"):init()
local Evolution=require("src.core.game5.Evolution")
local Progression=require("src.core.game5.Progression")

local g=require("src.core.Game5").new()
g:init(cart,{blackMusicVol=0,blackSfxVol=0})
g.opening=nil
g:scene("field")
local p=g.player
p.name,p.stage,p.starter,p.trainerId="Hilbert",6,495,77
local sounds,fanfare,held={},0,nil
g.audio=setmetatable({fanfarePlaying=function() return fanfare>0 end,cryPlaying=function() return false end,
  effect=function(_,id) sounds[#sounds+1]=id end,cry=function(_,id) sounds[#sounds+1]=-id end,
  play=function(_,id) sounds[#sounds+1]=id end,hold=function(_,on) held=on end,
  fanfare=function(_,id) sounds[#sounds+1]=id fanfare=90 end},{__index=function(_,name) if name~="layers" and name~="source" and name~="song" then return function() end end end})

-- Plays the event to its end. keys presses B while the pieces fly, answer
-- picks from the questions.
local function play(fn,stop,answer)
  sounds,fanfare,held={},0,nil
  local seen,frames,asked={},0,0
  g.finished=nil
  g:event(function() fn() g.finished=true end)
  while not g.finished and frames<6000 do
    if g.mode=="dialogue" then
      local line=table.concat(g.page," ")
      if seen[#seen]~=line then seen[#seen+1]=line end
      if frames%30==0 then g:press("a") end
    elseif g.mode=="confirm" then
      asked=asked+1
      g:resume(answer(asked))
    elseif stop and g.mode=="evolution" and g.evolution.view.state==4 then g:press("b") end
    g:step(1/60)
    fanfare=math.max(0,fanfare-1)
    frames=frames+1
  end
  T.check(g.finished,"the event ends")
  return seen,frames
end
local function has(list,want)
  for i,v in ipairs(list) do if v==want then return i end end
end

g:place({map="zone:346",x=30,y=49,dir="down"})
local data=g.battle.data
local mon=data:mon(495,17)
mon.moves={mon.moves[1]}
p.party,p.caught={mon},{}
local lines=play(function() Evolution.run(g,mon,assert(Progression.target(data,p,mon,{level=true}))) end)
T.eq(mon.id,496,"it evolved")
T.check(p.caught["496"],"it is in the Pokédex")
T.eq(lines[1],"What? Snivy is evolving!","first message")
T.eq(lines[2],"Congratulations! Your Snivy evolved into Servine!","last message")
local order={-495,1010,0x7dc,1011,0x7dd,0x7de,0x7df,0x7e0,-496,0x519}
local at=0
for _,id in ipairs(order) do
  local found=has(sounds,id)
  T.check(found and found>at,("sound %d in its place"):format(id))
  at=found or at
end
local waves=0
for _,id in ipairs(sounds) do if id==0x7de then waves=waves+1 end end
T.eq(waves,4,"four waves of light")
T.eq(held,false,"the music goes on after the light")
T.eq(g.evolution,nil,"the scene is gone")

mon=data:mon(495,17)
p.party={mon}
lines=play(function() Evolution.run(g,mon,Progression.target(data,p,mon,{level=true})) end,true)
T.eq(mon.id,495,"B stops it")
T.eq(lines[2],"Huh? Snivy stopped evolving!","the message after B")
T.check(not has(sounds,0x519),"no fanfare after B")

-- A stone cannot be stopped.
mon=data:mon(133,20)
p.party={mon}
local found=Progression.target(data,p,mon,{item=82})
T.eq(found and found.id,136,"Fire Stone")
play(function() Evolution.run(g,mon,found) end,true)
T.eq(mon.id,136,"B does not stop a stone")

-- Pignite's Arm Thrust at level 17.
local function pignite(level)
  local one=data:mon(498,level)
  p.party={one}
  return one
end
mon=pignite(17)
mon.moves={mon.moves[1]}
lines=play(function() Evolution.run(g,mon,Progression.target(data,p,mon,{level=true})) end)
T.eq(mon.id,499,"Pignite")
T.eq(mon.moves[2] and mon.moves[2].id,292,"Arm Thrust")
T.eq(lines[3],"Pignite learned Arm Thrust!","new move message")

mon=pignite(17)
mon.moves={}
for i,id in ipairs({33,39,52,316}) do mon.moves[i]={id=id,pp=5,maxPp=5} end
lines=play(function() Evolution.run(g,mon,Progression.target(data,p,mon,{level=true})) end,false,
  function(n) return n==2 end)
T.eq(lines[#lines],"Pignite did not learn Arm Thrust.","the new move is given up")
T.eq(#mon.moves,4,"it keeps its moves")

-- A Rare Candy from the Bag.
mon=data:mon(495,16)
p.party,p.inventory={mon},{[50]=1}
lines=play(function() require("src.core.game5.Apps").useItem(g,50,function() end,1) end)
T.check(mon.level==17 and mon.id==496,"a Rare Candy ends in the scene")
T.eq(lines[2],"What? Snivy is evolving!","after its own message")
T.finish("Black evolution")
