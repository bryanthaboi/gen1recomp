-- tests/engine/android_shortcuts_payload_test.lua
-- Tests Android dynamic shortcuts synchronization, launch options intent resolution,
-- and love.handlers.intent_game in-process game hot-swapping.
--   luajit tests/engine/android_shortcuts_payload_test.lua

package.path = "./?.lua;./?/init.lua;" .. package.path

local T = require("tests.harness")
local check, eq = T.check, T.eq
love = love or require("tests.love_stub")

require("main")

-- 1. Verify LaunchOptions handles getLaunchGame on Android
local LaunchOptions = require("src.core.LaunchOptions")

local savedOS = love.system and love.system.getOS
local savedGetLaunchGame = love.system and love.system.getLaunchGame

love.system = love.system or {}
love.system.getOS = function() return "Android" end
love.system.getLaunchGame = function() return "gold" end

local game, slot = LaunchOptions.resolve({})
check(game == "gold", "LaunchOptions resolves intent game from love.system.getLaunchGame on Android")

local gameCli, slotCli = LaunchOptions.resolve({ "--game=red" })
check(gameCli == "red", "CLI --game flag overrides intent game")

-- 2. Verify RomImporter.syncAndroidShortcuts ranking and 4-item cap
local RomImporter = require("src.import.RomImporter")

local originalIsReady = RomImporter.isReady
local capturedShortcuts = nil

love.system.updateShortcuts = function(versions)
  capturedShortcuts = versions
  return true
end

-- Mock isReady
RomImporter.isReady = function(v)
  return v == "red" or v == "gold" or v == "blue" or v == "yellow"
    or v == "silver" or v == "crystal" or v == "firered" or v == "leafgreen"
end

local ok = RomImporter.syncAndroidShortcuts("gold")
check(ok == true, "syncAndroidShortcuts returns true on Android")
check(#capturedShortcuts == 4, "syncAndroidShortcuts caps at 4 items")
check(capturedShortcuts[1] == "gold", "activeVersion 'gold' is placed first")
check(capturedShortcuts[2] == "red" and capturedShortcuts[3] == "blue"
  and capturedShortcuts[4] == "yellow",
  "the rest follow GameVersion.ORDER until the cap")

capturedShortcuts = nil
RomImporter.syncAndroidShortcuts("silver")
check(#capturedShortcuts == 4, "a fifth ready game does not widen the payload")
check(capturedShortcuts[1] == "silver", "activeVersion 'silver' is placed first")

capturedShortcuts = nil
RomImporter.syncAndroidShortcuts("crystal")
check(#capturedShortcuts == 4, "nor does a sixth")
check(capturedShortcuts[1] == "crystal", "activeVersion 'crystal' is placed first")
check(capturedShortcuts[2] == "red" and capturedShortcuts[3] == "blue"
  and capturedShortcuts[4] == "yellow",
  "and the rest still follow GameVersion.ORDER until the cap")

capturedShortcuts = nil
RomImporter.syncAndroidShortcuts("firered")
check(#capturedShortcuts == 4, "firered shortcut sync caps at 4")
check(capturedShortcuts[1] == "firered", "activeVersion 'firered' is placed first")

capturedShortcuts = nil
RomImporter.syncAndroidShortcuts("leafgreen")
check(#capturedShortcuts == 4, "leafgreen shortcut sync caps at 4")
check(capturedShortcuts[1] == "leafgreen", "activeVersion 'leafgreen' is placed first")

-- A DS shortcut shares art with the corresponding Game Boy game, but the
-- label and launch intent must select its own edition.
local source = assert(io.open("mobile/android/love/src/main/java/org/love2d/android/GameActivity.java", "rb"))
local java = source:read("*a")
source:close()
for game, art in pairs({heartgold = "gold", soulsilver = "silver"}) do
  local ready = { heartgold = true, soulsilver = true }
  RomImporter.syncAndroidShortcuts(game, ready)
  eq(capturedShortcuts[1], game, "newly imported " .. game .. " ranks first")
  eq(LaunchOptions.fromGame(capturedShortcuts[1]).game, game, "shortcut intent keeps the DS edition")
  local branch = assert(java:match('case "' .. game .. '":(.-)break;'))
  local label = "Play " .. require("src.core.GameVersion").info(game).label
  check(branch:find('shortLabel = "' .. label .. '"', 1, true)
      and branch:find('longLabel = "' .. label .. '"', 1, true), game .. " shortcut labels")
  check(branch:find('"ic_shortcut_' .. art .. '"', 1, true), game .. " shortcut artwork")
end

RomImporter.isReady = function() return true end
local launcher = RomImporter.new(nil, { launcher = true, initialTab = "heartgold" })
eq(capturedShortcuts[1], "heartgold", "launcher's selected edition keeps a shortcut")
launcher:play("soulsilver")
eq(capturedShortcuts[1], "soulsilver", "playing SoulSilver promotes the matching shortcut")
RomImporter.new(nil, { launcher = true })
eq(capturedShortcuts[1], "soulsilver", "last played Johto shortcut survives a launcher restart")
eq(#capturedShortcuts, 4, "Johto still respects the four-shortcut cap")

-- Test with subset of ready games (e.g. only Red and Gold)
RomImporter.isReady = function(v)
  return v == "red" or v == "gold"
end

capturedShortcuts = nil
RomImporter.syncAndroidShortcuts("red")
check(#capturedShortcuts == 2, "syncAndroidShortcuts only includes ready ROMs")
check(capturedShortcuts[1] == "red" and capturedShortcuts[2] == "gold", "ready ROMs correctly passed")

-- Test on non-Android platform (safe no-op)
love.system.getOS = function() return "Linux" end
capturedShortcuts = nil
local nonAndroidOk = RomImporter.syncAndroidShortcuts("red")
check(nonAndroidOk == false, "syncAndroidShortcuts safely no-ops on non-Android")
check(capturedShortcuts == nil, "no shortcuts updated on non-Android")

-- 3. Verify love.handlers.intent_game definition
check(type(love.handlers.intent_game) == "function", "main.lua defines love.handlers.intent_game")

-- Restore
RomImporter.isReady = originalIsReady
if savedOS then
  love.system.getOS = savedOS
else
  love.system.getOS = nil
end
love.system.getLaunchGame = savedGetLaunchGame
love.system.updateShortcuts = nil

T.finish("android_shortcuts_payload_test")
