-- HEARTGOLD_ROM=/path/to/your.nds luajit tests/gen4/pokerus_test.lua
-- Pokérus: how it begins, spreads and ends, and what the nurse and Professor Elm say about it.
local T=require("tests.harness").suite("HeartGold Pokérus")
local Pokerus=require("src.core.game4.field.Pokerus")
local check,eq,same=T.check,T.eq,T.same

-- Each number is what the next roll gives.
local asked
local function rolls(...)
  local list={...}
  asked=0
  Pokerus.roll=function(n)
    asked=asked+1
    local value=table.remove(list,1)
    assert(value and value<n,"roll "..asked.." of "..n)
    return value
  end
end
local function party(...)
  local list={}
  for i,value in ipairs({...}) do list[i]={species=16,level=5,pokerus=value>0 and value or nil,egg=value<0 or nil} end
  return list
end
local function now(list)
  local out={}
  for i,record in ipairs(list) do out[i]=record.pokerus or 0 end
  return out
end

-- 1. Three numbers of 65536 bring it.
for _,roll in ipairs({0,1,0x3FFF,0x4001,0x7FFF,0xBFFF,0xFFFF}) do
  local list=party(0,0)
  rolls(roll,1)
  Pokerus.afterBattle(list)
  same(now(list),{0,0},"nothing with "..roll)
end
for _,roll in ipairs({0x4000,0x8000,0xC000}) do
  local list=party(0,0,0)
  rolls(roll,1,0x21,1) -- the second one, strain 1
  Pokerus.afterBattle(list)
  same(now(list),{0,0x12,0},"with "..roll)
end
do
  -- 0 in the last three bits is rolled again. A small number is a strain of
  -- its own, up to 15.
  local list=party(0)
  rolls(0x4000,0,0x40,0x08,0x0F,1)
  Pokerus.afterBattle(list)
  same(now(list),{0xF4},"strain 15 lasts four days")
  local lasts={}
  for kind=1,7 do
    list=party(0)
    rolls(0x4000,0,kind+16,1)
    Pokerus.afterBattle(list)
    lasts[kind]=list[1].pokerus
  end
  same(lasts,{0x12,0x23,0x34,0x41,0x52,0x63,0x74},"one to four days, by the strain")
  list=party(-1,0)
  rolls(0x4000,0,0,1,1,1)
  Pokerus.afterBattle(list)
  same(now(list),{0,0x12},"not an Egg")
  list=party(0x20,0)
  rolls(0x4000,0,1)
  Pokerus.afterBattle(list)
  same(now(list),{0x20,0},"and not one that is over it")
  list=party(-1)
  rolls(0x4000,1)
  Pokerus.afterBattle(list)
  eq(asked,2,"a party of Eggs ends the search")
end

-- 2. To the neighbours, one time in three.
local function spread(roll,...)
  local list=party(...)
  rolls(0,roll)
  Pokerus.afterBattle(list)
  return now(list)
end
same(spread(1,0,0x12,0),{0,0x12,0},"mostly it stays")
same(spread(2,0,0x12,0),{0,0x12,0},"where it is")
same(spread(0,0,0x12,0,0),{0x12,0x12,0x12,0},"both neighbours, but not theirs")
same(spread(0,0x23,0,0,0),{0x23,0x23,0,0},"only one from the front")
same(spread(0,0,0,0x23),{0,0x23,0x23},"or from the back")
same(spread(0,0x20,0x13,0x30),{0x20,0x13,0x30},"nobody gets it twice")
same(spread(0,0x20,0,0x10),{0x20,0,0x10},"nobody gets it from one that is over it")
same(spread(0,0x12,0,0x34,0),{0x12,0x12,0x34,0x34},"the first one was quicker")
same(spread(0,-1,0x12),{0x12,0x12},"an Egg can catch it")

-- 3. The days.
local function pass(count,...)
  local list=party(...)
  Pokerus.pass(list,count)
  return now(list)
end
same(pass(1,0x14,0x21,0x30,0),{0x13,0x20,0x30,0},"a day")
same(pass(3,0x74,0x73,0x72),{0x71,0x70,0x70},"three days")
same(pass(5,0x74,0xF4),{0x70,0xF0},"more than four end every one")
same(pass(1,0x01),{0x10},"without a strain it leaves one")
do
  local Days,date=require("src.core.game4.field.Days"),os.date
  local function on(p,today)
    os.date=function(...) return (...)=="%Y%m%d" and today or date(...) end
    Days.update(p)
    os.date=date
  end
  local p={day="20270104",party=party(0x14,0),flags={},vars={}}
  on(p,"20270106")
  eq(p.party[1].pokerus,0x12,"by the calendar")
  on(p,"20261231")
  eq(p.party[1].pokerus,0x12,"but never backwards")
  on({party=p.party,flags={},vars={}},"20270108")
  eq(p.party[1].pokerus,0x12,"and not without a day before")
  check(Pokerus.contagious({pokerus=0x12}) and not Pokerus.over({pokerus=0x12}),"contagious")
  check(Pokerus.over({pokerus=0x10}) and not Pokerus.contagious({pokerus=0x10}),"over it")
  check(not Pokerus.had({}) and Pokerus.had({pokerus=0x10}),"healthy")
