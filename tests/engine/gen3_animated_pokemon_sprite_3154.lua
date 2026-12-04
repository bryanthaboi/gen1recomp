local T = require("tests.harness")
love = require("tests.love_stub")

local GameVersion = require("src.core.GameVersion")
GameVersion.set("emerald")
package.loaded["src.core.game3.runtime"] = { getSession = function() return nil end }

local Pokemon = require("src.core.game3.pokemon")
local Gen3Compat = require("src.mods.Gen3Compat")
local Hooks = require("src.mods.Hooks")
local Runtime = require("src.mods.Runtime")
local MonAnim = require("src.core.game3.mon_anim")
local Anim = require("src.core.game3.battle.anim")
local Ui = require("src.core.game3.battle.ui")
local Summary = require("src.ui.game3.rse.summary_menu")

local species = 1
local normalPath = MonAnim.Data.SHEET:format(species)
local shinyPath = MonAnim.Data.SHEET_SHINY:format(species)
local size = 64 * 64 * 4
local normalBytes, shinyBytes = ("n"):rep(size), ("s"):rep(size)
local reads = {}
MonAnim.Data.useCache({ read = function(_, path)
  reads[path] = (reads[path] or 0) + 1
  if path == normalPath then return ("0"):rep(size) .. normalBytes end
  if path == shinyPath then return ("0"):rep(size) .. shinyBytes end
end })

local basePath, modPath = "synthetic-base.png", "synthetic-frame.png"
love.image.newImageData = function(path, _, _, bytes)
  assert(bytes or path == basePath or path == modPath)
  return { data = bytes or path, getDimensions = function() return 64, 64 end }
end
love.graphics.newImage = function(data)
  return { data = data.data, setFilter = function() end }
end
local vanillaFront, vanillaBack = { image = {}, w = 64, h = 64 }, { image = {}, w = 64, h = 64 }
Pokemon.frontPic = function() return vanillaFront end
Pokemon.backPic = function() return vanillaBack end
Pokemon.name = function() return "BULBASAUR" end
Gen3Compat.applyMerged({ phase = "field", data = {}, mods = { content = {} } })

local function upvalue(fn, key)
  local i = 1
  while true do
    local name, value = debug.getupvalue(fn, i)
    assert(name, key)
    if name == key then return value end
    i = i + 1
  end
end

local drawBattle = upvalue(Ui.draw, "draw_mon_sprite")
local drawSummary = upvalue(Summary.draw, "drawPortrait")
local coords = require("src.core.game3.battle.pic_coords")
coords.front, coords.back, coords.elev = {}, {}, {}
local drawn, transform
love.graphics.draw = function(image, _, _, rotation, sx, sy)
  drawn, transform = image, { rotation, sx, sy }
end

local normal = { species = species, isShiny = false }
local shiny = { species = species, isShiny = true }
local other = { species = species, isShiny = false }
local pres = { rotation = 0.25, sx = 0.5, sy = 0.75 }
Anim.present = function() return pres end
Summary._st.monWatch = true

local function battle(mon, frame, back)
  pres.monFrame = frame
  drawBattle({ species = mon.species, mon = mon }, { x = 80, y = 64 }, back)
  return drawn
end

local function summary(mon, frame)
  local sprite = MonAnim.newSprite(mon.species, { affineMode = "off", hFlip = true })
  sprite.mon, sprite.frame = mon, frame
  Summary._st.monSprite = sprite
  drawSummary({ windows = {} }, {}, mon, false, true, 2)
  return drawn
end

T.eq(battle(normal, 0), vanillaFront.image, "battle no hook keeps base image")
local vanillaFrame = battle(normal, 1)
T.eq(vanillaFrame.data, normalBytes, "battle no hook selects vanilla frame 1")
T.eq(summary(normal, 1), vanillaFrame, "summary no hook shares vanilla frame cache")

Runtime.hooks = Hooks.new()
local replaceBase, replaceFrame = false, true
local calls = {}
Runtime.hooks:wrap("pokemon.sprite", function(next, path, ctx)
  calls[#calls + 1] = { path = path, ctx = ctx }
  if ctx.frame == 1 and replaceFrame and ctx.mon ~= other then return modPath end
  if ctx.frame == nil and replaceBase and ctx.side == "front" then return basePath end
  return next(path, ctx)
end)

local function checkContext(kind, path, mon, form)
  local call = calls[#calls]
  local ctx = call.ctx
  T.eq(ctx.kind, kind, kind .. " scene kind")
  T.eq(ctx.frame, 1, kind .. " zero-based frame")
  T.eq(ctx.side, "front", kind .. " side")
  T.eq(ctx.mon, mon, kind .. " mon identity")
  T.eq(ctx.shiny, mon.isShiny, kind .. " shiny")
  T.eq(ctx.gen3Species, species, kind .. " species")
  T.eq(ctx.form, form, kind .. " form")
  T.eq(ctx.trueColor, true, kind .. " true color")
  T.eq(call.path, path, kind .. " input sheet path")
  T.eq(ctx.path, path, kind .. " context sheet path")
end

T.eq(battle(normal, 0), vanillaFront.image, "battle frame-1-only mod keeps base image")
T.check(battle(normal, 1).data == modPath, "battle frame 1 draws the synthetic replacement")
checkContext("battle_anim", normalPath, normal, 0)
T.same(transform, { 0.25, 0.5, 0.75 }, "battle keeps animation transform")
T.eq(summary(shiny, 0), vanillaFront.image, "summary frame-1-only mod keeps base image")
T.check(summary(shiny, 1).data == modPath, "summary frame 1 draws the synthetic replacement")
checkContext("summary_anim", shinyPath, shiny, nil)
T.same(transform, { 0, -1, 1 }, "summary keeps animation flip")
T.eq(summary(other, 1), vanillaFrame, "same cached frame honors a different mon's hook result")
T.eq(reads[normalPath], 1, "normal frame is decoded once")

replaceBase, replaceFrame = true, false
T.eq(battle(normal, 0).data, basePath, "battle frame-0-only mod replaces base image")
T.eq(summary(shiny, 0).data, basePath, "summary frame-0-only mod replaces base image")
T.eq(battle(normal, 1), vanillaFrame, "battle frame 1 passthrough keeps vanilla animation")
T.eq(summary(shiny, 1).data, shinyBytes, "summary frame 1 passthrough keeps shiny animation")
T.eq(reads[shinyPath], 1, "shiny frame is decoded once")

calls = {}
T.eq(battle(normal, 1, true), vanillaBack.image, "back draw keeps its static picture")
T.eq(#calls, 1, "back draw only dispatches the static hook")
T.eq(calls[1].ctx.side, "back", "back hook side")
calls = {}
T.eq(battle({ species = 2, isShiny = false }, 1).data, basePath, "missing alternate image keeps base replacement")
T.eq(#calls, 1, "missing alternate image only dispatches the static hook")

T.finish("emerald animated pokemon.sprite frames")
