local GameVersion = require("src.core.GameVersion")
local Profile = require("src.core.game3.profile")
local FM = require("src.core.game3.field_moves")
for _, version in ipairs({ "ruby", "sapphire", "emerald", "firered" }) do
  GameVersion.set(version)
  Profile.reset()
  assert(FM.isFastWater(0x11) == (version == "firered"), version)
  assert(not FM.isFastWater(0x10))
end
assert(not FM.trySurfOW({ party = {}, isFacingWater = true, isFastCurrent = true }).text)
print("PASS fast water by game")

-- Launch from the Gen1Recomp root with an imported FireRed cache.
local Cache = require("tests.game3_cache")
local root = Cache.mountOrSkip("seafoam_surf", "scripts/events.lua", { native = true })
local Space = require("src.core.game3.scripting.space")
Space.bundle = assert(require("src.import.gba.extract_scripts").loadBundle(
  Cache.cache(), root, { allowIncomplete = true }))
local Flags = require("src.core.game3.scripting.flags")
local Field = require("src.core.game3.field")
local Message = require("src.ui.game3.message")
local game = { data = {} }
require("src.core.game3.dataset").hydrate(game)
local session = { map = "FR_PALLET_TOWN", x = 12, y = 20, facing = "down", flags = {}, vars = {} }
game.session = session
require("src.core.game3.runtime").start(nil, game, session, { reason = "new_game" })
for i = 1, 2 do
  Flags.setFlag(Space.store, nil, "FLAG_HIDE_SEAFOAM_B3F_BOULDER_" .. i, true)
end
require("src.core.game3.map").load(nil, game, "FR_SEAFOAM_ISLANDS_B3F",
  { x = 21, y = 10, facing = "down" })
for _ = 1, 4 do Field.update(1 / 60) end
session.party = {{ nickname = "TEST", moves = { FM.MOVES.SURF } }}
Flags.setFlag(Space.store, nil, FM.badgeFlag("SURF"), true)
local shown
local show = Message.show
Message.show = function(text) shown = text end
assert(Field.interact(game))
Message.show = show
assert(shown and shown == FM.TEXT.CANT_SURF_CURRENT, "Surf offered on Seafoam fast water")
local ctx = { store = Space.store, party = session.party, isFacingWater = true,
  isFastCurrent = FM.isFastWater(0x11) }
assert(not FM.surfFromMenu(ctx).ok)
ctx.isFastCurrent = FM.isFastWater(0x10)
assert(FM.trySurfOW(ctx).ask and FM.surfFromMenu(ctx).ok)
print("PASS Seafoam Surf")
