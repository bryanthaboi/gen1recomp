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
T.eq(view.enemy.shiny,false,"the enemy tells its colors")
b.foe.shiny=true
T.eq(api:snapshot().enemy.shiny,true,"also when it is shiny")
b.foe.shiny=nil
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

assert(b:begin(p,"wild",{species=504,level=5}))
b.game,game.mode=game,"battle"
Lifecycle.battleStarted(game)
b.hero.hp=10
b.foe.maxHp,b.foe.hp=500,500
p.balls,p.potions,b.ballId=3,2,4
settle()
view=api:snapshot()
T.eq(view.prompt,"menu","back at the menu")
T.check(view.canSwitch and view.canUseItem,"a switch and an item are possible")
T.same({view.party[1].canSwitch,view.party[1].switchReason,view.party[2].canSwitch,view.party[2].switchReason},
  {false,"it is already in battle",true},"who can come in")
local potion
for _,row in ipairs(view.items) do if row.id=="POTION" then potion=row end end
T.same({potion and potion.count,potion and potion.ball,potion and potion.needsTarget},{2,false,true},"the Potion is listed")
local function refused2(label,want,kind,fields)
  local ok,why=submit(kind,fields)
  T.check(ok==nil and why==want,label..": "..tostring(why))
  T.eq(b.mode,"commands",label.." leaves the menu alone")
end
refused2("the one that is out","it is already in battle","switch",{slot=1})
refused2("an empty slot","no Pokemon in that slot","switch",{slot=5})
refused2("an item that isn't there","that item can't be used now","item",{item="MASTER_BALL"})
refused2("a Potion for a healthy one","it won't have any effect","item",{item="POTION",slot=2})
refused2("a Potion for nobody","no Pokemon in that slot","item",{item="POTION",slot=5})
local stage=b.stages[b.hero]
stage.rooted=true
T.eq(api:snapshot().party[2].switchReason,"the Pokemon in battle can't leave","a rooted one stays")
refused2("switching it","the Pokemon in battle can't leave","switch",{slot=2})
stage.rooted=nil
T.eq(submit("item",{item="POTION"}),true,"a Potion")
T.eq(b.mode,"message","is used")
settle()
T.eq(p.potions,1,"for the turn")
b.hero.hp=b.hero.maxHp
refused2("a Potion at full HP","it won't have any effect","item",{item="POTION"})
T.eq(submit("switch",{slot=2}),true,"a switch")
T.check(b.hero==p.party[2] and b.mode=="message","sends the other one out")
settle()
b.hero.hp=1
b.foe.moves={{id=33,pp=35}}
p.party[1].hp=p.party[1].maxHp
b.hero.hp,b.stages[b.hero].protect=0,nil
submit("menu",{choice="fight"})
for i,move in ipairs(b.hero.moves) do if b:canUse(b.hero,move) then submit("move",{slot=i}) break end end
settle()
if api:snapshot().prompt=="party" then
  T.eq(api:snapshot().party[2].switchReason,"it has fainted","the fainted one can't")
  T.eq(submit("switch",{slot=1}),true,"a fainted one is replaced")
  T.check(b.hero==p.party[1],"by the one that was chosen")
  settle()
else T.check(false,"a replacement is asked for, not "..tostring(b.mode)) end
local balls=p.balls
T.eq(submit("item",{item="POKE_BALL"}),true,"a Ball")
T.eq(p.balls,balls-1,"is thrown")
DSHost.close(game)
T.finish()
