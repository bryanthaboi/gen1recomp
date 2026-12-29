-- Battle commands from a mod in the real Black game.
package.path="./?.lua;./?/init.lua;"..package.path
local path=os.getenv("BLACK_ROM")
if not path then print("Black mod battle skipped (set BLACK_ROM)") return end
local T=require("tests.modkit")
love.audio=nil
local DSHost=require("src.mods.DSHost")
local Lifecycle=require("src.core.game5.Lifecycle")
require("src.core.GameVersion").set("black")
local f=assert(io.open(path,"rb"))
local cart=require("src.import.gen5.Cart").open(f:read("*a"))
f:close()
love.filesystem.write("mods/probe/manifest.json",[[{"id":"probe","name":"Commands","version":"1.0",
  "api":3,"games":["black"],"entry":"main.lua"}]])
love.filesystem.write("mods/probe/main.lua",[[
  local mod=...
  mod.exports.battle=mod.battle
]])
local game=require("src.core.Game5").new()
game:init(cart,{blackMusicVol=0,blackSfxVol=0})
if not game.mods then DSHost.start(game,"black") end
local api=assert(game.mods and game.mods.exports.probe).battle
local p=game.player
p.name="Test"
local b=game.battle
p.party={b:mon(497,50,31),b:mon(495,20,20)}
p.balls=3
Lifecycle.enter(game,true)
assert(b:begin(p,"wild",{species=504,level=5}))
b.game,game.mode=game,"battle"
Lifecycle.battleStarted(game)
local function settle()
  for _=1,200 do
    if b.mode~="message" or b.result then return end
    b:press("start")
  end
end
settle()
local serial=0
local function submit(kind,fields)
  serial=serial+1
  local intent={kind=kind,id=serial,revision=assert(api:snapshot()).revision}
  for key,value in pairs(fields or {}) do intent[key]=value end
  return api:submit(intent)
end
local view=assert(api:snapshot())
T.eq(view.prompt,"menu","the command menu is up")
T.eq(view.party[2].species,"SNIVY","the party is listed")
T.eq(view.items[1].id,"POKE_BALL","with the Balls")
T.eq(view.items[1].count,3,"and how many there are")
T.check(view.catchable,"a wild Pokemon can be caught")
T.eq(submit("menu",{choice="fight"}),true,"FIGHT")
view=api:snapshot()
T.eq(view.prompt,"moves","opens the moves")
T.check(view.moves[1].type and view.moves[1].disabled==false,"with their types")
T.eq(submit("back"),true,"going back")
T.eq(api:snapshot().prompt,"menu","closes them")
submit("menu",{choice="fight"})
local slot
for i,move in ipairs(api:snapshot().moves) do if (move.power or 0)>1 then slot=slot or i end end
local pp=b.hero.moves[slot].pp
T.eq(submit("move",{slot=slot}),true,"a move")
T.check(b.mode=="message","plays out")
settle()
T.eq(b.hero.moves[slot].pp,pp-1,"and spends its PP")
DSHost.close(game)
T.finish()
