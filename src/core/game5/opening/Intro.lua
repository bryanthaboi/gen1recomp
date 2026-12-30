-- New game artwork from ov204. Juniper is a multicell animation, the
-- friends are ordinary OBJ portraits and the player selector is a model.
local Art = require("src.core.game4.UiArt")
local Particles = require("src.core.game4.battle.Particles")
local Trainers = require("src.core.game5.opening.Trainers")
local Graphics = require("src.import.gen5.Graphics")
local Animation = require("src.import.gen5.Animation")
local Cells = require("src.import.gen5.Cells")
local Composer = require("src.import.gen5.Composer")
local Intro = {}
Intro.__index = Intro
local INTRO = "a/1/7/0"
local floor = math.floor
local white2D = 251/255

local function professorTracks(data)
  local bank = assert(Animation.nanr(data))
  -- The Ball is painted into Juniper's hand through frame 53. Hide the
  -- separate flying cell until that hand opens.
  local ball = bank.animations[25].frames
  local tick = 0
  for _,frame in ipairs(ball) do
    if tick<54 then frame.cell_id = 0 end
    tick = tick+frame.duration
  end
  return bank
end

-- ov204/intro_particle.c starts all three emitters together at the ball.
local function releaseClouds(cart)
  local bank = Particles.decode(cart:member("a/0/0/6",6))
  local clouds = {}
  for i=2,0,-1 do
    local e = bank.emitters[i]
    clouds[#clouds+1] = {set=bank,e=e,at=e.offset,untilFrame=e.offset+e.life+e.span,
      origin={x=113,y=72},ball=true}
  end
  return clouds
end

function Intro.new(cart)
  local function read(id) return Art.member(cart,INTRO,id) end
  return setmetatable({
    background=Art.screen(cart,INTRO,0,3,1),
    lower=Art.screen(cart,INTRO,0,2,1,{opaque=true}),
    cells=Cells.parse(read(33)), tiles=Graphics.ncgr(read(31)), palette=Graphics.nclr(read(34)),
    animations=professorTracks(read(30)), maps=assert(Animation.nmcr(read(36))),
    poses=assert(Animation.nmar(read(35))), clouds=releaseClouds(cart), parts={},
    strip=Art.screen(cart,INTRO,12,14,1,{width=512,blocks=true}),
    stripQuad=love.graphics.newQuad(0,32,256,80,512,192),
    boy=Art.cell(cart,INTRO,6,5,0,7,0,4),
    girl=Art.cell(cart,INTRO,10,9,0,11,0,4),
    cheren=Art.cell(cart,INTRO,17,16,0,18,0,4),
    bianca=Art.cell(cart,INTRO,21,20,0,22,0,4),
    trainers=Trainers.new(read),
  },Intro)
end

-- Each pose references a multicell map. In the throwing pose, the ball,
-- forearm and face are independent animation tracks on the same timeline.
function Intro:professor(x,tick,pose,open)
  local map = Animation.frame(self.poses,pose,tick).map_index
  -- INTRO_CMD_CmdPrintAndMepachi toggles Juniper's second facial layer
  -- every six printed ticks. Its two MCSS quads are NCER cells 4 and 5.
  local mouth = self.animations.animations[16].frames[1]
  local id = open and 4 or 5
  local changed = self.map~=map or mouth.cell_id~=id
  mouth.cell_id = id
  for i,record in ipairs(self.maps.maps[map+1].records) do
    local part = Animation.frame(self.animations,record.animation_index,tick)
    if self.parts[i]~=part then
      self.parts[i],changed = part,true
    end
  end
  if changed then
    local data,bounds = Composer.render(self.tiles,self.palette,self.cells,
      self.animations,self.maps,map,tick)
    if self.image then self.image:release() end
    self.image = love.graphics.newImage(data)
    self.image:setFilter("nearest","nearest")
    data:release()
    self.bounds,self.map = bounds,map
  end
  love.graphics.draw(self.image,x+self.bounds.min_x,78+self.bounds.min_y)
end

-- Mirror the front sprite around its MCSS origin. The 424-tick NMAR
-- finishes on the first pose. INTRO_G3D_UpdateIdleAnim holds it for
-- 200–280 ticks before restarting. Use the midpoint, keeping draws
-- independent of the random sequence used for encounters and battles.
local function minccinoSprite(draw,time,height)
  local g = love.graphics
  local tick = floor(time*60+1e-6)%(424+240)
  g.push()
  g.translate(256,0)
  g.scale(-1,1)
  draw(148,144-(height or 0),1,tick<424 and tick/60 or 0)
  g.pop()
end

