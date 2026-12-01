local U = require("tests.drivers.util")
local Map = require("src.core.game3.map")
local Native = require("src.core.game3.tileset_native")
local Anim = require("src.core.game3.tileset_anim")
local Player = require("src.core.game3.player")

local cases = {
  { "FR_SILPH_CO_1F", 14, 10, 0x3DE, "silph_fountain" },
  { "FR_CELADON_CITY", 13, 19, 0x2D1, "celadon_fountain" },
  { "FR_ONE_ISLAND_KINDLE_ROAD_EMBER_SPA", 15, 13, 0x326, "ember_steam", true },
  { "FR_VERMILION_CITY_GYM", 5, 6, 0x285, "vermilion_beam" },
  { "FR_CELADON_CITY_GYM", 4, 5, 0x2B6, "celadon_gym_flowers" },
}

local function pixels(ts, mid, over)
  local img = over and ts.overImageData or ts.imageData
  local slot = assert(ts.midToSlot[mid], "metatile is absent from atlas")
  local x0, y0 = slot % ts.cols * 16, math.floor(slot / ts.cols) * 16
  local out = {}
  for y = y0, y0 + 15 do
    for x = x0, x0 + 15 do
      local r, g, b, a = img:getPixel(x, y)
      out[#out + 1] = r * 256 ^ 3 + g * 256 ^ 2 + b * 256 + a
    end
  end
  return table.concat(out, ",")
end

return function(game)
  for _ = 1, 900 do
    if game.phase == "boot" and game.boot then break end
    U.wait(1)
  end
  game:_handleBootAction({ action = "new_game", name = "RED" })
  U.wait(220)
  local ok, err = pcall(function()
    local out = assert(os.getenv("POKEPORT_SHOT_DIR"))
    for _, row in ipairs(cases) do
      local id, x, y, mid, name, over = unpack(row)
      Map.load(nil, game, id, { x = x, y = y + 2, facing = "up" })
      local def = assert(Map.currentDef())
      assert(Map.current == id and def.midLayout:midAt(x, y) == mid, "wrong sample tile in " .. id)
      local pair = assert(def.midLayout.pair)
      local atlas = assert(Native.get(pair))
      local anim = assert(Anim._pairs[pair]).secondary
      assert(anim and anim.row.name == name, "missing animation " .. name)
      local base = pixels(atlas, mid, over)
      for _ = 1, anim.row.period - 1 do Anim.step() end
      assert(pixels(atlas, mid, over) == base, "animation started early in " .. id)
      local changed = false
      for _ = 1, anim.row.frames * anim.row.period do
        Anim.step()
        if pixels(atlas, mid, over) ~= base then changed = true; break end
      end
      assert(changed, "animated pixels remained unchanged in " .. id)
      Player.reset(x, y + 2, "up")
      assert(U.still(game, out .. "/3167_" .. name .. ".png"), "capture failed in " .. id)
      assert(Anim.enterMap(pair, true) and pixels(atlas, mid, over) == base,
        "the secondary tiles did not reset on entry to " .. id)
      print("PASS 3167 " .. name .. " animates and resets on entry")
    end
  end)
  if not ok then print("FAIL 3167 " .. tostring(err)) end
  love.event.quit(ok and 0 or 1)
end
