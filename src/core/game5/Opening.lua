local Art = require("src.core.game4.UiArt")
local Movie = require("src.core.game5.opening.Movie")
local Title = require("src.core.game5.opening.Title")
local Intro = require("src.core.game5.opening.Intro")
local Opening = {}
Opening.__index = Opening
-- ov088 STARTMENU_LogoScreenMain. GFL_USE sets fade speed 2, making
-- FADE_Start(...,2) step after two ticks, then every third tick.
local fade = 23
local hold = 91+1
local pause = 32+1
local splash = (2*fade+hold+pause)/60
Opening.duration = 2*splash + Movie.duration
Opening.again = splash
-- Include the first tick of playback in the title cry.
local cryTicks = {black=110,white=130}
Opening.cryDuration = (cryTicks.black+fade+18)/60
Opening.titleReady = fade/60
Opening.titleStart = 2/60
Opening.titleFade = (fade+0x1248+2)/60
Opening.titleDuration = Opening.titleFade+31/60

-- Use master-brightness steps for both LCDs. A positive offset blends
-- towards white, a negative one towards black.
local function brightness(tick,interval,initial)
  initial = initial or math.floor(interval/2)
  return math.max(0,8-math.floor((tick+interval-initial)/(interval+1)))/8
end

local function overlay(value)
  if value == 0 then return end
  local g = love.graphics
  local c = value>0 and 1 or 0
  g.setColor(c,c,c,math.abs(value))
  g.rectangle("fill",0,0,256,192)
  g.setColor(1,1,1)
end

function Opening.new(cart, version)
  version = version or (cart and cart.version) or "black"
  local ticks = cryTicks[version]
  return setmetatable({cart=cart,version=version,cryTicks=ticks,cryDuration=(ticks+fade+18)/60},Opening)
end

function Opening.music(seconds)
  local clip = Movie.at(seconds-2*splash)
  return clip and clip.music
end

-- asm/unk_0201FC1C.s:19453 _0202F9F4. A, B or Start ends one clip. The title
-- follows the first and the last, and the last follows the second.
function Opening:skip(seconds)
  local tick = math.floor((seconds-2*splash)*60+1e-6)
  if self.skipping or tick<0 then return false end
  for i,clip in ipairs(Movie.clips) do
    if tick<clip.stop then
      local elapsed = tick-clip.start
      local heard = elapsed>=0 and elapsed<clip.sound
      self.skipping = {at=seconds,wait=heard and 11/60 or 0,
        to=i==2 and 2*splash+(Movie.clips[3].start-21)/60}
      return heard
    end
  end
  return false
end

function Opening:skipped(seconds)
  local skip = self.skipping
  if not skip then return end
  local elapsed = seconds-skip.at-skip.wait+1e-6
  if elapsed<0 or not skip.to and elapsed<1 then return end
  self.skipping = nil
  return skip.to or Opening.duration
end

-- STARTMENU_TitleDemoCheckInput treats the first key during the
-- full-screen tour as a return to the idle pose. Keep the score playing.
function Opening:resumeTitle(seconds,key)
  if key~="a" and key~="b" and key~="start" then return false end
  local tick = math.floor(seconds*60+1e-6)
  if self.resumeAt or tick<Title.swap or seconds>=Opening.titleFade then return false end
  self.resumeAt = tick
  return true
end

function Opening:draw(stage,seconds,gender,minccino,friend,releaseTime,drawMinccino,screen,game)
  local g = love.graphics
  g.setColor(0,0,0)
  g.rectangle("fill",0,0,256,192)
  g.setColor(1,1,1)
  if stage == "opening" then
    local skip = self.skipping
    if skip then
      if seconds-skip.at-skip.wait+1e-6>=0 then return end
      seconds = skip.at
    end
    if seconds < 2*splash then
      local bottom = screen==2
      self.cards = self.cards or {}
      local index = bottom and 2 or 1
      if not self.cards[index] then
        self.cards[index] = {
          Art.screen(self.cart,"a/0/2/6",12,bottom and 14 or 13,11,{opaque=true}),
          Art.screen(self.cart,"a/1/6/4",bottom and 3 or 1,bottom and 4 or 2,0,{opaque=true}),
        }
      end
      local tick = math.floor((seconds%splash)*60+1e-6)
      -- STARTMENU_LogoScreenMain fades the Nintendo card in from white
      -- and the copyright card in from black, with a pause between them.
      local white = 251/255
      g.setColor(white,white,white)
      g.draw(self.cards[index][seconds<splash and 1 or 2])
      g.setColor(1,1,1)
      if tick<fade then
        overlay((seconds<splash and 1 or -1)*brightness(tick,2))
      elseif tick>=fade+hold then
        overlay(brightness(tick-fade-hold,2)-1)
      end
    elseif screen~=2 then
      -- ov179 uploads its bitmaps to BG2/BG3 of the upper display.
      self.movie = self.movie or Movie.new(self.cart)
      self.movie:draw(seconds-2*splash)
    end
  elseif stage == "title" or stage == "cry" then
    self.movie = nil
    self.title = self.title or Title.new(self.cart, self.version)
    local tick = math.floor(seconds*60+1e-6)
    local cry = stage=="cry"
    self.title:draw(tick,screen,cry,not cry and self.resumeAt,game)
    if not cry and tick>=Opening.titleFade*60 then
      overlay(brightness(tick-Opening.titleFade*60,2)-1)
    elseif cry and tick>=self.cryTicks then
      overlay(brightness(tick-self.cryTicks,2)-1)
    elseif cry or tick>=Title.swap then
      overlay(brightness(cry and tick or tick-Title.swap,3,0))
    else
      overlay(-brightness(tick,2))
    end
  else
    self.intro = self.intro or Intro.new(self.cart)
    self.intro:draw(stage,seconds,gender,minccino,friend,releaseTime,drawMinccino,screen,game)
    if releaseTime then
      -- ov204 scenario 3 starts the particles and a white master-brightness
      -- fade on both LCDs before the Pokémon descends.
      local elapsed = math.floor(releaseTime*60+1e-6)-138
      if elapsed>=0 then overlay(brightness(elapsed,6)) end
    end
  end
end

return Opening
