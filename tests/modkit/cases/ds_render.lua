package.path="./?.lua;./?/init.lua;"..package.path
local T=require("tests.modkit")
local DSHost=require("src.mods.DSHost")
local DSRender=require("src.mods.DSRender")
local Preferences=require("src.core.game4.Preferences")
local Viewport=require("src.render.GameViewport")
local Version=require("src.core.GameVersion")
local previous=Version.get()
T.sdk.captureRuntime()
Version.set("heartgold")
local g=love.graphics
local size,pixels=g.getDimensions,g.getPixelDimensions
g.getDimensions=function() return 1024,768 end
g.getPixelDimensions=g.getDimensions
love.filesystem.write("mods/probe/manifest.json",[[{"id":"probe","name":"Render","version":"1.0",
  "api":3,"games":["heartgold"],"entry":"main.lua"}]])
love.filesystem.write("mods/probe/main.lua",[[
  local mod=...
  local out=mod.exports
  out.calls={}
  local function note(name,value) out.calls[name]=value end
  mod.hooks:wrap("render.viewport",function(next,ctx) note("viewport",ctx) return out.rect or next(ctx) end)
  mod.hooks:wrap("render.window",function(next,game,ctx) note("window",ctx) return next(game,ctx) end)
  mod.hooks:wrap("render.letterbox",function(next,ctx) note("letterbox",ctx) return next(ctx) end)
  mod.hooks:wrap("render.compose",function(next,r,ctx) note("compose",ctx) if out.own then return true end return next(r,ctx) end)
  mod.hooks:wrap("render.output_enabled",function(next) return out.output or next() end)
  mod.hooks:wrap("render.output",function(next,ctx) note("output",ctx) return next(ctx) end)
  mod.hooks:wrap("render.hud",function(next,game,view) note("hud",view) return next(game,view) end)
]])
local game={player={},dualScreen=true,options={}}
local top,bottom=g.newCanvas(512,384),g.newCanvas(512,384)
local function frame()
  DSRender.begin(game)
  Preferences.present(top,bottom)
  DSHost.hud(game,Preferences.hudViewport)
  DSRender.finish(game)
end
frame()
T.eq(Viewport.rect,nil,"no viewport without mods")
DSHost.start(game,"heartgold")
local probe=assert(game.mods.exports.probe)
local calls=probe.calls
frame()
T.eq(calls.viewport.generation,4,"render.viewport runs")
T.eq(calls.window,nil,"render.window waits for a viewport")
local ctx=calls.compose
T.check(ctx.sceneCanvas==top and ctx.bottomCanvas==bottom and ctx.generation==4,"render.compose gets both screens")
T.eq(ctx.vpw,ctx.uiw*ctx.Sx,"one scale maps the canvas to the window")
T.check(calls.letterbox and calls.letterbox.ox==ctx.ox,"render.letterbox")
T.eq(calls.output,nil,"render.output waits for render.output_enabled")
probe.output=true
frame()
T.eq(calls.output.width,1024,"render.output gets the finished frame")
probe.own,calls.letterbox=true,nil
frame()
T.eq(calls.letterbox,nil,"render.compose can own the frame")
probe.own=nil
local x,y,scale=Preferences.viewport(true)
probe.rect={x=512,y=0,width=512,height=384}
frame()
T.check(calls.window.x==512 and calls.window.canvas~=nil,"render.window places the game")
T.eq(calls.hud.width,512,"render.hud measures the viewport")
local wx,_,narrow=Preferences.viewport(true)
T.check(wx>=512 and narrow<scale,"the window rectangle follows it")
T.check(Preferences.touch(wx+10,300,true)~=nil and Preferences.touch(100,300,true)==nil,"so does the stylus")
DSHost.close(game)
frame()
T.eq(Preferences.viewport(true),x,"closing the session restores the window")
Viewport.reset()
require("src.mods.Loader").endSession()
g.getDimensions,g.getPixelDimensions=size,pixels
T.sdk.restoreRuntime()
Version.set(previous)
T.finish("ds_render")
