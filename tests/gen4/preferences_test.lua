local T=require("tests.harness").suite("HeartGold Gen1Recomp options")
love=require("tests.love_stub") -- all settings writes stay in memory
local Game=require("src.core.Game4")
local Menu=require("src.core.game4.FieldMenu")
local Prefs=require("src.core.game4.Preferences")
local Save=require("src.core.SaveData")
local Deferred=require("src.core.DeferredWrite")
local Shader=require("src.render.ShaderFX")
local function noop() end
local w,h=1024,768
love.graphics.getDimensions=function() return w,h end
love.graphics.getPixelDimensions=love.graphics.getDimensions
local opts=Save.defaultOptions()
T.eq(opts.highResModels,false,"high resolution models are opt-in")
do
  local g=love.graphics
  local getLimits=g.getSystemLimits
  g.getSystemLimits=function() return {texturesize=4096} end
  local scale=1
  g.getPixelDimensions=function() return w*scale,h*scale end
  local function size(width,height,density,dual,expectedW,expectedH)
    w,h,scale=width,height,density
    local dpi=Prefs.modelDpi(dual)
    T.same({512*dpi,384*dpi},{expectedW,expectedH},"per-screen physical size")
  end
  size(1920,1080,1,false,1440,1080)
  size(1920,1080,2,false,2880,2160)
  size(3840,2160,1,true,1440,1080)
  size(1024,768,2,true,1024,768)
  size(1440,2560,1,true,1440,1080)
  size(1279,853,2,false,2276,1707)
  size(640,480,1,false,1024,768)
  size(8192,6144,1,false,4096,3072)
  local playfield=require("src.render.Playfield")
  local cutout=playfield.cutout
  playfield.cutout=function() return 100,200,800,600 end
  size(1920,1080,2,false,1600,1200)
  playfield.cutout=cutout
  local host={dualScreen=false}
  local options={highResModels=true}
  T.check(Prefs.configureScreens(host,options,true),"allocate screen and depth")
  host.bottom=Prefs.newScreen(host.modelDpi)
  local screen,bottom,depth=host.canvas,host.bottom,host.depth
  T.check(not Prefs.configureScreens(host,options,true),"stable viewport reuses buffers")
  w,h=0,0
  T.check(not Prefs.configureScreens(host,options,true),"minimize retains valid targets")
  w,h=1024,768
  T.check(Prefs.configureScreens(host,options,true),"resize replaces buffers")
  T.check(screen.released and bottom.released and depth.released,"resize releases the old screens and depth")
  options.highResModels=false
  Prefs.configureScreens(host,options,true)
  T.eq(host.modelDpi,1,"off restores the original resolution on Retina")
  g.getPixelDimensions,g.getSystemLimits=g.getDimensions,getLimits
end
do
  local VideoMode=require("src.core.VideoMode")
  local osName,window=love._os,love.window
  local full,retina,changes=false,false,0
  love._os="OS X"
  love.window={
    getMode=function()
      return full and 1800 or 960,full and 1130 or 720,
        {fullscreen=full,fullscreentype="desktop",highdpi=retina}
    end,
    setFullscreen=function(value) full=value end,
    updateMode=function(width,height,flags)
      T.same({width,height,flags.fullscreen},{960,720,false},"preserve the windowed size on Retina")
      full,retina,changes=flags.fullscreen,flags.highdpi,changes+1
      return true
    end,
  }
  VideoMode.apply("borderless")
  VideoMode.retina(true)
  T.check(full and retina,"enabling Retina keeps fullscreen")
  VideoMode.retina(true)
  VideoMode.retina(false)
  T.check(full and not retina and changes==2,"return to standard density without redundant changes")
  retina=true
  VideoMode.retina(true)
  VideoMode.retina(false)
  T.check(retina and changes==2,"preserve an existing high-DPI window")
  love._os,love.window=osName,window
