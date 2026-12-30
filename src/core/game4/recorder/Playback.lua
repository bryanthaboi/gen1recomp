-- A Battle Video while it plays: the battle is fought again and nobody but the
-- STOP button is listened to (battle_recording_stop.c).
local Fight = require("src.core.game4.frontier.Fight")
local Printer = require("src.core.game4.battle.Printer")
local Recording = require("src.core.game4.battle.Recording")
local Sound = require("src.core.game4.field.Sound")
local UiArt = require("src.core.game4.UiArt")
local Widgets = require("src.core.game4.battle.Widgets")
local Playback = {}
Playback.__index = Playback
local bank,frames=197,30
local brain,trainer=1147,1117
-- How long the upper screen takes to go dark, and what is said meanwhile.
local dusk=32
-- Stands in for the sound of a battle that ends unheard.
local silence=setmetatable({},{__index=function() return function() end end})
local ink={color={82/255,82/255,90/255},shadow={165/255,165/255,173/255}}
local lines={[Recording.stopped]=1261,[Recording.corrupted]=1263,[Recording.long]=1265}

local function words(game,why)
  local text=game.dialogue
  return {text:message(bank,lines[why],nil,true),text:message(bank,lines[why]+1,nil,true)}
end

-- Why a video can't be played, or nil. It has to go exactly as it did: one
-- that was made with other rules is kept, but it isn't shown wrong. rest is
-- called after every fiftieth of a second of work, so that a phone doesn't
-- take the game for a dead one.
function Playback.refuse(game,video,rest)
  local since=os.clock()
  local ok,why=Recording.check(game.cart,video,rest and function()
    if os.clock()-since<0.02 then return end
    rest()
    since=os.clock()
  end)
  return not ok and table.concat(words(game,why or Recording.corrupted),"\n") or nil
end

function Playback.new(game,video)
  local self=setmetatable({game=game,audio=game.audio,dark=0},Playback)
  local battle
  battle,self.deck=Recording.play(game.cart,video,game.player.settings,function(why) self:halt(why) end,
    function() self:leave() end)
  battle.game,battle.audio,battle.hud=game,game.audio,game.hud
  self.battle=battle
  local update,advance=battle.update,battle._advance
  function battle.update(b,dt)
    update(b,dt)
    self:choose()
  end
  -- Once it is dark the battle ends where its next step would begin.
  function battle._advance(b,...)
    if self.halted and self.dark>=dusk then return self:leave() end
    return advance(b,...)
  end
  game.battle=battle
  local audio=self.audio
  if audio and audio.ambient then audio:ambient(nil) end
  if audio and audio.play then audio:play(Fight.brains[battle.trainer.class] and brain or trainer,true) end
  battle:intro()
  return self
end

-- Both commands of a double battle, before anyone sees the menu.
function Playback:choose()
  local b=self.battle
  for _=1,8 do
    if self.over or b.phase~="choose" or b.anim or b.transition then return end
    self.ready=true
    if self.halted then
      if self.dark>=dusk then self:leave() end
      return
    end
    self.deck:choose()
  end
end

-- Silence, dark above and two lines below.
function Playback:halt(why)
  if self.halted or self.over then return end
  self.halted,self.words=why,words(self.game,why)
  local audio=self.audio
  if audio and audio.stopMusic then
    audio:stopMusic()
    self.battle.audio=silence
    for _,source in pairs(audio.effects or {}) do source:stop() end
  end
end

function Playback:leave()
  if self.over then return end
  self.over=true
  local game,audio=self.game,self.audio
  if game.battle==self.battle then game.battle=nil end
  if audio and audio.play then audio:play(game.player.map,true) end
  Sound.ambient(game)
end

function Playback:stop()
  if not self.ready or self.pressed or self.halted or self.battle.phase=="done" then return end
  self.pressed=0
  if self.audio and self.audio.effect then self.audio:effect(1501) end
end

-- True when it is over. The game itself moves the battle on.
function Playback:update(dt)
  if self.over then return true end
  if self.pressed and not self.halted then
    self.pressed=self.pressed+dt*frames
    if self.pressed>8 then self:halt(Recording.stopped) end
  elseif self.halted then self.dark=math.min(dusk,self.dark+dt*frames) end
end

-- A and B hurry the text along. Start and Select are STOP, for those who can't
-- touch it.
function Playback:action(key)
  if key=="z" or key=="x" then Printer.press(self.battle)
  elseif key=="escape" or key=="select" then self:stop() end
end
function Playback:pointer(x,y)
  if self.game.dualScreen then if y>=152 then self:stop() end
  elseif x>=196 and y<34 then self:stop() end
end

local function button(self,g)
  self.ui=self.ui or Widgets.new(self.game.cart)
  self.bar=self.bar or UiArt.screen(self.game.cart,"a/0/0/7",28,40,246)
  local colors,font=self.ui.buttons,self.ui.bold
  local text=self.game.dialogue:message(bank,1260,nil,true)
  local x,y=128,163
  g.setColor(1,1,1)
  if self.game.dualScreen then g.draw(self.bar)
  else
    -- The corners of the same button, put close together.
    if not self.corners then
      self.corners={}
      for i=0,3 do
        self.corners[i]=g.newQuad(i%2*230,154+math.floor(i/2)*24,26,13,256,192)
      end
    end
    for i=0,3 do g.draw(self.bar,self.corners[i],202+i%2*26,2+math.floor(i/2)*13) end
    x,y=228,7
  end
  font:draw(text,x-math.floor(font:width(text)/2),y,{color=colors[33],shadow=colors[34]})
end

function Playback:draw()
  local g,game=love.graphics,self.game
  local dual=game.dualScreen
  g.push("all")
  game:screen(1)
  g.origin()
  if not self.over then self.battle:draw() end
  game:screen(1)
  g.origin()
  g.scale(2)
  if self.halted then
    g.setColor(0,0,0,math.floor(self.dark/2)/16)
    g.rectangle("fill",0,0,256,192)
  end
  if dual then
    game:screen(2)
    g.origin()
    g.scale(2)
  end
  g.setColor(1,1,1)
  if self.ready and (dual or not self.halted) then button(self,g) end
  if self.halted then
    local hud=game.hud
    hud:window(16,56,224,32)
    for i,line in ipairs(self.words) do hud.font:draw(line,16,40+16*i,ink) end
  end
  g.pop()
end

return Playback
