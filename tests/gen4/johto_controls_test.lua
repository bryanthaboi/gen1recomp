-- Input parity at the game boundary. The filesystem is in memory and the
-- title checks stop at the fade, before opening a microphone or a save.
local T=require("tests.harness").suite("Johto controls")
local originalLove=love
love=dofile("tests/love_stub.lua")
love.graphics.getDimensions=function() return 475,751 end
love.graphics.getPixelDimensions=love.graphics.getDimensions
local Game=require("src.core.Game4")
local Version=require("src.core.GameVersion")
local Input=require("src.core.Input")
local Touch=require("src.core.TouchControls")
local Registered=require("src.core.game4.field.Registered")
local Title=require("src.core.game4.Title")
local Recomp=require("src.core.game4.Recomp")
local Save=require("src.core.SaveData")
local pad={isGamepad=function() return true end}
local raw={isGamepad=function() return false end}
local sensor={getName=function() return "Phone Accelerometer" end}
local function noop() end

-- Input and touch are process singletons. Keep the caller's bindings,
-- callbacks and held inputs intact when this suite runs via dofile.
local versionBefore,usesBefore=Version.get(),Registered.uses
local originals={}
for _,module in ipairs({Input,Touch,require("src.core.TouchSkin")}) do
  originals[module]={}
  for k,v in pairs(module) do originals[module][k]=v end
end

