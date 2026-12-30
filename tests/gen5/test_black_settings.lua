-- Exercise settings with in-memory storage.
love=require("tests.love_stub")
local T=require("tests.harness").suite("Black settings")
local Game=require("src.core.Game5")
local Save=require("src.core.SaveData")
local Deferred=require("src.core.DeferredWrite")
local Prefs=require("src.core.game4.Preferences")
local Launcher=require("src.import.LauncherSettings")
local Volume=require("src.core.ds.Volume")
local Touch=require("src.core.TouchControls")
local Menu=require("src.core.game5.Menu")
local Profile=require("src.core.game5.Profile")
require("src.core.GameVersion").set("black")
local opts=Save.defaultOptions()
opts.lastVersion,opts.performance="black","high"
opts.musicVol,opts.sfxVol=0,0
opts.heartgoldMusicVol,opts.heartgoldSfxVol=5,6
opts.speedOverworld,opts.speedBattle,opts.speedMenu=2,4,1
opts.game5={dualScreen=true,touchControls={scale=0.9}}
opts.zoom=-3
assert(Save.saveOptions(opts))
local rows=Launcher.audioRows(opts,5)
T.eq(rows.musicVol.value(),"4","shared mute does not silence a new Black profile")
T.eq(rows.sfxVol.value(),"4","independent effects")
T.eq(Launcher.audioRows(opts,4).musicVol.value(),"5","HG override unaffected")
T.eq(Launcher.audioRows(opts,1).musicVol.value(),"OFF","shared mute preserved")
for _=1,4 do rows.musicVol.step(-1) end
T.eq(Volume.get(opts,5,"musicVol"),0,"an explicit Black mute sticks")
T.eq(Volume.get({musicVol=3,sfxVol=6},5,"musicVol"),3,"inherit other shared levels")

