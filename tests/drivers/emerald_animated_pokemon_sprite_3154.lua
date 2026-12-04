local U = require("tests.drivers.util")
local dir = assert(os.getenv("POKEPORT_SHOT_DIR"))

local function check(ok, label)
  print((ok and "PASS " or "FAIL ") .. label)
  assert(ok, label)
end

local function waitFor(pred, limit)
  for _ = 1, limit do
    if pred() then return true end
    U.wait(1)
  end
  return false
end

local function writeSprite(path, second)
  local data = love.image.newImageData(64, 64)
  data:mapPixel(function(x, y)
    local dx, dy = math.abs(x - 31.5), math.abs(y - 31.5)
    if second and dx + dy < 25 then return 0.1, 0.8, 1, 1 end
    if not second and math.max(dx, dy) < 17 then return 1, 0.3, 0.65, 1 end
    return 0, 0, 0, 0
  end)
  data:encode("png", path)
end

local function run(game)
  check(waitFor(function() return game.phase == "boot" and game.boot end, 900), "emerald boot")
  game:_handleBootAction({ action = "new_game", name = "NICK", gender = 0 })
  U.wait(30)
  local FieldRuntime = require("src.core.game3.runtime")
  local session = FieldRuntime.getSession()
  check(session and session.version == "emerald", "emerald session")

  local ModRuntime = require("src.mods.Runtime")
  local Gen3Compat = require("src.mods.Gen3Compat")
  local MonAnim = require("src.core.game3.mon_anim")
  local Pokemon = require("src.core.game3.pokemon")
  local Party = require("src.core.game3.party")
  local Map = require("src.core.game3.map")
  local BattleBridge = require("src.core.game3.battle_bridge")
  local Battle = require("src.core.game3.battle")
  local Anim = require("src.core.game3.battle.anim")
  local MonAnimBattle = require("src.core.game3.battle.mon_anim_battle")
  local Ui = require("src.core.game3.battle.ui")
  local Summary = require("src.ui.game3.summary_menu")
  local SummarySkin = require("src.ui.game3.rse.summary_menu")
  local species = require("src.core.game3.constants").of("emerald"):require("species", "SPECIES_BULBASAUR")

  session.party = {}
  local given, _, mon = Party.giveMon(session, species, 25)
  check(given and mon, "bulbasaur party mon")
  mon.isShiny = true

  local vanilla = MonAnim.framePic(species, 1, true)
  check(vanilla and not ModRuntime.wantsHook("pokemon.sprite")
    and MonAnim.framePic(species, 1, true, "summary_anim", mon) == vanilla, "no mod draws the cached frame")

  local paths = { [0] = "3154-base.png", [1] = "3154-frame.png" }
  writeSprite(paths[0], false)
  writeSprite(paths[1], true)
  local images = {
    [0] = assert(Gen3Compat.centredSprite(paths[0])).image,
    [1] = assert(Gen3Compat.centredSprite(paths[1])).image,
  }

  local seen, replace = nil, false
  ModRuntime.hooks:wrap("pokemon.sprite", function(next, path, ctx)
    if ctx.gen3Species == species and ctx.side == "front" then
      seen = ctx
      if replace then return paths[ctx.frame or 0] end
    end
    return next(path, ctx)
  end, 0, "test-3154")
  check(MonAnim.framePic(species, 1, true, "summary_anim", mon) == vanilla
    and seen and seen.frame == 1, "passthrough draws the cached frame")
  replace = true

  local function capture(label, frame, kind, expectedMon)
    seen = nil
    local drawn = false
    local draw = love.graphics.draw
    love.graphics.draw = function(image, ...)
      if image == images[frame] then drawn = true end
      return draw(image, ...)
    end
    local saved = U.still(game, dir .. "/3154_" .. label .. ".png")
    love.graphics.draw = draw
    check(saved and drawn, label .. " replacement drawn")
    check(seen and seen.kind == kind and seen.side == "front" and seen.mon == expectedMon
      and seen.shiny == Pokemon.isShiny(expectedMon) and seen.frame == (frame == 1 and 1 or nil),
      label .. " hook context")
    if frame == 1 then
      local path = (seen.shiny and MonAnim.Data.SHEET_SHINY or MonAnim.Data.SHEET):format(species)
      check(seen.path == path, label .. " sheet path")
    end
  end

  Map.load(nil, game, "EM_ROUTE117", { x = 32, y = 15, facing = "down" })
  U.wait(40)
  check(BattleBridge.startWild(FieldRuntime._mod, game, { species = species, level = 14 }, {}),
    "wild bulbasaur battle starts")
  local nextFrame = 0
  for tick = 1, 1600 do
    local pres = Anim.present("enemy")
    if pres and MonAnimBattle._active[pres] and pres.monFrame == nextFrame and not pres.invisible then
      local kind = nextFrame == 0 and "battle" or "battle_anim"
      capture("battle_frame_" .. nextFrame, nextFrame, kind, Battle._st.enemy.mon)
      nextFrame = nextFrame + 1
      if nextFrame == 2 then break end
    end
    if tick % 14 == 0 and Ui.dialogPending() then U.tap(game, "a") else U.wait(1) end
  end
  check(nextFrame == 2, "battle reaches both front animation frames")
  Battle.abort("run")
  check(waitFor(function() return not Battle.isActive() and game.phase == "field" end, 600),
    "battle returns to field")
  U.wait(60)

  Summary.openMenu(session.party, 1, { session = session })
  for frame = 0, 1 do
    check(waitFor(function()
      local sprite = SummarySkin._st.monSprite
      return sprite and sprite.mon == mon and sprite.frame == frame and not sprite.invisible
    end, 600), "summary reaches front frame " .. frame)
    capture("summary_frame_" .. frame, frame, frame == 0 and "battle" or "summary_anim", mon)
  end
  Summary.close()
  ModRuntime.hooks:removeOwner("test-3154")
end

return function(game)
  local ok, err = xpcall(run, debug.traceback, game)
  if ok then
    print("PASS emerald animated pokemon.sprite")
    love.event.quit(0)
  else
    print("FAIL emerald animated pokemon.sprite " .. tostring(err))
    love.event.quit(1)
  end
end
