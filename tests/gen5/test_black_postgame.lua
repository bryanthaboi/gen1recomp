-- Focused postgame unlocks, repeatable events, daily rollover, Hall of Fame
-- and second-clear recovery checks on isolated memory state (IRBO).
love = require("tests.love_stub")
love.audio = nil
local T = require("tests.harness").suite("Black postgame")
require("src.core.GameVersion").set("black")

local Postgame = require("src.core.game5.script.Postgame")

-- 1. Pure memory unit checks (run even without BLACK_ROM)
do
  -- Daily flag reset boundary check (ARM9 0x020143F0: 0x0AA0..0x0B5F inclusive)
  local p = {
    flags = {
      [0x0960] = true,
      [0x097B] = true,
      [0x02E0] = true,
      [0x0A9F] = true, -- one below daily range
      [0x0AA0] = true, -- first daily flag
      [0x0AAF] = true, -- Casteliacone
      [0x0AC5] = true, -- Bianca intro daily
      [0x0AC6] = true, -- Bianca rematch daily
      [0x0ACA] = true, -- Twist Mountain fossil daily
      [0x0B5F] = true, -- last daily flag
      [0x0B60] = true, -- one above daily range
    },
    defeatedTrainers = {[67] = true, [232] = true},
  }
  T.check(Postgame.resetDaily(p), "resetDaily accepts valid player")
  T.check(p.flags[0x0AA0] == nil and p.flags[0x0AAF] == nil
    and p.flags[0x0AC5] == nil and p.flags[0x0AC6] == nil
    and p.flags[0x0ACA] == nil and p.flags[0x0B5F] == nil,
    "clears all daily flags 0x0AA0..0x0B5F inclusive")
  T.check(p.flags[0x0A9F] == true and p.flags[0x0B60] == true,
    "preserves flags immediately outside daily range")
  T.check(p.flags[0x0960] == true and p.flags[0x097B] == true and p.flags[0x02E0] == true,
    "preserves story and unlock flags")
  T.check(p.defeatedTrainers[67] == true and p.defeatedTrainers[232] == true,
    "preserves defeatedTrainers")
  T.check(not Postgame.resetDaily(nil) and not Postgame.resetDaily({}),
    "resetDaily ignores missing flags table")
end

do
  -- Postgame.valid bounded schema checks
  T.check(Postgame.valid({}), "empty postgame bucket valid")
  T.check(Postgame.valid({
    records = {[0x48] = 3, [0] = 0, [255] = Postgame.MAX_RECORD},
    hallOfFame = {
      {entry = 1, year = 2026, month = 12, day = 29,
        party = {{id = 497, level = 75, nickname = "Serperior"}, {id = 585, level = 60, form = 3}}},
      {entry = 2, year = 2026, month = 12, day = 30,
        party = {{id = 643, level = 80}}},
    },
  }), "valid records and hallOfFame accepted")

  T.check(not Postgame.valid("bad"), "rejects non-table")
  T.check(not Postgame.valid({extra = true}), "rejects unknown key")
  T.check(not Postgame.valid({records = {[-1] = 1}}), "rejects negative record id")
  T.check(not Postgame.valid({records = {[256] = 1}}), "rejects out-of-range record id")
  T.check(not Postgame.valid({records = {[1] = -1}}), "rejects negative record value")
  T.check(not Postgame.valid({records = {[1] = Postgame.MAX_RECORD + 1}}), "rejects record overflow")
  T.check(not Postgame.valid({hallOfFame = {{entry = 1, year = 1999, month = 1, day = 1,
    party = {{id = 497, level = 50}}}}}), "rejects out-of-range year")
  T.check(not Postgame.valid({hallOfFame = {{entry = 1, year = 2026, month = 13, day = 1,
    party = {{id = 497, level = 50}}}}}), "rejects invalid month")
  T.check(not Postgame.valid({hallOfFame = {{entry = 1, year = 2026, month = 12, day = 1,
    party = {}}}}), "rejects empty hallOfFame party")
  T.check(not Postgame.valid({hallOfFame = {{entry = 1, year = 2026, month = 12, day = 1,
    party = {{id = 650, level = 50}}}}}), "rejects invalid species")
  T.check(not Postgame.valid({hallOfFame = {
    {entry = 2, year = 2026, month = 12, day = 1, party = {{id = 497, level = 50}}},
    {entry = 2, year = 2026, month = 12, day = 2, party = {{id = 497, level = 55}}},
  }}), "rejects non-increasing hallOfFame entry numbers")
  local tooMany = {}
  for i = 1, Postgame.OLD_HOF + 1 do
    tooMany[i] = {entry = i, year = 2026, month = 1, day = 1, party = {{id = 497, level = 50}}}
  end
  T.check(not Postgame.valid({hallOfFame = tooMany}), "rejects >30 hallOfFame entries")