local g=Game.new()
g.host,g.dualScreen=Save.loadOptions(),true
g.menu=Menu.new()
g.text={get=function(_,_,i) return "T"..i end}
g.player=Profile.new()
g.player.name="Test"
local menu=g.menu
menu:begin({stage=1},true)
menu:press("right")
menu:press("down")
local prior=menu.choice
menu:press("down")
T.eq(menu:press("a"),8,"EXIT below the shorter column")
menu:press("up")
T.eq(menu.choice,prior,"return to previous menu column")
T.eq(menu:tap(40,180),8,"EXIT by touch")
T.eq(menu:tap(64,85),7,"tap opens the trainer card")
local ticks,seconds,sounds,mix=0,0,{}
local function noop() end
g.field={tile=function() return "floor" end,clearAnimation=noop}
g.audio={
  applyOptions=function(_,_,settings) mix=settings end,
  update=function(_,dt,stepped) assert(stepped);seconds=seconds+dt end,
  advance=function() ticks=ticks+1 end,
  effect=function(_,id) sounds[#sounds+1]=id end,
  play=noop,pause=noop,stop=noop,
}
g.menu.audio=g.audio
g.battle={mode="message"}
g.input:init(true)
g.input:applyBindings(g.host.bindings)
g:applyDisplay()
g:applyAudio()
T.eq(mix.musicVol,4,"live player uses the launcher's initial level")
g.mode="opening"
T.eq(g:logicSpeed(),1,"movie starts synced to its score")
g:scene("field")
local function tap(k)
  g:keypressed(k)
  g:keyreleased(k)
  g:update(1/60)
end
g:update(1/60)
T.eq(ticks,2,"two overworld ticks")
T.eq(seconds,1/60,"one audio device update")
g.mode="battle"
T.eq(g:logicSpeed(),4,"battle event timing")
g.battle.mode="commands"
T.eq(g:logicSpeed(),1,"command menu timing")
g.mode="field"
g:gamepadaxis(nil,"triggerright",1)
g:gamepadaxis(nil,"triggerright",1)
g:gamepadaxis(nil,"triggerright",0)
T.eq(g:logicSpeed(),3,"one speed step per trigger edge")
tap("0")
T.eq(Save.loadOptions().speedBattle,2,"hotkeys persist all categories")
g:skinAction("fast_forward_hold",true)
T.eq(g:logicSpeed(),4,"skin fast-forward")
g:skinAction("fast_forward_hold",false)
T.eq(g:logicSpeed(),2,"release restores saved speed")
g:gamepadpressed(nil,"back")
g:gamepadpressed(nil,"b")
g:gamepadreleased(nil,"b")
g:gamepadreleased(nil,"back")
T.eq(g.host.tilt,1,"Select and B tilt the field")
for _=1,3 do g:keypressed("3") end
T.eq(g.host.tilt,0,"3 steps through the levels")
g:update(1/60)
g:wheelmoved(0,1)
T.check(g.field.zoom>1,"wheel changes field projection")
Deferred.flush("options")
T.eq(Save.loadOptions().blackZoom,1,"zoom persists")
tap("escape")
g:press("select")
T.check(not g.menu.recomp,"Select opens nothing")
g.menu.recomp=require("src.core.game5.Recomp").new(g)
local r=g.menu.recomp
T.eq(r:top().view[1].id,"group.speed","settings come in groups")
local function enter(id)
  for i,row in ipairs(r:top().view) do if row.id==id then r:top().index=i end end
  tap("z")
end
tap("-")
T.eq(g.host.blackZoom,1,"zoom hotkeys gated in menus")
local function click(x,y)
  local left,top,s=Prefs.viewport(g.dualScreen)
  g:mousepressed(left+x*2*s,top+(y+(g.dualScreen and 192 or 0))*2*s,1,false)
end
enter("group.speed")
click(220,36)
T.eq(g.player.speed,3,"text speed by touch")
click(230,84)
click(146,108)
tap("x")
T.eq(g.host.speedBattle,3,"independent battle speed")
T.eq(g.host.speedMenu,1,"independent menu speed")
T.eq(g.host.speedOverworld,2,"field speed unchanged")
enter("group.extras")
tap("left")
T.eq(g.host.tilt,3,"tilt row wraps to its last level")
tap("right")
T.eq(g.host.tilt,0,"and back to OFF")
click(146,60)
T.eq(g.field.zoom,1,"menu restores fit")
tap("x")
enter("group.battle")
click(200,36)
tap("down")
tap("right")
T.check(g.player.noScene and g.player.setStyle,"battle settings of the cartridge")
tap("x")
enter("group.video")
click(230,36)
T.check(not g.dualScreen and not Save.loadOptions().game5.dualScreen,"single-screen preference")
tap("x")
r:top().index=1
click(204,36)
T.eq(r:top().view[2].id,"speedOverworld","single-screen touch opens speed settings")
tap("x")
tap("f6")
T.check(g.dualScreen and not Save.loadOptions().dualScreen,"F6 keeps HeartGold independent")
enter("group.graphics")
local graphics=r:top()
graphics:focusRow("highResModels")
click(230,24*graphics.index+12)
T.eq(graphics.view[graphics.index].value(),"OFF","tap turns High Res Models off")
T.check(not g.host.highResModels and not Save.loadOptions().highResModels,"model quality uses shared options")
tap("x")
enter("group.audio")
click(200,36)
T.check(g.player.mono and g.audio.mono,"mono applies at once")
for _=1,4 do click(150,60) end
T.eq(mix.musicVol,0,"live music mute")
click(230,60)
click(150,84)
T.eq(mix.musicVol,1,"unmute applies immediately")
T.eq(mix.sfxVol,3,"independent SFX")
local disk=Save.loadOptions()
T.eq(disk.blackMusicVol,1,"Black volume persisted")
T.eq(disk.musicVol,0,"shared volume intact")
T.eq(disk.heartgoldSfxVol,6,"HG effects intact")
T.eq(disk.lastVersion,"black","launcher setting intact")
T.eq(disk.game5.touchControls.scale,0.9,"touch layout intact")
tap("x")
enter("controls")
tap("z")
tap("1")
T.eq(Save.loadOptions().bindings.up.key,"1","capture beats speed hotkey")
tap("x")
tap("x")
T.check(not g.menu.recomp and g.mode=="menu","Back returns to the game menu")
tap("x")
tap("f1")
T.eq(g.hint,"Game saved","quick save")
g.player.money=11
g.motion={}
g:keypressed("f2")
T.eq(g.player.money,11,"cannot load during a step")
g.motion=nil
g.route={}
g:keypressed("f1")
g.route=nil
tap("f2")
T.eq(g.player.money,3000,"reload skips save attempted during a route")
T.eq(g.player.options,nil,"options kept out of the profile")
T.eq(g.host.blackMusicVol,1,"quick load retains host preferences")
Touch:init()
Touch:applyOptions(Prefs.touchControls(g.host,5))
local names={}
for i,c in ipairs(Touch:hotbarItems()) do names[i]=c.label end
T.eq(table.concat(names,","),"SAVE,LOAD,SPEED,TILT,ZOOM,SCREENS","Black key bar")
g:reset()
T.finish()
