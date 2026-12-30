-- API 3 battle observations through each active Unova session.
package.path="./?.lua;./?/init.lua;"..package.path
local T=require("tests.modkit")
local DSHost=require("src.mods.DSHost")
local Lifecycle=require("src.core.game5.Lifecycle")
local Version=require("src.core.GameVersion")
local previous=Version.get()
T.sdk.captureRuntime()
for _,version in ipairs({"black","white"}) do
Version.set(version)
love.filesystem.write("mods/probe/manifest.json",[[{"id":"probe","name":"Battle observer","version":"1.0",
  "api":3,"games":["gen5"],"entry":"main.lua"}]])
love.filesystem.write("mods/probe/main.lua",[[
  local mod=...
  local api=mod.battle
  mod.exports.read=function() return api:snapshot() end
  mod.exports.submit=function(intent) return api:submit(intent) end
  mod.exports.supports=function(method) return mod:supports("battle",method) end
]])
local banks={[70]={[495]="Snivy",[501]="Oshawott",[506]="Lillipup"},[203]={[33]="Tackle",[45]="Growl"}}
local game={text={get=function(_,bank,index) return assert(banks[bank][index]) end},
  version=version,player=require("src.core.game5.Profile").new(version),field={zone=function() return {id=391} end}}
DSHost.start(game,version)
DSHost.ready(game)
local probe=assert(game.mods.exports.probe)
T.eq(probe.supports("snapshot"),true,"snapshot capability")
T.eq(probe.supports("submit"),true,"command capability")
T.eq(probe.read(),nil,"no battle at title")
Lifecycle.enter(game,true)
local usable=true
local b={p=game.player,turn=1,data={stat=function(_,_,i) return i end},mode="commands",cursor=1,move=function() return {pp=35,kind=9,power=50,accuracy=100} end,
  canUse=function() return usable end}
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
T.same(initial.moves[1],{id="TACKLE",name="Tackle",pp=17,maxPp=35,slot=1,type="FIRE",power=50,
  accuracy=100,disabled=false},"displayed move")
local pressed={}
game.mode,game.menu="battle",{}
function game:press(key) pressed[#pressed+1]={key,b.cursor} end
local serial=0
local function submit(kind,fields)
  serial=serial+1
  local intent={kind=kind,id=serial,revision=probe.read().revision}
  for key,value in pairs(fields or {}) do intent[key]=value end
  return probe.submit(intent)
end
T.eq(submit("menu",{choice="party"}),true,"a command is chosen")
T.same(pressed[1],{"a",3},"with the key a player would press")
b.cursor=1
local _,why=submit("menu",{choice="run",id=1})
T.eq(why,"replayed intent","an ID counts once")
_,why=submit("move",{slot=1})
T.eq(why,"move menu is not active","the menu has to be open")
_,why=submit("menu",{choice="run",revision=99})
T.eq(why,"stale battle context","an old revision is refused")
b.mode="moves"
_,why=submit("move",{slot=2})
T.eq(why,"invalid move slot","an empty slot")
usable=false
_,why=submit("move",{slot=1})
T.eq(why,"move is disabled","a move that can't be used")
usable=true
T.eq(submit("move",{slot=1}),true,"a move is chosen")
T.eq(submit("back"),true,"or the menu is left")
T.eq(pressed[3][1],"b","with its own key")
game.cover={}
_,why=submit("back")
T.eq(why,"battle menu is covered","or before the battle is on screen")
game.cover=nil
b.tape={playing=true}
_,why=submit("back")
T.eq(why,"battle kind is not controllable","a recording plays by itself")
T.eq(probe.read().kind,"wild","and keeps its kind")
b.tape=nil
game.motion=true
_,why=submit("back")
T.eq(why,"battle menu is covered","nothing is pressed behind a fade")
game.motion,b.mode,b.cursor=nil,"commands",1
initial=assert(probe.read())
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
b.picks={other,foe}
T.eq(probe.read().prompt,"target","target selection")
T.same(probe.read().targets,{3,1},"the battlers it can reach")
T.eq(submit("target",{target=1}),true,"a target is chosen")
T.eq(pressed[4][2],2,"by its place in the list")
_,why=submit("target",{target=0})
T.eq(why,"that move cannot target that battler","an ally out of reach")
b.format,b.lanes=2,{[first]=1,[second]=2,[foe]=1,[other]=3}
T.eq(probe.read().battlers[4].id,5,"an empty lane does not renumber other battlers")
T.eq(submit("target",{target=5}),true,"the third enemy can be chosen")
T.eq(pressed[5][2],1,"by its place in the list")
b.format,b.mode,b.picks=3,"rotate",{first,second}
T.eq(submit("target",{target=2}),true,"so can the one to rotate in")
b.format,b.mode,b.picks=2,"target",{other,foe}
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
end
T.sdk.restoreRuntime()
Version.set(previous)
T.finish("gen5_battle")
