-- A glass of Aprijuice for one of the party (aprijuice_screen.c), on the lower
-- screen: its Performance, and what of it changes.
local Animation = require("src.import.gen5.Animation")
local Aprijuice = require("src.core.game4.Aprijuice")
local Art = require("src.core.game4.UiArt")
local Particles = require("src.core.game4.battle.Particles")
local Portrait = require("src.core.game4.battle.Portrait")
local Roster = require("src.core.game4.battle.Roster")
local Screen = require("src.core.game4.mail.Screen")
local Shiny = require("src.core.game4.battle.Shiny")
local Stats = require("src.core.game4.pokeathlon.Stats")
local Drink = Screen.class()
local g = love and love.graphics
local floor, abs, min, max, pi = math.floor, math.abs, math.min, math.max, math.pi
local path, bank = "a/2/4/2", 22
-- SEQ_SE_GS_POT_HYOUJI, _JUICE_SIYOU, _KOUKAEFFECT, _KIRAKIRA, _PARAMETER_UP
-- and _PARAMETER_DOWN.
local GLASS, GULP, GLOW, GLITTER, UP, DOWN = 2337, 2338, 2339, 2340, 2341, 2342
local WHITE = 0x7fff
-- From top to bottom: Speed, Power, Skill, Stamina and Jump.
local rows = {5, 1, 3, 2, 4}
Drink.rows = rows
local common = {path=path, tiles=1, cells=2, anims=3, colors=0, stride=1}

-- How long a sequence takes that plays once.
local function length(self, sequence)
  common.moves = common.moves or assert(Animation.nanr(Art.member(self.cart, path, common.anims)))
  common.poses = common.poses or {}
  return common.moves.animations[sequence + 1].duration / 2
end

local function today(self, slot)
  return Stats.today(self.cart, self.player.party[slot], Aprijuice.effect(self.player, slot))
end

-- What is shown of a row changes later than the Pokémon does.
local function draw(self, stat)
  local juice = Aprijuice.effect(self.player, self.slot)
  self.stars[stat], self.effects[stat] = Stats.row(self.today, stat), juice and juice[stat] or 0
end

-- Where the stars of a row are.
local function height(stat)
  for i, other in ipairs(rows) do if other == stat then return 32*i + 24 end end
end

local function show(self, at)
  self.at, self.slot = at, self.slots[at]
  self.mon = Roster.mon(self.cart, self.player.party[self.slot])
  self.today = today(self, self.slot)
  for stat = 1, 5 do draw(self, stat) end
end

-- With a break at the end the message waits for a button.
local function tell(self, id)
  local text = self.text:message(bank, id, nil, true)
  self:type(text:gsub("\r", ""), 27)
  if text:find("\r", 1, true) then
    self.more = 0
    repeat coroutine.yield() until self.touch or self.key == "z" or self.key == "x"
    self.more = nil
    self:effect(Screen.select)
  end
end

-- ------- drinking
-- The picture grows wide and narrow in turn, 12/256 a frame.
local function shake(self)
  self:effect(GULP)
  local wide = 0
  for phase = 0, 4 do
    for _ = 1, phase == 0 and 1 or 9 do
      wide = wide + (phase % 2 == 0 and 12 or -12)
      self.wide = wide
      coroutine.yield()
    end
  end
  self.wide = 0
end

local function burst(self, id)
  self.bank = self.bank or Particles.decode(self.cart:member(path, 10))
  local e = self.bank.emitters[id]
  local at = self.tick/2 + e.offset
  self.clouds[#self.clouds + 1] = {set=self.bank, e=e, at=at, origin={x=204, y=120}, ball=true, field=true,
    untilFrame=at + e.span + e.life}
end
local function burning(self)
  for _, cloud in ipairs(self.clouds) do if self.tick/2 < cloud.untilFrame then return true end end
end

-- A sixteenth every five frames, to white or back.
local function paint(from, to, frame) return from + (to - from) * min(16, floor(frame / 5)) / 16 end