end
opts.heartgoldZoom,opts.speedOverworld,opts.speedBattle,opts.speedMenu=-1,3,3,3
opts.performance,opts.lastVersion="high","heartgold"
assert(Save.saveOptions(opts))
local Zoom=require("src.render.Zoom")
local Launcher=require("src.import.LauncherSettings")
for _,size in ipairs({{390,844},{844,390},{1024,768}}) do
  w,h=size[1],size[2]
  for _,zoom in ipairs({-6,-3,0,5}) do
    Prefs.apply({performance="high",zoom=zoom})
    T.eq(Prefs.scale(),1,"another game's zoom "..zoom.." at "..w.."x"..h)
    Prefs.apply({performance="high",zoom=zoom,heartgoldZoom=1})
    T.check(Prefs.scale()>1,"HeartGold's own zoom sticks")
  end
end
for version,key in pairs({heartgold="heartgoldZoom",soulsilver="heartgoldZoom",black="blackZoom",white="blackZoom"}) do
  local model=Launcher.open({},version)
  local row
  for _,section in ipairs(model.sections) do
    for _,item in ipairs(section.rows) do if item.label=="ZOOM" then row=item end end
  end
  model.opts.zoom,model.opts[key]=-3,nil
  T.eq(row.value(),"FIT",version.." starts at FIT in the launcher")
  row.step(1)
  T.check(row.value()=="IN1" and model.opts[key]==1 and model.opts.zoom==-3,version.." keeps its own zoom there")
  model.opts[key],model.opts.zoom=nil,0
end
Zoom.reset()
local before=love.filesystem.read("options.lua")
local game=Game.new()
game.input:init(true,true)
game:applyOptions(Save.loadOptions())
T.eq(love.filesystem.read("options.lua"),before,"applying preferences does not rewrite them")
T.check(Prefs.scale()<1,"saved survey zoom takes effect")
game.player={settings={1,0,0,0,0,0},map=64,playtime=0}
game.events={update=noop}
game.dialogue={message=function(_,bank,i) return "T"..i end}
game.world={objects=function() return {} end}
game.scene={lifting=noop,update=noop}
local mixer,logic=0,0
game.audio={update=function(_,dt) mixer=mixer+dt end,
  setSpeed=function() error("game speed must not retime the audio device") end,
  advance=function(_,dt) logic=logic+dt end,applyOptions=noop}
local function tick()
  game:update(1/60)
end
local function tap(key)
  game:keypressed(key)
  game:keyreleased(key)
  tick()
end
tick()
T.check(math.abs(game.time-3/60)<1e-8 and logic==game.time,"3X field and audio script clocks")
T.eq(mixer,1/60,"mixer clock stays at normal speed")
game.speedOverride=1
T.eq(game:logicSpeed(),1,"driver override wins")
game.speedOverride=nil
game.title={}
T.eq(game:logicSpeed(),1,"title ignores saved speed")
game.title=nil
game:keypressed("0")
T.eq(game:logicSpeed(),2,"speed down")
game:gamepadaxis(nil,"triggerright",1)
game:gamepadaxis(nil,"triggerright",1)
game:gamepadaxis(nil,"triggerright",0)
T.eq(game:logicSpeed(),3,"trigger changes speed once per press")
game:wheelmoved(0,1)
T.eq(Prefs.scale(),1,"wheel restores Fit")
game:keypressed("4")
T.check(Prefs.scale()>1,"cycle close zoom")
game:keypressed("-")
Deferred.flush("options")
T.eq(Save.loadOptions().heartgoldZoom,0,"deferred zoom write")
local asked
game.player.canSave=true
game.say=function() asked=true end
game:gamepadpressed(nil,"back")
game:gamepadpressed(nil,"b")
game:gamepadreleased(nil,"b")
game:gamepadreleased(nil,"back")
tick()
T.check(game.options.tilt==1 and not asked,"Select and B tilt the field")
game:gamepadpressed(nil,"back")
T.check(not asked,"Select waits for its release")
game:gamepadreleased(nil,"back")
T.check(asked and game.options.tilt==1,"and alone still asks to leave")
game.say,game.player.canSave=nil,nil
for _=1,3 do game:keypressed("3") end
T.eq(game.options.tilt,0,"3 steps through the levels")
game.menu=setmetatable({time=0,cursor=7,icons={[7]={slot=7}}},Menu)
game:action("z")
local r=game.menu.recomp
local function enter(id)
  for i,row in ipairs(r:top().view) do if row.id==id then r:top().index=i end end
  tap("z")
