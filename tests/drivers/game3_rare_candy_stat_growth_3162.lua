local U = require("tests.drivers.util")
local DIR = assert(os.getenv("POKEPORT_SHOT_DIR"), "set POKEPORT_SHOT_DIR")
local STAT_FIELDS = {"maxHp", "attack", "defense", "spAtk", "spDef", "speed"}

local function waitFor(predicate)
  for _ = 1, 900 do
    if predicate() then return true end
    U.wait(1)
  end
  return false
end

local function expect(ok, label)
  assert(ok, label)
  print("PASS " .. label)
end

local function run(game)
  expect(waitFor(function() return game.phase == "boot" and game.boot end), "boot_reached")
  game:_handleBootAction({action = "new_game", name = "BRENDAN", gender = 0})
  local Runtime = require("src.core.game3.runtime")
  expect(waitFor(Runtime.getSession), "fresh_session")
  local session = Runtime.getSession()
  assert(session.version == "ruby" or session.version == "sapphire", "Ruby or Sapphire required")

  local Party = require("src.core.game3.party")
  local Bag = require("src.core.game3.bag")
  local BagMenu = require("src.ui.game3.bag_menu")
  local PartyMenu = require("src.ui.game3.party_menu")
  local Items = require("src.core.game3.items_data")
  local RomText = require("src.core.game3.rom_text")
  local Font = require("src.ui.game3.frlg_font")
  local C = require("src.core.game3.constants").of(session.version)
  local candy = C:require("items", "ITEM_RARE_CANDY")
  session.party, session.bag = {}, Bag.new()
  Party.giveMonToPlayer(session, C:require("species", "SPECIES_SLAKOTH"), 14)
  local mon = assert(session.party[1])
  expect(mon.level == 14 and mon.hp > 0 and Bag.add(session.bag, candy, 2), "slakoth_and_two_candies")
  local before = {}
  for i, field in ipairs(STAT_FIELDS) do before[i] = assert(mon[field]) end
  local names = RomText.list("StatNames")
  assert(#names == 6, "expected six cached stat labels")

  BagMenu.show(session, {pocket = "ITEMS"})
  expect(waitFor(function() return BagMenu.open and not BagMenu._open end), "bag_open")
  local row = BagMenu.list()[BagMenu.cursor]
  expect(row and Items.toNumericId(row.id) == candy, "rare_candy_selected")
  U.tap(game, "a")
  expect(waitFor(function() return BagMenu.mode == "action" end)
    and BagMenu.ACTIONS[BagMenu.actionCursor] == "USE", "use_selected")
  U.tap(game, "a")
  expect(waitFor(function() return PartyMenu.isOpen() and PartyMenu.mode == "use" end), "target_party_open")
  U.wait(60)
  U.tap(game, "a")
  expect(waitFor(function() return PartyMenu.mode == "stat_growth" end), "stat_growth_open")
  expect(mon.level == 15 and Bag.get(session.bag, candy) == 1, "one_candy_used_for_level_15")

  local calls, observedPage
  local drawParty, drawFont = PartyMenu.draw, Font.draw
  PartyMenu.draw = function()
    if PartyMenu.mode == "stat_growth" then
      calls, observedPage = {}, PartyMenu._statGrowthPage
    end
    drawParty()
  end
  Font.draw = function(value, x, y, opts)
    local drawn, endX, endY = drawFont(value, x, y, opts)
    if PartyMenu.mode == "stat_growth" and calls and (x == 154 or x == 204) and y >= 10 and y <= 80 then
      calls[#calls + 1] = {value, x, y, drawn}
    end
    return drawn, endX, endY
  end

  local function checkPage(page, label)
    local valid = waitFor(function() return observedPage == page end) and #calls == 12
    if valid then
      for i, field in ipairs(STAT_FIELDS) do
        local value = page == 1 and string.format("+%2d", mon[field] - before[i])
          or string.format("%3d", mon[field])
        local nameCall, valueCall = calls[2 * i - 1], calls[2 * i]
        local y = 10 + (i - 1) * 14
        if nameCall[1] ~= names[i] or nameCall[2] ~= 154 or nameCall[3] ~= y or nameCall[4] == 0
          or valueCall[1] ~= value or valueCall[2] ~= 204 or valueCall[3] ~= y or valueCall[4] == 0 then
          valid = false
          print(("FAIL %s row %d expected %q %q got %q %q"):format(
            label, i, names[i], value, nameCall[1], valueCall[1]))
        end
      end
    end
    print(("%s %s (%d of 12 label/value draw calls)"):format(valid and "PASS" or "FAIL", label, calls and #calls or 0))
    if valid then
      expect(U.still(game, DIR .. "/3162_" .. label .. ".png"), label .. "_capture")
    end
    return valid
  end

  local deltas = checkPage(1, "stat_growth_deltas")
  U.tap(game, "a")
  local totals = checkPage(2, "stat_growth_totals")
  U.tap(game, "a")
  PartyMenu.draw, Font.draw = drawParty, drawFont
  expect(waitFor(function() return PartyMenu.isOpen() and PartyMenu.mode == "use" end)
    and mon.level == 15 and Bag.get(session.bag, candy) == 1, "returns_to_target_selection")
  return deltas and totals
end

return function(game)
  local ok, passed = pcall(run, game)
  if not ok then print("FAIL " .. tostring(passed)) end
  love.event.quit(ok and passed and 0 or 1)
end