end

local rom=os.getenv("HEARTGOLD_ROM")
if not rom or rom=="" then return T.finish() end
local file=assert(io.open(rom,"rb"))
local cart=require("src.import.gen4.Cart").open(file:read("*a"))
file:close()
local Calls=require("src.core.game4.Calls")
local Phone=require("src.core.game4.field.Phone")
local Run=require("tests.gen4.support.field_run")
local route33=require("tests.gen4.support.route33_save")
local function f(id) return tostring(id) end

-- 4. The nurse, once. Elm calls about it and mentions it from then on.
do
  Calls.roll=function() return 0 end
  local r=Run.new(cart,route33(0,155))
  local function heal()
    r.messages={}
    r:go(69,8,13)
    r.p.calls={}
    r.ev:begin(2002) -- std_nurse
    r:drain()
  end
  heal()
  check(r.messages["40/2"] and not r.messages["40/10"] and not r:flag(0x65),"she says nothing at first")
  r.p.party[1].pokerus=0x10
  heal()
  check(r.messages["40/10"] and not r.messages["40/2"],"then she notices something")
  check(r:flag(0x65) and r.p.calls[f(Phone.pokerus)],"and Elm will call")
  local ring=Phone.caller(cart,Phone.pokerus)
  eq(ring.contact,1,"it is Elm")
  local call=Calls.new(cart,r.p,{contact=1,incoming=true,scripted=3,script=ring.script},r.game.dialogue)
  local said,event={},call:next()
  while event do said[#said+1]=event.text;event=call:next() end
  check(table.concat(said," "):find("Pok.-rus"),"who explains it")
  heal()
  check(r.messages["40/2"] and not r.messages["40/10"] and not r.p.calls[f(Phone.pokerus)],"she only says it once")
  check(r:continue() and r.p.party[1].pokerus==0x10,"Continue keeps it")
  -- The last of what Elm says about it, among his usual words.
  local p=r.p
  p.badges,p.map=8,60
  for _,id in ipairs({0xEE,0x79,0x9F,0x70,0x983,0x11A,0x964,0xF2}) do p.flags[f(id)]=true end
  local top
  Calls.roll=function(n) top=n;return n-1 end
  local function ask()
    local talk,lines=Calls.new(cart,p,{contact=1},r.game.dialogue),{}
    local one=talk:next()
    while one do lines[#lines+1]=one.index;one=talk:next() end
    return lines[#lines]
  end
  local told=ask()
  eq(top,3,"one of three")
  p.flags[f(0x65)]=nil
  check(ask()~=told and top==2,"one of two without it")
end
-- 5. Effort values: twice, also when it is over, and with a Macho Brace four
-- times.
do
  local Roster=require("src.core.game4.battle.Roster")
  local function train(pokerus,item)
    local record={species=152,level=10,moves={33},pokerus=pokerus,item=item}
    Roster.train(cart,record,74) -- a Geodude: one of Defense
    return record.evs[3]
  end
  same({train(),train(0x12),train(0x10),train(0x10,215),train(0x12,290)},{1,2,2,4,10},"for a Geodude")
end

-- 6. Where the game asks for it: after any battle, on a new day and in a save.
do
  local Battle=require("src.core.game4.battle.Battle")
  local SaveCheck=require("src.core.game4.SaveCheck")
  local Run=require("tests.gen4.support.field_run")
  local r=Run.new(cart,require("tests.gen4.support.route33_save")(0,155))
  local p=r.p
  local after,asks=Pokerus.afterBattle,0
  Pokerus.afterBattle=function(list) asks=asks+1; check(list==p.party,"for the party") end
  for i,result in ipairs({"won","lost","ran","caught"}) do
    local ended
    local b=Battle.new(cart,p,16,5,function(how) ended=how end)
    b.phase,b.result="result",result
    b:_advance()
    same({ended,asks},{result,i},"after a battle that ended with "..result)
  end
  Pokerus.afterBattle=after
  p.party[1].pokerus=0x14
  check(SaveCheck.check(cart,p,r.w),"it can be saved")
  p.party[1].pokerus=256
  check(not SaveCheck.check(cart,p,r.w),"but not as anything")
  p.party[1].pokerus,p.day=0x14,os.date("%Y%m%d",os.time()-2*86400)
  r:go(p.map,p.x,p.z)
  same({p.party[1].pokerus,p.day},{0x12,os.date("%Y%m%d")},"two days later")
end
T.finish()
