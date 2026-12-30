-- What the Pal Pad and the Wi-Fi Club share: the steps of the Global Terminal's
-- screens with the texts of another system bank.
local App = require("src.core.game5.gts.App")
local Buttons = require("src.core.game5.menu.Buttons")
local Clock = require("src.core.game5.Clock")
local Friends = require("src.online.global.Friends")
local Kit = require("src.core.game4.dex.Kit")
local Link = require("src.core.game5.global.Link")
local Screen = setmetatable({}, { __index = App })
Screen.__index = Screen

Screen.people = "a/1/4/4"
Screen.quiet = true
local LOOKS = { main = { 7, 11, 23, 2, stride = 4, own = true } }
local LOOK, CLUB, TERMINAL = 11, 209, 208
local LIGHT = { color = { 1, 1, 1 }, shadow = { .3, .3, .3 } }

function Screen:prepare()
  self.art = Kit.new(self.cart, self.kit.ui, self.picture, self.pictures)
  self.crowd = Kit.new(self.cart, self.kit.ui, Screen.people, LOOKS)
  self.buttons = Buttons.new(self.cart, self.game.font)
  self.friends = Friends.new(Link.terminal(self.game), 5, self.game)
end

-- Numbers belong to the screen's own bank.
function Screen:text(id, values)
  if type(id) == "table" then
    if id[3] then return (self.game.text:get(id[1], id[2], true):gsub("{.-}", "")) end
    return self:line(id[1], id[2], values)
  end
  if id == 57 or id == 58 then return App.text(self, id) end
  return self:line(self.bank, id, values)
end

function Screen:light(text, x, y, align)
  LIGHT.align = align
  self.kit.ui.normal:draw(text, x, y, LIGHT)
end
function Screen:dark16(text, x, y, align) self:put(text, x, y, false, align) end

function Screen:button(text, x, y, width, lit, no) self.buttons:draw(text, x, y, width, lit, no) end
function Screen:person(look, x, y) self.crowd:sprite("main", LOOK + look, x, y, { tick = self.tick / 2 }) end
function Screen:called(one)
  if one.species or one.id then return App.called(self, one) end
  return one.name or Screen.spaced(one.code)
end
function Screen.spaced(code) return code:sub(1, 4) .. " " .. code:sub(5, 8) .. " " .. code:sub(9) end
function Screen.within(x, y, left, top, w, h) return x and x >= left and x < left + w and y >= top and y < top + h end

function Screen:today() return Clock.date(self.player) end
function Screen.dated(last) return ("%d/%d/%d"):format(last[2], last[3], last[1]) end

function Screen:busyWith(run) return self:during({ CLUB, 8 }, run) end

function Screen:trouble(why) self:tell({ TERMINAL, why == "rate_limited" and 40 or 171 }) end

return Screen
