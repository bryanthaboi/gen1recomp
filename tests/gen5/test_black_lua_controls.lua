-- Isolated session checks with a supplied cartridge. Device buffers are
-- counted in memory so an interrupted fanfare cannot leak into a new game.
local path=os.getenv("BLACK_ROM")
if not path then return end
love=require("tests.love_stub")
local T=require("tests.harness").suite("Black Lua controls and display")
local Cart=require("src.import.gen5.Cart")
local Game=require("src.core.Game5")
local Save=require("src.core.SaveData")
local Preferences=require("src.core.game4.Preferences")
local Touch=require("src.core.TouchControls")
local Input=require("src.core.Input")
local f=assert(io.open(path,"rb"))
local cart=Cart.open(f:read("*a"))
f:close()
Cart.cached=function() return Cart.new(cart.read) end
require("src.core.GameVersion").set("black")
assert(Save.persistenceFs()==love.filesystem)
local options=Save.defaultOptions()
options.lastVersion,options.game5="black",{dualScreen=true}
options.blackMusicVol,options.blackSfxVol=4,4
options.speedOverworld=1
options.touchControls={enabled=false}
assert(Save.saveOptions(options))

-- Deliberately use a fractional layout scale and a different pixel scale.
local lg=love.graphics
lg.getDimensions=function() return 873,711 end
lg.getPixelDimensions=function() return 1746,1422 end
local imageData=love.image.newImageData
love.image.newImageData=function(...)
  local data=imageData(...)
  function data:release() self.released=true end
  return data
end

local live=0
local function resource()
  live=live+1
  return {release=function(self)
    assert(not self.released,"released twice")
    self.released=true
    live=live-1
  end}
end
local function buffer()
  local data=resource()
  function data:setSample(_,_,v) assert(math.abs(v)<=1) end
  return data
end
local function source()
  local s=resource()
  function s:play() self.active=true end
  function s:stop() self.active=false end
  s.pause=s.stop
  function s:isPlaying() return self.active end
  function s:setVolume(v) self.volume=v end
  function s:setPitch(v) self.pitch=v end
  function s:getFreeBufferCount() return 1 end
  function s:queue() self.queued=(self.queued or 0)+1 end
  s.clone=source
  return s
end
love.sound={newSoundData=buffer}
love.audio={newSource=source,newQueueableSource=source}

local g=Game.new()
for _,dual in ipairs({true,false}) do
  g:load()
  if not dual then g:keypressed("f6") end
  T.eq(g.dualScreen,dual,"layout selected")
  g:draw()
  T.eq(g.bottom~=nil,dual,"only the stacked layout allocates the second screen")
  T.eq(lg.getCanvas(),nil,"draw restores the canvas")
  local text=g.text:get(179,0)
  for _,font in ipairs({g.font,g.small}) do
    local width=font:width(text)
    T.check(width>0 and width<=256,"title label has a measurable cartridge font")
    T.eq(#font:wrap(text.." "..text,width),2,"word wrap uses glyph widths")
    font:draw(text,128,12,{align="center"})
    T.check(font.atlas~=nil,"cartridge glyph atlas created")
  end
  local x,y,s=Preferences.viewport(dual)
  local function touch(u,v,top)
    local tx,ty=x+u*2*s,y+(v+(dual and not top and 192 or 0))*2*s
    g:touchpressed(1,tx,ty)
    g:touchreleased(1,tx,ty)
  end
  g:scene("field")
  local music=assert(g.audio.source)
  T.check(music.active and music.queued>0,"field score queued")
  touch(-1,32)
  T.eq(g.mode,"field","letterbox ignored")
  if dual then touch(128,96) else touch(232,12) end
  T.eq(g.mode,"menu","layout-specific menu tap")
  if dual then
    touch(180,92,true)
    T.eq(g.mode,"menu","upper LCD cannot select lower menu icons")
  end
  touch(180,92)
  g:press("a")
  T.eq(g.mode,"options","touch opens options through the fade")
  local page=g.menu.recomp
  touch(200,32)
  T.eq(page:top().view[1].id,"textSpeed","a tap opens the first group")
  touch(220,32)
  T.eq(g.player.speed,3,"right side of text speed row")
  g:gamepadpressed(nil,"dpdown")
  g:gamepadreleased(nil,"dpdown")
  g:update(1/60)
  T.eq(page:top().index,2,"controller press and release between steps")
  local before=g.time
  g:skinAction("fast_forward_hold",true)
  g:update(1/60)
  T.check(math.abs(g.time-before-4/60)<1e-6,"four fixed ticks per fast frame")
  g.audio:fanfare(1304)
  local reward=assert(g.audio.jingle)
  g:keypressed("up")
  g:focus(false)
  T.check(not Input:isDown("up") and not g.skinSpeed,"focus clears keys and speed hold")
  if not os.getenv("POKEPORT_DRIVER") then
    T.check(not reward.active and not music.active,"paused reward stays above paused music")
    local t=g.time
    g:update(0.1)
    T.eq(g.time,t,"paused host does not advance")
  end
  g:onResume()
  T.check(reward.active and not music.active,"reward resumes before field music")
  local canvas,depth,bottom=g.canvas,g.depth,g.bottom
  g:reset()
  g:reset()
  T.check(canvas.released and depth.released and (not bottom or bottom.released),"display surfaces released")
  T.check(not Touch.hotkeyHandler and not music.active and not reward.active,"session detached")
  T.eq(live,0,"all audio sources and buffers released once")
end
T.finish()
