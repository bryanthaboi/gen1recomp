-- A real API 3 entry with the worker's reusable reply buffer and no ROM.
package.path="./?.lua;./?/init.lua;"..package.path
local ffi=require("ffi")
local C=require("src.core.game5.native.Client").bind()
local T=require("tests.modkit")
local Loader=require("src.mods.Loader")
local fs=T.sdk.memfs({
  ["mods/probe/manifest.json"]=[[{"id":"probe","name":"Battle observer","version":"1.0",
    "api":3,"games":["black"],"entry":"main.lua"}]],
  ["mods/probe/main.lua"]=[[
    local mod=...
    local api=mod.battle
    mod.exports.read=function() return api:snapshot() end
    mod.exports.submit=function() return api:submit({kind="move",id=1,revision=1,slot=1}) end
    mod.exports.supports=function(method) return mod:supports("battle",method) end
  ]],
})
local banks={[70]={[495]="Snivy",[501]="Oshawott",[506]="Lillipup"},[203]={[33]="Tackle",[45]="Growl"}}
local f=ffi.new("BlackFrame")
local game={native={frame=f},text={get=function(_,bank,index) return assert(banks[bank][index]) end}}
T.sdk.captureRuntime()
local loader=Loader.new({fs=fs,version="black",generation=5})
loader.game=game
assert(loader:load({}))
local probe=assert(loader.exports.probe)
T.eq(probe.supports("snapshot"),true,"snapshot capability")
local supported,reason=probe.supports("submit")
T.eq(supported,false,"no automated battle input")
T.eq(probe.read(),nil,"no battle at title")
f.flags=C.BLACK_IN_GAME+C.BLACK_BATTLE
f.battle_screen,f.battle_wild,f.mod_battle_chooser=1,1,2
T.eq(probe.read(),nil,"no snapshot before the battlers are available")

local function position(index,slot,species)
  local m=f.mod_battle[index]
  m.slot,m.species,m.level,m.hp,m.max_hp=slot,species,5,9,20
  m.moves[0],m.pp[0],m.max_pp[0]=33,17,35
  f.mod_battle_count=index+1
  return m
end
local first=position(0,2,495)
local foe=position(1,3,506)
local initial=assert(probe.read())
T.check(initial.kind=="wild" and initial.format=="single" and initial.prompt=="menu","wild single battle")
T.eq(initial.player.species,"SNIVY","player species")
T.eq(initial.enemy.id,1,"enemy position")
T.eq(initial.enemy.moves,nil,"enemy moves stay private even if the buffer contains move data")
T.same(initial.moves[1],{id="TACKLE",name="Tackle",pp=17,maxPp=35,slot=1},"displayed move")
local accepted,why=probe.submit()
T.check(not accepted and why==reason,"submit explains the read-only capability")
initial.moves[1].pp,initial.player.hp=0,0
f.frame=f.frame+1
local same=assert(probe.read())
T.eq(same.revision,initial.revision,"identical visible context keeps its revision")
T.check(same.moves[1].pp==17 and first.hp==9,"editing a snapshot leaves the worker untouched")
foe.hp=4
T.eq(initial.enemy.hp,9,"a retained enemy record survives frame reuse")
T.check(probe.read().revision>initial.revision,"visible damage advances the revision")

f.battle_rule,f.battle_screen,f.battle_wild,f.mod_battle_chooser=1,2,0,4
local other=position(2,4,501)
other.moves[0],other.max_pp[0]=45,40
local double=assert(probe.read())
T.check(double.double and double.kind=="trainer" and double.prompt=="moves","trainer double")
T.check(double.active==2 and double.player.species=="OSHAWOTT","the second battler is choosing")
T.eq(double.moves[1].id,"GROWL","move list follows the chooser")
f.battle_busy=1
T.eq(probe.read().prompt,"locked","an animation covers the menu")
f.battle_busy,f.battle_screen=0,3
T.eq(probe.read().prompt,"target","native target selection")
f.battle_rule=2
local last=position(3,7,506)
T.eq(probe.read().battlers[4].id,5,"an empty position does not renumber other battlers")
last.slot=4
T.eq(probe.read(),nil,"duplicate positions refused")
last.slot=8
T.eq(probe.read(),nil,"invalid view position refused")
f.mod_battle_count=7
T.eq(probe.read(),nil,"out-of-range count refused before indexing")
f.mod_battle_count=2
game.loading=true
T.eq(probe.read(),nil,"no battle while reloading")
game.loading=nil
f.flags=C.BLACK_IN_GAME+C.BLACK_FIELD
T.eq(probe.read(),nil,"stale worker bytes hidden after battle")
Loader.endSession()
T.sdk.restoreRuntime()
T.finish("gen5_battle")
