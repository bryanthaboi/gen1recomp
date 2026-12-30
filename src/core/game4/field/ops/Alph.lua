-- The Ruins of Alph: 527, 545, 713, 714 and 770 (scrcmd_c.c,
-- scrcmd_message.c, scrcmd_pokemon_misc.c and script_field_effects.c).
local Art = require("src.core.game4.UiArt")
local Font = require("src.core.game4.Font")
local Sound = require("src.core.game4.field.Sound")
local Unown = require("src.core.game4.Unown")
local Widgets = require("src.core.game4.battle.Widgets")
local g = love and love.graphics
local archive, words = "a/1/7/4", 198

-- Opens a screen of its own and waits until it is closed.
local function open(s, screen)
  local game = s.game
  game.menu, game.fieldPanel = screen, true
  coroutine.yield("task", {update=function() return true end})
end

-- A word in the letters of Unown on a stone slab over the field, until A.
local Word = {}
Word.__index = Word
function Word:update() end
function Word:keypressed(key)
  if key ~= "z" and key ~= "return" and key ~= "space" then return end
  self.game:effect(Sound.select)
  self.game.menu = nil
end
function Word:mousepressed() self:keypressed("z") end
function Word:draw()
  local game = self.game
  -- The field goes on behind it, with what the lower screen shows.
  game.menu = nil
  g.push()
  g.scale(0.5)
  game:field()
  g.pop()
  game.menu, game.fieldPanel = self, true
  if game.dualScreen then game:screen(1) end
  if not self.slab then
    self.slab = Art.screen(game.cart, archive, 16, 17, 15)
    self.font, self.ink = Font.new(game.cart, 3), Widgets.colors(game.cart, archive, 15)
  end
  local c = self.ink
  g.setColor(1, 1, 1)
  g.draw(self.slab)
  g.setColor(c[9])
  g.rectangle("fill", 72, 80, 112, 16)
  g.setColor(1, 1, 1)
  self.font:draw(self.text, 72 + math.floor((112 - self.font:width(self.text)) / 2), 80,
    {color=c[15], shadow=c[14]})
end

return {ops={
  -- The stone in the innermost room speaks in the letters of Unown as well.
  [527]={"MsgFont3","h",run=function(s, message)
    s:flush()
    local hud = s.game.hud
    local font = hud.font
    hud.font = Font.new(s.game.cart, 3)
    s:message(s.bank, message)
    s:flush()
    hud.font = font
  end},
  [545]={"CountUnownLettersRegistered","h",run=function(s, result)
    s:set(result, #Unown.caught(s.p))
  end},
  [713]={"AlphPuzzle","b",run=function(s, puzzle)
    s:flush()
    open(s, require("src.core.game4.AlphPuzzle").new(s.game, puzzle > 4 and 0 or puzzle, function()
      s.game.menu = nil
    end))
  end},
  [714]={"OpenAlphHiddenRoom","b",run=function(s, word)
    s:flush()
    s.game:effect(Sound.select)
    open(s, setmetatable({game=s.game, text=assert(s.game.dialogue:message(words, word))}, Word))
  end},
  -- All of the alphabet, whatever else there is.
  [770]={"CheckSeenAllLetterUnown","h",run=function(s, result)
    local count = 0
    for _, form in ipairs(Unown.caught(s.p)) do if form < 26 then count = count + 1 end end
    s:set(result, count == 26 and 1 or 0)
  end},
}}
