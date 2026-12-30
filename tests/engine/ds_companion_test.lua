local T = require("tests.harness").suite("DS second display")
love = require("tests.love_stub")
local w, h = 1920, 1080
love.graphics.getDimensions = function() return w, h end
love.graphics.getPixelDimensions = love.graphics.getDimensions
local clock = 0
love.timer.getTime = function() return clock end
local seen, takes, on, pushed, queue, built = true, true, nil, 0, {}, false
package.loaded["src.render.SecondScreen"] = {
  detected = function() return seen end,
  builtIn = function() return built end,
  setEnabled = function(value) on = value end,
  push = function(_, width, height, background)
    T.same({ width, height, background }, { 512, 384, 0 }, "the display gets one DS screen")
    pushed = pushed + 1
    return takes
  end,
  pollTouch = function() return table.remove(queue, 1) end,
}
local Companion = require("src.core.ds.Companion")
local Prefs = require("src.core.game4.Preferences")
local Layer = require("src.core.ds.FieldLayer")
local Faithful = require("src.core.FaithfulRes")
local Stylus = require("src.core.game4.Stylus")
local modded = false
Layer.modded = function() return modded end
Faithful.fixedDisplay = function() return true end
love.graphics.newCanvas = function(width, height)
  return { getDimensions = function() return width, height end, release = function() end,
    newImageData = function()
      return { getDimensions = function() return width, height end, release = function() end }
    end }
end
local events = {}
local game = { dualScreen = true }
for _, name in ipairs({ "touchpressed", "touchmoved", "touchreleased" }) do
  game[name] = function(_, id, x, y) events[#events + 1] = { name, id, x, y } end
end
local function frame()
  clock = clock + 0.1
  Companion.update(game)
  Companion.draw({}, function() end)
end

Companion.apply(true)
T.eq(Faithful.HEIGHT, 384, "two screens in the window")
frame()
T.eq(on, true, "a display that is there gets switched on")
T.eq(Companion.apart(), false, "the window keeps both screens until a picture is shown")
takes = false
frame()
T.eq(Companion.apart(), false, "a display that takes no picture changes nothing")
takes = true
frame()
T.eq(Companion.apart(), true, "then the lower screen moves over")
T.eq(Faithful.HEIGHT, 192, "one screen in the window")
local x, y, scale, area = Prefs.field(true)
local sx, sy, single = Prefs.field(false)
T.same({ x, y, scale }, { sx, sy, single }, "the upper screen is as large as a single one")
T.same(area, { x = 0, y = 0, w = 1920, h = 1080 }, "its field fills the window")
T.check(Prefs.touch(960, 540, true, true), "it still takes taps")
for px = 0, w, 60 do
  for py = 0, h, 60 do T.eq(Prefs.touch(px, py, true), nil, "no tap in the window lands below") end
end

queue = { "down,0,0", "move,511,383" }
frame()
local tx, ty = Prefs.touch(events[1][3], events[1][4], true)
T.check(tx < 1 and ty < 1, "the first corner")
tx, ty = Prefs.touch(events[2][3], events[2][4], true)
T.check(tx > 511 and ty > 383, "the last corner")
T.eq(Companion.mouse().isDown(1), true, "screens that are dragged on see the finger")
local stylus = Stylus.new(game)
stylus:press(0, 0)
local hx, hy = stylus:held()
T.check(hx > 255 and hy > 191, "so does the stylus")
queue = { "up,511,383" }
frame()
T.eq(events[3][1], "touchreleased", "and it lets go")
T.eq(stylus:held(), nil, "for the stylus as well")

queue = { "down,10,10" }
frame()
seen, clock = false, clock + 1
frame()
T.eq(events[#events][1], "touchreleased", "a display that goes away lets go")
T.eq(Companion.apart(), false, "and both screens are in the window again")
T.eq(on, false, "with the display off")
T.eq(Faithful.HEIGHT, 384, "at the height of two")

seen = true
frame() frame()
T.eq(Companion.apart(), true, "it comes back")
modded = true
frame()
T.eq(Companion.apart(), false, "a mod that lays out the screens has the display")
modded = false
frame() frame()
game.dualScreen = false
Companion.apply(false)
frame()
T.eq(on, false, "one screen leaves the display alone")
local before = pushed
frame() frame()
T.eq(pushed, before, "and sends it nothing")

local Game4 = require("src.core.Game4")
local Save = require("src.core.SaveData")
local options = Save.mergeOptions({ dualScreen = false })
local hg = { options = options, dualScreen = false }
function hg:applyOptions() self.dualScreen = Companion.dual(self.options) Companion.apply(self.dualScreen) end
hg.displaysChanged = Game4.displaysChanged
hg.touchreleased = function() end
hg.writeOptions = function() return true end
hg.toggleScreens = Game4.toggleScreens
local function look() clock = clock + 1 Companion.update(hg) end
look()
T.eq(hg.dualScreen, false, "a TV does not turn on two screens")
built = true
look()
T.eq(hg.dualScreen, true, "a built-in display does, also with an old saved SINGLE")
T.eq(options.dualScreen, false, "and leaves the option as it was")
seen = false
look()
T.eq(hg.dualScreen, false, "one screen without the display")
seen = true
modded = true
look()
T.eq(hg.dualScreen, false, "or with a mod on it")
modded = false
look()
hg:toggleScreens()
T.eq(hg.dualScreen, false, "a player who picks SINGLE")
look() look()
T.eq(hg.dualScreen, false, "keeps it")
options = Save.mergeOptions(options)
T.eq(Companion.dual(options), false, "after a restart as well")
hg:toggleScreens()
T.eq(hg.dualScreen, true, "and can go back to DUAL")
T.finish()
