-- API 3 battle observations through the active Black session.
package.path="./?.lua;./?/init.lua;"..package.path
local T=require("tests.modkit")
local DSHost=require("src.mods.DSHost")
local Lifecycle=require("src.core.game5.Lifecycle")
local Version=require("src.core.GameVersion")
local previous=Version.get()
T.sdk.captureRuntime()
Version.set("black")
love.filesystem.write("mods/probe/manifest.json",[[{"id":"probe","name":"Battle observer","version":"1.0",
  "api":3,"games":["black"],"entry":"main.lua"}]])
love.filesystem.write("mods/probe/main.lua",[[
  local mod=...
  local api=mod.battle
  mod.exports.read=function() return api:snapshot() end
  mod.exports.submit=function() return api:submit({kind="move",id=1,revision=1,slot=1}) end
  mod.exports.supports=function(method) return mod:supports("battle",method) end
]])
local banks={[70]={[495]="Snivy",[501]="Oshawott",[506]="Lillipup"},[203]={[33]="Tackle",[45]="Growl"}}
local game={text={get=function(_,bank,index) return assert(banks[bank][index]) end},
  player=require("src.core.game5.Profile").new(),field={zone=function() return {id=391} end}}
DSHost.start(game,"black")
DSHost.ready(game)
local probe=assert(game.mods.exports.probe)
T.eq(probe.supports("snapshot"),true,"snapshot capability")
local supported,reason=probe.supports("submit")
T.eq(supported,false,"no automated battle input")
T.eq(probe.read(),nil,"no battle at title")
Lifecycle.enter(game,true)
local b={turn=1,mode="commands",move=function() return {pp=35} end}
game.battle=b
Lifecycle.battleStarted(game)
T.eq(probe.read(),nil,"no snapshot before the battlers are available")
local function member(id,move)
  return {id=id,level=5,hp=9,maxHp=20,moves={{id=move,pp=17}}}
end
local first,foe=member(495,33),member(506,45)
b.hero,b.foe=first,foe
local initial=assert(probe.read())
T.check(initial.kind=="wild" and initial.format=="single" and initial.prompt=="menu","wild single battle")
T.eq(initial.player.species,"SNIVY","player species")
T.eq(initial.enemy.id,1,"enemy position")
T.eq(initial.enemy.moves,nil,"foe moves stay private")
T.same(initial.moves[1],{id="TACKLE",name="Tackle",pp=17,maxPp=35,slot=1},"displayed move")
local accepted,why=probe.submit()
T.check(not accepted and why==reason,"submit explains the read-only capability")
initial.moves[1].pp,initial.player.hp=0,1
local same=assert(probe.read())
T.eq(same.revision,initial.revision,"identical visible context keeps its revision")
T.check(same.moves[1].pp==17 and first.hp==9,"editing a snapshot leaves the battle untouched")
foe.hp=3
T.eq(initial.enemy.hp,9,"a retained enemy record survives changes")
T.check(probe.read().revision>initial.revision,"visible damage advances the revision")
local second,other=member(501,45),member(506,33)
b.allies,b.enemies={first,second},{foe,other}
b.hero,b.trainer,b.format,b.mode=second,"Trainer",1,"moves"
local double=assert(probe.read())
T.check(double.double and double.kind=="trainer" and double.prompt=="moves","trainer double")
T.check(double.active==2 and double.player.species=="OSHAWOTT","the second battler is choosing")
T.eq(double.moves[1].id,"GROWL","move list follows the chooser")
b.mode="message"
T.eq(probe.read().prompt,"locked","an animation covers the menu")
b.mode="target"
T.eq(probe.read().prompt,"target","target selection")
b.format,b.lanes=2,{[first]=1,[second]=2,[foe]=1,[other]=3}
T.eq(probe.read().battlers[4].id,5,"an empty lane does not renumber other battlers")
b.lanes[other]=1
T.eq(probe.read(),nil,"duplicate positions refused")
b.lanes[other]=4
T.eq(probe.read(),nil,"invalid view position refused")
b.lanes[other]=2
b.format=0
T.eq(probe.read(),nil,"too many battlers refused")
b.format=1
first.moves[1].pp=100
T.eq(probe.read(),nil,"invalid PP refused")
first.moves[1].pp=5
b.result="win"
Lifecycle.battleChanged(game)
T.eq(probe.read(),nil,"no snapshot after battle")
Lifecycle.close(game)
require("src.mods.Loader").endSession()
T.sdk.restoreRuntime()
Version.set(previous)
T.finish("gen5_battle")
