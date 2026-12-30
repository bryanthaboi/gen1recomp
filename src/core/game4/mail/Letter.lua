-- Reading a letter and writing one (mail_view.c, overlay_55.c). The paper is
-- on the lower screen, and the upper one stays dark.
local Art = require("src.core.game4.UiArt")
local Binary = require("src.import.gen5.Binary")
local EasyChat = require("src.core.game4.mail.EasyChat")
local Graphics = require("src.import.gen5.Graphics")
local Mail = require("src.core.game4.Mail")
local Records = require("src.core.game4.Records")
local Screen = require("src.core.game4.mail.Screen")
local Letter = Screen.class()
local g = love and love.graphics
local path, bank = "a/0/7/9", 233
-- The three lines, then the buttons that keep the letter and give it up.
local boxes = {{24,24,208,32},{24,64,208,32},{24,104,208,32},{24,148,64,24},{160,148,64,24}}

-- a/0/7/9 has palettes, then tiles, then screens of the 12 kinds, and last the
-- frames around what can be chosen, which are drawn over any paper.
local frames = 36

-- When writing, the second palette comes from further into the file.
local function palettes(self, letter, writing)
  if not writing then return letter.kind end
  if not self.brighter then
    local file = Art.member(self.cart, path, letter.kind)
    local at = file:find("TTLP", 1, true) - 1
    local start = at + 8 + Binary.reader(file).u32(at + 20)
    self.brighter = file:sub(1, start + 32) .. file:sub(start + 97, start + 128) .. file:sub(start + 65)
  end
  return self.brighter
end

local function inkOf(self, letter, writing)
  local colors = self:colors(path, letter.kind)
  local at = writing and 48 or 16
  return {color=colors[at + 1], shadow=colors[at + 2]}
end

-- The mailbox shows letters as well, so these take the one to draw.
function Letter.drawPaper(self, letter, writing)
  g.setColor(1, 1, 1)
  g.draw(self:picture("paper" .. letter.kind, Art.screen, path, 12 + letter.kind, 24 + letter.kind,
    palettes(self, letter, writing), {opaque=true}))
end

function Letter.drawText(self, letter, writing)
  local ink = inkOf(self, letter, writing)
  for i = 1, 3 do
    local text = Mail.line(self.cart, letter.messages[i])
    if text then self:font(1):draw(text, 24, 40*i - 16, ink) end
  end
end

function Letter.drawAuthor(self, letter)
  g.setColor(1, 1, 1)
  for i = 1, 3 do
    local member, palette = Mail.icon(self.cart, letter.icons[i] or {})
    if member then
      g.draw(self:picture("icon" .. member, Art.tiles, "a/0/2/0", member, 0, 4, 4,
        {palette=palette, ramp=not letter.icons[i].egg and require("src.mods.DSSprites").monRamp(letter.icons[i].species) or nil}), 152 - 40*i, 144)
    end
  end
  self:font(1):draw(letter.author, 168, 161, inkOf(self, letter))
end

-- The original lays the pattern of the paper here, but never lights the screen.
function Letter:drawUpper()
  g.setColor(0, 0, 0)
  g.rectangle("fill", 0, 0, 256, 192)
end

-- The frames are added to a quarter of the paper below them, and the inside of
-- the chosen one goes to white and back.
local function drawFrames(self)
  local tiles, palette = 12 + self.letter.kind, palettes(self, self.letter, true)
  g.setBlendMode("alpha", "premultiplied")
  g.setColor(1, 1, 1, 0.75)
  g.draw(self:picture("frames", Art.screen, path, tiles, frames, palette))
  local at = 0x22 + self.position
  local level = self.game.stylus and 0 or self.level
  if level > 0 then
    local color = self:colors(path, self.letter.kind)[at]
    local mask = self:picture("mask" .. at, Art.screen, path, tiles, frames, palette, {mask=at})
    g.setBlendMode("add")
    g.setColor((1 - color[1]) * level/16, (1 - color[2]) * level/16, (1 - color[3]) * level/16)
    g.draw(mask)
  end
  g.setBlendMode("alpha")
  g.setColor(1, 1, 1)
end

function Letter:drawLower()
  Letter.drawPaper(self, self.letter, self.writing)
  if self.writing then drawFrames(self) end
  Letter.drawText(self, self.letter, self.writing)
  if self.writing then
    local ink, font = inkOf(self, self.letter, true), self:font(1)
    for i = 0, 1 do
      local text = self.text:message(bank, i)
      font:draw(text, 24 + 144*i + math.floor((64 - font:width(text)) / 2), 162, ink)
    end
  else Letter.drawAuthor(self, self.letter) end
  self:drawMessage(4)
  self:drawPrompt()
end

