-- Host presentation uses the shared port preferences. Only the map camera
-- follows Zoom and Tilt. The HUD, menus and battles keep a 256x192 touch surface.
local Faithful = require("src.core.FaithfulRes")
local Screen = require("src.core.ScreenPosition")
local VideoMode = require("src.core.VideoMode")
local FrameCap = require("src.core.FrameCap")
local Performance = require("src.core.Performance")
local ShaderFX = require("src.render.ShaderFX")
local Letterbox = require("src.render.Letterbox")
local Zoom = require("src.render.Zoom")
local FieldZoom = require("src.core.ds.Zoom")
local Tilt = require("src.core.ds.Tilt")
local Playfield = require("src.render.Playfield")
local GameViewport = require("src.render.GameViewport")
local DSRender = require("src.mods.DSRender")
local DSPipelines = require("src.mods.DSPipelines")
local SafeArea = require("src.core.SafeArea")
local TouchControls = require("src.core.TouchControls")
local FieldLayer = require("src.core.ds.FieldLayer")
local Colors = require("src.core.ds.Colors")
local P = {}

function P.apply(opts)
  VideoMode.retina(opts.highResModels == true)
  Faithful.setNativeSize(256,opts.dualScreen == true and 384 or 192)
  VideoMode.applyOptions(opts)
  require("src.core.Orientation").applyOptions(opts)
  Faithful.applyOptions(opts)
  Screen.applyOptions(opts)
  Letterbox.applyOptions(opts)
  require("src.core.VSync").applyOptions(opts)
  FrameCap.applyOptions(opts)
  require("src.core.LogicClock").applyOptions(opts)
  require("src.core.PresentSync").applyFixedStepPeriod()
  ShaderFX.applyOptions(opts)
  Colors.apply(opts)
  local caps = Performance.applyOptions(opts)
  if not caps.shaderfx then ShaderFX.deactivate() end
  if caps.fpsMax then FrameCap.clampToPerformance(caps.fpsMax) end
  Zoom.allowSurvey = caps.survey
  FieldZoom.apply(opts)
  require("src.core.ds.VoidFill").apply(opts)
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
  Colors.reset()
  Zoom.reset()
  Tilt.reset()
  Zoom.allowSurvey = true
  Faithful.apply(0)
  VideoMode.retina(false)
  Faithful.setNativeSize()
  GameViewport.reset()
end

local function phone()
  if not Faithful.fixedDisplay() then return false end
  local name=love.system and love.system.getOS()
  return name~="NX" and name~="PS4"
end

