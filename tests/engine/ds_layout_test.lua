local T = require("tests.harness").suite("DS screen layout")
love = require("tests.love_stub")
local Prefs = require("src.core.game4.Preferences")
local Layer = require("src.core.ds.FieldLayer")
local Safe = require("src.core.SafeArea")
local Touch = require("src.core.TouchControls")
local Faithful = require("src.core.FaithfulRes")
local w, h = 1280, 720
love.graphics.getDimensions = function() return w, h end
love.graphics.getPixelDimensions = love.graphics.getDimensions
local inset, phone, buttons = 0, true, nil
Safe.rect = function() return inset, 0, w - 2 * inset, h end
Faithful.fixedDisplay = function() return phone end
Touch.visible = function() return buttons ~= nil end
Touch.controls = function()
  local names = {}
  for name in pairs(buttons or {}) do names[#names + 1] = name end
  return names
end
Touch.layout = function() return buttons end
Touch.hotbarShown = function() return false end

local function window(width, height) w, h = width, height end
local function near(a, b, name) T.check(math.abs(a - b) < 1.01, name .. " " .. a .. " " .. b) end

window(844, 390)
local x, y, scale, area, across, down = Prefs.field(true)
T.eq(across, 512, "a phone on its side puts the lower screen on the right")
near(1024 * scale, 844, "two screens fill the width")
T.same(area, { x = 0, y = 0, w = 844, h = 390 }, "the field fills the phone behind them")
local lx, ly, lw, lh = Prefs.lower()
near(lx, x + lw, "the lower screen starts where the upper one ends")
near(ly + lh, 390, "it touches the bottom edge")
local tx, ty = Prefs.touch(lx + lw / 2, ly + lh / 2, true)
near(tx, 256, "touch column") near(ty, 192, "touch row")
T.eq(Prefs.touch(x + lw / 2, y + lh / 2, true), nil, "the upper screen takes no stylus")

inset = 50
buttons = { dpad = { cx = 90, cy = 310, w = 150 }, a = { cx = 760, cy = 310, w = 140, h = 140 } }
x, y, scale, area = Prefs.field(true)
T.check(x >= 50, "the upper picture stays clear of the notch")
lx, ly, lw, lh = Prefs.lower()
near(lx + lw, 844, "the lower screen touches the right wall")
near(ly + lh, 390, "and the bottom")
near(1024 * scale, 794, "buttons do not shrink the screens")
T.eq(area.w, 844, "the field goes on under the notch")
Prefs.makeRoom(Touch, true)
near(Touch.side, (Prefs.lower()), "the buttons end where the lower screen starts")
T.eq(Prefs.touch(700, 20, true), nil, "above the lower screen")
T.check(Prefs.beyond({ dualScreen = true, layer = {} }, 700, 20), "is still the field")
inset = 0
Prefs.makeRoom(Touch, false)
T.eq(Touch.side, nil, "one screen gives the window back")

window(390, 844)
inset = 0
local notch = 47
require("src.core.ScreenPosition").safeTop = function() return notch end
buttons.a.cy, buttons.a.w, buttons.a.h = 480, 50, nil
buttons.dpad.cy = 470
Touch.floor = 551
x, y, scale, area, across = Prefs.field(true)
lx, ly, lw, lh = Prefs.lower()
T.eq(across, 0, "upright stacks them again")
near(ly + lh, 844, "the lower screen touches the bottom edge")
near(area.y + area.h, ly, "the field fills everything above it")
T.check(y >= notch and y + 384 * scale <= 395, "its picture stays clear of the notch and the buttons")
tx, ty = Prefs.touch(195, 843, true)
near(tx, 256, "touch column") T.check(ty > 382, "touch reaches the edge")
local wide, high = Layer.size(x, y, scale, area)
T.check(wide == 520 and high * scale >= area.h - 1, "the layer covers it")
Prefs.makeRoom(Touch, true)
near(Touch.floor, ly, "the buttons stand on the lower screen")
window(375, 667)
Prefs.makeRoom(Touch, true)
T.eq(Touch.floor, nil, "a short phone has no room for them")
near(select(2, Prefs.lower()) + 281, 667, "it still touches the bottom")
buttons, phone = nil, false
window(844, 390)
_, _, _, _, across, down = Prefs.field(true)
T.same({ across, down }, { 0, 384 }, "a computer keeps them stacked")

local function size(width, height)
  window(width, height)
  local left, top, k, whole = Prefs.field(false)
  local across_, down_ = Layer.size(left, top, k, whole)
  return across_, down_, k, left, top
end
for _, shape in ipairs({ { 1280, 720 }, { 2560, 1080 }, { 390, 844 }, { 844, 390 }, { 1023, 768 } }) do
  local across_, down_, k, left, top = size(shape[1], shape[2])
  local name = shape[1] .. "x" .. shape[2]
  T.check(left + 256 * k + across_ * k / 2 >= shape[1] - 1 and top + 192 * k + down_ * k / 2 >= shape[2] - 1, name .. " is covered")
  T.eq((across_ - 512) % 8 + (down_ - 384) % 8, 0, name .. " keeps the DS pixels in the middle")
end
T.same({ size(1024, 768) }, { 512, 384, 2, 0, 0 }, "a 4:3 window needs no more")

T.eq(Layer.detail(688, 384, 1.875, false), 1, "normal zoom keeps DS pixels")
T.eq(Layer.detail(688, 384, 1.875, true), 1.875, "zoomed out uses the screen's pixels")
local dpi = Layer.detail(1536, 1152, 6, true)
T.check(dpi < 6 and 1536 * 1152 * dpi * dpi <= 9.1e6, "there is a limit")

local Save = require("src.core.SaveData")
T.eq(Save.defaultOptions().highResModels, true, "High Res Models starts on")
T.eq(Save.mergeOptions({ highResModels = false }).highResModels, true, "an old OFF nobody picked turns on")
T.eq(Save.mergeOptions({ highResModels = false, highResPicked = true }).highResModels, false, "a picked OFF stays off")

window(1280, 720)
local host = { layer = { x = 88, y = 0 } }
tx, ty = Prefs.beyond(host, 10, 360)
near(tx, -80, "a tap beside the picture") near(ty, 192, "keeps its row")
T.eq(Prefs.touch(10, 360, false), nil, "windows get no touch from there")
host.dualScreen = true
T.eq(Prefs.beyond(host, 10, 360), nil, "two screens have no field to tap there")
T.finish("DS screen layout")
