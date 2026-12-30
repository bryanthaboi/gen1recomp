-- Black City is assembled from its residents. BLACK_ROM covers the map,
-- its doors, the residents' scripts and the shops.
package.path="./?.lua;"..package.path
local T=require("tests.harness")
local BlackCity=require("src.core.game5.field.BlackCity")

-- The daily rules need no cartridge.
local function town(stays,visitors)
  local city={seed=1,wins=0,goal=10,day=0,residents={},visitors={}}
  for i,stay in ipairs(stays) do city.residents[i]={id=i-1,stay=stay,flags=0} end
  for i=1,visitors or 0 do city.visitors[i]={id=29-i,stay=30,flags=7} end
  return city
end
local city=town({30,4,5},3)
BlackCity.daily(city,1,10)
T.check(#city.residents==2 and city.residents[1].stay==25 and city.residents[2].stay==0,"a day costs five points")
T.check(city.residents[1].flags==7,"daily chances return")
T.check(#city.visitors==4 and city.visitors[1].id==1,"the departed wait first in line")
city=town({30,4},3)
BlackCity.daily(city,1,0)
T.check(#city.residents==2 and city.residents[2].stay==0 and city.residents[2].flags==1,"nobody leaves in front of the player")
BlackCity.enter(city,2)
T.eq(#city.residents,2,"nor from a building in the city")
BlackCity.enter(city,379)
T.check(#city.residents==1 and city.residents[1].id==0,"they leave with the player")
city=town({0,0,0,0,0,0,0,0,0,0},3)
BlackCity.daily(city,400,10)
T.check(#city.residents==3 and #city.visitors==10 and BlackCity.valid(city),"three residents always stay")
city=town({30,99})
city.residents[1].flags,city.residents[2].flags=7,7
BlackCity.enter(city,0)
BlackCity.enter(city,0)
T.check(city.residents[1].stay==33 and city.residents[2].stay==100,"one visit bonus a day")
BlackCity.talk(city.residents[1])
BlackCity.talk(city.residents[1])
T.eq(city.residents[1].stay,43,"one talk bonus a day")
BlackCity.defeat(city,city.residents[1])
BlackCity.defeat(city,city.residents[1])
T.check(city.wins==1 and city.residents[1].flags==0,"one battle a day")
for _,damage in ipairs({
  function(c) c.residents[2].id=c.residents[1].id end,
  function(c) c.residents[1].id=30 end,
  function(c) c.residents[1].stay=101 end,
  function(c) c.visitors[2]={id=20,stay=1,flags=0} end,
  function(c) c.goal=0 end,
  function(c) c.seed=0.5 end,
}) do
  local c=town({30,30})
  T.check(BlackCity.valid(c),"valid city")
  damage(c)
  T.check(not BlackCity.valid(c),"damaged city")
end

local path=os.getenv("BLACK_ROM")
if not path then print("BLACK_ROM unset; Black City map skipped") return T.finish("Black City") end
local Binary=require("src.import.gen5.Binary")
local Cart=require("src.import.gen5.Cart")
local Field=require("src.core.game5.Field")
local Inventory=require("src.core.game5.Inventory")
local Shops=require("src.core.game5.script.Shops")
local file=assert(io.open(path,"rb"))
local cart=Cart.open(file:read("*a"))
file:close()
local field=Field.new(cart)

local used={}
city=BlackCity.new(cart,31337,20000)
city.day=20000
T.check(#city.residents==10 and #city.visitors==3 and BlackCity.valid(city),"ten residents and three visitors")
T.same(city.residents,BlackCity.new(cart,31337,20000).residents,"a city repeats for its trainer and day")
for _,resident in ipairs(city.residents) do
  used[resident.id]=true
  T.eq(resident.stay,BlackCity.person(cart,resident.id).stay,"starting stay")
end

local function player(c)
  return {map="zone:0",x=43,y=37,dir="down",vars={},flags={},badges={},money=0,inventory={},potions=0,balls=0,stage=6,gender="boy",
    services={visited={},claimed={},care={},objects={},city=c}}
end
local function reach(p)
  local seen,queue={[43+37*64]=true},{{43,37}}
  local doors={}
  while #queue>0 do
    local at=table.remove(queue)
    for _,d in ipairs({{0,1},{0,-1},{1,0},{-1,0}}) do
      local x,y=at[1]+d[1],at[2]+d[2]
      if not seen[x+y*64] then
        seen[x+y*64]=true
        local tile=field:tile(p,x,y)
        if type(tile)=="table" then doors[tile.map or tile.zone]=true
        elseif tile=="floor" or tile=="grass" then queue[#queue+1]={x,y} end
      end
    end
  end
  return doors,seen
end
local p=player(city)
local doors,seen=reach(p)
T.eq(field.lastError,nil,"the city assembles")
for _,zone in ipairs({1,2,3,4,5,375,379}) do T.check(doors["zone:"..zone],"door to zone "..zone) end
for _,actor in ipairs(field:actors(p)) do
  if actor.id>=0x80 then
    used[actor.id-0x80]=nil
    T.check(seen[actor.x+actor.y*64],"resident "..actor.id.." can be reached")
    T.eq(actor.script,2,"resident script")
  end
end
T.eq(next(used),nil,"every resident stands in the city")
local bare=town({})
local small=reach(player(bare))
for _,zone in ipairs({1,375,379}) do T.check(small["zone:"..zone],"an empty city keeps zone "..zone) end
for _,zone in ipairs({2,3,4,5}) do T.check(not small["zone:"..zone],"an empty city lacks zone "..zone) end
for id=0,29 do
  local record=Binary.reader(cart:member("a/1/5/4",id))
  T.eq(BlackCity.person(cart,id).price,record.u16(0x2a),"resident price")
end

-- The market sells two residents' goods at the residents' prices.
local g={cart=cart,player=p,field=field}
for clerk=0,4 do
  local offer=Shops.offer(g,0xf7+clerk)
  for i=1,2 do
    local person=BlackCity.person(cart,city.residents[2*clerk+i].id)
    T.check(offer.items[i]==person.item and offer.prices[person.item]==person.price,"market stock")
  end
end
local item=Shops.offer(g,0xf7)
p.money=item.prices[item.items[1]]
T.check(Inventory.buy(cart,p,item.items[1],1,item.prices[item.items[1]]) and p.money==0,"market price")
T.check(not Inventory.buy(cart,p,item.items[1],1,item.prices[item.items[1]]),"no credit")

-- Every other shop comes from overlay 21.
p.badges={true,true}
T.eq(#Shops.offer(g,0xff).items,11,"two badges")
p.badges={true,true,true,true,true,true,true,true}
T.eq(#Shops.offer(g,0xff).items,19,"eight badges")
T.eq(#Shops.offer(g,0).items,7,"mail counter")
T.check(not pcall(Shops.offer,g,20),"unknown shop")
local reward=Shops.offer(g,0xfe)
T.check(#reward.items==38 and reward.items[7]==289 and reward.prices[289]==16,"Battle Points prices")
reward.points.points=20
T.check(Inventory.buy(cart,p,289,1,16,reward.points) and reward.points.points==4 and p.money==0,"pay in BP")
T.check(not Inventory.buy(cart,p,289,1,16,reward.points),"too few BP")
local machine=Shops.offer(g,0xfd)
reward.points.points=99
T.check(#machine.items==10 and Inventory.buy(cart,p,machine.items[1],1,36,reward.points)
  and not Inventory.buy(cart,p,machine.items[1],1,36,reward.points),"one of each machine")

-- The commands of member 0's resident event.
local Commands=require("src.core.game5.script.Commands")
local resident=city.residents[1]
local wrote
local s={g=g,object={id=0x80+resident.id},write=function(_,_,value) wrote=value end}
local function query(id)
  local operands={id,0x8020}
  s.value=function() return table.remove(operands,1) end
  s.word=s.value
  Commands[0x1c4](s)
  return wrote
end
resident.flags=7
T.check(query(10)==1 and query(11)==0x80+resident.id and query(3)==10 and query(5)==10,"city queries")
T.eq(query(0),BlackCity.person(cart,resident.id).trainer,"resident trainer")
Commands[0x1c3](s)
T.check(query(10)==0 and query(4)==1,"a win counts once")
Commands[0x1c7](s)
T.eq(query(5),20,"the next goal")
Commands[0x1c2](s)
T.eq(resident.flags,2,"talk bonus used")
T.finish("Black City")
