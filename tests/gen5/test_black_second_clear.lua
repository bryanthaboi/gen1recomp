-- Prepared second-clear (0x0156 mode 1) integration checks from #290 e1.
-- Verifies IRBO ov10 0x0215F988 state order, strict preconditions, rollback
-- before commit, post-save playback resilience, real CreditsView playback,
-- 2nd and 3rd clears, and Continue recovery on disposable memory storage.
local source = os.getenv("BLACK_ROM")
if not source or source == "" then
  print("Black second clear skipped (set BLACK_ROM)")
  return
end
love = require("tests.love_stub")
love.audio = nil
local T = require("tests.harness").suite("Black second clear")
require("src.core.GameVersion").set("black")

local Cart = require("src.import.gen5.Cart")
local Game5 = require("src.core.Game5")
local Save = require("src.core.SaveData")
local Runtime = require("src.mods.Runtime")
local Lifecycle = require("src.core.game5.Lifecycle")
local Persistence = require("src.core.game5.Persistence")
local Credits = require("src.core.game5.Credits")
local Script = require("src.core.game5.script.Script")
local Opening = require("src.core.game5.script.Opening")
local Postgame = require("src.core.game5.script.Postgame")

local file = assert(io.open(source, "rb"))
local cart = Cart.open(file:read("*a"))
file:close()

local fs = love.filesystem
assert(Save.persistenceFs() == fs)

