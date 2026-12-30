-- Verify Nimbasa Gym (zone 63) coaster stations, switch routing, trainer gates,
-- safe ride transitions, persistence validation and error rejection against IRBO.
local T = require("tests.harness")
local Coaster = require("src.core.game5.field.Coaster")
local Field = require("src.core.game5.Field")
local Cart = require("src.import.gen5.Cart")
local Script = require("src.core.game5.script.Script")
local Scenes = require("src.core.game5.Scenes")
local Text = require("src.core.game5.Text")
local Profile = require("src.core.game5.Profile")
local Battle = require("src.core.game5.Battle")

local path = os.getenv("BLACK_ROM")
if not path then
  print("Black coaster skipped (set BLACK_ROM)")
  return
end

local f = assert(io.open(path, "rb"))
local cart = Cart.open(f:read("*a"))
f:close()

local field = Field.new(cart)
local battle = Battle.new(cart)
local z = assert(field:zone("zone:63"))
local data = assert(Coaster.load(field))

-- 1. Verify all 9 stations, 4 tracks, switch triggers and boarding directions.
local expectedStations = {
  [0] = {14, 39, 0}, [1] = {22, 39, 0}, [2] = {16, 27, 0},
  [3] = {16, 15, 1}, [4] = {41, 40, 1}, [5] = {49, 40, 2},
  [6] = {34, 8,  2}, [7] = {22, 8,  3}, [8] = {5,  39, 3},
}
for id = 0, 8 do
  local e = expectedStations[id]
  local st = data.stations[id]
  T.check(st ~= nil, "station " .. id .. " present")
  T.eq(st.x, e[1], "station " .. id .. " x")
  T.eq(st.y, e[2], "station " .. id .. " y")
  T.eq(st.track, e[3], "station " .. id .. " track")
  T.eq(Coaster.stationAt(field, e[1], e[2]), st, "stationAt lookup " .. id)
end
T.eq(Coaster.stationAt(field, 14, 40), nil, "non-station platform tile")

-- 2. Verify persistence validation rejects malformed shapes.
T.eq(Coaster.valid({switches = {0, 0, 0, 0}, trainers = {false, false}}), true, "valid initial state")
T.eq(Coaster.valid({switches = {1, 0, 1, 1}, trainers = {true, true}}), true, "valid progressed state")
T.eq(Coaster.valid(nil), false, "reject nil")
T.eq(Coaster.valid({switches = {0, 0, 0}, trainers = {false, false}}), false, "reject short switches")
T.eq(Coaster.valid({switches = {0, 0, 0, 2}, trainers = {false, false}}), false, "reject switch value 2")
T.eq(Coaster.valid({switches = {0, 0, 0, 0}, trainers = {false}}), false, "reject short trainers")
T.eq(Coaster.valid({switches = {0, 0, 0, 0}, trainers = {1, false}}), false, "reject non-bool trainer")
T.eq(Coaster.valid({switches = {0, 0, 0, 0}, trainers = {false, false}, extra = 1}), false, "reject extra key")

