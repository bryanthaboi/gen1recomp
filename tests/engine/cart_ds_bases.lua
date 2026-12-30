package.path = "./?.lua;./?/init.lua;" .. package.path

local T = require("tests.harness")
love = love or require("tests.love_stub")
local check, eq = T.check, T.eq

local GameVersion = require("src.core.GameVersion")
local SaveData = require("src.core.SaveData")
local Serializer = require("src.core.SaveSerializer")
local CartManifest = require("src.carts.CartManifest")
local CartStore = require("src.carts.CartStore")
local RomImporter = require("src.import.RomImporter")
local Profile4 = require("src.core.game4.Profile")
local Session5 = require("src.core.game5.offline.Session")

local BASES = { "heartgold", "soulsilver", "black", "white" }
local hashes = {}
for _, base in ipairs(BASES) do
  local id = base .. "_run"
  local cart, why = CartManifest.parse({ id = id, title = GameVersion.info(base).label .. " Run",
    version = "1.0.0", author = "Lyra", shell = "#b92e32", base = base, seal = "sealed",
    mods = { { id = "rare_soda", source = "github", repo = "ren/rare-soda", version = "0.4.1",
      sha256 = ("c0ffee00"):rep(8) } } })
  check(cart, base .. " is a cart base: " .. tostring(why))
  check(CartStore.install(CartManifest.encode(cart)), base .. " cart installs")
  hashes[base] = CartManifest.hash(cart)
end

local imp = RomImporter.new(function() end, { launcher = true })
for _, base in ipairs(BASES) do
  local id = base .. "_run"
  local rows = imp:_ensureCarts(base)
  eq(#rows, 1, base .. " lists its own cart only")
  imp:_selectCart(base, id)
  eq(imp.activeCart[base], id, "picking the " .. base .. " cart activates it")
  eq(imp:slotScope(base), "cart_" .. id, "and scopes its saves")
  local handed = {}
  local player = RomImporter.new(function(version, cartId) handed.version, handed.cart = version, cartId end,
    { launcher = true })
  player.ready[base] = true
  player:_selectCart(base, id)
  player:play(base)
  eq(handed.version, base, "Play starts " .. base)
  eq(handed.cart, id, "with its cart")
end

for _, base in ipairs(BASES) do
  local id = base .. "_run"
  local own = SaveData.createSlot(base)
  check(SaveData.writeSlot(base, own, { version = base, name = "Own" }), base .. " has a save of its own")
  local before = SaveData.readSlotSource(base, own)
  SaveData.setCart(id, hashes[base])
  eq(SaveData.live.key(base), "cart_" .. id, "the running game uses the cart's slots")
  eq(#SaveData.live.registry(base), 0, "which start empty")
  local slot = SaveData.live.createSlot(base)
  check(SaveData.live.writeSlot(base, slot, { version = base, name = "Cart" }), "it can save there")
  eq(SaveData.live.setActiveSlot(base, slot), slot, "it can pick that slot")
  eq(SaveData.live.activeSlot(base), slot, "and finds it again")
  check(SaveData.readCartSlotSource(id, slot), "the save belongs to the cart")
  SaveData.stampCartSlot()
  eq(SaveData.slotCartHash(id, slot), hashes[base], "stamped with the cart's build")
  if GameVersion.generation(base) == 5 then
    eq(Session5.new({ version = base }).slot, slot, "Game Sync sees the cart's slot")
  end
  SaveData.setCart(nil)
  eq(SaveData.readSlotSource(base, own), before, base .. "'s own save is untouched")
  eq(#SaveData.listSlots(base), 1, "and it gained no slots")
end

SaveData.setCart("heartgold_run", hashes.heartgold)
local slot = SaveData.live.createSlot("heartgold")
SaveData.live.setActiveSlot("heartgold", slot)
SaveData.invalidateOptionsCache()
check(Profile4.saveApart({ version = "heartgold", name = "Apart" }), "HeartGold saves apart in a cart")
local apart = SaveData.activeCartSlot("heartgold_run")
check(apart ~= slot, "in a new slot of the cart")
eq(Serializer.decode(SaveData.readCartSlotSource("heartgold_run", apart)).meta.cartId, "heartgold_run",
  "named after its cart")
SaveData.setCart(nil)
eq(#SaveData.listSlots("heartgold"), 1, "the plain game gained nothing")

T.finish("cart DS bases")
