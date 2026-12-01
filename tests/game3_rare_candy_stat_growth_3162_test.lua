local Cache = require("tests.game3_cache")
local version = arg[1] or "ruby"
assert(version == "ruby" or version == "sapphire")
if not Cache.bundle(version, "scripts/text_tables.lua") then
  print("[skip] rare candy stat growth: " .. tostring(Cache.reason))
  os.exit(0)
end

local PartyMenu = require("src.ui.game3.party_menu")
local Profile = require("src.core.game3.profile")
local RomText = require("src.core.game3.rom_text")
local Font = require("src.ui.game3.frlg_font")
local Window = require("src.ui.game3.window")
local function noop() end
local skin = Profile.of(version).ui.party
skin.drawParty, skin.afterDraw, Window.stdFrame = noop, noop, noop

local labels = RomText.list("StatNames")
assert(#labels == 6)
local calls = {}
Font.draw = function(text, x, y)
  calls[#calls + 1] = {text, x, y}
end

local function assertPage(name, values)
  calls = {}
  PartyMenu.draw()
  assert(#calls == 12, name .. ": expected 12 stat draw calls")
  for i, value in ipairs(values) do
    local label, number = calls[2 * i - 1], calls[2 * i]
    assert(label[1] == labels[i] and number[1] == value,
      ("%s row %d: expected %q %q, got %q %q"):format(name, i, labels[i], value, label[1], number[1]))
    assert(label[2] < number[2] and label[3] == number[3], name .. ": stat row alignment")
  end
  print("PASS " .. version .. " " .. name)
end

local mon = {}
local done = 0
PartyMenu.open, PartyMenu._party, PartyMenu._session = true, {mon}, {version = version}
PartyMenu.showStatGrowth(mon,
  { maxHp = 29, atk = 11, def = 13, spa = 14, spd = 17, spe = 18 },
  { maxHp = 32, atk = 12, def = 15, spa = 18, spd = 17, spe = 23 },
  function() done = done + 1 end)
local pressA = {wasPressed = function(_, key) return key == "a" end}

assertPage("stat_growth_deltas", {"+ 3", "+ 1", "+ 2", "+ 4", "+ 0", "+ 5"})
PartyMenu.handleInput(pressA)
assert(PartyMenu._statGrowthPage == 2 and done == 0)
assertPage("stat_growth_totals", {" 32", " 12", " 15", " 18", " 17", " 23"})
PartyMenu.handleInput(pressA)
assert(PartyMenu.mode == "message" and PartyMenu._statGrowthDone == nil and done == 1)
print("PASS " .. version .. " stat_growth_completion")