function Intro:release(tick,drawMinccino)
  -- The throw, bounce and opening occur at frames 52, 112 and 138.
  if tick<138 then
    self:professor(158,tick,2)
    return
  end
  self:professor(158,tick-138,1)
  if drawMinccino then
    -- CmdMoveVoice waits four ticks after the flash, then moves the
    -- sprite by one unit for eleven ticks. Its idle track starts at cry.
    local rise = math.min(11,math.max(0,209-tick))
    minccinoSprite(drawMinccino,math.max(0,tick-224)/60,floor(rise*3.75+0.5))
  end
  Particles.draw(love.graphics,{clouds=self.clouds,frame=tick-138})
end

-- INTRO_CMD_CmdSlotAlpha steps each MCSS object by two of 31 levels.
local function slotAlpha(tick,show)
  if show then return math.max(1,math.min(31,2*tick))/31 end
  return math.max(0,31-2*tick)/31
end

-- ov204 INTRO_CMD_CmdDrawTile reveals ten rows of BG2 from the middle.
-- The three OBJs use the same centers as gIntroActorPos, each fading
-- over 16 ticks while the earlier portraits remain on screen.
function Intro:friends(gender,friend,tick,scroll)
  local g = love.graphics
  if friend=="cheren" then
    if tick<16 then
      g.setColor(1,1,1,slotAlpha(tick,false))
      self:professor(128,tick,0)
      return
    end
    tick=tick-16
  end
  local hiding = friend=="hide"
  local function rows(first,last)
    self.stripQuad:setViewport(scroll%256,first*8,256,(last-first+1)*8)
    g.draw(self.strip,self.stripQuad,0,first*8)
  end
  if hiding and tick>=16 then
    local step = tick-16
    if step<4 then
      rows(4,math.min(6,7-step))
      rows(math.min(9,8+step),math.min(13,15-step))
    end
    return
  end
  local reveal = friend=="cheren" and math.min(4,tick) or 4
  rows(8-reveal,9+reveal)
  local function portrait(who,x)
    local alpha = 1
    if hiding then alpha = (16-tick)/16
    elseif who==friend or (who==gender and friend=="trio") then
      alpha = math.max(0,math.min(1,(tick-(who=="cheren" and 5 or 0))/16))
    end
    g.setColor(white2D,white2D,white2D,alpha)
    self[who](x,72)
  end
  portrait("cheren",64)
  if friend~="cheren" then portrait("bianca",192) end
  if friend=="trio" or hiding then portrait(gender,128) end
  g.setColor(1,1,1)
end

function Intro:draw(stage,seconds,gender,minccino,friend,releaseTime,drawMinccino,screen,game)
  local g = love.graphics
  g.setColor(white2D,white2D,white2D)
  if screen==2 then
    g.draw(self.lower)
    g.setColor(1,1,1)
    return
  end
  g.draw(self.background)
  local tick = floor(seconds*60+1e-6)
  local time = game and game.time or seconds
  local wipe = game and game.mode=="wipe"
  if stage=="intro" and friend then
    if game and not wipe then tick=math.max(tick,37) end
    self:friends(gender,friend,tick,floor(time*60))
    g.setColor(1,1,1)
    return
  end
  g.setColor(1,1,1)
  if stage=="intro" and releaseTime then
    self.voiceAt = time-releaseTime+224/60
    self:release(floor(releaseTime*60+1e-6),drawMinccino)
  elseif stage=="intro" and game and game.presenting then
    self:professor(128+math.min(30,floor(tick*0.75)),tick,0)
  elseif stage=="intro" and game and game.recalling then
    if tick<16 and drawMinccino then
      g.setColor(1,1,1,slotAlpha(tick,false))
      minccinoSprite(drawMinccino,math.max(0,time-(self.voiceAt or time)))
      g.setColor(1,1,1)
    end
    local delta=math.max(0,tick-16)
    self:professor(128+math.max(0,30-floor(delta*0.75)),tick,1)
  elseif stage=="intro" and wipe then
    g.setColor(1,1,1,slotAlpha(tick,true))
    self:professor(128,tick,0)
    g.setColor(1,1,1)
  elseif stage == "intro" then
    if minccino and drawMinccino then
      if not self.voiceAt or time<self.voiceAt then self.voiceAt=time end
      minccinoSprite(drawMinccino,time-self.voiceAt)
    end
    local speaking = game and game.mode=="dialogue" and game.printTime*game.printRate<game.pageLength
      and floor(game.printTime*60+1e-6)%12>=6
    -- False during the return line means Juniper has already thrown
    -- the ball. A new introduction or the naming screen resets to nil.
    self:professor(minccino and 158 or 128,tick,minccino~=nil and 1 or 0,speaking)
  else
    self.voiceAt = nil
    if game and not wipe then
      if stage=="selector" then tick=math.max(tick,40)
      elseif stage=="name" then tick=math.max(tick,50) end
    end
    self.trainers:draw(tick,gender=="boy",stage)
  end
end

return Intro
