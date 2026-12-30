-- Host presentation uses the shared port preferences. Only the map camera
-- follows Zoom and Tilt. The HUD, menus and battles keep a 256x192 touch surface.
local Faithful = require("src.core.FaithfulRes")
local Screen = require("src.core.ScreenPosition")
local FrameCap = require("src.core.FrameCap")
local Performance = require("src.core.Performance")
local ShaderFX = require("src.render.ShaderFX")
local Letterbox = require("src.render.Letterbox")
local Zoom = require("src.render.Zoom")
local Tilt = require("src.core.ds.Tilt")
local Playfield = require("src.render.Playfield")
local GameViewport = require("src.render.GameViewport")
local DSRender = require("src.mods.DSRender")
local DSPipelines = require("src.mods.DSPipelines")
local P = {}

function P.apply(opts)
  Faithful.setNativeSize(256,opts.dualScreen == true and 384 or 192)
  require("src.core.VideoMode").applyOptions(opts)
  require("src.core.Orientation").applyOptions(opts)
  Faithful.applyOptions(opts)
  Screen.applyOptions(opts)
  Letterbox.applyOptions(opts)
  require("src.core.VSync").applyOptions(opts)
  FrameCap.applyOptions(opts)
  require("src.core.LogicClock").applyOptions(opts)
  require("src.core.PresentSync").applyFixedStepPeriod()
  ShaderFX.applyOptions(opts)
  local caps = Performance.applyOptions(opts)
  if not caps.shaderfx then ShaderFX.deactivate() end
  if caps.fpsMax then FrameCap.clampToPerformance(caps.fpsMax) end
  Zoom.allowSurvey = caps.survey
  Zoom.applyOptions(opts)
  Tilt.apply(opts,caps)
  DSPipelines.applyOptions(opts)
end

-- What the shared touch controls need to know. The on/off switch, skin,
-- vibration and key bar are the same for every game. Each DS game
-- uses the shared layout until the player edits its own layout.
function P.touchControls(opts,gen)
  gen=gen or 4
  local flat=type(opts.touchControls)=="table" and opts.touchControls or {}
  local home=opts["game"..gen]
  local own=type(home)=="table" and home.touchControls
  local layout=type(own)=="table" and own or flat
  return {
    touchControls={enabled=flat.enabled,skin=flat.skin,
      layouts=layout.layouts,positions=layout.positions,scale=layout.scale},
    haptics=opts.haptics,hotbar=opts.hotbar,generation=gen,
  }
end

function P.reset()
  ShaderFX.deactivate()
  Zoom.reset()
  Tilt.reset()
  Zoom.allowSurvey = true
  Faithful.apply(0)
  Faithful.setNativeSize()
  GameViewport.reset()
end

local function fit(dual)
  local w,h=GameViewport.dimensions()
  local height=dual and 768 or 384
  -- A touch skin says where the picture goes.
  local x,y,cw,ch=Playfield.cutout(w,h)
  if x then
    local scale=math.min(cw/512,ch/height)
    return math.floor(x+(cw-512*scale)/2),math.floor(y+(ch-height*scale)/2),scale
  end
  local scale=math.min(w/512,h/height)
  local cap=Faithful.scaleCap()
  if cap then
    local pixels=GameViewport.pixelDimensions()
    scale=math.min(scale, cap*w/(2*pixels))
  end
  y=math.floor((h-height*scale)/2)
  if Screen.mode~="center" then y=y-Screen.lift(h,height*scale,Screen.safeTop()) end
  return math.floor((w-512*scale)/2),y,scale
end

function P.viewport(dual)
  local x,y,scale=fit(dual)
  local left,top=GameViewport.toLocal(0,0)
  return x-left,y-top,scale
end

-- render.hud draws in window units over the primary 256×192 display.
-- Fit both screens together, then report the top screen in window units.
function P.hudViewport(game)
  local width,height=GameViewport.dimensions()
  local pw,ph=GameViewport.pixelDimensions()
  local x,y,scale=fit(game.dualScreen)
  return {width=width,height=height,gameX=x,gameY=y,
    gameWidth=512*scale,gameHeight=384*scale,scale=2*scale,
    dpiX=width>0 and pw/width or 1,dpiY=height>0 and ph/height or 1}
end

-- OptionsApp's paper shade (palette 2, color 13).
local function paper() return 231/255,239/255,239/255 end

function P.display(target)
  if not ShaderFX.active() then return love.graphics.draw(target) end
  ShaderFX.render(target,{x=0,y=0,w=512,h=384,scale=2},{w=256,h=192},1,1)
end

function P.present(canvas,bottom)
  local left,top,scale=fit(bottom~=nil)
  local g=love.graphics
  if DSRender.present(canvas,bottom,left,top,scale,Letterbox.fill(0.035,0.05,0.08,paper)) then return end
  g.clear(Letterbox.fill(0.035,0.05,0.08,paper))
  g.translate(left,top)
  g.scale(scale,scale)
  P.display(canvas)
  if bottom then
    g.translate(0,384)
    P.display(bottom)
  end
end

-- Use the very same fractional fit as the compositor, including on HiDPI
-- displays. Only the lower display accepts a stylus in dual mode.
-- upper asks about the upper of two screens instead of the lower.
function P.touch(x,y,dual,upper)
  local left,top,scale=P.viewport(dual)
  if scale<=0 then return end
  x,y=(x-left)/scale,(y-top)/scale-(dual and not upper and 384 or 0)
  if x>=0 and y>=0 and x<512 and y<384 then return x,y end
end

function P.zoom(opts,dir,wrap)
  local fit=Zoom.windowFitScale()
  Zoom.offset=Zoom.clampOffset(opts.zoom,fit)
  if wrap then
    opts.zoom=Zoom.offset
    Zoom.nudgeOptions(opts,dir,fit)
  else
    opts.zoom=dir and Zoom.step(dir,fit) or Zoom.cycle(fit)
  end
end

function P.scale()
  local fit=Zoom.windowFitScale()
  return Zoom.scale(fit)/fit
end

return P
