package.path = "./?.lua;./?/init.lua;" .. package.path
love = love or require("tests.love_stub")
local T = require("tests.harness").suite("DS Union mods and broken records")
local Caps = require("src.online.union.Caps")
local DSRecord = require("src.online.xgen.DSRecord")
local DSTradeAdapter = require("src.online.union.DSTradeAdapter")
require("src.online.Protocol2").XGEN = 2

local function game(registry, value, manifest)
  manifest = manifest or { id = "m", version = "1", affects_link = false }
  local loader = { mods = { m = { manifest = manifest } }, content = {} }
  if registry then loader.content[registry] = { ops = { x = { { owner = "m", op = "patch", value = value } } } } end
  function loader:status() return { loaded = { manifest } } end
  return { mods = loader, player = {} }
end

for _, version in ipairs({ "heartgold", "soulsilver", "black" }) do
  local function caps(g) return Caps.compute({ version = version, game = g, vanillaFingerprint = "abcd" }) end
  T.check(not Caps.empty(caps({})), version .. " joins with its data when there are no mods")
  T.check(not Caps.empty(caps(game("sprites", { png = "a" }))), version .. " still does with a picture mod")
  T.check(Caps.empty(caps(game("pokemon", { baseStats = { hp = 255 } }))), version .. " holds its data back with a species mod")
  T.check(Caps.empty(caps(game("moves", { pp = 64 }))), version .. " and with a move mod")
  T.check(Caps.empty(caps(game("items", { effect = "x" }))), version .. " and with an item mod")
  T.check(Caps.empty(caps(game(nil, nil, { id = "m", version = "1" }))), version .. " and with a mod that says it changes link play")
end

local VALUES = { -1, 0, 65536, 1.5, "x", true, {}, { 9999 }, { { id = 9999, pp = 99 } }, { "a" }, { {} } }
local FIELDS = { "species", "id", "level", "exp", "experience", "moves", "pp", "ppUps", "item", "form", "ivs", "evs", "nature",
  "ability", "abilitySlot", "pid", "otId", "gender", "pokerus" }
for _, gen in ipairs({ 4, 5 }) do
  local data = { generation = gen, species = { [157] = { genderRatio = 31, abilities = { 66, 0 }, friendship = 70 } } }
  if gen == 4 then
    local Forms = require("src.core.game4.Forms")
    data.abilitiesOf = function(n, form) Forms.valid(n, form) return { 66, 0 } end
  end
  for _, field in ipairs(FIELDS) do
    local bad
    for _, value in ipairs(VALUES) do
      local rec = { species = 157, id = 157, level = 50, moves = gen == 4 and { 53 } or { { id = 53, pp = 5 } }, ivs = { 1, 2, 3, 4, 5, 6 } }
      rec[field] = value
      local ok, why = pcall(DSRecord.open, rec, data)
      if ok then ok, why = pcall(DSTradeAdapter.identity, gen, rec) end
      if not ok then bad = why end
    end
    T.eq(bad, nil, "a broken " .. field .. " in gen " .. gen .. " is read without an error")
  end
end
T.finish()