-- 3. Set up isolated coroutine host with real Script.enter/Script.run and battle capture.
local function newSession()
  local p = Profile.new()
  p.name, p.stage, p.starter, p.map, p.x, p.y, p.dir = "A", 5, 495, "zone:63", 14, 44, "up"
  p.party[1] = battle:mon(495, 35)
  p.seen["495"] = true
  local g = {
    time = 0,
    mode = "field",
    cart = cart,
    field = field,
    battle = battle,
    text = Text.new(cart),
    player = p,
    opponents = {},
    sfx = {},
    audio = {
      effect = function(_, id) end,
      stopEffect = function() end,
      effectPlaying = function() return false end,
      fanfare = function() end,
      fanfarePlaying = function() return false end,
    },
    say = function(self) self.mode = "dialogue"; coroutine.yield() end,
    music = function() end,
    notice = function(self, msg) self.lastNotice = msg end,
    place = function(self, target)
      self.player.map, self.player.x, self.player.y, self.player.dir =
        target.map, target.x, target.y, target.dir or self.player.dir
    end,
    fight = function(self, _, opts)
      self.opponents[#self.opponents + 1] = opts.trainerId
      return self.battleOutcome or "win"
    end,
  }
  function g.audio:effect(id) g.sfx[#g.sfx + 1] = id end
  function g:resume(answer)
    local ok, err = coroutine.resume(self.script, answer)
    assert(ok, err)
    if coroutine.status(self.script) == "dead" then
      self.script = nil
      self.mode = "field"
    end
  end
  function g:run(fn, ...)
    local args = {...}
    local r1, r2
    local sawActive, sawSaveBlocked, sawMidPose = false, false, false
    self.script = coroutine.create(function() r1, r2 = fn(unpack(args)) end)
    self:resume()
    for _ = 1, 600 do
      if not self.script then break end
      if Coaster.active(self) then
        sawActive = true
        if not Coaster.saveAllowed(self) then sawSaveBlocked = true end
        local pose = Coaster.ridePose(self.field, self.time)
        if pose and pose.progress > 0 and pose.progress < 1 then sawMidPose = true end
      end
      if Scenes.active(self.mode) then
        self.time = self.time + 1 / 60
        -- Verify coaster mode cannot be prematurely skipped via skip=true!
        Scenes.update(self, 1 / 60, self.mode == "coaster")
      else
        self:resume()
      end
    end
    assert(not self.script, "coroutine did not complete")
    return r1, r2, {active = sawActive, saveBlocked = sawSaveBlocked, midPose = sawMidPose}
  end
  return g
end

local g = newSession()
local p = g.player

-- 4. Verify 0x17f zero-preservation and no writes to 0x400b..0x400e!
p.services = {visited = {}, claimed = {}, care = {}, objects = {},
  coaster = {switches = {1, 0, 0, 0}, trainers = {true, false}}}
local ok, err = g:run(Script.enter, g, z)
T.check(ok, err or "zone 63 entry with pre-existing state")
T.eq(p.services.coaster.trainers[1], true, "0x17f zero operand preserves trainer 1 true")
T.eq(p.services.coaster.trainers[2], false, "0x17f zero operand preserves trainer 2 false")
T.eq(p.services.coaster.switches[1], 1, "0x17f preserves persisted switches")
for i = 0, 3 do T.eq(p.vars[0x400b + i], nil, "0x17f does not write 0x400" .. string.format("%x", 0xb + i)) end

-- Fresh session from entrance to Elesa and return!
g = newSession()
p = g.player
ok, err = g:run(Script.enter, g, z)
T.check(ok, err or "fresh zone 63 entry")
T.check(Coaster.valid(p.services.coaster), "initialized coaster state valid")
T.check(Profile.valid(p, field, battle), "fresh entry profile valid")

-- Non-station and wrong facing direction rejected cleanly.
p.x, p.y = 14, 40
T.eq(Coaster.canBoard(field, p, "up"), false, "cannot board off station")
p.x, p.y = 14, 39
T.eq(Coaster.canBoard(field, p, "up"), true, "can board on station 0 facing up")
T.eq(Coaster.canBoard(field, p, "down"), false, "cannot board facing down")
T.eq(Coaster.canBoard(field, {map = "zone:64", x = 14, y = 39}, "up"), false, "other zones rejected")

-- Disconnected stations explicitly rejected before switches are flipped!
for _, closed in ipairs({{16, 27, "st2 sw0=0"}, {16, 15, "st3 sw1=0"}, {49, 40, "st5 sw2=0"}, {22, 8, "st7 sw3=0"}}) do
  p.x, p.y = closed[1], closed[2]
  local plan, reason = Coaster.route(field, p)
  T.eq(plan, nil, closed[3] .. " rejected")
  T.eq(reason, "closed", closed[3] .. " reason=closed")
end

-- Ride Track 0: Station 0 (14,39) -> Station 1 (22,39) with unsafe transition locks checked!
p.x, p.y, p.dir = 14, 39, "up"
local rode, dest, meta = g:run(Coaster.board, g)
T.eq(rode, true, "ride 0->1 succeeds")
T.eq(dest.id, 1, "arrived station 1")
T.eq(p.x, 22, "player x at station 1")
T.eq(p.y, 39, "player y at station 1")
T.eq(p.dir, "down", "disembark faces down")
T.check(meta.active and meta.saveBlocked and meta.midPose, "ride locked movement/saving and animated")
T.eq(Coaster.active(g), false, "ride state cleared after arrival")
T.eq(Coaster.saveAllowed(g), true, "saving re-enabled on platform")
T.check(Profile.valid(p, field, battle), "post-ride profile valid")

-- Return ride before Switch 0: Station 1 (22,39) -> Station 0 (14,39) and back!
rode, dest = g:run(Coaster.board, g)
T.eq(rode, true, "return 1->0 succeeds")
T.eq(dest.id, 0, "returned station 0")
T.eq(p.x, 14, "returned x=14")
rode, dest = g:run(Coaster.board, g)
T.eq(rode, true, "ride 0->1 again")
T.eq(dest.id, 1, "back at station 1")

-- Step on Switch 0 (29,33) via real trigger script e3 -> toggles sw0 to 1 (and leaves 0x400b==0!)
local function triggerSwitch(x, y)
  p.x, p.y = x, y
  local trig = assert(field:triggerAt(p, x, y), ("switch trigger at %d,%d"):format(x, y))
  local sok, serr = g:run(Script.run, g, z, trig.script, trig)
  T.check(sok, serr or ("switch script at %d,%d"):format(x, y))
end

triggerSwitch(29, 33)
T.eq(Coaster.switchState(p, 0), 1, "sw0 toggled to 1")
T.eq(p.vars[0x400b], nil, "0x400b untouched so switch remains re-triggerable")

-- Verify Station 0 is now disconnected while Station 1 -> Station 2 (16,27) works!
p.x, p.y = 14, 39
local plan, reason = Coaster.route(field, p)
T.eq(plan, nil, "st0 disconnected when sw0=1")
T.eq(reason, "closed", "st0 closed reason")

p.x, p.y = 22, 39
rode, dest = g:run(Coaster.board, g)
T.eq(rode, true, "ride 1->2 succeeds")
T.eq(dest.id, 2, "arrived station 2 (16,27)")
T.eq(p.x, 16, "station 2 x")
T.eq(p.y, 27, "station 2 y")

-- Verify return path 2->1 and toggling Switch 0 back to 0 to return to entrance!
rode, dest = g:run(Coaster.board, g)
T.eq(dest.id, 1, "return 2->1")
triggerSwitch(29, 33)
T.eq(Coaster.switchState(p, 0), 0, "sw0 toggled back to 0")
p.x, p.y = 22, 39
rode, dest = g:run(Coaster.board, g)
T.eq(dest.id, 0, "can return to entrance 1->0 after toggling sw0 back")
-- Go back to Platform 2
rode, dest = g:run(Coaster.board, g)
triggerSwitch(29, 33)
p.x, p.y = 22, 39
rode, dest = g:run(Coaster.board, g)
T.eq(dest.id, 2, "back on Platform 2")

-- Switch 1 (13,16) enables Track 1 (3<->4), but Trainer 67 gates first boarding at Station 3 (16,15)!
triggerSwitch(13, 16)
T.eq(Coaster.switchState(p, 1), 1, "sw1 toggled to 1")
p.x, p.y = 16, 15
plan = assert(Coaster.route(field, p))
T.eq(plan.kind, "trainer", "track 1 first boarding triggers trainer 67 gate")
T.eq(plan.slot, 1, "trainer slot 1")

-- Losing trainer 67 blacks out and preserves the gate on re-entry (cannot bypass!).
g.battleOutcome = "lose"
p.x, p.y = 16, 15
g:run(Coaster.board, g)
T.eq(p.map, "home", "defeat triggers blackout")
p.map, p.x, p.y, p.dir = "zone:63", 14, 44, "up"
local reOk, reErr = g:run(Script.enter, g, z)
T.check(reOk, reErr or "re-enter zone 63 after trainer 67 defeat")
T.eq(Coaster.trainerDefeated(p, 1), false, "loss preserves trainer 1 gate across re-entry")
T.eq(Coaster.switchState(p, 1), 1, "re-entry preserves switch 1 state")
p.x, p.y = 16, 15
plan = assert(Coaster.route(field, p))
T.eq(plan.kind, "trainer", "still gated after loss and re-entry")

-- Defeating trainer 67 clears slot 1 via 0x181(1) + flag 0x74; next board rides 3->4 (41,40)!
g.battleOutcome = "win"
p.x, p.y = 16, 15
local bOk, bKind = g:run(Coaster.board, g)
T.eq(bOk, true, "trainer 67 encounter completed")
T.eq(bKind, "trainer", "returned trainer kind")
T.check(p.flags[0x74] and Coaster.trainerDefeated(p, 1), "trainer 67 cleared via flag 0x74 + 0x181(1)")

p.x, p.y = 16, 15
rode, dest = g:run(Coaster.board, g)
T.eq(rode, true, "ride 3->4 after trainer 67")
T.eq(dest.id, 4, "arrived station 4 (41,40)")
T.eq(p.x, 41, "station 4 x")
T.eq(p.y, 40, "station 4 y")

-- Verify closed-loop return when boarding Station 4 with sw1 toggled back to 0 (dest -1 -> loops to 4).
p.services.coaster.switches[2] = 0
local loopPlan = assert(Coaster.route(field, p))
T.eq(loopPlan.kind, "ride", "closed loop is a valid ride")
T.eq(loopPlan.looped, true, "looped=true for -1 pair")
T.eq(loopPlan.to.id, 4, "loops back to station 4 safely")
p.services.coaster.switches[2] = 1

-- Switch 2 (46,41) enables Track 2 (5<->6), gated by Trainer 69 at Station 5 (49,40)!
triggerSwitch(46, 41)
T.eq(Coaster.switchState(p, 2), 1, "sw2 toggled to 1")
p.x, p.y = 49, 40
plan = assert(Coaster.route(field, p))
T.eq(plan.kind, "trainer", "track 2 first boarding triggers trainer 69 gate")
T.eq(plan.slot, 2, "trainer slot 2")

bOk, bKind = g:run(Coaster.board, g)
T.eq(bOk, true, "trainer 69 encounter completed")
T.check(p.flags[0x75] and Coaster.trainerDefeated(p, 2), "trainer 69 cleared via flag 0x75 + 0x181(2)")

p.x, p.y = 49, 40
rode, dest = g:run(Coaster.board, g)
T.eq(rode, true, "ride 5->6 after trainer 69")
T.eq(dest.id, 6, "arrived station 6 (34,8) on Elesa platform")
T.eq(p.x, 34, "station 6 x")
T.eq(p.y, 8, "station 6 y")
T.check(Profile.valid(p, field, battle), "Elesa platform profile valid")

-- Switch 3 (25,9) enables Track 3 express return: Station 7 (22,8) <-> Station 8 (5,39)!
triggerSwitch(25, 9)
T.eq(Coaster.switchState(p, 3), 1, "sw3 toggled to 1")
p.x, p.y = 22, 8
rode, dest = g:run(Coaster.board, g)
T.eq(rode, true, "ride 7->8 express return")
T.eq(dest.id, 8, "arrived station 8 (5,39) on entrance platform")
T.eq(p.x, 5, "station 8 x")
T.eq(p.y, 39, "station 8 y")

-- Express return works in reverse too (8->7 back to Elesa)!
rode, dest = g:run(Coaster.board, g)
T.eq(rode, true, "ride 8->7 back to Elesa")
T.eq(dest.id, 7, "arrived station 7 (22,8)")

-- Cars snapshot for rendering
local cars = assert(Coaster.cars(field, p))
T.eq(#cars, 4, "4 track car snapshots")
T.eq(cars[2].trainerPending, false, "track 1 trainer cleared in snapshot")
T.eq(cars[3].trainerPending, false, "track 2 trainer cleared in snapshot")

-- 5. Async 0x180 unequal completion (index+4 vs index+8), single toggle, and cancel/error cleanup!
do
  local ag = newSession()
  local ap = ag.player
  local ok2, err2 = ag:run(Script.enter, ag, z)
  T.check(ok2, err2 or "async test entry")
  -- Channel 4 finishes on tick 1; channel 8 finishes on tick 3.
  local ticks = 0
  local animState = {}
  ag.field.coasterAnimDone = function(animId) return animState[animId] == true end
  local trig = assert(field:triggerAt(ap, 29, 33), "switch 0 trigger")
  local swOk, swErr
  ag.script = coroutine.create(function() swOk, swErr = Script.run(ag, z, trig.script, trig) end)
  ag:resume()
  -- After phase 0 start: sound 0x689 played, pending active, save blocked, NOT toggled yet!
  T.eq(ag.sfx[#ag.sfx], 0x689, "0x180 plays 0x689 switch SFX")
  T.check(ag.field.coasterSwitch ~= nil, "pending switch active while both channels incomplete")
  T.eq(Coaster.active(ag), true, "active during async switch")
  T.eq(Coaster.saveAllowed(ag), false, "save disabled during async switch")
  T.eq(Coaster.switchState(ap, 0), 0, "not toggled when neither channel complete")

  -- Complete channel 4 (index+4) ONLY -> Scenes.update skip=true ignored, tick polls once and STILL waits!
  animState[4] = true
  Scenes.update(ag, 1 / 60, true)
  T.check(ag.field.coasterSwitch ~= nil, "skip=true cannot advance or skip pending switch")
  Scenes.update(ag, 1 / 60, false)
  T.check(ag.field.coasterSwitch ~= nil, "still waiting when only channel index+4 complete")
  T.eq(Coaster.switchState(ap, 0), 0, "still not toggled on single channel completion")

  -- Complete channel 8 (index+8) -> tick polls once, toggles ONCE and clears pending state!
  animState[8] = true
  Scenes.update(ag, 1 / 60, false)
  for _ = 1, 20 do if not ag.script then break end; ag:resume() end
  T.check(swOk, swErr or "unequal-completion 0x180 finishes cleanly")
  T.eq(Coaster.switchState(ap, 0), 1, "toggled exactly once after both channels complete")
  T.eq(ag.field.coasterSwitch, nil, "pending switch cleared")
  T.eq(Coaster.saveAllowed(ag), true, "save re-enabled after switch")
  -- Extra poll after completion is a no-op (never double-toggles!)
  T.eq(Coaster.pollSwitch(ag, true, true), true, "extra poll no-op")
  T.eq(Coaster.switchState(ap, 0), 1, "no double toggle")

  -- Cancel/error mid-switch leaves NO pending state and does NOT toggle!
  animState = {}
  local cOk, cErr
  ag.script = coroutine.create(function() cOk, cErr = Script.run(ag, z, trig.script, trig) end)
  ag:resume()
  T.check(ag.field.coasterSwitch ~= nil, "pending switch active before cancel")
  ag:resume("cancel")
  for _ = 1, 10 do if not ag.script then break end; ag:resume() end
  T.eq(cOk, nil, "cancelled 0x180 fails script cleanly")
  T.eq(ag.field.coasterSwitch, nil, "cancel leaves no pending state")
  T.eq(Coaster.switchState(ap, 0), 1, "cancel does not toggle switch")
  ag.field.coasterAnimDone = nil
end

-- 6. Damaged zone 63 script fails safely without bypassing switches.
local badCart = {
  archive = function(_, pth) return cart:archive(pth) end,
  member = function(_, pth, idx)
    if pth == "a/0/5/7" and idx == z.script then return string.rep("\0", 32) end
    return cart:member(pth, idx)
  end,
}
local badField = Field.new(badCart)
local dData, dErr = Coaster.load(badField)
T.eq(dData, nil, "damaged zone 63 rejected")
T.eq(dErr, "Missing or damaged Nimbasa Gym coaster data.", "clear error message")
local badPlan, badReason = Coaster.route(badField, {map = "zone:63", x = 14, y = 39})
T.eq(badPlan, nil, "damaged data blocks boarding")
T.eq(badReason, "Missing or damaged Nimbasa Gym coaster data.", "propagates error reason")

T.finish("Black coaster")
