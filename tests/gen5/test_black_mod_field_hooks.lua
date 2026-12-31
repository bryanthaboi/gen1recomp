-- Which table a wild Pokemon comes from, and saving with another starter.
package.path="./?.lua;./?/init.lua;"..package.path
local path=os.getenv("BLACK_ROM")
if not path then print("[skip] Black field hooks (set BLACK_ROM)") return end
local T=require("tests.modkit")
love.audio=nil
require("src.core.GameVersion").set("black")
local f=assert(io.open(path,"rb"))
local cart=require("src.import.gen5.Cart").open(f:read("*a"))
f:close()
love.filesystem.write("mods/field/manifest.json",[[{"id":"field","name":"Field","version":"1.0",
  "api":3,"games":["black"],"entry":"main.lua"}]])
love.filesystem.write("mods/field/main.lua",[[
  local mod=...
  local out=mod.exports
  mod.hooks:wrap("encounter.species",function(next,enc,ctx)
    out.last=ctx.terrain.." "..ctx.kind.." "..ctx.table
    return next(enc,ctx)
  end)
  mod.events:on("pokemon.before_give",function(ev) ev.species=out.swap or ev.species end)
]])
local g=require("src.core.Game5").new()
g:init(cart,{blackMusicVol=0,blackSfxVol=0})
if not g.mods then require("src.mods.DSHost").start(g,"black") end
local out=assert(g.mods and g.mods.exports.field)
local Wild=require("src.core.game5.field.Wild")
local Profile=require("src.core.game5.Profile")
local Identity=require("src.core.game5.Identity")
local DSHooks=require("src.mods.DSHooks")
local p=g.player
p.party,p.season,g.season={g.battle:mon(495,50)},1,1
p.map=g.field:mapName(321) -- it has every table but one
local method
g.field.encounterMethod=function() return method,false end
local function rolled(call,...)
  out.last=nil
  for _=1,3000 do call(g,...) if out.last then return out.last end end
end
method=1
T.eq(rolled(Wild.step),"land wild grass","grass")
T.eq(rolled(Wild.special,3),"land wild rustlingGrass","rustling grass")
T.eq(rolled(Wild.lure),"land sweet_scent grass","Sweet Scent")
T.eq(rolled(Wild.special,5),"water wild ripplingWater","rippling water")
T.eq(rolled(Wild.fish),"water fishing fishing","the rod")
method=2
T.eq(rolled(Wild.step),"land wild darkGrass","dark grass")

local function saves(species,stage)
  out.swap=species
  local q=Profile.new("black")
  q.name,q.starter,q.stage="Hilbert",495,stage
  local given=DSHooks.gift(g,{species=495,level=5})
  q.party={Identity.gift(g.battle,q,given.species,given.level)}
  q.seen={["495"]=true,[tostring(given.species)]=true}
  return (Profile.valid(q,g.field,g.battle)),q
end
for stage=1,5 do
  T.eq(saves(nil,stage),true,"stage "..stage.." saves with the game's starter")
  T.eq(saves("CHIMCHAR",stage),true,"stage "..stage.." saves with a mod's")
end
local _,q=saves(nil,1)
q.party={}
T.check(not Profile.valid(q,g.field,g.battle),"an empty party still doesn't")
T.finish("Black field hooks")
