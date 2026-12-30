-- Focused Big Stadium and Small Court checks (IRBO OV10 0x0215F2F0..0x0215F62C).
-- Verifies a/2/0/9 integrity, scheduling, game-hours lock, badge/postgame tiers,
-- dynamic actor scripts/models, trainer item rewards, daily repeat limits,
-- midnight rollover and Continue reconstruction on disposable memory state.
love = require("tests.love_stub")
love.audio = nil
local T = require("tests.harness").suite("Black stadium")
require("src.core.GameVersion").set("black")

local Stadium = require("src.core.game5.script.Stadium")

-- 1. Pure memory unit checks (always run, even without BLACK_ROM)
do
  local ok, err = Stadium.load(nil)
  T.check(not ok and err == Stadium.missing, "nil cart returns re-import error")

  local missingCart = {archive = function() error("missing") end}
  ok, err = Stadium.load(missingCart)
  T.check(not ok and err == Stadium.missing, "missing a/2/0/9 returns re-import error")

  local shortCart = {
    archive = function() return {count = 1} end,
    member = function() return string.rep("\0", 80) end,
  }
  ok, err = Stadium.load(shortCart)
  T.check(not ok and err == Stadium.missing, "truncated a/2/0/9 rejected")

  local badTier = {
    archive = function() return {count = 1} end,
    member = function() return string.rep("\0", Stadium.count * 8) end,
  }
  ok, err = Stadium.load(badTier)
  T.check(not ok and err == Stadium.missing, "invalid tier/trainer in a/2/0/9 rejected")

  -- Deterministic drawVisitors: 6 distinct values in 55..106
  local picks = Stadium.drawVisitors(function() return 0 end)
  T.same(picks, {55, 56, 57, 58, 59, 60}, "drawVisitors picks lowest unused slots when rng=0")
  local highPicks = Stadium.drawVisitors(function(_, hi) return hi end)
  T.same(highPicks, {106, 105, 104, 103, 102, 101}, "drawVisitors picks highest unused slots at max")
  for _ = 1, 20 do
    local rnd = Stadium.drawVisitors()
    local seen = {}
    T.eq(#rnd, 6, "drawVisitors always returns 6 picks")
    for _, v in ipairs(rnd) do
      T.check(v >= 55 and v <= 106 and not seen[v], "distinct visitor index in 55..106")
      seen[v] = true
    end
  end

  -- Lookup fallback to index 0
  local fakeRecords = {[0] = {slot = 0, tier = 1, model = 60, trainer = 5}}
  for i = 1, Stadium.count - 1 do
    fakeRecords[i] = {slot = i, tier = 4, model = 60, trainer = 10 + i}
  end
  local found, idx = Stadium.lookup(fakeRecords, 9, 4)
  T.check(found.trainer == 19 and idx == 9, "lookup matches exact (slot, tier)")
  local fb, fbIdx = Stadium.lookup(fakeRecords, 999, 4)
  T.check(fb == fakeRecords[0] and fbIdx == 0, "lookup falls back to record 0")

  -- Command guards: reject without 0x01F4 and do not leak overrides before 0x01F5
  local C = {}
  Stadium.install(C)
  local dummy = {g = {player = {}, field = {}}, zone = {actors = {}}, word = function() return 0 end,
    value = function() return 0 end, write = function() end}
  for _, op in ipairs({0x01f3, 0x01f6, 0x01f7, 0x01f8, 0x025c}) do
    T.check(not pcall(C[op], dummy), ("cmd 0x%04X rejects unloaded table"):format(op))
  end
  dummy.stadium = fakeRecords
  dummy.zone.actors[0] = {id = 0}
  dummy.value = function() return 0 end
  C[0x01f6](dummy)
  T.check(dummy.g.field.stadiumActors == nil, "staged overrides stay off field until 0x01F5")
  C[0x01f5](dummy)
  T.check(dummy.g.field.stadiumActors and dummy.g.field.stadiumActors.actors[0].script == 3005,
    "0x01F5 commits staged overrides to field")
end

local source = os.getenv("BLACK_ROM")
if not source or source == "" then
  print("Black stadium IRBO checks skipped (set BLACK_ROM)")
  T.finish()
  return
end

-- 2. Isolated IRBO integration checks
local Cart = require("src.import.gen5.Cart")
local Game5 = require("src.core.Game5")
local Services = require("src.core.game5.Services")
local Opening = require("src.core.game5.script.Opening")
local Script = require("src.core.game5.script.Script")
local Story = require("src.core.game5.Story")

local file = assert(io.open(source, "rb"))
local cart = Cart.open(file:read("*a"))
file:close()

local records, loadErr = Stadium.load(cart)
T.check(records ~= nil and not loadErr and records[0].trainer == 5 and records[106] ~= nil,
  "IRBO a/2/0/9 loads all 107 stadium records")

local function runEvent(g, fn)
  local ok, err
  local battles = 0
  g:event(function() ok, err = fn() end)
  local ticks = 0
  while g.script and ticks < 8000 do
    ticks = ticks + 1
    if g.mode == "dialogue" then
      g:press("a")
    elseif g.mode == "confirm" then
      g.cursor = 1
      g:press("a")
    elseif g.mode == "battle" then
      battles = battles + 1
      g.battle.result = "win"
      g:resume("win")
    else
      g:update(1 / 60)
    end
  end
  assert(not g.script, "event stuck in mode=" .. tostring(g.mode))
  return ok, err, battles
end

local g = Game5.new()
g:init(cart, {blackMusicVol = 0, blackSfxVol = 0})
local p = g.player
p.name, p.stage, p.starter = "Hero", 5, 495
p.party[1] = g.battle:mon(497, 80)
p.party[2] = g.battle:mon(500, 80)
Opening.sync(p)

local function setTime(y, m, d, hour)
  local target = os.time({year = y, month = m, day = d, hour = hour, min = 15})
  p.clock = {offset = target - os.time(), last = target}
  Services.visit(g, os.time())
  return target
end

local function enterZone(zoneName, x, y, dir)
  g:place({map = zoneName, x = x, y = y, dir = dir or "up"})
  return runEvent(g, function()
    return Script.enter(g, g.field:zone(zoneName), true)
  end)
end

-- 2A. Missing a/2/0/9 on older cache fails explicitly and rolls back cleanly
do
  local oldCart = setmetatable({
    archive = function(self, name)
      if name == "a/2/0/9" then error("missing archive") end
      return cart:archive(name)
    end,
  }, {__index = cart})
  local gOld = Game5.new()
  gOld:init(oldCart, {blackMusicVol = 0, blackSfxVol = 0})
  gOld.player.name, gOld.player.stage, gOld.player.starter = "Hero", 5, 495
  gOld.player.party[1] = gOld.battle:mon(497, 60)
  Opening.sync(gOld.player)
  gOld:place({map = "zone:79", x = 10, y = 18, dir = "up"})
  local ok, err = runEvent(gOld, function()
    return Script.enter(gOld, gOld.field:zone("zone:79"), true)
  end)
  T.check(not ok and tostring(err):find(Stadium.missing, 1, true) ~= nil,
    "missing a/2/0/9 reports explicit re-import error")
  T.check(gOld.player.flags[0xab9] == nil and (gOld.player.vars[0x4110] or 0) == 0,
    "failed 0x01F4 rolls back lobby init state")
end

-- 2B. Scheduling & game-hours lock: Big Stadium (zone:79) and Small Court (zone:84)
-- Sunday 2026-07-05 14:15 -> Big Stadium football/game in progress (0x4110=1, 0x11E=true)
setTime(2026, 7, 5, 14)
local ok, err = enterZone("zone:79", 10, 18, "up")
T.check(ok, "Big Stadium Sunday game-hour init passes: " .. tostring(err))
T.eq(p.vars[0x4110], 1, "Sunday schedules Big Stadium sport 1")
T.eq(p.vars[0x4020], 0x39, "Sunday sets lobby athlete model 57 (0x39)")
T.check(p.flags[0x11e] == true and p.flags[0x2d8] == nil and p.flags[0x2f9] == true,
  "game-in-progress hour shows guards blocking field and hides lobby athletes")
T.check(p.flags[0xab9] == true, "first daily lobby visit sets daily flag 0xAB9")

-- Leaving to Nimbasa (zone:62 #124) resets 0x4110=0 and clears 0x11E
ok, err = enterZone("zone:62", 525, 450, "down")
T.check(ok and p.vars[0x4110] == 0 and p.flags[0x11e] == nil,
  "Nimbasa City resets 0x4110 and game-hour flag 0x11E: " .. tostring(err))

-- Sunday 17:15 -> practice hours open (0x11E=nil, guards hidden via 0x2D8=true, (11,8) walkable!)
setTime(2026, 7, 5, 17)
ok, err = enterZone("zone:79", 10, 18, "up")
T.check(ok and p.vars[0x4110] == 1 and p.flags[0x11e] == nil
  and p.flags[0x2d8] == true and p.flags[0x2f9] == nil,
  "Sunday practice hour opens Big Stadium field: " .. tostring(err))
local lobbyActors = g.field:actors(p)
local lobbyModel
for _, a in ipairs(lobbyActors) do if a.id == 2 then lobbyModel = a.model end end
T.eq(lobbyModel, 0x39, "Big Stadium lobby actor 2 resolves dynamic model 0x4020")
T.eq(g.field:tile(p, 11, 8), "floor", "zone:79 (11,8) return-anchor warp stays walkable for trigger e6")

-- Trigger (11,8) -> #158 e6 warps via 0x00BF to zone:82 (0x4110==1)
p.x, p.y, p.dir = 11, 8, "up"
ok, err = runEvent(g, function()
  local trig = assert(g.field:triggerAt(p, 11, 8), "missing Big Stadium entrance trigger")
  return Script.run(g, g.field:zone("zone:79"), trig.script, trig)
end)
T.check(ok and p.map == "zone:82", "Big Stadium trigger enters sport-1 field zone:82: " .. tostring(err))
local back = g.field:warp(p, 79, 1)
T.check(back and back.map == "zone:79" and back.x == 11 and back.y == 9 and back.dir == "down",
  "field exit anchor returns to zone:79 (11,9) down")

-- Wednesday 2026-07-08 -> Big Stadium sport 3 (zone:81) & Small Court sport 4 (zone:86)
setTime(2026, 7, 8, 17)
p.vars[0x4110], p.flags[0x11e] = 0, nil
ok, err = enterZone("zone:79", 10, 18, "up")
T.check(ok and p.vars[0x4110] == 3 and p.vars[0x4020] == 0x3b, "Wednesday Big Stadium schedules sport 3")

-- Small Court Wednesday 10:15 (game hour 10) vs 11:15 (practice open -> zone:86)
setTime(2026, 7, 8, 10)
p.vars[0x4110], p.flags[0x11e] = 0, nil
ok, err = enterZone("zone:84", 10, 18, "up")
T.check(ok and p.vars[0x4110] == 4 and p.flags[0x11e] == true and p.flags[0x2d8] == nil,
  "Small Court Wednesday 10:00 locks field during tennis match")

setTime(2026, 7, 8, 11)
p.vars[0x4110], p.flags[0x11e] = 0, nil
ok, err = enterZone("zone:84", 10, 18, "up")
T.check(ok and p.vars[0x4110] == 4 and p.flags[0x11e] == nil and p.flags[0x2d8] == true,
  "Small Court Wednesday 11:00 opens tennis court")
T.eq(g.field:tile(p, 11, 8), "floor", "zone:84 (11,8) return-anchor warp stays walkable for trigger e5")
p.x, p.y, p.dir = 11, 8, "up"
ok, err = runEvent(g, function()
  local trig = assert(g.field:triggerAt(p, 11, 8), "missing Small Court entrance trigger")
  return Script.run(g, g.field:zone("zone:84"), trig.script, trig)
end)
T.check(ok and p.map == "zone:86", "Small Court trigger enters tennis field zone:86: " .. tostring(err))

-- Small Court Tuesday 12:15 -> basketball (0x4110=5 -> zone:87)
setTime(2026, 7, 7, 12)
p.vars[0x4110], p.flags[0x11e] = 0, nil
ok, err = enterZone("zone:84", 10, 18, "up")
T.check(ok and p.vars[0x4110] == 5 and p.vars[0x4020] == 0x85 and p.flags[0x11e] == nil,
  "Small Court Tuesday 12:00 opens basketball court")

-- 2C. Eligibility tiers (badges 0..4, badge 5, badge 7, postgame 0x960) on zone:81 (#162 e1)
local function actorById(list, id)
  for _, a in ipairs(list) do if a.id == id then return a end end
end

-- Tier 1 (no badges, pre-postgame): only actor 5 visible with slot 9 tier 1 -> trainer 6 (3006)
p.badges = {}
p.flags[0x960] = nil
ok, err = enterZone("zone:81", 9, 29, "up")
T.check(ok, "zone:81 tier-1 init passes: " .. tostring(err))
local a1 = g.field:actors(p)
T.check(actorById(a1, 5) and actorById(a1, 5).script == 3006, "tier 1 binds actor 5 to trainer 6")
T.check(not actorById(a1, 3) and not actorById(a1, 6) and not actorById(a1, 0),
  "tier 1 hides badge-5/7/postgame stadium trainers")
-- 0x025C populated 6 distinct daily visitor vars 0x411F..0x4124 in 55..106
local drawn = {}
for v = 0x411f, 0x4124 do
  local val = p.vars[v]
  T.check(val >= 55 and val <= 106 and not drawn[val], "0x025C drew distinct visitor in 55..106")
  drawn[val] = true
end

-- Tier 2 (badge 5): reveals doubles pair (actors 3 & 23) with paired scripts 3000+tr / 5000+tr
p.badges[5] = true
ok, err = enterZone("zone:81", 9, 29, "up")
T.check(ok, "zone:81 tier-2 init passes: " .. tostring(err))
local a2 = g.field:actors(p)
local pA, pB = actorById(a2, 3), actorById(a2, 23)
T.check(pA and pB and pA.script > 3000 and pA.script < 4000 and pB.script == pA.script + 2000,
  "tier 2 reveals doubles pair with 0x01F3 paired 3000/5000 scripts")
T.check(actorById(a2, 5).script == 3330, "tier 2 upgrades actor 5 to trainer 330")
T.check(not actorById(a2, 6) and not actorById(a2, 0), "tier 2 still hides badge-7/postgame trainers")

-- Tier 3 (badge 7): reveals athlete 2 (actor 6)
p.badges[7] = true
ok, err = enterZone("zone:81", 9, 29, "up")
T.check(ok, "zone:81 tier-3 init passes: " .. tostring(err))
local a3 = g.field:actors(p)
T.check(actorById(a3, 6) and actorById(a3, 6).script == 3177, "tier 3 reveals actor 6 (trainer 177)")
T.check(not actorById(a3, 0), "tier 3 still hides postgame visitors")

-- Tier 4 (postgame 0x960): reveals all athletes, doubles pairs, and 3 daily visitors (0x01F7)
p.flags[0x960] = true
-- Pin visitor slot 0x411F to record 56 (trainer 363, model 42, a/0/9/2 item reward = 30!)
p.vars[0x411f], p.vars[0x4120], p.vars[0x4121] = 56, 57, 58
ok, err = enterZone("zone:81", 9, 29, "up")
T.check(ok, "zone:81 tier-4 postgame init passes: " .. tostring(err))
local a4 = g.field:actors(p)
local v0 = actorById(a4, 0)
T.check(v0 and v0.script == 3363 and v0.model == 42, "tier 4 binds visitor actor 0 to rec 56 (tr 363, model 42)")
T.check(actorById(a4, 7) and actorById(a4, 7).script == 3329, "tier 4 reveals actor 7 (trainer 329)")

-- Continue inside field (field.stadiumActors cleared) reconstructs dynamic actors without mutating z.list
g.field.stadiumActors = nil
local resumed = g.field:actors(p)
local rv0 = actorById(resumed, 0)
T.check(rv0 and rv0.script == 3363 and rv0.model == 42,
  "Continue inside zone:81 reconstructs dynamic visitor script & model")
T.eq(g.field:zone("zone:81").actors[0].model, 163, "shared zone cache untouched")

-- 2D. Battle reward (item 30 from trainer 363), same-day repeat limit, and midnight rollover (0xAB9 + 0x01F8)
local beforeItem = p.inventory[30] or 0
local battles
ok, err, battles = runEvent(g, function()
  Story.talk(g, "actor", rv0.x, rv0.y)
  return not g.scriptError, g.scriptError
end)
T.check(ok and battles == 1 and p.defeatedTrainers and p.defeatedTrainers[363] == true,
  "beating stadium visitor 363 marks defeated: " .. tostring(err))
T.eq(p.inventory[30], beforeItem + 1, "stadium visitor 363 awards durable post-battle item 30")

-- Same-day repeat talk enforces repeat limit (0 battles, no duplicate item)
ok, err, battles = runEvent(g, function()
  Story.talk(g, "actor", rv0.x, rv0.y)
  return not g.scriptError, g.scriptError
end)
T.check(ok and battles == 0 and p.inventory[30] == beforeItem + 1,
  "same-day repeat talk gives no second battle or duplicate reward")

-- Re-entering lobby SAME DAY does NOT reset defeated stadium trainers or daily visitors
p.defeatedTrainers[1] = true -- unrelated non-stadium trainer must never be cleared by 0x01F8
p.vars[0x4110], p.flags[0x11e] = 0, nil
ok, err = enterZone("zone:79", 10, 18, "up")
T.check(ok and p.flags[0xab9] == true and p.defeatedTrainers[363] == true and p.vars[0x411f] == 56,
  "same-day lobby re-entry preserves defeated stadium trainers and daily visitors")

-- Next-day calendar rollover clears 0xAB9 -> lobby runs 0x01F8 resetting 107 stadium trainers only
setTime(2026, 7, 9, 17) -- Thursday (next day!)
T.check(p.flags[0xab9] == nil, "Services.clock midnight rollover clears daily flag 0xAB9")
p.vars[0x4110], p.flags[0x11e] = 0, nil
ok, err = enterZone("zone:79", 10, 18, "up")
T.check(ok and p.flags[0xab9] == true, "next-day lobby visit sets fresh 0xAB9: " .. tostring(err))
T.check(p.defeatedTrainers[363] == nil, "0x01F8 resets defeated stadium trainer 363 on new day")
T.check(p.defeatedTrainers[1] == true, "0x01F8 preserves unrelated non-stadium defeated trainer")
T.eq(p.vars[0x411f], 0, "next-day lobby zeroes daily visitor vars 0x411F..0x4124 for fresh 0x025C roll")

T.finish()
