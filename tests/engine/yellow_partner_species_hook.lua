package.path = "./?.lua;./?/init.lua;" .. package.path
if not _G.love then _G.love = require("tests.love_stub") end

local S = require("tests.harness").suite("yellow partner.species hook")
local check, eq = S.check, S.eq

local GameVersion = require("src.core.GameVersion")
local Hooks = require("src.mods.Hooks")
local Runtime = require("src.mods.Runtime")
local UnifiedCallbacks = require("src.mods.UnifiedCallbacks")
local Follower = require("src.world.PikachuFollower")
local ItemEffects = require("src.inventory.ItemEffects")

local oldVersion = GameVersion.get()
local savedHooks = Runtime.hooks
GameVersion.set("yellow")

local data = {
  items = {
    THUNDER_STONE = { name = "THUNDERSTONE" },
    MOON_STONE = { name = "MOON STONE" },
  },
  pokemon = {
    PIKACHU = { name = "PIKACHU",
      evolutions = { { method = "ITEM", item = "THUNDER_STONE", species = "RAICHU" } } },
    CLEFAIRY = { name = "CLEFAIRY",
      evolutions = { { method = "ITEM", item = "MOON_STONE", species = "CLEFABLE" } } },
  },
  text = { _RefusingText = "{RAM} is refusing!" },
}

local function newSave()
  return {
    player = { id = 7, name = "RED" },
    party = {
      { species = "PIKACHU", otId = 7, ot = "RED", hp = 20 },
      { species = "CLEFAIRY", otId = 7, ot = "RED", hp = 20 },
      { species = "CLEFAIRY", otId = 8, ot = "BLUE", hp = 20 },
    },
    pikachuHappiness = 90,
  }
end

local function stone(save, item, mon)
  return (ItemEffects.use(data, save, item, mon))
end

local function starterName()
  local game = { data = data }
  require("src.script.Commands").load_player_starter_name({
    save = { flags = { EVENT_CHOSE_PIKACHU = true }, party = {} }, game = game })
  return game.stringBuffer
end

local function vanillaCases(label)
  local save = newSave()
  local pika, clef, foreign = save.party[1], save.party[2], save.party[3]
  check(Follower.isStarterPikachu(save, pika), label .. ": PIKACHU with the player's OT is the partner")
  check(not Follower.isStarterPikachu(save, clef), label .. ": CLEFAIRY is not")
  check(not Follower.isStarterPikachu(save, { species = "PIKACHU", otId = 8, ot = "RED" }),
    label .. ": a PIKACHU with another OT ID is not")
  check(not Follower.isStarterPikachu(save, { species = "PIKACHU", otId = 7, ot = "BLUE" }),
    label .. ": a PIKACHU with another OT name is not")
  eq(Follower.starterInParty(save), pika, label .. ": starterInParty finds the PIKACHU")
  Follower.modifyHappiness(save, "LEVELUP", clef)
  eq(save.pikachuHappiness, 90, label .. ": a CLEFAIRY level-up leaves happiness alone")
  Follower.modifyHappiness(save, "LEVELUP", pika)
  eq(save.pikachuHappiness, 95, label .. ": a PIKACHU level-up raises it")
  eq(stone(save, "THUNDER_STONE", pika), "failed", label .. ": the THUNDERSTONE is refused")
  eq(stone(save, "MOON_STONE", clef), "consumed", label .. ": the MOON STONE evolves CLEFAIRY")
  eq(stone(save, "MOON_STONE", foreign), "consumed", label .. ": and a traded CLEFAIRY too")
  eq(starterName(), "PIKACHU", label .. ": the chosen starter is PIKACHU")
end

vanillaCases("null bus")

local bus = Hooks.new()
Runtime.hooks = bus
vanillaCases("empty bus")

eq(UnifiedCallbacks.supports("hooks", "partner.species", 1, "yellow"), true,
  "partner.species is supported on Yellow")
check(UnifiedCallbacks.supports("hooks", "partner.species", 1, "red") ~= true,
  "and is native to Yellow only")
check(UnifiedCallbacks.supports("hooks", "partner.species", 2) ~= true,
  "and has no Gen 2 site")

local loader = { generation = 1, version = "yellow", hooks = bus }
function loader:_game() return nil end
local api = UnifiedCallbacks.new(loader, "pink_partner")
local seen
local remove = api.hooks:wrap("partner.species", function(nextFn, ctx)
  seen = ctx
  eq(nextFn(), "PIKACHU", "the vanilla partner under the hook is PIKACHU")
  return "CLEFAIRY"
end)

do
  local save = newSave()
  local pika, clef, foreign = save.party[1], save.party[2], save.party[3]
  check(Follower.isStarterPikachu(save, clef), "hooked: CLEFAIRY with the player's OT is the partner")
  eq(type(seen), "table", "the hook gets a ctx table")
  eq(seen and seen.save, save, "carrying the live save")
  check(not Follower.isStarterPikachu(save, pika), "hooked: PIKACHU is no longer the partner")
  check(not Follower.isStarterPikachu(save, foreign), "hooked: a CLEFAIRY with another OT is not")
  eq(Follower.starterInParty(save), clef, "hooked: starterInParty finds the CLEFAIRY")
  Follower.modifyHappiness(save, "LEVELUP", pika)
  eq(save.pikachuHappiness, 90, "hooked: a PIKACHU level-up leaves happiness alone")
  Follower.modifyHappiness(save, "LEVELUP", clef)
  eq(save.pikachuHappiness, 95, "hooked: a CLEFAIRY level-up raises it")
  eq(stone(save, "MOON_STONE", clef), "failed", "hooked: the partner refuses its MOON STONE")
  eq(save.pikachuMood, 0x82, "and sulks the way the refusal does")
  eq(stone(save, "THUNDER_STONE", pika), "consumed", "hooked: a PIKACHU takes the THUNDERSTONE")
  eq(stone(save, "MOON_STONE", foreign), "consumed", "hooked: a traded CLEFAIRY still evolves")
  eq(starterName(), "CLEFAIRY", "hooked: the chosen starter is CLEFAIRY")

  GameVersion.set("red")
  check(Follower.isStarterPikachu(save, pika), "Red ignores the hook: PIKACHU stays the partner")
  check(not Follower.isStarterPikachu(save, clef), "and CLEFAIRY is not")
  GameVersion.set("yellow")
end

remove()
eq(bus.chains["partner.species"], nil, "unwrapping drops the chain")
vanillaCases("after unwrap")

Runtime.hooks = savedHooks
GameVersion.set(oldVersion)
S.finish()
