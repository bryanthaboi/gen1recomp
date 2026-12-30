-- pokemon.before_give for what HeartGold's own scripts hand over.
package.path="./?.lua;./?/init.lua;"..package.path
local rom=os.getenv("HEARTGOLD_ROM")
if not rom then print("[skip] HeartGold gifts (set HEARTGOLD_ROM)") return end
local T=require("tests.modkit")
love.audio=nil
require("src.core.GameVersion").set("heartgold")
local file=assert(io.open(rom,"rb"))
local cart=require("src.import.gen4.Cart").open(file:read("*a"))
file:close()
love.filesystem.write("mods/giver/manifest.json",[[{"id":"giver","name":"Gifts","version":"1.0",
  "api":3,"games":["heartgold"],"entry":"main.lua"}]])
love.filesystem.write("mods/giver/main.lua",[[
  local mod=...
  mod.events:on("pokemon.before_give",function(ev)
    mod.exports.seen={ev.species,ev.level,ev.isEgg}
    for key,value in pairs(mod.exports.change or {}) do ev[key]=value end
  end)
]])
local r=require("tests.gen4.support.field_run").new(cart,require("tests.gen4.support.goldenrod_save")(0,155))
local game,p=r.game,r.p
require("src.mods.DSHost").start(game,"heartgold")
local out=assert(game.mods and game.mods.exports.giver)
local Egg=require("src.core.game4.field.Egg")
local Script=require("src.core.game4.field.Script")
local give=require("src.core.game4.field.ops.Common").ops[137].run
local function gift(change)
  out.change=change
  while #p.party>1 do table.remove(p.party) end
  give(Script.new(game),19,5,17,0,0,0x800c)
  return p.party[2]
end
local mon=gift()
T.same(out.seen,{"RATTATA",5,false},"a gift is announced")
T.same({mon.species,mon.level,mon.item,mon.nickname},{19,5,17,nil},"and given as it is")
mon=gift({species="HOOTHOOT",level=300,nickname="A name that is far too long"})
T.same({mon.species,mon.level,mon.nickname},{163,100,"A name tha"},"species, level and nickname can change")
mon=gift({species="NOTHING",level="x"})
T.same({mon.species,mon.level},{19,5},"nonsense is ignored")
mon=gift({cancel=true})
T.check(mon~=nil,"the game's own gifts can't be refused")
while #p.party>1 do table.remove(p.party) end
out.change=nil
local egg=Egg.give(cart,p,175,"togepi")
T.same(out.seen,{"TOGEPI",1,true},"an Egg is announced")
T.check(egg.species==175 and egg.gift=="togepi" and egg.moves,"Mr. Pokémon's Egg")
out.change={species="PICHU",level=40}
egg=Egg.give(cart,p,175,"togepi")
T.same({egg.egg,egg.species,egg.level,egg.gift},{true,172,1,"togepi"},
  "another species can hatch")
while #p.party<6 do p.party[#p.party+1]=p.party[1] end
out.seen=nil
T.check(Egg.give(cart,p,175)==nil and out.seen==nil,"no room, no event")
T.finish("HeartGold gifts")
