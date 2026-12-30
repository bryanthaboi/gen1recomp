-- HEARTGOLD_ROM=/path/to/your.nds luajit tests/gen4/partner_rules_test.lua
-- What the partner looks at when it is spoken to: the weather, the ground and
-- its best event. And what scripts ask about it and about the Trainer Card.
local T=require("tests.harness").suite("HeartGold partner rules")
local rom=os.getenv("HEARTGOLD_ROM")
if not rom or rom=="" then T.finish();return end
local file=assert(io.open(rom,"rb"))
local cart=require("src.import.gen4.Cart").open(file:read("*a"))
file:close()
local Events=require("src.core.game4.field.Events")
local Commands=require("src.core.game4.field.Commands")
local Stats=require("src.core.game4.pokeathlon.Stats")
local World=require("src.core.game4.World")
local function noop() end

local mon={species=7,level=30,hp=80,maxHp=80,friendship=70,nature=0,pid=0,gender="male"}
local p={name="ETHAN",x=11,z=10,map=88,dir="left",starter=155,flags={},vars={},party={mon}}
local tile,weather=0,1
local game={player=p,follower={x=10,z=10,dir="right"},cart=cart,effect=noop,say=function() end,
  world=setmetatable({tile=function() return tile end,objects=function() return {} end,
    weather=function() return weather end},{__index=World.new(cart)}),
  audio={play=noop,cry=noop},dialogue=require("src.core.game4.Dialogue").new(cart)}
local events=Events.new(game)
events.data={background={},conditions={}}
game.events=events
local rng=math.random
-- The interaction that is chosen when the nth rule in line gets its chance. The
-- others get it only if they always do.
local function chosen(n,friendship)
  local calls=0
  math.random=function() calls=calls+1;return calls==n and 1 or 100 end
  mon.mood,mon.friendship,events.thread,events.id=0,friendship or 70,nil,nil
  game.follower={x=10,z=10,dir="right"}
  events:talk()
  math.random=rng
  local id=events.id
  events.thread,events.task,events.timer=nil,nil,nil
  return id
end

-- The Lake of Rage: a Water type likes the rain (rule 6 of its place).
T.eq(chosen(0),142,"rain at the Lake of Rage")
weather=0
T.neq(chosen(0),142,"a dry day at the Lake of Rage")
weather=5
T.neq(chosen(0),142,"snow is not rain")
local w=World.new(cart)
T.check(w:weather(37)==1 and w:weather(60)==0,"rain on Route 33 and none in New Bark Town")

-- The lawn of the Pokéathlon Dome: rules 2 to 6 ask for the best event.
-- Pin the day so the lineup includes a Jump specialist even when daily
-- performance changes. The cartridge checks 12 common rules before the
-- local table, whose zero-based rules 2 through 6 use rolls 15 through 19.
local dailyStars=Stats.today
Stats.today=function(cart,record,juice) return dailyStars(cart,record,juice,29) end
weather,p.map=0,280
local lines={[292]=1,[265]=2,[200]=5,[286]=3,[353]=4}
local names={"power","stamina","skill","jump","speed"}
local order={1,2,4,3,5} -- power, stamina, jump, skill, speed
local met={}
for _,species in ipairs({68,113,65,25,101,143,130,94,121}) do
  mon.species=species
  local today=Stats.course(Stats.today(cart,mon))
  local best=1
  for i=2,5 do if today[i]>today[best] then best=i end end
  local found
  for n=15,19 do
    local id=chosen(n)
    if lines[id] then
      T.check(not found or found==lines[id],"one line for species "..species)
      found=lines[id]
    end
  end
  T.eq(found and names[found],names[order[best]],"best event of species "..species)
  met[order[best]]=true
end
Stats.today=dailyStars
local kinds=0
for _ in pairs(met) do kinds=kinds+1 end
T.eq(kinds,5,"all five events are the best of someone")

-- Rule 29 of the same place: a present that it finds in grass and the like.
p.flags["332"],mon.species=true,155
local function finds()
  for n=13,60 do if chosen(n,100)==947 then return true end end
  return false
end
for _,row in ipairs({{0,false},{2,true},{3,true},{8,true},{33,false},{114,true}}) do
  tile=row[1]
  T.eq(finds(),row[2],"something wild on tile "..tile)
end

-- 590 and 596 for scripts.
local function ask(op)
  local got
  local s={game=game,p=p,cart=cart,get=function(_,v) return v end,set=function(_,_,v) got=v==true and 1 or v==false and 0 or v end}
  Commands.run(s,op,0,0x800C)
  return got
end
for _,row in ipairs({{155,0},{208,1},{249,1},{25,0}}) do
  mon.species=row[1]
  T.eq(ask(596),row[2],"large: species "..row[1])
end
p.caught={}
T.eq(ask(590),0,"no stars at first")
p.flags["2404"],p.flags["241"],p.flags["388"]=true,true,true
T.eq(ask(590),3,"three stars")
for id=1,493 do p.caught[tostring(id)]=true end
T.eq(ask(590),4,"four stars")

-- The nurse knows a trainer with four stars.
local Run=require("tests.gen4.support.field_run")
local goldenrod=require("tests.gen4.support.goldenrod_save")
for _,stars in ipairs({3,4}) do
  local player=goldenrod(cart)
  player.flags["2404"],player.flags["241"],player.flags["388"]=true,true,true
  player.caught={}
  for id=1,stars==4 and 493 or 100 do player.caught[tostring(id)]=true end
  local run=Run.new(cart,player)
  run:talk("up")
  T.eq(run.messages["40/7"]~=nil,stars==4,"what the nurse says to "..stars.." stars")
  T.eq(run.messages["40/1"]~=nil,stars==3,"the usual words to "..stars.." stars")
end
T.finish()