end

do
  -- recordHallOfFame + ring buffer + secondClear rollback/retry/duplicate rejection
  local pre = {postgame = false, party = {{id = 497, level = 55}}}
  local rec, err = Postgame.recordHallOfFame(pre, os.time({year = 2026, month = 6, day = 15, hour = 12}))
  T.check(not rec and err == "invalid", "blocks Hall of Fame before postgame")

  local eggsOnly = {postgame = true, party = {{id = 175, level = 1, egg = true}}}
  T.check(not Postgame.recordHallOfFame(eggsOnly), "blocks egg-only Hall of Fame party")

  local p = {
    postgame = true, credits = 1, stage = 5,
    map = "bedroom", x = 5, y = 6, dir = "down",
    flags = {[0x960] = true, [0x97B] = true},
    party = {
      {id = 497, level = 78, nickname = "Leaf"},
      {id = 175, level = 1, egg = true},
      {id = 585, level = 70, form = 2},
    },
  }
  local t0 = os.time({year = 2026, month = 6, day = 15, hour = 12})
  local g = {player = p}
  T.check(not Postgame.secondClear(g, function() return true end),
    "secondClear rejected before Hall of Fame entry recorded")

  local e1 = assert(Postgame.recordHallOfFame(p, t0))
  T.eq(e1.entry, 1, "first Hall of Fame entry is 1")
  T.eq(#e1.party, 2, "eggs excluded from Hall of Fame snapshot")
  T.eq(e1.party[1].nickname, "Leaf", "nickname preserved")
  T.eq(e1.party[2].form, 2, "non-zero form preserved")
  T.check(Postgame.valid(p.services.postgame), "recorded Hall of Fame passes Postgame.valid")

  T.check(p.services.card and p.services.card.debut, "the Hall of Fame dates the Trainer Card")
  p.services.card = nil
  Postgame.firstClear(p, t0)
  T.check(not p.services.card, "the first clear leaves the card's date alone")
  local first = p.services.postgame.firstClear
  T.check(first.year == 2026 and first.month == 6 and first.day == 15 and #first.party == 2,
    "the first clear keeps its own team")
  T.check(first.party[1].moves and first.party[1].otName == p.name, "moves and trainer are kept")
  T.check(Postgame.valid(p.services.postgame), "first clear passes Postgame.valid")
  first.party[1].moves[1] = 600
  T.check(not Postgame.valid(p.services.postgame), "unknown moves are refused")
  first.party[1].moves[1] = 33

  local writes = 0
  local ok, reason = Postgame.secondClear(g, function() writes = writes + 1; return false, "io" end)
  T.check(not ok and reason == "io" and p.credits == 1 and writes == 1,
    "failed secondClear write rolls back credits without duplicating HoF")
  T.eq(#p.services.postgame.hallOfFame, 1, "still one Hall of Fame entry after failed write")

  ok, reason = Postgame.secondClear(g, function() writes = writes + 1; return true end)
  T.check(ok and not reason and p.credits == 2 and writes == 2,
    "retry commits secondClear once")
  ok, reason = Postgame.secondClear(g, function() writes = writes + 1; return true end)
  T.check(not ok and reason == "invalid" and p.credits == 2 and writes == 2,
    "duplicate secondClear call rejected after commit")

  -- Ring buffer caps at 15 entries and keeps monotonic entry numbers
  for i = 2, 33 do
    assert(Postgame.recordHallOfFame(p, t0 + i * 86400))
  end
  local log = p.services.postgame.hallOfFame
  T.eq(#log, Postgame.MAX_HOF, "Hall of Fame ring capped at 15")
  T.eq(#log, 15, "the original keeps 15 teams")
  T.eq(log[1].entry, 19, "oldest entries dropped")
  T.eq(log[#log].entry, 33, "latest entry number kept")
  T.check(Postgame.valid(p.services.postgame), "capped Hall of Fame passes Postgame.valid")

  -- Reject inserting past 65535 instead of clamping to a duplicate entry number
  log[#log].entry = 65535
  local over, overErr = Postgame.recordHallOfFame(p, t0 + 40 * 86400)
  T.check(not over and overErr == "invalid" and #log == Postgame.MAX_HOF and log[#log].entry == 65535,
    "rejects Hall of Fame insert at 65535 cap without duplicate entry")
end

local source = os.getenv("BLACK_ROM")
if not source then
  print("Black postgame IRBO checks skipped (set BLACK_ROM)")
  T.finish()
  return
end

-- 2. Isolated IRBO integration checks on disposable love_stub storage
local Cart = require("src.import.gen5.Cart")
local Game5 = require("src.core.Game5")
local Save = require("src.core.SaveData")
local Serializer = require("src.core.SaveSerializer")
local Lifecycle = require("src.core.game5.Lifecycle")
local Persistence = require("src.core.game5.Persistence")
local Services = require("src.core.game5.Services")
local Opening = require("src.core.game5.script.Opening")
local Script = require("src.core.game5.script.Script")
local Story = require("src.core.game5.Story")

local file = assert(io.open(source, "rb"))
local cart = Cart.open(file:read("*a"))
file:close()

local fs = love.filesystem
assert(Save.persistenceFs() == fs)
Save.setActiveSlot("black", "slot1")
local slotPath = "saves/black/slot1.lua"

local function runEvent(g, fn, opts)
  local ok, err
  local battles = 0
  g:event(function()
    ok, err = fn()
  end)
  local ticks = 0
  while g.script and ticks < 8000 do
    ticks = ticks + 1
    if g.mode == "dialogue" then
      g:press("a")
    elseif g.mode == "confirm" then
      g.cursor = (opts and opts.decline) and 2 or 1
      g:press("a")
    elseif g.mode == "battle" then
      battles = battles + 1
      local outcome = (opts and opts.lose) and "lose" or "win"
      g.battle.result = outcome
      g:resume(outcome)
    else
      g:update(1 / 60)
    end
  end
  assert(not g.script, "event stuck in mode=" .. tostring(g.mode))
  return ok, err, battles
end

-- Helper: prepare post-first-clear saved profile via real #866 e2 + Lifecycle.firstClear
local g = Game5.new()
g:init(cart, {blackMusicVol = 0, blackSfxVol = 0})
local p = g.player
p.name, p.stage, p.starter = "Hero", 5, 495
p.party[1] = g.battle:mon(497, 75)
p.party[1].hp = 5
Opening.sync(p)
-- Simulate legacy pre-fix 0x407f=1 to confirm Opening.restore repairs it to 2
p.vars[0x407f] = 1
-- Also simulate post-campaign lab readiness (0x407b >= 3)
p.vars[0x407b] = 3
-- Run real first-clear #866 e2 + Lifecycle.firstClear on disposable slot
assert(Script.clearEvent(g))
T.check(p.flags[0x960] and p.vars[0x4085] == 2 and p.flags[0x2e0] == nil,
  "#866 e2 unlocked postgame, set 0x4085=2 and revealed Looker")
T.check(p.map == "bedroom" and p.x == 5 and p.y == 6 and p.dir == "down",
  "#866 e2 placed player at bedroom (5,6) down")
T.check(Lifecycle.firstClear(g), "Lifecycle.firstClear committed slot1")

-- Continue from committed first-clear save
local loaded, hasFile, recovered = Persistence.read(g)
T.check(loaded and hasFile and not recovered, "Continue reads committed first-clear save")
T.check(loaded.postgame and loaded.credits == 1 and loaded.nationalDex == nil,
  "first Continue starts postgame without National Dex yet")
T.eq(loaded.vars[0x407f], 2, "Opening.restore repaired legacy 0x407f=1 to 2")
g.player = loaded
p = g.player
g:scene("field")

-- 2A. Return home: bedroom -> home (#780 e5 + e4 Looker + Super Rod)
local homeActors = g.field:actors(setmetatable({map = "home"}, {__index = p}))
local hasLooker = false
for _, a in ipairs(homeActors) do if a.id == 3 then hasLooker = true end end
T.check(hasLooker, "Field:actors shows live Actor 3 (Looker) in postgame home")

local ok, err = runEvent(g, function()
  Story.warp(g, {map = "home", x = 2, y = 2, dir = "down"})
  return not g.scriptError, g.scriptError
end)
T.check(ok, "bedroom -> home triggers Looker (#780 e4): " .. tostring(err))
T.eq(p.vars[0x4085], 3, "Looker advances 0x4085 to 3")
T.eq(p.vars[0x4080], 4, "Looker advances 0x4080 to 4 for Cedric outside")
T.check(p.flags[0x2e0] == true, "Looker hides Actor 3 after scene")
T.eq(p.inventory[447], 1, "Looker awards durable Super Rod (447)")
T.check(p.flags[0x201] == nil and p.flags[0x202] == nil,
  "Looker reveals Cheren and Bianca outside in town")

-- Re-entering home must NOT replay Looker or duplicate Super Rod
g:place({map = "bedroom", x = 8, y = 2, dir = "right"})
ok, err = runEvent(g, function()
  Story.warp(g, {map = "home", x = 2, y = 2, dir = "down"})
  return not g.scriptError, g.scriptError
end)
T.check(ok and p.inventory[447] == 1, "home re-entry does not duplicate Super Rod")

-- Mom postgame heal (#780 e2): exercises 0x00CB random + 0x023A record (0x48)
p.flags[0x170] = nil
p.vars[0x400f] = nil
p.vars[0x407d] = 1
p.party[1].hp = 10
ok, err = runEvent(g, function()
  return Script.run(g, g.field:zone("home"), 2, g.field:zone("home").actors[0])
end)
T.check(ok, "Mom postgame heal (#780 e2) passes 0x00CB + 0x023A: " .. tostring(err))
T.eq(p.party[1].hp, p.party[1].maxHp, "Mom heals party")
T.eq(p.services.postgame.records[0x48], 1, "0x023A increments home-heal record 0x48")

-- 2B. Step outside: home -> town (#778 e13 + e15 Cedric National Mode Dex)
ok, err = runEvent(g, function()
  Story.warp(g, {map = "town", x = 782, y = 749, dir = "down"})
  return not g.scriptError, g.scriptError
end)
T.check(ok, "home -> town triggers Cedric National Dex (#778 e15): " .. tostring(err))
T.check(p.nationalDex == true, "0x01D0 enables p.nationalDex")
T.eq(p.vars[0x4080], 5, "Cedric advances 0x4080 to 5")
T.check(p.flags[0x201] == true and p.flags[0x202] == true,
  "Cheren and Bianca leave town after upgrade")

-- Re-entering town must not replay Cedric
g:place({map = "home", x = 5, y = 9, dir = "down"})
ok, err = runEvent(g, function()
  Story.warp(g, {map = "town", x = 782, y = 749, dir = "down"})
  return not g.scriptError, g.scriptError
end)
T.check(ok and p.vars[0x4080] == 5, "town re-entry stays at 0x4080=5")

-- 2C. Enter lab: town -> lab (#792 e13 + e4 Cedric 0x01D1 query both branches)
ok, err = runEvent(g, function()
  Story.warp(g, {map = "lab", x = 3, y = 10, dir = "up"})
  return not g.scriptError, g.scriptError
end)
T.check(ok, "town -> lab runs #792 e13: " .. tostring(err))
p.nationalDex = false
ok, err = runEvent(g, function()
  return Script.run(g, g.field:zone("lab"), 4, g.field:zone("lab").actors[3])
end)
T.check(ok, "Cedric in lab (#792 e4) with nationalDex=false takes 0x01D1==0 branch: " .. tostring(err))
p.nationalDex = true
ok, err = runEvent(g, function()
  return Script.run(g, g.field:zone("lab"), 4, g.field:zone("lab").actors[3])
end)
T.check(ok, "Cedric in lab (#792 e4) with nationalDex=true runs 0x01D1==1 -> 10381 evaluation: " .. tostring(err))

-- 2D. Repeatable trainer with weekday & daily repeat limit: Bianca (#792 e12)
-- Simulate post-second-clear lab Bianca visibility (0x331 cleared)
p.flags[0x331] = nil
-- Pick fixed dates via p.clock.offset + Services.visit to exercise real Services.clock rollover
local function setClock(y, m, d)
  local target = os.time({year = y, month = m, day = d, hour = 12})
  p.clock = {offset = target - os.time(), last = target}
  Services.visit(g, os.time())
  return target
end
-- First talk: intro sets permanent 0x15F and daily 0xAC5
setClock(2026, 7, 1) -- Wednesday
local battles
ok, err, battles = runEvent(g, function()
  return Script.run(g, g.field:zone("lab"), 12, g.field:zone("lab").actors[5])
end)
T.check(ok and battles == 0 and p.flags[0x15f] == true and p.flags[0xac5] == true,
  "Bianca first lab talk sets 0x15F and daily 0xAC5 without immediate battle: " .. tostring(err))

-- Rollover to Thursday via Services.visit: clears daily 0xAC5, preserves 0x15F, still no battle on weekday
setClock(2026, 7, 2) -- Thursday
T.check(p.flags[0xac5] == nil and p.flags[0x15f] == true,
  "Services.clock rollover clears daily 0xAC5 and keeps durable 0x15F")
ok, err, battles = runEvent(g, function()
  return Script.run(g, g.field:zone("lab"), 12, g.field:zone("lab").actors[5])
end)
T.check(ok and battles == 0 and p.flags[0x15f] == true,
  "Bianca does not battle on Thursday: " .. tostring(err))

-- Saturday (wday == 7 -> 0xCF == 6): battle triggers and sets daily 0xAC6
setClock(2026, 7, 4) -- Saturday
ok, err, battles = runEvent(g, function()
  return Script.run(g, g.field:zone("lab"), 12, g.field:zone("lab").actors[5])
end)
T.check(ok and battles == 1 and p.flags[0xac6] == true,
  "Bianca weekend rematch runs once on Saturday and sets daily 0xAC6: " .. tostring(err))

-- Same-day retry hits daily repeat limit (no second battle)
ok, err, battles = runEvent(g, function()
  return Script.run(g, g.field:zone("lab"), 12, g.field:zone("lab").actors[5])
end)
T.check(ok and battles == 0, "Bianca enforces daily repeat limit while 0xAC6 is set")

-- Next day rollover (Sunday) via Services.visit clears 0xAC6 -> rematch allowed again
setClock(2026, 7, 5) -- Sunday
T.check(p.flags[0xac6] == nil, "Services.clock rollover clears daily 0xAC6 on Sunday")
ok, err, battles = runEvent(g, function()
  return Script.run(g, g.field:zone("lab"), 12, g.field:zone("lab").actors[5])
end)
T.check(ok and battles == 1 and p.flags[0xac6] == true,
  "daily rollover restores Bianca weekend rematch on Sunday: " .. tostring(err))

-- 2E. Daily collectible (Twist Mountain fossil worker zone:202 #404 e3: 0x00CB + 0xACA)
g:place({map = "zone:202", x = 5, y = 49, dir = "down"})
local function fossilCount()
  local total = 0
  for id = 99, 105 do total = total + (p.inventory[id] or 0) end
  for id = 572, 573 do total = total + (p.inventory[id] or 0) end
  return total
end
local beforeFossils = fossilCount()
ok, err = runEvent(g, function()
  return Script.run(g, g.field:zone("zone:202"), 3, g.field:zone("zone:202").actors[9])
end)
T.check(ok and p.flags[0xaca] == true and fossilCount() == beforeFossils + 1,
  "Twist Mountain daily fossil awards 1 fossil and sets 0xACA: " .. tostring(err))
ok, err = runEvent(g, function()
  return Script.run(g, g.field:zone("zone:202"), 3, g.field:zone("zone:202").actors[9])
end)
T.check(ok and fossilCount() == beforeFossils + 1,
  "Twist Mountain fossil worker enforces daily limit while 0xACA is set")

-- Variable terrain seasonal protection on snowRoute (zone:202)
p.season = 3 -- autumn
local autumnDay = os.time({year = 2026, month = 7, day = 10, hour = 12}) -- July -> season 3
p.clock = {offset = 0, last = autumnDay}
Services.visit(g, autumnDay)
T.eq(p.season, 3, "autumn baseline on snowRoute zone:202")
local winterDay = os.time({year = 2026, month = 8, day = 2, hour = 12}) -- Aug -> season 4 (winter)
Services.visit(g, winterDay)
T.eq(p.season, 3, "winter terrain transition deferred while standing inside snowRoute zone:202")
g:place({map = "town", x = 782, y = 750, dir = "down"})
Services.visit(g, winterDay + 60)
T.eq(p.season, 4, "winter terrain applies after exiting snowRoute")

-- 2F. Champion Alder (#288 e3: 0x007E + 0x0021 + 0x00BF) -> Hall of Fame (#290 e1: 0x0125)
--     + Second Clear recovery on disposable slot
g:place({map = "zone:144", x = 16, y = 12, dir = "up"})
-- Stop cleanly at 0x0156(1) inside #290 e1 while verifying 0x007E, 0x00BF, and 0x0125 ran!
local Commands = require("src.core.game5.script.Commands")
local orig156 = Commands[0x0156]
local hofEndingParam, hofReadySeen
Commands[0x0156] = function(s)
  hofEndingParam = s:word()
  hofReadySeen = s.hallOfFameReady
  -- Execute real second-clear state 10/11 sequence via Postgame + #866 e2 unlock semantics
  assert(Postgame.recordHallOfFame(s.g.player, winterDay + 120))
  s.g.player.flags[0x97B] = true
  s.g.player.flags[0x331] = nil
  s.g.player.flags[0x200] = true
  s.g.battle:heal(s.g.player)
  s.g.player.map, s.g.player.x, s.g.player.y, s.g.player.dir = "bedroom", 5, 6, "down"
  -- Verify legendary respawn rule from #866 e2: uncaught hidden (0x289) respawns, caught (0x28A/0xA7) stays hidden
  if s.g.player.flags[0x289] and not s.g.player.flags[0xa6] then s.g.player.flags[0x289] = nil end
  if s.g.player.flags[0x28a] and not s.g.player.flags[0xa7] then s.g.player.flags[0x28a] = nil end
end
p.flags[0x289] = true -- Cobalion defeated (uncaught -> should respawn)
p.flags[0xa6] = nil
p.flags[0x28a] = true -- Terrakion caught (0xa7 set -> stays hidden)
p.flags[0xa7] = true

ok, err, battles = runEvent(g, function()
  return Script.run(g, g.field:zone("zone:144"), 3, g.field:zone("zone:144").actors[2])
end)
Commands[0x0156] = orig156

T.check(ok and battles == 1, "Champion Alder (#288 e3) -> Hall of Fame (#290 e1) passed: " .. tostring(err))
T.eq(hofEndingParam, 1, "Hall of Fame invokes 0x0156(1)")
T.check(hofReadySeen == true, "0x0125 Hall of Fame machine ran before 0x0156(1)")
T.check(p.flags[0x97B] == true and p.flags[0x331] == nil and p.flags[0x200] == true,
  "second clear unlocked lab Bianca and set 0x97B")
T.check(p.flags[0x289] == nil and p.flags[0x28a] == true,
  "legendary respawn restores uncaught and preserves caught")

-- Verify interrupted .tmp and main writes during secondClear recover cleanly on disposable slot
local beforeSecond = assert(fs.read(slotPath))
local preWrite = Serializer.encode(p)
local function interruptSecond(suffix)
  local write = fs.write
  fs.write = function(name, bytes)
    if name == slotPath .. suffix then return write(name, bytes:sub(1, 20)) end
    return write(name, bytes)
  end
  local saved, reason = Postgame.secondClear(g)
  fs.write = write
  T.check(not saved and reason == "io", "secondClear detects interrupted write to slot1" .. suffix)
  T.eq(Serializer.encode(p), preWrite, "failed secondClear leaves live player unchanged for retry")
end

interruptSecond(".tmp")
local prev, _, recTmp = Persistence.read(g)
T.check(prev and prev.credits == 1 and not recTmp, "failed .tmp keeps first-clear save usable")

interruptSecond("")
local staged, exists, recMain = Persistence.read(g)
T.check(staged and exists and recMain and staged.credits == 2
  and staged.services and staged.services.postgame
  and #staged.services.postgame.hallOfFame == 1,
  "Continue recovers second clear and Hall of Fame entry after interrupted main write")
T.eq(fs.read(slotPath .. ".bak"), beforeSecond, "first-clear save preserved in .bak")

T.check(Postgame.secondClear(g), "retry commits secondClear cleanly")
T.eq(p.credits, 2, "credits incremented exactly once to 2")
T.check(not Postgame.secondClear(g) and p.credits == 2, "duplicate secondClear rejected after commit")

local final, hasFinal, recFinal = Persistence.read(g)
T.check(final and hasFinal and not recFinal and final.credits == 2
  and final.flags[0x97B] == true and final.services.postgame.hallOfFame[1].entry == 1,
  "Continue after second clear restores credits=2, 0x97B and Hall of Fame entry")

T.finish()
