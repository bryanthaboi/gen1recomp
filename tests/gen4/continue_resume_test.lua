-- luajit tests/gen4/continue_resume_test.lua
-- ROM-free tests for shared flag 0x966 ("2406") Continue routing through the
-- real Title -> Continue path: Union Room desks (Pokemon Center 1F matrix 73
-- and League 300), non-desk maps at 6,6 (including B1F 359 and Frontier),
-- Hall of Fame / Red credits wake, malformed dynamicWarp guards, and ordinary
-- saves.
local T = require("tests.harness").suite("Johto Title Continue resume routing")
love = require("tests.love_stub")

local HallOfFame = require("src.core.game4.HallOfFame")
local Profile = require("src.core.game4.Profile")
local Title = require("src.core.game4.Title")
local UnionRoom = require("src.core.game4.field.UnionRoom")
local check, eq = T.check, T.eq

for _,version in ipairs({"heartgold","soulsilver"}) do
local function makeSave(opts)
  local p = Profile.new(0, "Gold", version)
  Profile.prepare(p)
  p.map = opts.map
  p.x, p.z, p.y = opts.x, opts.z, opts.y
  p.dir = opts.dir or "up"
  p.flags["2404"] = opts.clear
  p.flags["2406"] = opts.wake
  p.dynamicWarp = opts.dynamicWarp
  p.actors = opts.actors
  p.liftUp = opts.liftUp
  p.travel = opts.travel
  return p
end

-- Exercise Title:action("z") on CONTINUE followed by Game4:place's boot resume.
local function continueFromTitle(p)
  local title = setmetatable({mode = "menu", index = 1, save = p}, Title)
  local placed = 0
  local game = {
    title = title,
    effect = function() end,
    place = function(self)
      placed = placed + 1
      UnionRoom.resume(self.player)
    end,
  }
  title:action(game, "z")
  eq(placed, 1, "Title Continue calls game:place once")
  eq(game.title, nil, "Title clears itself on Continue")
  eq(game.player, p, "Title loads the save onto game.player")
  return p
end

-- 1. Real Union Room desks resolve first even when dynamicWarp holds a stale
--    Hall of Fame bedroom warp or lift warp, and clear stale field state.
do
  local stale = {map = 64, warp = 65535, x = 6, z = 6, dir = "down"}
  local p358 = continueFromTitle(makeSave({
    map = 358, x = 6, z = 6, y = 16, dir = "up", clear = true, wake = true,
    dynamicWarp = stale, actors = {["1"] = {x = 1, z = 1, dir = "down"}}, liftUp = true, travel = "bike",
  }))
  eq(p358.map, 358, "Vermilion Pokemon Center 1F (358) Union desk stays in 358")
  eq(p358.x, 7, "Vermilion 358 desk exits to x=7")
  eq(p358.z, 2, "Vermilion 358 desk exits to z=2")
  eq(p358.y, nil, "Vermilion 358 desk clears y")
  eq(p358.dir, "down", "Vermilion 358 desk faces down")
  eq(p358.flags["2406"], nil, "Vermilion 358 desk clears flag 2406")
  eq(p358.actors, nil, "Vermilion 358 desk clears stale actors")
  eq(p358.liftUp, nil, "Vermilion 358 desk clears stale liftUp")
  eq(p358.travel, nil, "Vermilion 358 desk clears stale travel")
  eq(p358.dynamicWarp.map, 358, "Vermilion 358 desk updates dynamicWarp map")
  eq(p358.dynamicWarp.x, 7, "Vermilion 358 desk updates dynamicWarp x")
  eq(p358.dynamicWarp.z, 2, "Vermilion 358 desk updates dynamicWarp z")

  local p81 = continueFromTitle(makeSave({
    map = 81, x = 6, z = 6, dir = "up", wake = true,
    dynamicWarp = {map = 371, warp = 2, x = 19, z = 3, dir = "down"},
  }))
  eq(p81.map, 81, "Ecruteak Pokemon Center 1F (81) Union desk stays in 81")
  eq(p81.x, 7, "Ecruteak 81 desk exits to x=7")
  eq(p81.z, 2, "Ecruteak 81 desk exits to z=2")
  eq(p81.dir, "down", "Ecruteak 81 desk faces down")

  local p300 = continueFromTitle(makeSave({
    map = 300, x = 3, z = 15, y = 8, dir = "up", clear = true, wake = true,
    dynamicWarp = stale, actors = {["2"] = {x = 2, z = 2, dir = "up"}}, liftUp = true, travel = "surf",
  }))
  eq(p300.map, 300, "League Entrance (300) Union desk stays in 300")
  eq(p300.x, 4, "League 300 desk exits to x=4")
  eq(p300.z, 11, "League 300 desk exits to z=11")
  eq(p300.y, nil, "League 300 desk clears y")
  eq(p300.dir, "down", "League 300 desk faces down")
  eq(p300.flags["2406"], nil, "League 300 desk clears flag 2406")
  eq(p300.actors, nil, "League 300 desk clears stale actors")
  eq(p300.liftUp, nil, "League 300 desk clears stale liftUp")
  eq(p300.travel, nil, "League 300 desk clears stale travel")
