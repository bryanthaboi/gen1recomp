-- The Apricorn Box, the party and the juice in a row (apricorn_box_overlay.c).
-- Each covers both screens from black to black, and the next one follows at
-- once.
local Aprijuice = require("src.core.game4.Aprijuice")
local Box = require("src.core.game4.aprijuice.Box")
local Drink = require("src.core.game4.aprijuice.Drink")
local Screen = require("src.core.game4.mail.Screen")
local Party = Screen.class()
local App = {}

-- ------- who drinks it
function Party:run()
  local over, slot
  local menu = require("src.core.game4.Party").new(self.cart, self.player, function() over = true end,
    function(at) slot, over = at, true end, 29)
  menu.audio, menu.game, menu.refuseEggs = self.audio, self.game, true
  menu.cursor = self.slot
  self.party = menu
  self:fade(false, 6)
  repeat coroutine.yield() until over
  self:fade(true, 6)
  return slot
end
function Party:action(key) if self.dark == 0 then self.party:keypressed(key) end end
function Party:pointer(x, y) if self.dark == 0 then self.party:mousepressed(2*x, 2*y, 1) end end
function Party:update(dt)
  if self.party then self.party:update(dt) end
  Screen.update(self, dt)
end
function Party:draw()
  if self.party then self.party:draw() end
  if self.game.dualScreen then
    self.game:screen(1)
    self:shade()
    self.game:screen(2)
  end
  self:shade()
end

-- ------- from one to the next
local function own(self) return Aprijuice.own(self.game.player) end

-- After the party comes the juice, and Back leads to the party again.
local function party(self, slot)
  Screen.open(Party, self.game, {slot=slot}, function(chosen)
    if not chosen then return self:refused() end
    Screen.open(Drink, self.game, {slot=chosen, juice=self.juice or own(self), own=not self.juice}, function(result)
      if result.used then self:used() else party(self, result.slot) end
    end)
  end)
end

local function box(self, rows)
  Screen.open(Box, self.game, {mode=self.mode, rows=rows}, function(result)
    if result and result.rows then
      -- Whoever finds nobody to drink it is at the Apriblender again.
      self.refused = function() box(self, result.rows) end
      party(self, 1)
    elseif self.done then self.done(result) end
  end)
end

-- mode is view, blender, kurt or stand. The stand's juice comes along, and
-- done gets whether it was used. For Kurt it gets what he was given, if
-- anything: {apricorn=, quantity=}.
function App.open(game, fields, done)
  local self = fields
  self.game, self.done = game, done
  if self.mode == "stand" then
    local function finish(used) return function() if done then done(used) end end end
    self.refused, self.used = finish(false), finish(true)
    party(self, 1)
  else
    self.used = function() box(self) end
    box(self)
  end
  return game.pc
end

return App