end
enter("group.extras")
T.check(r:top().view[1].id=="tilt" and r:top().view[2].id=="zoom","tilt and zoom in Extras")
tap("right")
T.eq(game.options.tilt,1,"the tilt row steps the level")
tap("left")
T.eq(Save.loadOptions().tilt,0,"and saves it")
tap("x")
r:top().index=1
game:keypressed("=")
T.eq(game.options.heartgoldZoom,0,"field zoom shortcut gated in menu")
tap("z")
tap("down")
tap("left")
tap("down")
tap("right")
tap("down")
tap("left")
tap("left")
T.eq(game:logicSpeed(),1,"menu speed")
T.eq(logic,game.time,"script waits follow the menu clock")
tap("x")
local disk=Save.loadOptions()
T.eq(disk.speedOverworld,2,"overworld row persists")
T.eq(disk.speedBattle,4,"battle row persists")
T.eq(disk.speedMenu,1,"menu row persists")
T.eq(disk.lastVersion,"heartgold","launcher preference preserved")
T.eq(game.player.options,nil,"engine options kept out of cartridge saves")
local beforeBattle=mixer
game.battle={update=function() game.battle=nil end}
T.eq(game:logicSpeed(),4,"battle speed")
tick()
T.eq(game:logicSpeed(),1,"battle hands back to the menu")
T.check(math.abs(mixer-beforeBattle-1/60)<1e-8,"one device update through a speed change")

local function click(x,y)
  local left,top,scale=Prefs.viewport()
  game:touchpressed(1,left+x*scale*2,top+y*scale*2)
end
enter("group.extras")
for _,size in ipairs({{480,360},{1280,800},{720,1000}}) do
  w,h=size[1],size[2]
  click(232,60)
  T.eq(game.options.heartgoldZoom,1,"tap right arrow after resize")
  click(122,60)
  T.eq(game.options.heartgoldZoom,0,"tap left arrow with zoom active")
end
tap("x")
enter("group.video")
T.eq(r:top().view[1].id,"dualScreen","screen layout heads Video")
click(180,36)
T.check(game.dualScreen and Save.loadOptions().dualScreen,"native dual screen toggle persists")
for _,size in ipairs({{480,360},{1280,800},{720,1000},{491,799},{256,384}}) do
  w,h=size[1],size[2]
  local left,top,scale=Prefs.viewport(true)
  T.eq(scale,math.min(w/512,h/768),"stack fits both axes")
  T.check(left>=0 and top>=0 and left+512*scale<=w and top+768*scale<=h,"no cropping")
  local function at(x,y) return Prefs.touch(left+x*scale,top+y*scale,true) end
  T.eq(at(256,383),nil,"ignore top panel")
  T.eq(at(-1,500),nil,"ignore side margin")
  T.eq(at(256,769),nil,"ignore lower margin")
  local x,y=at(300,484)
  T.check(math.abs(x-300)<1e-6 and math.abs(y-100)<1e-6,"map touch after live resize")