end

-- 2. Non-desk maps at (6,6) are NOT treated as Union desks: Vermilion B1F
--    Wi-Fi Room (359, matrix 77), Battle Tower (265), Bedroom (64), and
--    non-desk tiles on 300/358 all preserve valid dynamicWarp.
do
  local p359 = continueFromTitle(makeSave({
    map = 359, x = 6, z = 6, dir = "up", clear = true, wake = true,
    dynamicWarp = {map = 64, warp = 65535, x = 6, z = 6, dir = "down"},
    actors = {["1"] = {x = 4, z = 6, dir = "down"}}, liftUp = true, travel = "bike",
  }))
  eq(p359.map, 64, "Vermilion B1F (359) at 6,6 is not a Union desk and honors dynamicWarp")
  eq(p359.x, 6, "359 follows dynamicWarp x=6 (not Union exit x=7)")
  eq(p359.z, 6, "359 follows dynamicWarp z=6 (not Union exit z=2)")
  eq(p359.dir, "down", "359 keeps dynamicWarp dir")
  eq(p359.flags["2406"], nil, "359 clears flag 2406")
  eq(p359.actors, nil, "359 clears stale actors on warp")
  eq(p359.liftUp, nil, "359 clears stale liftUp on warp")
  eq(p359.travel, nil, "359 clears stale travel on warp")

  local pFrontier = continueFromTitle(makeSave({
    map = 265, x = 6, z = 6, dir = "up", wake = true,
    dynamicWarp = {map = 265, warp = 0, x = 6, z = 6, dir = "up"},
    actors = {["1"] = {x = 6, z = 4, dir = "down"}}, liftUp = true, travel = "bike",
  }))
  eq(pFrontier.map, 265, "Battle Tower (265) at 6,6 is not rewritten as a Union desk")
  eq(pFrontier.x, 6, "Battle Tower preserves dynamicWarp x=6")
  eq(pFrontier.z, 6, "Battle Tower preserves dynamicWarp z=6")
  eq(pFrontier.dir, "up", "Battle Tower preserves dir=up")
  eq(pFrontier.flags["2406"], nil, "Battle Tower clears flag 2406")
  eq(pFrontier.actors, nil, "Battle Tower clears stale actors")
  eq(pFrontier.liftUp, nil, "Battle Tower clears stale liftUp")
  eq(pFrontier.travel, nil, "Battle Tower clears stale travel")

  local pLeagueOther = continueFromTitle(makeSave({
    map = 300, x = 6, z = 6, dir = "up", wake = true,
    dynamicWarp = {map = 64, warp = 65535, x = 6, z = 6, dir = "down"},
  }))
  eq(pLeagueOther.map, 64, "League 300 at 6,6 (not 3,15) follows dynamicWarp")

  local pCenterOther = continueFromTitle(makeSave({
    map = 358, x = 8, z = 12, dir = "up", wake = true,
    dynamicWarp = {map = 64, warp = 65535, x = 6, z = 6, dir = "down"},
  }))
  eq(pCenterOther.map, 64, "Vermilion 358 away from 6,6 follows dynamicWarp")

  local pInsideUnion = continueFromTitle(makeSave({
    map = UnionRoom.map, x = 3, z = 8, dir = "up", wake = true,
    dynamicWarp = {map = 358, warp = 0, x = 7, z = 2, dir = "down"},
  }))
  eq(pInsideUnion.map, 358, "Save inside Union Room returns to saved dynamicWarp map")
  eq(pInsideUnion.x, 7, "Save inside Union Room returns to x=7")
  eq(pInsideUnion.z, 2, "Save inside Union Room returns to z=2")
end

