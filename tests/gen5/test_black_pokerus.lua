-- LuaJIT. BLACK_ROM adds the nurse and the saved game.
love=require("tests.love_stub")
local T=require("tests.harness")
local Pokerus=require("src.core.game5.Pokerus")
local Services=require("src.core.game5.Services")
local Profile=require("src.core.game5.Profile")
local Battle=require("src.core.game5.Battle")

local queue
Pokerus.roll=function(n)
  local value=table.remove(queue,1)
  assert(value and value<n,"unexpected roll")
  return value
end
local function fought(party,...)
  queue={...}
  Pokerus.fought({player={party=party}})
  T.eq(#queue,0,"every roll used")
end

local a,b,c={},{},{}
fought({a,b,c},0x4001,1)
T.check(not a.pokerus and not b.pokerus and not c.pokerus,"most battles bring nothing")
fought({a,b,c},0x8000,1,0x08,0x0b,1)
T.eq(b.pokerus,0xb4,"strain 11 lasts four days")
fought({a,b,c},0x4000,1,1)
T.eq(b.pokerus,0xb4,"who has it keeps its strain")
b.pokerus=nil
fought({a,b,c},0xc000,1,0xf5,1)
T.eq(b.pokerus,0x52,"a high half is cut down to the low three bits")
local egg={egg=true}
fought({egg,a},0x4000,0,1,0x01,1)
T.check(a.pokerus==0x12 and not egg.pokerus,"never an Egg")
fought({egg},0x4000,1)
T.check(not egg.pokerus,"only Eggs, nobody to infect")

a,b,c={},{pokerus=0x52},{}
local d={}
fought({a,b,c,d},0,0)
T.check(a.pokerus==0x52 and c.pokerus==0x52,"the neighbors catch it")
T.check(d.pokerus==nil,"the new carrier waits a battle")
fought({a,b,c,d},0,0)
T.eq(d.pokerus,0x52,"then passes it on")
a,b,c={pokerus=0x30},{pokerus=0x21},{pokerus=true}
fought({a,b,c},0,0)
T.check(a.pokerus==0x30,"an old strain protects")
T.check(c.pokerus==true,"so does one from an older save")

a,b,c=({pokerus=0x54}),{pokerus=0x01},{pokerus=0x30}
Pokerus.passed({a,b,c},1)
T.check(a.pokerus==0x53 and b.pokerus==0x10 and c.pokerus==0x30,"one day less")
Pokerus.passed({a},3)
T.check(a.pokerus==0x50 and Pokerus.over(a) and not Pokerus.contagious(a),"cured, the strain stays")
a.pokerus=0x54
Pokerus.passed({a},5)
T.eq(a.pokerus,0x50,"five days end it")

local p=Profile.new()
local g={player=p,field={},battle=Battle.new(nil)}
local day=os.time{year=2026,month=12,day=30,hour=23,min=50}
p.party={{pokerus=0x54}}
Services.visit(g,day)
T.eq(p.party[1].pokerus,0x54,"the first visit takes nothing")
Services.visit(g,day+1200)
T.eq(p.party[1].pokerus,0x53,"midnight takes a day")
Services.visit(g,day+1200+3600)
T.eq(p.party[1].pokerus,0x53,"once a day")
Services.visit(g,day+1200+2*86400)
T.eq(p.party[1].pokerus,0x51,"two days away, over the new year")

for _,value in ipairs{0,16,0x54,255,true} do T.check(Pokerus.valid(value),"valid") end
for _,value in ipairs{-1,256,1.5,"16"} do T.check(not Pokerus.valid(value),"refused") end

local path=os.getenv("BLACK_ROM")
if path then
  local file=assert(io.open(path,"rb"))
  local cart=require("src.import.gen5.Cart").open(file:read("*a"))
  file:close()
  local battle=Battle.new(cart)
  local mon=battle.data:mon(495,20)
  mon.pokerus=0x54
  T.check(battle.data:valid(mon),"the strain and days are saved")
  mon.pokerus=true
  T.check(battle.data:valid(mon),"older saves still load")
  mon.pokerus=256
  T.check(not battle.data:valid(mon),"a broken number is refused")

  mon.pokerus=0x54
  local text=require("src.core.game5.Text").new(cart)
  p=Profile.new()
  p.party={mon}
  p.x,p.y=5,6
  local said={}
  g={player=p,battle=battle,cart=cart,text=text,
    field={attribute=function() return 0 end,objectAt=function() return {script=2100} end,
      zone=function() return {id=0} end}}
  function g:say(line) said[#said+1]=line end
  function g:ask() return true end
  require("src.core.game5.field.Nurse").heal=function() end -- black_nurse_test
  Services.interact(g,"tile",5,5)
  local last=text:get(346,12,true):gsub("{be01:0}\n?","\f"):gsub("\f$","")
  T.eq(said[#said],last,"the nurse tells about the Pokérus")
  T.check(p.flags[0x65],"and remembers it")
  Services.interact(g,"tile",5,5)
  T.check(said[#said]~=last,"only once")
end
T.finish("Black Pokérus")
