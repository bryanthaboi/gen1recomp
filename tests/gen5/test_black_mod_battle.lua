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
  mod.events:on("world.interacted",function(ev)
    if mod.exports.talked then mod.exports.talked(ev) end
  end)
  mod.events:on("battle.turn_started",function()
    if mod.exports.during then mod.exports.during() end
  end)
]])
local game=require("src.core.Game5").new()
game:init(cart,{blackMusicVol=0,blackSfxVol=0})
if not game.mods then DSHost.start(game,"black") end
local api=assert(game.mods and game.mods.exports.probe)
local probe=api
api=probe.battle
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
local tried,refused
probe.during=function()
  tried=api:snapshot()
  refused={submit("back")}
end
T.eq(submit("move",{slot=slot}),true,"a move")
T.check(b.mode=="message","plays out")
T.eq(tried and tried.prompt,"locked","the turn is not a prompt")
T.eq(refused and refused[2],"battle menu is not active","and takes no command")
settle()
T.eq(b.hero.moves[slot].pp,pp-1,"and spends its PP")
view=api:snapshot()
for _,key in ipairs({"nickname","isEgg","shiny","stats","stages","moves","status"}) do
  T.check(view.player[key]~=nil or key=="nickname" or key=="status",key.." is on the battler")
end
for _,key in ipairs({"species","name","level","hp","maxHp","isEgg","shiny","stats","moves","native","slot"}) do
  T.check(view.party[1][key]~=nil,key.." is on the party row")
end
for _,key in ipairs({"attack","defense","speed","specialAttack","specialDefense","accuracy","evasion"}) do
  T.eq(type(view.player.stages[key]),"number",key.." stage")
end
local Balls=require("src.core.game5.battle.Balls")
b.foe.hp,b.foe.status=b.foe.maxHp,nil
local odds=api:snapshot().items[1].catchChance
local tries,caught=4000,0
for _=1,tries do
  p.balls,b.ballId=3,4
  if Balls.throw(b)==3 then caught=caught+1 end
end
T.check(odds>0 and odds<100 and math.abs(caught/tries*100-odds)<4,"the catch chance matches what is thrown")
local Records=require("src.world.game5.Records")
T.eq(Records.name(game,"species",29),"NIDORAN_F","the two Nidoran")
T.eq(Records.name(game,"species",32),"NIDORAN_M","have their own IDs")
T.eq(Records.number(game,"species","NIDORAN_M"),32,"which lead back to them")
local seen={}
for number=1,649 do
  local id=Records.name(game,"species",number)
  T.check(id and not seen[id],"species "..number.." has its own ID")
  seen[id or 0]=true
end
probe.talked=function(ev) seen.event=ev end
game.field.objectAt=function() return {id=7,script=12,sprite=30,dir="up"} end
Lifecycle.interacted(game,"npc",4,5)
T.same(seen.event and seen.event.target,{id=7,script=12,sprite=30,x=4,y=5,dir="up"},"a person is not read as a Pokemon")
DSHost.close(game)
T.finish()
