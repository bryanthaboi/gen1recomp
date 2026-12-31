-- Items of a mod where a save keeps them out of the Bag, in the save editor,
-- in a cartridge's save, and with a mod that stops after adding one.
package.path="./?.lua;./?/init.lua;./tools/save-editor/?.lua;./tools/save-editor/panels/?.lua;"..package.path
local cart,bytes=require("tests.gen4.support.johto").open()
if not cart then print("Johto new items in play test skipped (set HEARTGOLD_ROM or SOULSILVER_ROM)") return end
local version=cart.version
local T=require("tests.modkit")
love.audio=nil
require("src.core.GameVersion").set(version)
local Cart=require("src.import.gen4.Cart")
local DS=require("src.box.DS")
local DSHost=require("src.mods.DSHost")
local DSSave=require("src.save_convert.ds.DSSave")
local Fishing=require("src.core.game4.field.Fishing")
local Inventory=require("src.core.game4.Inventory")
local ItemList=require("src.core.game4.ItemList")
local Profile=require("src.core.game4.Profile")
local Registered=require("src.core.game4.field.Registered")
local Runtime=require("src.mods.Runtime")
local SaveData=require("src.core.SaveData")

local ENTRY=[[
  local c=(...).content.items
  c:register("MOD_ORB",{base="METAL_COAT",index=537,name="Mod Orb",price=500})
  c:register("MOD_BERRY",{base="ORAN_BERRY",index=538,name="Mod Berry",price=20})
  c:register("MOD_ROD",{base="OLD_ROD",index=539,name="Mod Rod",price=0})
]]
love.filesystem.write("mods/goods/manifest.json",[[{"id":"goods","name":"Goods","version":"1.0","api":3,"games":["]]
  ..version..[["],"entry":"main.lua"}]])
love.filesystem.write("mods/goods/main.lua",ENTRY)
local game={version=version,cart=Cart.open(bytes,version)}
DSHost.start(game,version)

-- ------- in a battle and in the field
local Bout=require("tests.gen4.support.bout")(game.cart)
local function pluck(id)
  local _,ids,user,target=Bout.damage(365,{hp=100},{item=id})
  return table.concat(ids," ").." "..user.hp.." "..tostring(target.item)
end
T.eq(pluck(538),pluck(155),"Pluck eats the Berry")
local start,cast=Fishing.start,nil
Fishing.start=function(_,id) cast=id end
game.player={registered={539},bag=true,flags={},map=1}
local refusal=Fishing.refusal
Fishing.refusal=function() end
Registered.use(game,1)
Fishing.start,Fishing.refusal=start,refusal
T.eq(cast,445,"a button uses the rod as its base")

-- ------- away from the party, once the mod is off
local function save()
  local p=require("tests.gen4.support.goldenrod_save")(require("src.core.game4.Actors").male,155)
  p.version,p.meta=version,SaveData.buildMeta()
  p.party={p.party[1]}
  return p
end
local p=save()
p.contest={held={{species=155,moves={33},item=537}},caught={species=16,moves={33},item=538}}
p.globalTerminal={gts={mon={species=155,moves={33},item=537}}}
Profile.reclaim(p)
T.eq(p.contest.held[1].item,537,"with the mod nothing changes")
if game.mods then Runtime.emit("session.ending",{game=game}) DSHost.close(game) end
ItemList.reset()
Profile.reclaim(p)
T.eq(p.contest.held[1].item or p.contest.caught.item or p.globalTerminal.gts.mon.item,nil,"without it nobody holds one")
T.eq(#p.orphaned.items,3,"and all of them wait")

-- ------- in the save editor
p=save()
local path=os.tmpname()
DSSave.setCart(cart)
local file=assert(io.open(path,"wb"))
file:write(SaveData.encode(assert(DSSave.ready(cart,p,version))))
file:close()
local App,D=require("App"),require("DSOps")
local function open(entry)
  love.filesystem.write("mods/goods/main.lua",entry)
  DSSave.setCart(Cart.open(bytes,version))
  DS.reset()
  App.load(path,{version=version,embedded=true,onClose=function() end})
  return App.getState()
end
local function row(list,id) for _,entry in ipairs(list) do if entry[1]==id then return entry[2] end end end
local S=open(ENTRY)
local bag=#S.choices.bag
T.eq(row(S.choices.held,537),"Mod Orb","it can be held")
T.check(D.setItem(S,537),"and is: "..tostring(S.status))
T.eq(D.mon(S).item,537,"by number")
T.check(D.setItemCount(S,538,5),"it goes into the Bag: "..tostring(S.status))
T.eq(Inventory.count(S.save,538),5,"five of them")
local function export(q)
  local out,why=DSSave.export(q,version)
  return out,type(why)=="table" and why[1] or why
end
local out,why=export(S.save)
T.check(not out and tostring(why):find("item",1,true),"a cartridge's save can't have one: "..tostring(why))
T.check(D.setItem(S,0),"the item is taken")
out,why=export(S.save)
T.check(not out and tostring(why):find("BAG item (538)",1,true),"nor in the Bag: "..tostring(why))
App.unload()

S=open(ENTRY.."\nerror('stop')")
T.eq(#ItemList.list(),0,"a mod that stops leaves no item behind")
T.eq(#S.choices.bag,bag-3,"nor in the editor")
App.unload()
open(ENTRY)
App.unload()
T.eq(#ItemList.list(),0,"closing the editor leaves none either")
os.remove(path)
T.finish("gen4 mod items in play")