-- Part 1: Strict precondition guards and exact mode-1 state order / failure boundaries
do
  local field = require("src.core.game5.Field").new(cart)
  local zone = field:zone("zone:145")

  -- Direct 0x0156(1) guard checks without running 0x0125 or without postgame clear
  local Commands = require("src.core.game5.script.Commands")
  local function fakeScript(overrides)
    local p = {
      postgame = true, credits = 1, stage = 5,
      map = "zone:145", x = 8, y = 7, dir = "up",
      flags = {[0x960] = true}, vars = {},
      party = {{id = 497, level = 75}},
    }
    local s = {
      zone = {id = 145}, member = 290, at = 0xD5,
      hallOfFameReady = true, limit = {},
      g = {player = p, cart = cart, field = field},
      word = function() return 1 end,
    }
    for k, v in pairs(overrides or {}) do
      if k == "player" then
        for pk, pv in pairs(v) do p[pk] = pv end
      else s[k] = v end
    end
    return pcall(Commands[0x0156], s)
  end
  T.check(not fakeScript({hallOfFameReady = false}), "rejects mode 1 without 0x0125 readiness")
  T.check(not fakeScript({player = {postgame = false}}), "rejects mode 1 before postgame")
  T.check(not fakeScript({player = {credits = 0}}), "rejects mode 1 with credits==0")
  T.check(not fakeScript({player = {flags = {}}}), "rejects mode 1 without flag 0x960")
  T.check(not fakeScript({zone = {id = 144}}), "rejects mode 1 outside zone 145")
  T.check(not fakeScript({member = 288}), "rejects mode 1 outside script #290")

  -- Exact mode-1 order from real IRBO #290 e1 (0x0125 -> 0x0156 1) + real #866 e2
  local origLoad = Credits.load
  local origRecord = Postgame.recordHallOfFame
  local origSecond = Postgame.secondClear

  local function runOrder(failure, hadSecond)
    local mod = {probe = {v = 9}}
    local p = {
      map = "zone:145", x = 8, y = 16, dir = "up", stage = 5, name = "Hero", gender = "boy",
      flags = {[0x960] = true, [0x97B] = hadSecond or nil, [0x289] = true, [0x28a] = true, [0xa7] = true},
      vars = {}, modData = mod, postgame = true, credits = hadSecond and 2 or 1,
      party = {{id = 497, level = 78, hp = 10, maxHp = 220}},
      services = hadSecond and {
        visited = {}, claimed = {}, care = {}, objects = {},
        postgame = {hallOfFame = {{entry = 1, year = 2026, month = 12, day = 28,
          party = {{id = 497, level = 75}}}}},
      } or nil,
    }
    local events = {}
    local function mark(k) events[#events + 1] = k end
    local resources = {}
    local g = {
      cart = cart, field = field, player = p, time = 0,
      text = require("src.core.game5.Text").new(cart),
      battle = {heal = function() mark("heal"); p.party[1].hp = p.party[1].maxHp end},
    }
    function g:say() end
    function g:place(t) p.map, p.x, p.y, p.dir = t.map, t.x, t.y, t.dir end
    function Credits.load()
      mark("load")
      if failure == "load" then return nil, "missing test credits" end
      return resources
    end
    function Postgame.recordHallOfFame(pl)
      mark("hof")
      return origRecord(pl, os.time({year = 2026, month = 12, day = 29, hour = 12}))
    end
    local attempts = 0
    function Postgame.secondClear(game)
      T.check(game == g and p.map == "bedroom" and p.x == 5 and p.y == 6 and p.dir == "down"
        and p.flags[0x960] and p.flags[0x97B] and p.modData == mod,
        "state 11 save follows #866 e2 bedroom return and keeps modData")
      mark("write")
      attempts = attempts + 1
      if attempts == 1 then return false, "io" end
      return origSecond(game, function() return true end)
    end
    function g:ask()
      mark("ask")
      return failure ~= "save"
    end
    function g:playCredits(part, res)
      T.eq(res, resources, "single preflighted resource bundle")
      mark(part)
      if failure == part then return nil, "test playback error" end
      return true
    end

    local ok, err, committed
    local co = coroutine.create(function() return Script.run(g, zone, 1) end)
    function g:resume()
      local status
      status, ok, err, committed = coroutine.resume(co)
      assert(status, ok)
    end
    g:resume()
    local Scenes = require("src.core.game5.Scenes")
    local ticks = 0
    while coroutine.status(co) ~= "dead" and ticks < 600 do
      ticks = ticks + 1
      g.time = g.time + 1 / 60
      Scenes.update(g, 1 / 60)
    end
    T.eq(coroutine.status(co), "dead", err or "mode 1 script terminated")
    T.eq(p.modData, mod, "adopted modData identity preserved")

    local wantCredits = hadSecond and 3 or 2
    local wantEntries = hadSecond and 2 or 1
    if not failure then
      T.check(ok and p.credits == wantCredits and p.map == "bedroom"
        and p.flags[0x97B] == true and p.flags[0x289] == nil and p.flags[0x28a] == true
        and #p.services.postgame.hallOfFame == wantEntries,
        err or "clean second/third clear commit")
      if not hadSecond then
        T.check(p.flags[0x331] == nil and p.flags[0x200] == true, "2nd clear unlocks lab Bianca")
      end
    elseif failure == "credits" or failure == "end" then
      T.check(not ok and committed and tostring(err):find("0x0156", 1, true)
        and p.credits == wantCredits and p.map == "bedroom"
        and #p.services.postgame.hallOfFame == wantEntries,
        "post-save playback failure keeps committed state without duplicate HoF")
    else
      T.check(not ok and not committed and p.map == "zone:145"
        and p.credits == (hadSecond and 2 or 1)
        and (hadSecond and #p.services.postgame.hallOfFame == 1 or p.services == nil),
        "failure before commit rolls back Hall of Fame and #866 e2")
    end
    return table.concat(events, ",")
  end

  local pre = "load,hof,heal,write,ask"
  T.eq(runOrder("load"), "load", "preflight credits fails before HoF/return")
  T.eq(runOrder("save"), pre, "cancelled save retry rolls back before commit")
  T.eq(runOrder("credits"), pre .. ",write,credits", "credits failure after commit preserves save")
  T.eq(runOrder("end"), pre .. ",write,credits,end", "end failure after commit preserves save")
  T.eq(runOrder(nil, false), pre .. ",write,credits,end", "2nd clear exact state order (no demo/wait)")
  T.eq(runOrder(nil, true), pre .. ",write,credits,end", "3rd clear skips 0x00E4 cleanly")

  Credits.load = origLoad
  Postgame.recordHallOfFame = origRecord
  Postgame.secondClear = origSecond
end

-- Part 2: Real Game5 playback + real Persistence/Lifecycle + Continue recovery (2nd & 3rd clears)
do
  Save.setActiveSlot("black", "slot1")
  local slotPath = "saves/black/slot1.lua"

  local g = Game5.new()
  g:init(cart, {blackMusicVol = 0, blackSfxVol = 0})
  local p = g.player
  p.name, p.stage, p.starter = "Hero", 5, 495
  p.party[1] = g.battle:mon(497, 78)
  p.party[1].hp = 12
  p.party[2] = g.battle:mon(175, 1)
  p.party[2].egg = true
  Opening.sync(p)
  p.flags[0x960] = true
  p.flags[0x289] = true -- uncaught legendary -> should respawn via #866 e2
  p.flags[0x28a] = true -- caught legendary -> stays hidden
  p.flags[0xa7] = true
  p.flags[0x331] = true -- lab Bianca hidden until 2nd clear
  p.postgame = true
  p.credits = 1
  g:place({map = "zone:145", x = 8, y = 16, dir = "up"})

  g.mods = {game = g, events = Runtime.events, hooks = Runtime.hooks,
    modSave = {probe = {count = 11}}, migrations = {}}
  g.modStatus = {loaded = {{id = "probe", version = "1.0", api = 3}}}
  Lifecycle.enter(g, true)
  local modData = p.modData
  local playthroughId = p.meta.playthroughId
  T.check(Lifecycle.write(g), "baseline post-first-clear save written to slot1")
  local beforeSecond = assert(fs.read(slotPath))

  local function runHallOfFame(failOnce)
    local resOk, resErr, resCommitted
    local failedOnce = false
    local origWrite = fs.write
    if failOnce then
      fs.write = function(name, bytes)
        if not failedOnce and name == slotPath .. ".tmp" then
          failedOnce = true
          return origWrite(name, bytes:sub(1, 20))
        end
        return origWrite(name, bytes)
      end
    end

    g:event(function()
      resOk, resErr, resCommitted = Script.run(g, g.field:zone("zone:145"), 1)
    end)

    local ticks = 0
    local dismissedEnd = false
    while g.script and ticks < 20000 do
      ticks = ticks + 1
      if g.mode == "dialogue" then
        g:press("a")
      elseif g.mode == "confirm" then
        g.cursor = 1
        g:press("a")
      elseif g.mode == "credits" and g.credits and g.credits.part == "end"
          and g.credits.phase == "wait" and not dismissedEnd then
        dismissedEnd = true
        g:keypressed("z")
        g:keyreleased("z")
        g:step(1 / 60)
      else
        g:step(1 / 60)
      end
    end
    fs.write = origWrite
    T.check(not g.script, "Hall of Fame event completed (stuck mode=" .. tostring(g.mode) .. ")")
    return resOk, resErr, resCommitted, failedOnce, dismissedEnd
  end

  -- 2nd Clear: real #290 e1 -> 0x0125 -> 0x0156(1) -> #866 e2 -> retry .tmp -> real CreditsView -> End
  local ok, err, _, retried, dismissed = runHallOfFame(true)
  T.check(ok and retried and dismissed, "real 2nd clear with retry and real playback PASS: " .. tostring(err))
  T.check(not g.credits and not g.creditsView and g:quickSaveAllowed(),
    "playback cleaned up and controls restored")
  T.check(p.map == "bedroom" and p.x == 5 and p.y == 6 and p.dir == "down",
    "live player returned to bedroom (5,6) down")
  T.eq(p.party[1].hp, p.party[1].maxHp, "#866 e2 healed party")
  T.eq(p.credits, 2, "credits incremented to 2")
  T.check(p.flags[0x97B] == true and p.flags[0x331] == nil and p.flags[0x200] == true,
    "2nd clear unlocked lab Bianca and set 0x97B")
  T.check(p.flags[0x289] == nil and p.flags[0x28a] == true,
    "uncaught legendary respawned, caught legendary stayed hidden")
  T.eq(#p.services.postgame.hallOfFame, 1, "one Hall of Fame entry recorded (no duplicate on retry)")
  T.eq(#p.services.postgame.hallOfFame[1].party, 1, "egg excluded from Hall of Fame record")
  T.eq(p.services.postgame.hallOfFame[1].entry, 1, "entry number 1")
  T.check(p.modData == modData and g.mods.modSave == modData, "adopted modData preserved")
  T.eq(fs.read(slotPath .. ".bak"), beforeSecond, "previous save preserved in backup")

  -- Continue after 2nd clear restores committed save cleanly and blocks duplicate commit
  local q, hasFile, recovered = Persistence.read(g)
  T.check(q and hasFile and not recovered, "Continue reads committed 2nd clear save")
  T.check(q.map == "bedroom" and q.x == 5 and q.y == 6 and q.dir == "down"
    and q.postgame == true and q.credits == 2,
    "Continue matches live committed location and clear count")
  T.same(q.flags, p.flags, "Continue matches committed flags")
  T.same(q.vars, p.vars, "Continue matches committed vars")
  T.same(q.services.postgame, p.services.postgame, "Continue matches committed Hall of Fame")
  T.check(not q.services.objects["zone:145"], "zone 145 ceremony pose cleared before save")
  T.check(q.modData.probe.count == 11 and q.meta.playthroughId == playthroughId,
    "Continue preserves modData and playthroughId")
  g.player = q
  p = g.player
  g:scene("field")
  T.check(not Postgame.secondClear(g) and p.credits == 2,
    "Continue cannot issue a duplicate secondClear")

  -- 3rd Clear: #866 e2 skips 0x00E4 cleanly, increments credits to 3, appends HoF entry 2
  g:place({map = "zone:145", x = 8, y = 16, dir = "up"})
  ok, err, _, _, dismissed = runHallOfFame(false)
  T.check(ok and dismissed, "real 3rd clear PASS: " .. tostring(err))
  T.eq(p.credits, 3, "credits incremented to 3")
  T.eq(#p.services.postgame.hallOfFame, 2, "two Hall of Fame entries after 3rd clear")
  T.eq(p.services.postgame.hallOfFame[2].entry, 2, "entry number 2")

  local r, hasThird, recThird = Persistence.read(g)
  T.check(r and hasThird and not recThird and r.credits == 3
    and r.map == "bedroom" and r.x == 5 and r.y == 6 and r.dir == "down"
    and #r.services.postgame.hallOfFame == 2 and r.services.postgame.hallOfFame[2].entry == 2,
    "Continue after 3rd clear restores credits=3 and both Hall of Fame entries")
end

T.finish()
