-- Items that a mod adds to the two Johto editions, through the public API.
package.path="./?.lua;./?/init.lua;"..package.path
local cart,bytes=require("tests.gen4.support.johto").open()
if not cart then print("Johto new items test skipped (set HEARTGOLD_ROM or SOULSILVER_ROM)") return end
local version=cart.version
local T=require("tests.modkit")
love.audio=nil
local Cart=require("src.import.gen4.Cart")
local DSHost=require("src.mods.DSHost")
local Dialogue=require("src.core.game4.Dialogue")
local Evolution=require("src.core.game4.Evolution")
local Holding=require("src.core.game4.battle.Holding")
local Inventory=require("src.core.game4.Inventory")
local ItemList=require("src.core.game4.ItemList")
local Medicine=require("src.core.game4.battle.Medicine")
local Profile=require("src.core.game4.Profile")
local Roster=require("src.core.game4.battle.Roster")
local Runtime=require("src.mods.Runtime")
local SaveCheck=require("src.core.game4.SaveCheck")
local SaveData=require("src.core.SaveData")
require("src.core.GameVersion").set(version)

local MANIFEST="mods/goods/manifest.json"
love.filesystem.write("mods/goods/main.lua",[[
  local mod=...
  local out,c=mod.exports,mod.content.items
  local function record(base,index,more)
    local r={base=base,index=index,name="Mod Orb",price=500}
    for k,v in pairs(more or {}) do r[k]=v end
    return r
  end
  mod.content.item_effects:register("TONIC",{needsTarget=true,use=function() return "consumed" end})
  out.made={
    c:register("MOD_ORB",record("METAL_COAT",537,{description="An orb."})),
    c:register("MOD_STONE",record("SUN_STONE",900,{name="Mod Stone"})),
    c:register("MOD_POTION",record("POTION",901,{name="Mod Potion"})),
    c:register("MOD_BALL",record("GREAT_BALL",902,{name="Mod Ball"})),
    c:register("MOD_RING",record("SQUIRTBOTTLE",9999,{name="Mod Ring",price=0})),
    c:register("MOD_TONIC",record("SUN_STONE",903,{name="Mod Tonic",effect="TONIC"})),
  }
  mod.content.balls:register("MOD_BALL",{autoCatch=true})
  for name,more in pairs({taken={"POTION",537},small={"POTION",536},baseless={"NOTHING",910},stacked={"MOD_ORB",911},
      machine={"TM01",912},mail={"GRASS_MAIL",913},bad={"POTION",914,{price=-1}}}) do
    out[name]={pcall(c.register,c,"MOD_"..name:upper(),record(more[1],more[2],more[3]))}
  end
  c:patch("MOD_STONE",{price=700})
  mod.content.pokemon:patch("PIDGEY",{evolutions={{method="ITEM",item="MOD_STONE",species="MEW"}}})
  out.orb,out.stone,out.sun=c:get("MOD_ORB"),c:get("MOD_STONE"),c:get("SUN_STONE")
  out.pidgey=mod.content.pokemon:get("PIDGEY").evolutions
  out.names={}
  for id in c:each() do out.names[id]=true end
]])
local world={canStand=function() return true end,setPlayer=function() end,resetObjects=function() end,restore=function() end}
local function session(on)
  if on then
    love.filesystem.write(MANIFEST,[[{"id":"goods","name":"Goods","version":"1.0","api":3,"games":["]]..version
      ..[["],"entry":"main.lua"}]])
  else love.filesystem.remove(MANIFEST) end
  local game={version=version,cart=Cart.open(bytes,version),world=world}
  world.cart=game.cart
  DSHost.start(game,version)
  return game
end
local function close(game)
  if game.mods then Runtime.emit("session.ending",{game=game}) DSHost.close(game) end
end

-- ------- without a mod
local game=session(false)
local same=true
for id=1,536 do
  if Inventory.pocket(id) then
    same=same and ItemList.data(game.cart,id)==cart:member("a/0/1/7",id-(id>428 and 23 or id>134 and 22 or 0))
  end
end
T.check(same,"no mod: every item reads the cartridge's record")
T.eq(Inventory.pocket(537),nil,"and 537 is no item")
close(game)

-- ------- with it
game=session(true)
local out=game.mods.exports.goods
T.check(out,"the mod loads: "..table.concat(game.mods.errors or {},"; "))
local made=0
for _,row in pairs(out.made) do made=made+(row and 1 or 0) end
T.eq(made,6,"six items")
for _,name in ipairs({"taken","small","baseless","stacked","machine","mail","bad"}) do
  T.check(not (out[name][1] and out[name][2]),name.." is refused")
  T.eq(out.names["MOD_"..name:upper()],nil,name.." leaves nothing behind")
end
local o=out.orb
T.eq(table.concat({o.index,o.name,o.description,o.price,o.native.pocket}," "),"537 Mod Orb An orb. 500 1","it reads back")
T.eq(out.stone.price.." "..out.sun.price,"700 "..Inventory.price(cart,80),"patching one leaves its base")
T.eq(out.pidgey[1].item,"MOD_STONE","an evolution can ask for one")

local c,text=game.cart,Dialogue.new(game.cart)
T.eq(text:message(222,537).."/"..text:message(223,537).."/"..text:message(224,537),"Mod Orb/a Mod Orb/Mod Orbs","its names")
T.eq(Inventory.description(c,901),Inventory.description(cart,17),"what it leaves out is its base's")
T.eq(Inventory.price(c,537).." "..Inventory.pocket(902).." "..Inventory.pocket(9999),"500 3 8","price and pockets")
T.eq(Holding.data(c,537).effect,Holding.data(cart,233).effect,"held, it does what its base does")
local mon=Roster.mon(c,{species=16,level=10,pid=2})
local record={species=16,level=10,pid=2,moves={33},pp={["33"]=35},hp=1,maxHp=mon.maxHp,experience=mon.experience}
T.eq((Evolution.target(c,{},record,900)),151,"the stone evolves whom the mod says")
T.eq((Evolution.target(c,{},{species=44,level=20,pid=2},900)),nil,"and not those of its base")
local p=Profile.new(0,"Test",version)
Profile.prepare(p)
T.check(Inventory.add(p,901,2) and Inventory.add(p,902,3) and Inventory.add(p,9999),"they go into the Bag")
T.eq(Inventory.add(p,9999),false,"one of a key item")
T.eq(Medicine.listed(c,901,1) and Medicine.listed(c,902,2),true,"two of them in battle")
T.eq(Inventory.use(p,901,record,c),true,"the Potion heals")
T.eq(record.hp.." "..Inventory.count(p,901),math.min(mon.maxHp,21).." 1","by 20, and is used up")
local Capture=require("src.core.game4.battle.Capture")
T.eq(Capture.chance({foe=Roster.mon(c,{species=150,level=70,pid=2}),ally=mon,cart=c,player=p,turns=1,random=math.random,game=game},902),100,
  "a Ball of the mod's own rules")

-- ------- in the save
record.item=537
p.party,p.box={record},{}
p.map,p.x,p.z=64,6,6
p.registered={9999}
Inventory.add(p,17,1)
SaveCheck.prepare(c,p)
SaveData.setActiveSlot(version,SaveData.createSlot(version))
T.eq(SaveData.save(p),true,"it saves")
local function continue(from)
  return (assert(Profile.open(world,function(q) SaveCheck.prepare(from.cart,q) end,version)))
end
local function bag(q)
  local ids={}
  for key,n in pairs(q.inventory) do ids[#ids+1]=key.."x"..n end
  table.sort(ids)
  return table.concat(ids," ")
end
local q=continue(game)
T.eq(bag(q),"17x1 901x1 902x3 9999x1","CONTINUE has them")
T.eq(q.party[1].item,537,"and the one that is held")
T.eq(q.orphaned,nil,"with nothing set aside")
close(game)

game=session(false)
q=continue(game)
T.eq(bag(q),"17x1","without the mod they are out of the Bag")
T.eq(#q.orphaned.items,4,"and wait in orphaned.items, as in the other games")
T.eq(q.party[1].item,nil,"also the one that was held")
T.eq(#q.registered,0,"no button has one")
T.eq(SaveData.save(q),true,"it saves")
q=continue(game)
T.eq(#q.orphaned.items,4,"they are kept from save to save")
SaveData.save(q)
close(game)

game=session(true)
q=continue(game)
T.eq(bag(q),"17x1 537x1 901x1 902x3 9999x1","with the mod they are back in the Bag")
T.eq(q.orphaned,nil,"all of them")
close(game)
T.finish("gen4 mod items")