local function glow(self)
  burst(self, 2)
  self:effect(GLOW)
  Screen.frames(21)
  burst(self, 1)
  burst(self, 0)
  local frame = 0
  repeat
    self.paint = paint(0, 16, frame)
    if frame == 26 then self:effect(GLITTER) end
    coroutine.yield()
    frame = frame + 1
  until frame > 81 and not burning(self)
  self.clouds = {}
  -- Both screens come back from white, a step every six frames.
  for i = 0, 81 do
    self.white = max(0, 1 - floor(i / 6) / 6)
    self.paint = paint(16, 0, i)
    coroutine.yield()
  end
  self.white, self.paint = 0, 0
end

-- Stars come or go one after the other, each in half a second, and still in
-- the color from before.
local function turn(self, stat, before, change)
  local gone, color = change < 0, before.change == 0 and 0 or before.change > 0 and 1 or 2
  self:effect(gone and DOWN or UP)
  local count, spins = abs(change), {}
  self.spins = spins
  local frame = 0
  repeat
    if frame % 16 == 0 and frame / 16 < count then
      local n = frame / 16
      local place = gone and before.stars - n or before.stars + n + 1
      self.stars[stat][place + 1] = false
      spins[#spins + 1] = {x=64 + 16*place, y=height(stat), color=color, gone=gone, age=0}
    end
    coroutine.yield()
    frame = frame + 1
    local busy
    for _, spin in ipairs(spins) do
      spin.age = spin.age + 1
      busy = busy or spin.age < 30
    end
  until not busy and frame > 16*(count - 1)
  self.spins = nil
  draw(self, stat)
  tell(self, (gone and 23 or 18) + stat)
end

local function drink(self)
  local p, before = self.player, self.today
  local rank = Aprijuice.rank(self.juice)
  Aprijuice.feed(p, self.slot, self.juice)
  if self.own then Aprijuice.serve(p) end
  self.today = today(self, self.slot)
  self:effect(Screen.select)
  self.pressed, self.pressedAt = 0, self.tick
  Screen.frames(length(self, 1))
  self.pressed = nil
  self.drinking = true
  local kind = rank[1].stat
  self:show(self.text:message(bank, kind == Aprijuice.none and 12
    or 13 + (kind == Aprijuice.mixed and rank.order[1] - 1 or kind)))
  self.glass, self.glassAt = 10, self.tick
  self:effect(GLASS)
  Screen.frames(length(self, 10))
  self.glass, self.glassAt = 11, self.tick
  Screen.frames(length(self, 11))
  shake(self)
  self.glass = nil
  glow(self)
  local changed
  for _, stat in ipairs(rows) do
    local change = self.today[stat].stars - before[stat].stars
    if change ~= 0 then
      changed = true
      turn(self, stat, before[stat], change)
    end
  end
  if not changed then tell(self, 18) end
end

-- slot is who is asked first. The result has the last one shown, and whether
-- it drank the juice.
function Drink:run()
  self.slots, self.stars, self.effects, self.clouds = {}, {}, {}, {}
  self.white, self.paint, self.wide = 0, 0, 0
  local at = 1
  for slot, record in ipairs(self.player.party) do
    if not record.egg then
      self.slots[#self.slots + 1] = slot
      if slot == self.slot then at = #self.slots end
    end
  end
  show(self, at)
  self:fade(false, 6)
  local used
  while true do
    coroutine.yield()
    local key = self.key
    if Screen.inside(self.touch, 192, 144, 64, 24) then key = "z"
    elseif Screen.inside(self.touch, 192, 168, 64, 24) then key = "x" end
    self:byTouch()
    if key == "x" then
      self:effect(Screen.select)
      self.pressed, self.pressedAt = 1, self.tick
      break
    elseif key == "z" then
      drink(self)
      used = true
      break
    elseif key == "up" or key == "down" then
      self:effect(Screen.select)
      show(self, (self.at - 1 + (key == "up" and -1 or 1)) % #self.slots + 1)
    end
  end
  self:fade(true, 6)
  return {used=used, slot=self.slot}
end

function Drink:update(dt)
  local before = self.tick
  Screen.update(self, dt)
  if self.more then self.more = self.more + self.tick - before end
end

-- ------- drawing
local function write(self, text, x, y, fore, shade)
  local colors = self:colors("a/0/1/6", 8)
  self:font(0):draw(text, x, y, {color=colors[fore or 1], shadow=colors[shade or 2]})
end

function Drink:shade()
  if (self.white or 0) > 0 then
    g.setColor(1, 1, 1, self.white)
    g.rectangle("fill", 0, 0, 256, 192)
  end
  Screen.shade(self)
end

function Drink:drawUpper() g.draw(self:picture("above", Art.screen, path, 6, 8, 4, {opaque=true})) end

local function drawMon(self)
  local mon = self.mon
  local female = mon.gender == 1
  local pose = {frame=1, x=0, y=0, sx=1, sy=1, rotation=0, fade=floor(self.paint), color=WHITE}
  local image = Portrait.get(self.cart, Portrait.of(mon), false, pose, female, Shiny.of(self.player, mon.record or self.player.party[self.slot]))
  g.draw(image, 204, 112, 0, 1 + self.wide/256, 1 - self.wide/256, 40, 40)
end

local function star(self, sequence, x, y, scale, angle)
  if not scale then return self:sprite(common, sequence, x, y, 0) end
  g.push()
  g.translate(x, y)
  g.rotate(angle * pi / 180)
  g.scale(scale)
  self:sprite(common, sequence, 0, 0, 0)
  g.pop()
end

function Drink:drawLower()
  if not self.mon then return end
  g.draw(self:picture("below", Art.screen, path, 7, 9, 5, {opaque=true}))
  write(self, self.text:message(bank, 0), 160, 8)
  for i, stat in ipairs(rows) do write(self, self.text:message(bank, 4 + stat), 12, 32*i) end
  local mon = self.mon
  write(self, mon.nickname or self.text:message(237, mon.species), 160, 32, 15, 2)
  if mon.gender == 0 then write(self, self.text:message(bank, 10), 224, 32, 5, 6)
  elseif mon.gender == 1 then write(self, self.text:message(bank, 11), 224, 32, 3, 4) end
  write(self, self.text:message(bank, 4, {("%d"):format(mon.level)}), 176, 48)
  for _, stat in ipairs(rows) do
    local y, effect = height(stat), self.effects[stat]
    for n = 1, 5 do
      local kind = self.stars[stat][n]
      if kind then star(self, 4 + kind, 48 + 16*n, y) end
    end
    if effect ~= 0 then self:sprite(common, effect > 0 and 8 or 9, 80, y - 16) end
  end
  for _, spin in ipairs(self.spins or {}) do
    if spin.age < 30 then
      local size, angle = spin.age / 30 + 0.1, 12 * spin.age
      if spin.gone then size, angle = 1.2 - size, -angle end
      star(self, 4 + spin.color, spin.x, spin.y, size, angle)
    elseif not spin.gone then star(self, 4 + spin.color, spin.x, spin.y) end
  end
  drawMon(self)
  Particles.draw(g, {clouds=self.clouds, frame=self.tick/2})
  if self.glass then self:sprite(common, self.glass, 208, 88, self.tick - self.glassAt) end
  if not self.drinking then
    for i = 0, 1 do
      local pressed = self.pressed == i
      self:sprite(common, 2*i + (pressed and 1 or 0), 224, 160 + 24*i, pressed and self.tick - self.pressedAt or 0)
      local colors = self:colors("a/0/1/6", 8)
      self:font(4):draw(self.text:message(bank, 1 + i), 200, 148 + 24*i, {color=colors[i == 0 and 3 or 7], shadow=colors[15]})
    end
  end
  if self.message then
    g.push()
    g.translate(0, -160)
    self:drawMessage(2)
    if self.more then self.hud:arrow(self.more / 60, self.hud.frameId) end
    g.pop()
  end
end

return Drink