local function reading(self)
  self:fade(false, 16)
  -- A picture of the paper alone stays until the first key too.
  repeat coroutine.yield() until self.key or self.touch
  self:byTouch()
  self:effect(Screen.leave)
  self:fade(true, 16)
end

-- The corners of a frame don't answer to the stylus.
local function touched(self)
  if not self.touch then return end
  for i, box in ipairs(boxes) do
    if Screen.inside(self.touch, unpack(box)) then
      if not self.tiles then
        self.tiles = Graphics.ncgr(Art.member(self.cart, path, 12 + self.letter.kind))
        local map = Art.member(self.cart, path, frames)
        local sections, r = Binary.sections(map, "RCSN")
        self.map = {r=r, at=sections.NRCS.dataOffset}
      end
      local x, y = math.floor(self.touch.x), math.floor(self.touch.y)
      local r, at = self.map.r, self.map.at
      local entry = r.u16(at + 12 + 2 * (math.floor(y/8) * (r.u16(at) / 8) + math.floor(x/8)))
      local u = entry % 2048 >= 1024 and 7 - x%8 or x%8
      local v = entry % 4096 >= 2048 and 7 - y%8 or y%8
      return self.tiles:getPixel(entry % 1024, u, v) ~= 0 and i or nil
    end
  end
end

local function blink(self)
  if self.game.stylus then return end
  if self.falling then
    self.level = self.level - 1
    if self.level == 0 then self.falling = false end
  else
    self.level = self.level + 1
    if self.level == 13 then self.falling = true end
  end
end

-- Answers with what was chosen: a line, "done" or "quit".
local function choose(self)
  while true do
    coroutine.yield()
    blink(self)
    local was = self.game.stylus
    local picked
    if self:byTouch() then
      picked = touched(self)
      if not was then self.level, self.falling = 0, false end
    elseif self.key and not was then
      -- After the stylus the first key only brings the cursor back.
      local key = self.key
      local row = math.min(3, self.position)
      if key == "z" then picked = row < 3 and row + 1 or 4 + self.side
      elseif key == "x" then picked = 5
      elseif key == "escape" then row, self.side = 3, 0
      elseif key == "down" then row = (row + 1) % 4
      elseif key == "up" then row = (row + 3) % 4
      elseif (key == "left" or key == "right") and row == 3 then self.side = 1 - self.side
      else key = nil end
      if key and not picked then
        self:effect(Screen.select)
        self.level, self.falling = 0, false
        self.position = row == 3 and 3 + self.side or row
      end
    end
    if picked and picked < 4 then
      self:effect(Screen.decide)
      return picked
    elseif picked == 5 then
      self:effect(Screen.decide)
      self.level, self.falling = 0, false
      self:type(self.text:message(bank, 3))
      local quit = self:ask(192, 80)
      self.message = nil
      if quit then return "quit" end
    elseif picked then
      for i = 1, 3 do if not Mail.empty(self.letter.messages[i]) then picked = "done" end end
      if picked == "done" then
        self:effect(Screen.leave)
        return picked
      end
      self:effect(Screen.decide)
      self:show(self.text:message(bank, 2))
      self:wait()
      self:byTouch()
      self.message = nil
    end
  end
end

local function writing(self)
  local side, position = 0, 0
  while true do
    self.side, self.position, self.level, self.falling = side, position, 0, false
    self:fade(false, 16)
    local picked = choose(self)
    self:fade(true, 16)
    if picked == "quit" then return end
    if picked == "done" then
      Records.score(self.player, 2) -- SCORE_EVENT_WROTE_MAIL
      Records.add(self.player, 46) -- GAME_STAT_MAIL_WRITTEN
      return self.letter
    end
    side, position = self.side, picked - 1
    -- A line starts with the first sentence of the "293" bank.
    local line = self.letter.messages[picked]
    local answer, over
    EasyChat.message(self.game, Mail.empty(line) and {bank=3, number=0} or line, function(result)
      answer, over = result, true
    end)
    repeat coroutine.yield() until over
    if answer then self.letter.messages[picked] = answer end
  end
end

function Letter:run()
  if self.writing then return writing(self) end
  reading(self)
end

function Letter.read(game, letter, done)
  return Letter.open(Letter, game, {letter=letter}, done)
end

-- The Bag shows the paper of a letter that isn't written yet.
function Letter.preview(game, item, done)
  return Letter.read(game, {kind=item - 137, author="", gender=0, otId=0, icons={}, messages={}}, done)
end

-- A new letter for the Pokémon at this place in the party. done gets it, or
-- nil when the player gave up.
function Letter.write(game, item, index, done)
  return Letter.open(Letter, game, {writing=true, letter=Mail.new(game.player, item - 137, index)}, done)
end

return Letter
