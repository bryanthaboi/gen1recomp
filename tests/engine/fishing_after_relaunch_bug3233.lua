-- Returning to the launcher in-process releases every session image.  The
-- overworld module survives that, so a player kept from the first session
-- draws its fishing pose from a released sheet (#3233).
--   luajit tests/engine/fishing_after_relaunch_bug3233.lua

package.path = "./?.lua;./?/init.lua;" .. package.path
if not _G.love then _G.love = require("tests.love_stub") end

local T = require("tests.modkit")
local check, eq = T.check, T.eq

-- LOVE raises on any use of a released Object; the stub's images do not.
local newImage = love.graphics.newImage
love.graphics.newImage = function(...)
  local image = newImage(...)
  local getDimensions = image.getDimensions
  image.release = function(self) self.released = true end
  image.getDimensions = function(self)
    if self.released then
      error("Cannot use object after it has been released.", 2)
    end
    return getDimensions(self)
  end
  return image
end

local SHEET = "tests/fixture_data/assets/fix_sprite.png"
local SaveData = require("src.core.SaveData")
local StateStack = require("src.core.StateStack")
local SessionLifecycle = require("src.core.SessionLifecycle")
local OverworldState = require("src.world.OverworldController")

local function startSession()
  local Data = T.fixtures.fresh()
  Data.tilesets.FIX_OUT.tilesPerRow = 16
  Data.field.flyWarps = Data.field.flyWarps or {}
  Data.field.playerSprites = { walk = "SPRITE_FIX_PLAYER" }
  Data.field.waterTilesets = {}
  Data.field.forcedMovement = { tiles = {} }
  Data.field.overworldFx = {
    redFishFront = { path = SHEET },
  }
  Data.audio = Data.audio or {}
  Data.audio.songs = Data.audio.songs or {}
  Data.audio.mapSongs = Data.audio.mapSongs or {}

  -- endGameSession drops this module, so each session requires its own
  local Game = require("src.core.Game")
  Game.data = Data
  Game.save = SaveData.newGame()
  Game.save.player.map = "FIX_TOWN"
  Game.renderer = { worldViewSize = function() return 160, 144 end }
  StateStack:init()
  Game.stack = StateStack
  StateStack:push(OverworldState, "FIX_TOWN", 5, 5, "down")
  return Game
end

local function drawFishing(player)
  player.fishing = true
  local ok, err = pcall(player.draw, player, 0, 0)
  player.fishing = nil
  return ok, err
end

local game = startSession()
local first = OverworldState.player
check(first.fishTiles and first.fishTiles.down ~= nil,
  "the fixture player has a fishing pose to draw")

-- what main.lua's rebuildLauncherInProcess runs; no fishing happened yet, so
-- the half-height frame is not cached on the first player
SessionLifecycle.endGameSession(game)
SessionLifecycle.endMountedSession(nil)
eq(OverworldState.player, nil, "ending the session drops its player")
check(first.sprite.image.released, "ending the session released its sheet")

startSession()
local second = OverworldState.player
check(second ~= first, "the next session builds a new player")
check(not second.sprite.image.released, "with a live sheet")
local ok, err = drawFishing(second)
check(ok, "the fishing pose draws after a relaunch: " .. tostring(err))

-- within one session the player is still carried from map to map
OverworldState:setMap("FIX_ROUTE", 3, 3, "up", {})
eq(OverworldState.player, second, "a warp keeps the same player")

T.finish("fishing_after_relaunch_bug3233")