local function exercise(version)
  Version.set(version)
  local game=Game.new(version)
  local profiler=dofile("src/core/FrameProfiler.lua")
  profiler.init(function() return nil end)
  Input:reset()
  Input:init(true,true)
  game:applyOptions()
  local function eq(got,want,label) T.eq(got,want,version.." "..label) end
  local function keyboard(k,down,isrepeat)
    if not down then return game:keyreleased(k) end
    if k=="f3" then return profiler.keypressed(k,game,Input,isrepeat) end
    game:keypressed(k,isrepeat,k)
  end
  local function button(b,down)
    if down then game:gamepadpressed(pad,b) else game:gamepadreleased(pad,b) end
  end
  local function stick(n,down)
    if down then game:joystickpressed(raw,n) else game:joystickreleased(raw,n) end
  end
  local function tap(send,key,withRepeat)
    send(key,true)
    if withRepeat then send(key,true,true) end
    send(key,false)
  end
  local source={[keyboard]="keyboard",[button]="gamepad",[stick]="raw joystick"}

  tap(keyboard,"f6",true)
  eq(Save.loadOptions().dualScreen,true,"F6 toggles screens once and persists")
  tap(keyboard,"f6")
  eq(game.dualScreen,false,"second F6 returns to single screen")
  profiler.keypressed("f3",game,Input,true)
  eq(profiler.enabled,false,"F3 repeat ignored")

  -- The title reads held buttons before the next per-frame input queue.
  local function services(send,selectKey,b,vertical)
    for _,dir in ipairs({"up","down"}) do
      local title=setmetatable({mode="title",since=0},Title)
      game.time=2
      send(selectKey,true)
      if dir=="up" then send(b,true) end
      vertical(dir,true)
      title:update(game,1/60)
      eq(title.wipeAt~=nil,dir=="up",source[send].." delete prompt chord")
      eq(title.service~=nil,dir=="down",source[send].." microphone chord")
      vertical(dir,false)
      send(selectKey,false)
      if dir=="up" then send(b,false) end
      eq(Input:isDown("select") or Input:isDown(dir) or Input:isDown("b"),false,
        source[send].." title chord released")
    end
  end
  services(keyboard,"tab","x",keyboard)
  services(button,"back","b",function(dir,down) button("dp"..dir,down) end)
  services(stick,7,2,function(dir,down)
    game:joystickhat(raw,1,down and (dir=="up" and "u" or "d") or "c")
  end)
  Input:reset()

  -- Exercise the real slot lookup without needing cartridge art or maps.
  game.player={settings={1,0,0,0,0,0},map=64,playtime=0,flags={},bag=true,registered={468,471}}
  game.audio={update=noop,advance=noop,stop=noop}
  game.events={update=noop}
  game.world={objects=function() return {} end}
  game.scene={lifting=noop,update=noop}
  local seen={}
  Registered.uses={
    [468]=function() seen[#seen+1]=1 end,
    [471]=function() seen[#seen+1]=2 end,
  }
  local function step() game:step(1/60) end
  local function items(send,first,second,shoulder)
    seen={}
    tap(send,first)
    step()
    if shoulder then send(shoulder,true) end
    tap(send,second)
    if shoulder then send(shoulder,false) end
    step()
    eq(table.concat(seen),"12",source[send].." first and second registered items")
    eq(Input:isDown("r"),false,source[send].." R released")
  end
  items(keyboard,"y","u")
  items(button,"y","y","rightshoulder")
  items(stick,4,4,6)
  game:keypressed("u",true,"u")
  step()
  eq(#seen,2,"key repeat does not toggle the second item again")
  local keys
  local panelMenu={panel={allKeys=true},update=noop,action=function(_,_,k) keys[#keys+1]=k end}
  game.menu=panelMenu
  local function panel(send,sequence,expected)
    keys={}
    for _,key in ipairs(sequence) do tap(send,key);step() end
    eq(table.concat(keys," "),expected,source[send].." panel controls")
  end
  local expected="z x escape select c y l r"
  panel(keyboard,{"z","x","escape","tab","c","y","q","e"},expected)
  panel(button,{"a","b","start","back","x","y","leftshoulder","rightshoulder"},expected)
  panel(stick,{1,2,8,7,3,4,5,6},expected)
  panel(keyboard,{"space","return","backspace","kpenter","lshift","rshift","lctrl","rctrl"},
    "z z x escape select select l r")
  panel(keyboard,{"w","a","s","d"},"up left down right")
  panel(button,{"dpup","dpleft","dpdown","dpright"},"up left down right")
  game.menu=nil

  game:joystickpressed(pad,12)
  game:joystickpressed(sensor,12)
  eq(game:logicSpeed(),1,"duplicate and sensor buttons ignored")
  tap(stick,12)
  eq(game:logicSpeed(),2,"raw right trigger")
  tap(stick,11)
  eq(game:logicSpeed(),1,"raw left trigger")
  game:gamepadaxis(pad,"righttrigger",0.7)
  game:gamepadaxis(pad,"righttrigger",0.3)
  game:gamepadaxis(pad,"righttrigger",0.6)
  game:gamepadaxis(pad,"righttrigger",0)
  eq(game:logicSpeed(),2,"one step for a noisy trigger press")

  -- Capture must receive the original event, even on a shortcut. Bind a
  -- shoulder to speed and let the old speed trigger inherit the DS button.
  game.dialogue={message=function(_,_,i) return "T"..i end}
  local menu=Recomp.new(game)
  local page
  local function controls()
    game.menu={recomp=menu,update=noop}
    local root=menu:top()
    for i,row in ipairs(root.view) do if row.id=="controls" then root.index=i end end
    menu:action("z")
    page=menu:top()
  end
  local function capture(id,send,key)
    for i,item in ipairs(page.items) do if item.button.id==id then page.index=i end end
    menu:action("z")
    -- A held key can repeat before release. Only a different key cancels.
    tap(send,key,send==keyboard)
    step()
    eq(Input.captureArmed,false,id.." binding released")
    eq(game:logicSpeed(),2,id.." no shortcut during capture")
  end
  controls()
  capture("speedUp",button,"rightshoulder")
  capture("speedDown",stick,12)
  capture("up",keyboard,"1")
  capture("down",keyboard,"4")
  capture("left",keyboard,"y")
  capture("right",keyboard,"u")
  capture("a",keyboard,"f6")
  capture("b",keyboard,"f3")
  eq(profiler.enabled,false,"F3 capture does not open profiler")
  eq(game.dualScreen,false,"F6 capture does not toggle screens")
  menu:action("x")
  game.menu=nil
  local saved=Save.loadOptions().bindings
  eq(saved.speedDown.pad,"joy12","raw binding persists")
  eq(saved.r.pad,"triggerright","trigger inherits R")
  tap(button,"rightshoulder")
  eq(game:logicSpeed(),3,"explicit shoulder binding wins")
  game:gamepadaxis(pad,"triggerright",1)
  eq(Input:isDown("r"),true,"reassigned trigger presses R")
  game:gamepadaxis(pad,"triggerright",0)
  eq(Input:isDown("r"),false,"reassigned trigger releases R")
  step()
  tap(stick,11)
  eq(game:logicSpeed(),3,"former speed trigger no longer lowers speed")
  tap(stick,12)
  eq(game:logicSpeed(),2,"explicit raw binding overrides default trigger")
  game.menu=panelMenu
  panel(keyboard,{"1","4","y","u","f6","f3"},"up down left right z x")
  game.menu=nil
  eq(profiler.enabled,false,"rebound F3 does not open profiler")

  -- The same physical stick that captured this binding must activate it.
  local function axis(device,down) game:joystickaxis(device,1,down and 1 or 0) end
  controls()
  capture("speedUp",axis,raw)
  menu:action("x")
  game.menu=nil
  eq(Save.loadOptions().bindings.speedUp.pad,"leftstick_right","raw stick capture")
  tap(axis,sensor)
  tap(axis,pad)
  eq(game:logicSpeed(),2,"ignore motion sensor and duplicate raw axes")
  tap(axis,raw)
  eq(game:logicSpeed(),3,"raw stick activates captured speed action")
  eq(#Input.pressQueue,0,"captured stick no longer moves right")

  -- The touch bar labels always refer to these actions, even when their
  -- corresponding keyboard keys have been reassigned to gameplay.
  Touch:init()
  Touch.active,Touch.img=true,{}
  Touch:setHotkeyHandler(function(...) game:skinAction(...) end)
  game.touchControls=Touch
  game:applyOptions()
  love.keypressed=function(key,scan,rep) game:keypressed(key,rep,scan) end
  love.keyreleased=function(key) game:keyreleased(key) end
  local function touch(x,y)
    game:touchpressed(1,x,y)
    game:touchreleased(1,x,y)
  end
  local function cell(label)
    if not Touch.hotbarOpen then
      local bar=Touch:layout().hotbar
      touch(bar.cx,bar.cy)
    end
    for _,c in ipairs(Touch:hotbarStrip()) do
      if c.label==label then touch(c.x+c.w/2,c.y+c.h/2);return end
    end
    error("Missing "..label)
  end
  local before,speed=game.options.heartgoldZoom,game:logicSpeed()
  cell("SPEED")
  eq(game:logicSpeed(),speed+1,"touch speed survives keyboard rebind")
  cell("ZOOM")
  T.check(game.options.heartgoldZoom~=before,version.." touch zoom survives keyboard rebind")
  seen={}
  cell("ITEM 1");step()
  cell("ITEM 2");step()
  eq(table.concat(seen),"12","touch item buttons keep their slots")
  cell("SCREENS")
  eq(game.dualScreen,true,"touch screen toggle survives keyboard rebind")
  eq(#Input.pressQueue,0,"touch shortcuts do not inject rebound actions")
  Touch:reset()
  Touch:setHotkeyHandler(nil)
  require("src.core.DeferredWrite").flush("options")
  Input:reset()
end
local ok,err=xpcall(function()
  exercise("heartgold")
  exercise("soulsilver")
end,debug.traceback)
for module,original in pairs(originals) do
  for k in pairs(module) do module[k]=nil end
  for k,v in pairs(original) do module[k]=v end
end
Registered.uses=usesBefore
Version.set(versionBefore)
love=originalLove
if not ok then error(err) end
T.finish()
