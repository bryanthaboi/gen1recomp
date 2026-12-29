-- White Forest keeps its map, residents and lines on this cartridge.
-- BLACK_ROM reads them; nothing in Black leads there yet.
love=require("tests.love_stub")
local T=require("tests.harness").suite("White Forest")
local BlackCity=require("src.core.game5.field.BlackCity")
local Commands=require("src.core.game5.script.Commands")

local values={}
local p={map="zone:424",x=42,y=36,dir="down",vars={},flags={},badges={},money=0,inventory={},potions=0,party={},
  services={visited={},claimed={},care={},objects={}}}
local g={player=p,field={zone=function() return {place=51} end,mapName=function(_,id) return "zone:"..id end}}
local s={g=g,slots={},write=function(_,id,value) values[id]=value end}
local function run(op,...)
  local operands={...}
  s.value=function() return table.remove(operands,1) end
  s.word=s.value
  Commands[op](s)
end

local city={seed=1,wins=0,goal=10,day=0,forest=true,species=63,residents={{id=4,stay=30,flags=7}},visitors={}}
p.services.city=city
s.object={id=0x84}
T.check(BlackCity.valid(city),"valid forest")
run(0x1c4,2,1)
T.eq(values[1],0,"moved in alone")
city.residents[1].from="Hilda"
run(0x1c4,2,1)
run(0x1c5,0)
T.check(values[1]==1 and s.slots[0]=="Hilda","brought along by a player")
run(0x1c9,1,4)
T.eq(values[1],28,"forest line")
run(0x1c4,8,1)
T.eq(values[1],63,"expected species")
local date=require("src.core.game5.Clock").date(p)
p.party={{id=1},{id=63,metLocation=51,metOn={0,1,1}}}
run(0x1c6,1,2,3)
T.check(values[1]==1 and values[2]==0 and values[3]==1,"caught on another day")
p.party[3]={id=63,metLocation=51,metOn={date.year%100,date.month,date.day}}
run(0x1c6,1,2,3)
T.check(values[1]==1 and values[2]==1 and values[3]==2,"caught today")
p.party={{id=63,metLocation=14},{id=63,metLocation=51,egg=true}}
run(0x1c6,1,2,3)
T.check(values[1]==0 and values[2]==0 and values[3]==65535,"caught elsewhere")
city.forest=nil
run(0x1c9,1,4)
T.eq(values[1],20,"city line")
for _,change in ipairs({{"forest",1},{"species",0},{"finds",{[11]=7051}},{"finds",{[1]=2}}}) do
  local old=city[change[1]]
  city[change[1]]=change[2]
  T.check(not BlackCity.valid(city),"damaged "..change[1])
  city[change[1]]=old
end

local path=os.getenv("BLACK_ROM")
local file=path and io.open(path,"rb")
if not file then T.finish() return end
local cart=require("src.import.gen5.Cart").open(file:read("*a"))
file:close()
local field=require("src.core.game5.Field").new(cart)
local woods=BlackCity.new(cart,31337,20000,true)
woods.day=20000
for _=1,40 do BlackCity.grow(cart,woods) end
T.check(BlackCity.valid(woods) and woods.species,"a day in the forest")
for _,find in pairs(woods.finds) do T.check(find>=7051 and find<=7080,"an item of the residents") end
for _,resident in ipairs(woods.residents) do
  T.eq(resident.stay,BlackCity.person(cart,resident.id).forestStay,"starting stay")
end
woods.finds={[1]=7051,[10]=7080}
p.services.city=woods
local function count()
  local folk,finds=0,0
  for _,actor in ipairs(field:actors(p)) do
    if actor.id>=0xa0 then finds=finds+1
    elseif actor.id>=0x80 then
      folk=folk+1
      T.check(actor.script==10 and type(field:tile(p,actor.x,actor.y+1))=="string","forest resident")
    end
  end
  return folk,finds
end
local folk,finds=count()
T.check(folk==10 and finds==2,"ten residents and two items")
p.flags[0xaa0]=true
T.eq(select(2,count()),1,"a found item is gone for the day")
p.map="zone:0"
T.eq(count(),0,"nobody lives in the city then")
T.eq(field.lastError,nil,"the forest assembles")
T.finish()