-- The largest place for a picture of 1024 by 384 that no button covers.
local function clearing(l,t,w,h)
  local zones={}
  if TouchControls:visible() then
    local pad=TouchControls:layout()
    local names=TouchControls:controls()
    if TouchControls:hotbarShown() then names[#names+1]="hotbar" end
    for _,name in ipairs(names) do
      local z=pad[name]
      if z then
        local cx,cy=GameViewport.toLocal(z.cx,z.cy)
        zones[#zones+1]={cx=cx,x=z.w/2,top=cy-(z.h or z.w)/2,bottom=cy+(z.h or z.w)/2}
      end
    end
  end
  local best,left,top=0,l,t
  local function try(bottom)
    local from,to=l,l+w
    for _,z in ipairs(zones) do
      if z.top<bottom and z.bottom>t then
        if z.cx<l+w/3 then from=math.max(from,z.cx+z.x)
        elseif z.cx>l+w*2/3 then to=math.min(to,z.cx-z.x)
        else return end
      end
    end
    local scale=math.min((to-from)/1024,(bottom-t)/384)
    if scale>best then best,left,top=scale,(from+to)/2-512*scale,(t+bottom)/2-192*scale end
  end
  try(t+h)
  for _,z in ipairs(zones) do try(math.min(t+h,z.top)) end
  return best,left,top
end

-- A phone on its side has room for the two screens next to each other.
local function beside(w,h)
  if w<=h or not phone() then return end
  local scale,left,top=clearing(SafeArea.rect())
  if scale<=0 or scale<0.75*math.min(w/512,h/768) then return end
  if Faithful.scaleCap() then
    local dots=2*GameViewport.pixelDimensions()/w
    local fewer=math.max(1,math.floor(scale*dots))/dots
    if fewer<scale then left,top,scale=left+512*(scale-fewer),top+192*(scale-fewer),fewer end
  end
  return math.floor(left),math.floor(top),scale
end

-- Where the upper picture goes, what its field may fill, and how far away the
-- lower picture is, in units of 512 by 384.
local function fit(dual)
  local w,h=GameViewport.dimensions()
  local height=dual and 768 or 384
  -- A touch skin says where the picture goes.
  local x,y,cw,ch=Playfield.cutout(w,h)
  if x then
    local scale=math.min(cw/512,ch/height)
    return math.floor(x+(cw-512*scale)/2),math.floor(y+(ch-height*scale)/2),scale,
      not dual and {x=x,y=y,w=cw,h=ch} or nil,0,384
  end
  if dual then
    local left,top,size=beside(w,h)
    if left then return left,top,size,nil,512,0 end
  end
  local scale=math.min(w/512,h/height)
  local cap=Faithful.scaleCap()
  if cap then
    local pixels=GameViewport.pixelDimensions()
    scale=math.min(scale, cap*w/(2*pixels))
  end
  y=math.floor((h-height*scale)/2)
  if Screen.mode~="center" then y=y-Screen.lift(h,height*scale,Screen.safeTop()) end
  return math.floor((w-512*scale)/2),y,scale,not dual and not cap and {x=0,y=0,w=w,h=h} or nil,0,384
end
P.field=fit

-- Measure one fitted screen in physical pixels, excluding letterboxing.
-- 512:384 = 128 * (4:3). Round up in 4x3 pixel steps so both axes have
-- exactly the same DPI, even for fractional scales and odd window sizes.
local maxTexture
function P.modelDpi(dual)
  local w,h=GameViewport.dimensions()
  local pw,ph=GameViewport.pixelDimensions()
  if w<=0 or h<=0 or pw<=0 or ph<=0 then return end
  local _,_,scale=fit(dual)
  local units=math.ceil(128*scale*math.max(pw/w,ph/h)-1e-6)
  if not maxTexture then
    local limits=love.graphics.getSystemLimits and love.graphics.getSystemLimits()
    maxTexture=limits and limits.texturesize or math.huge
  end
  -- Keep the previous 1024x768 supersampling for small views.
  return math.min(math.max(256,units),math.floor(maxTexture/4))/128
end

-- Scissors, projections and pointer coordinates stay in the same 512x384
-- space. Only the number of samples in the underlying textures changes.
function P.newScreen(dpi)
  local canvas=love.graphics.newCanvas(512,384,{dpiscale=dpi or 1})
  canvas:setFilter((dpi or 1)>1 and "linear" or "nearest","nearest")
  return canvas
end

function P.configureScreens(game,options,stencil)
  local dpi=1
  if options.highResModels==true then dpi=P.modelDpi(game.dualScreen) or game.modelDpi or 2 end
  if game.canvas and game.modelDpi==dpi then return false end
  -- LÖVE retains temporary depth buffers for several frames per size.
  -- Share one explicit buffer across passes and retire it on a live resize.
  local g=love.graphics
  local format=stencil and "depth24stencil8" or
    (g.getCanvasFormats and g.getCanvasFormats(false).depth24 and "depth24" or "depth16")
  local canvas=P.newScreen(dpi)
  local depth=g.newCanvas(512,384,{format=format,readable=false,dpiscale=dpi})
  if game.canvas then game.canvas:release() end
  if game.depth then game.depth:release() end
  -- The second screen is allocated on demand, including after a change
  -- made in single-screen mode.
  if game.bottom then game.bottom:release(); game.bottom=nil end
  game.canvas,game.depth,game.modelDpi=canvas,depth,dpi
  return true
end

function P.viewport(dual)
  local x,y,scale,_,across,down=fit(dual)
  local left,top=GameViewport.toLocal(0,0)
  return x-left,y-top,scale,across,down
end

-- The lower of two screens in the window.
function P.lower()
  local x,y,scale,across,down=P.viewport(true)
  return x+across*scale,y+down*scale,512*scale,384*scale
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
local function paper()
  local r,g,b=Colors.paper()
  if r then return r,g,b end
  return 231/255,239/255,239/255
end

local recolored
local function recolor(target)
  local g=love.graphics
  g.push("all")
  if not Colors.use(target) then g.pop(); return target end
  local w,h,dpi=target:getWidth(),target:getHeight(),target:getDPIScale()
  if not recolored or recolored:getWidth()~=w or recolored:getHeight()~=h or recolored:getDPIScale()~=dpi then
    if recolored then recolored:release() end
    recolored=g.newCanvas(w,h,{dpiscale=dpi})
    recolored:setFilter("nearest","nearest")
  end
  g.setCanvas(recolored)
  g.origin()
  g.setScissor()
  g.setColor(1,1,1,1)
  g.setBlendMode("replace","premultiplied")
  g.draw(target)
  g.pop()
  return recolored
end

local function shownSize(target)
  local g=love.graphics
  if not g.transformPoint then return end
  local x,y=g.transformPoint(0,0)
  local right,bottom=g.transformPoint(target:getWidth(),target:getHeight())
  local dpi=g.getDPIScale and g.getDPIScale() or 1
  return {w=(right-x)*dpi,h=(bottom-y)*dpi}
end

function P.display(target)
  local g=love.graphics
  if not ShaderFX.active() then
    g.push("all")
    Colors.use(target)
    g.draw(target)
    return g.pop()
  end
  local dpi=target:getDPIScale()
  local w,h=target:getPixelDimensions()
  ShaderFX.render(recolor(target),{x=0,y=0,w=w,h=h,scale=2*dpi},{w=w/(2*dpi),h=h/(2*dpi)},dpi,dpi,
    {viewport=shownSize(target)})
end

function P.present(canvas,bottom,game)
  local left,top,scale,area,across,down=fit(bottom~=nil)
  local g=love.graphics
  local layer=game and game.layer
  if not layer and DSRender.present(canvas,bottom,left,top,scale,across,down,Letterbox.fill(0.035,0.05,0.08,paper)) then return end
  g.clear(Letterbox.fill(0.035,0.05,0.08,paper))
  if layer then FieldLayer.present(game,canvas,left,top,scale,area,P.display,ShaderFX.active() or Colors.paper()~=nil)
  elseif game then FieldLayer.leave(game,left,top,scale,area,P.display,ShaderFX.active() or Colors.paper()~=nil,
    Letterbox.fill(0.035,0.05,0.08,paper)) end
  g.translate(left,top)
  g.scale(scale,scale)
  if not layer then P.display(canvas) end
  if bottom then
    g.translate(across,down)
    P.display(bottom)
  end
end

-- Use the very same fractional fit as the compositor, including on HiDPI
-- displays. Only the lower display accepts a stylus in dual mode.
-- upper asks about the upper of two screens instead of the lower.
function P.touch(x,y,dual,upper)
  local left,top,scale,across,down=P.viewport(dual)
  if scale<=0 then return end
  x,y=(x-left)/scale,(y-top)/scale
  if dual and not upper then x,y=x-across,y-down end
  if x>=0 and y>=0 and x<512 and y<384 then return x,y end
end

-- A place on the field outside the DS picture, for a game that shows one.
function P.beyond(game,x,y)
  local layer=not game.dualScreen and game.layer
  if not layer then return end
  local left,top,scale=P.viewport(false)
  x,y=(x-left)/scale,(y-top)/scale
  if x>=-layer.x and y>=-layer.y and x<512+layer.x and y<384+layer.y then return x,y end
end

function P.zoom(opts,dir,wrap)
  if wrap then FieldZoom.nudge(opts,dir) else FieldZoom.step(opts,dir) end
end

function P.scale()
  local fit=Zoom.windowFitScale()
  return Zoom.scale(fit)/fit
end

return P
