package.path = "./?.lua;./?/init.lua;" .. package.path
_G.love = require("tests.love_stub")
local T = require("tests.harness")
require("src.core.GameVersion").set("firered")
local Battle = require("src.core.game3.battle")
local Ui = require("src.core.game3.battle.ui")
local Anim = require("src.core.game3.battle.anim")
local Task = require("src.core.game3.task")
local Coords = require("src.core.game3.battle.pic_coords")
local img = { getDimensions = function() return 64, 64 end }
Ui.sidePic = function() return { image = img } end
require("src.core.game3.pokemon").isShiny = function() return false end
love.graphics.newQuad = function(x, y, w, h) return { x = x, y = y, w = w, h = h } end
local shot
love.graphics.draw = function(i, a, b, c, _, _, _, _, oy)
  if i ~= img then return end
  if type(a) == "table" then shot = { top = c - oy, bottom = c - oy + a.h }
  else shot = { top = b - 32, bottom = b + 32 } end
end
local function run(id, sp)
  Anim.reset({ headless = false })
  local function mon(s) return { species = s, personality = 1, hp = 0, maxHp = 10 } end
  local st = { enemy = { species = sp, mon = mon(sp) }, player = { species = sp, mon = mon(sp) } }
  Battle._st, Ui._st = st, st
  Anim.present(1 - id).visible = false
  Anim.present(id).visible = true
  Ui.draw(240, 160, true)
  local rest, done, frames, rows = shot, false, 0, {}
  Anim.faintMon(id, { playSe = false, onComplete = function() done = true end })
  while not done and frames < 80 do
    frames = frames + 1
    Task.update(1 / 60)
    shot = nil
    Ui.draw(240, 160, true)
    rows[frames] = shot
  end
  return rest, frames, rows
end
for _, sp in ipairs({ 16, 41, 143, 50, 81 }) do
  local rest, frames, rows = run(1, sp)
  local n = 8 - math.floor(Coords.front[sp] / 8)
  local floorY, low = rest.top + n * 8, 0
  for _, r in pairs(rows) do low = math.max(low, r.bottom) end
  T.check(low <= floorY, ("species %d never draws below its floor (%d <= %d)"):format(sp, low, floorY))
  T.eq(frames, 2 * (n + 1), "species " .. sp .. " faint length")
  for f = 2, 2 * n - 1 do
    T.eq(rows[f] and rows[f].top, rest.top + 8 * math.floor(f / 2), "species " .. sp .. " drop at frame " .. f)
  end
end
T.finish()