-- 3. Legitimate Hall of Fame and Red credits wakes land in New Bark Bedroom.
do
  for _, case in ipairs({
    {label = "Hall of Fame first clear", map = 306, x = 6, z = 22, red = false},
    {label = "Red summit clear", map = 465, x = 15, z = 11, red = true},
  }) do
    local p = makeSave({
      map = case.map, x = case.x, z = case.z, dir = "up",
      actors = {["1"] = {x = 6, z = 12, dir = "down"}}, liftUp = true, travel = "bike",
    })
    HallOfFame.new({player = p}, case.red)
    continueFromTitle(p)
    eq(p.map, 64, case.label .. ": wakes in bedroom (64)")
    eq(p.x, 6, case.label .. ": wakes at x=6")
    eq(p.z, 6, case.label .. ": wakes at z=6")
    eq(p.dir, "down", case.label .. ": wakes facing down")
    eq(p.flags["2406"], nil, case.label .. ": clears flag 2406")
    check(p.flags["2404"], case.label .. ": keeps FLAG_GAME_CLEAR")
    eq(p.actors, nil, case.label .. ": clears stale actors")
    eq(p.liftUp, nil, case.label .. ": clears stale liftUp")
    eq(p.travel, nil, case.label .. ": clears stale travel")
  end

  -- Legacy Hall of Fame save missing dynamicWarp still wakes safely in bedroom.
  local pLegacy = continueFromTitle(makeSave({
    map = 306, x = 6, z = 22, dir = "up", clear = true, wake = true, dynamicWarp = nil,
  }))
  eq(pLegacy.map, 64, "Hall of Fame with nil dynamicWarp falls back to bedroom")
  eq(pLegacy.x, 6, "Hall of Fame fallback x=6")
  eq(pLegacy.z, 6, "Hall of Fame fallback z=6")
  eq(pLegacy.dir, "down", "Hall of Fame fallback dir=down")

  -- Direct HallOfFame.wake delegates to the same unified desk-first logic.
  local pDirect = makeSave({
    map = 358, x = 6, z = 6, dir = "up", wake = true,
    dynamicWarp = {map = 64, warp = 65535, x = 6, z = 6, dir = "down"},
  })
  HallOfFame.wake(pDirect)
  eq(pDirect.map, 358, "HallOfFame.wake directly resolves Union desk first")
  eq(pDirect.x, 7, "HallOfFame.wake directly sets x=7")
  eq(pDirect.z, 2, "HallOfFame.wake directly sets z=2")
end

-- 4. Missing/malformed dynamicWarp and numeric/invalid directions are guarded.
do
  for _, bad in ipairs({
    {label = "missing dynamicWarp", dyn = nil},
    {label = "missing x/z", dyn = {map = 81, warp = 0}},
    {label = "negative x", dyn = {map = 81, warp = 0, x = -1, z = 2, dir = "down"}},
    {label = "fractional z", dyn = {map = 81, warp = 0, x = 7, z = 2.5, dir = "down"}},
    {label = "unknown map", dyn = {map = 99999, warp = 0, x = 7, z = 2, dir = "down"}},
    {label = "closed unused map", dyn = {map = 128, warp = 0, x = 7, z = 2, dir = "down"}},
    {label = "string map", dyn = {map = "81", warp = 0, x = 7, z = 2, dir = "down"}},
  }) do
    local p = continueFromTitle(makeSave({
      map = 359, x = 8, z = 6, dir = "left", wake = true, dynamicWarp = bad.dyn,
    }))
    eq(p.map, 359, bad.label .. ": preserves current map")
    eq(p.x, 8, bad.label .. ": preserves current x")
    eq(p.z, 6, bad.label .. ": preserves current z")
    eq(p.dir, "left", bad.label .. ": preserves current dir")
    eq(p.flags["2406"], nil, bad.label .. ": clears flag 2406")
  end

  local pNumDir = continueFromTitle(makeSave({
    map = 442, x = 2, z = 2, dir = "up", wake = true,
    dynamicWarp = {map = 371, warp = 2, x = 19, z = 3, dir = 0},
  }))
  eq(pNumDir.map, 371, "Numeric dir dynamicWarp warps to valid map")
  eq(pNumDir.dir, "up", "Numeric dir 0 normalizes to up")

  local pBadDir = continueFromTitle(makeSave({
    map = 442, x = 2, z = 2, dir = "up", wake = true,
    dynamicWarp = {map = 371, warp = 2, x = 19, z = 3, dir = "north"},
  }))
  eq(pBadDir.map, 371, "Invalid dir dynamicWarp still warps to valid map")
  eq(pBadDir.dir, "down", "Invalid dir falls back to down")

  local pNilDir = continueFromTitle(makeSave({
    map = 442, x = 2, z = 2, dir = "up", wake = true,
    dynamicWarp = {map = 371, warp = 2, x = 19, z = 3},
  }))
  eq(pNilDir.dir, "down", "Missing dir falls back to down")
end

-- 5. Ordinary saves (flag 2406 unset) are completely untouched by Title -> Continue.
do
  local savedActors = {["3"] = {x = 5, z = 5, dir = "right"}}
  local dyn = {map = 64, warp = 65535, x = 6, z = 6, dir = "down"}
  local p = continueFromTitle(makeSave({
    map = 358, x = 6, z = 6, y = 4, dir = "left", clear = true, wake = nil,
    dynamicWarp = dyn, actors = savedActors, liftUp = true, travel = "bike",
  }))
  eq(p.map, 358, "Ordinary save at 358,6,6 keeps map")
  eq(p.x, 6, "Ordinary save keeps x")
  eq(p.z, 6, "Ordinary save keeps z")
  eq(p.y, 4, "Ordinary save keeps y")
  eq(p.dir, "left", "Ordinary save keeps dir")
  eq(p.actors, savedActors, "Ordinary save keeps actors snapshot")
  eq(p.liftUp, true, "Ordinary save keeps liftUp")
  eq(p.travel, "bike", "Ordinary save keeps travel")
  eq(p.dynamicWarp, dyn, "Ordinary save keeps dynamicWarp")
end

end
T.finish()