end
game:touchpressed(1,180,36)
T.check(game.dualScreen,"top touch cannot toggle layout")
tap("left")
T.check(not game.dualScreen and not Save.loadOptions().dualScreen,"return to a single screen")
tap("x")
click(180,60)
T.eq(#r:top().items,14,"shared controls include X, Y, shoulders and triggers")
tap("z")
tap("1")
T.eq(Save.loadOptions().bindings.up.key,"1","capture takes priority over speed hotkey")
click(147,180)
T.eq(r:top().index,12,"touch paging")
tap("down")
tap("down")
tap("z")
game:gamepadpressed(nil,"y")
game:gamepadreleased(nil,"y")
tick()
tap("x")
T.eq(game.input.keyBindings["1"],"up","binding applied on exit")
tap("1")
T.eq(game:logicSpeed(),1,"bound digit no longer changes speed")
game:gamepadpressed(nil,"y")
game:gamepadreleased(nil,"y")
T.eq(game:logicSpeed(),2,"custom pad speed action")
enter("group.audio")
tap("down")
tap("left")
tap("down")
tap("left")
tap("x")
disk=Save.loadOptions()
T.eq(disk.heartgoldMusicVol,6,"DS music level")
T.eq(disk.heartgoldSfxVol,6,"DS SFX level")
T.eq(disk.musicVol,7,"shared volume intact")

-- Exercise real preset navigation without loading a native shader bridge.
Shader.list=function() return {{name="Test.slangp",converted=true}} end
Shader.clearBridgeQuarantine=noop
Shader.canConvert=function() return false end
Shader.activate=function(slot,entry)
  T.eq(slot,"main","main preset slot")
  return entry.name=="Test.slangp"
end
enter("group.graphics")
local graphics=r:top()
graphics:focusRow("highResModels")
local models=graphics.view[graphics.index]
T.eq(models.label,"High Res Models","model quality is under Graphics")
T.eq(models.value(),"OFF","models default to the original resolution")
tap("right")
T.check(game.options.highResModels and Save.loadOptions().highResModels,"model quality persists")
tap("left")
T.eq(Save.loadOptions().highResModels,false,"restore original resolution")
click(180,108)
T.eq(r:top().screenId,"ShaderFXScreen","shared graphics preset picker")
tap("down")
tap("z")
T.eq(Save.loadOptions()[Shader.OPTION_KEY.main],"Test.slangp","selected preset persists")
tap("x")
tap("x")
for _=1,12 do tick() end
T.check(not game.menu.recomp,"return to field menu")

-- A saved fast field must not accelerate the opening on its own. An explicit
-- press should act on the speed the player sees, even during Oak's intro.
for _,version in ipairs({"heartgold","soulsilver"}) do
  local host=Game.new(version)
  host.input:init(true,true)
  host.options.speedOverworld=200
  host.title={mode="title"}
  host.audio={update=noop}
  local steps=0
  host.step=function() steps=steps+1 end
  T.eq(host:logicSpeed(),1,version.." opening starts at normal speed")
  host:keypressed("1")
  host:update(1/60)
  T.eq(steps,2,"1 immediately advances the opening at 2×")
  T.eq(host.shortcutHint.text,"Speed  2×","visible speed feedback")
  host:keypressed("1",true,"1")
  T.eq(host:logicSpeed(),2,"key repeat does not cycle again")
  host.title.mode="oak"
  host:keypressed("&",false,"1")
  T.eq(host:logicSpeed(),3,"physical number row during intro")
  host:keypressed("kp0")
  T.eq(host:logicSpeed(),2,"keypad speed down")
  host.title=nil
  T.eq(host:logicSpeed(),2,"selected speed carries into the field")
  host:keypressed("kp1")
  T.eq(host:logicSpeed(),3,"keypad speed up in the field")
  host.battle={}
  host:keypressed("0")
  T.eq(host:logicSpeed(),2,"battle speed down")
  host.battle=nil
  host.menu={}
  host:keypressed("1")
  T.eq(host:logicSpeed(),3,"menu speed up")
  local saved=Save.loadOptions()
  for _,key in ipairs({"speedOverworld","speedBattle","speedMenu"}) do
    T.eq(saved[key],3,"speed hotkey saves "..key)
  end
  host.menu=nil
  host.pc={realtime=true}
  host:keypressed("1")
  T.eq(host:logicSpeed(),1,"Hall of Fame remains timed to its music")
  host.pc=nil
  T.eq(host:logicSpeed(),3,"music-timed scene did not change saved speed")
  host.speedOverride=200
  host:update(0.1)
  T.check(host.shortcutHint,"feedback stays visible during fast-forward")
  for _=1,14 do host:update(0.1) end
  T.eq(host.shortcutHint,nil,"feedback expires in real time")
end
T.finish()
