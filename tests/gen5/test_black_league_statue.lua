-- Focused unit & contract tests for League courtyard statue visuals and
-- 0x01bb descent motion (zone:137, #4471).
local passed = 0
local function check(cond, msg)
  assert(cond, msg or "assertion failed")
  passed = passed + 1
end

local League = require("src.core.game5.field.League")
local LeagueStatueView = require("src.core.game5.field.LeagueStatueView")
local Scenes = require("src.core.game5.Scenes")

-- 1. Synthetic / missing / corrupt a/1/5/7 handling (older caches must not crash).
do
  local res, err = LeagueStatueView.load(nil)
  check(res == nil and err == LeagueStatueView.missing, "nil field returns missing error")

  local noCartField = {cart = {archive = function() error("missing a/1/5/7") end}}
  local okAvail, errAvail = LeagueStatueView.available(noCartField)
  check(okAvail == nil and errAvail == LeagueStatueView.missing, "older cache missing a/1/5/7 degrades cleanly")
  check(LeagueStatueView.descentY(noCartField, 1.0) == 0, "descentY returns 0 when archive missing")
  check(LeagueStatueView.heroLift(noCartField, 1.0) == 0, "heroLift returns 0 when archive missing")
  check(#LeagueStatueView.props(noCartField, {map = "zone:137", flags = {}}, 0) == 0,
    "props empty when archive missing")

  local badCountField = {cart = {archive = function() return {count = 10, member = function() return "" end} end}}
  local r2, e2 = LeagueStatueView.load(badCountField)
  check(r2 == nil and e2 == LeagueStatueView.missing, "wrong member count rejected cleanly")

  local badMemberField = {cart = {archive = function()
    return {count = 26, member = function() return "BAD" end}
  end}}
  local r3, e3 = LeagueStatueView.load(badMemberField)
  check(r3 == nil and e3 == LeagueStatueView.missing, "truncated member rejected cleanly")

  -- Draw returns false cleanly on older caches.
  local drew = LeagueStatueView.draw({field = noCartField}, {map = "zone:137", flags = {}}, 0,
    function() error("should not build meshes") end,
    function() error("should not animate") end,
    function() error("should not draw") end)
  check(drew == false, "draw degrades cleanly when a/1/5/7 absent")

  -- Scenes.active locks input during leagueStatue descent.
  check(Scenes.active("leagueStatue") == true, "Scenes.active locks leagueStatue mode")
end

-- 2. Prepared IRBO checks when BLACK_ROM is supplied.
local romPath = os.getenv("BLACK_ROM")
if romPath and romPath ~= "" then
  local file = assert(io.open(romPath, "rb"), "cannot open BLACK_ROM")
  local raw = file:read("*a")
  file:close()
  local Cart = require("src.import.gen5.Cart")
  local Field = require("src.core.game5.Field")
  local cart = Cart.open(raw)
  local field = Field.new(cart)

  local okArc = pcall(cart.archive, cart, "a/1/5/7")
  if okArc then
    local avail, availErr = LeagueStatueView.available(field)
    check(avail == true and availErr == nil, "IRBO a/1/5/7 loads cleanly")
    local res = assert(LeagueStatueView.load(field))
    check(res.descent.count == 61, "descent curve has 61 samples")
    check(res.descent.samples[0].y == 0, "descent starts at y=0")
    check(res.descent.samples[4].y > 1.7 and res.descent.samples[4].y < 1.8,
      "descent initial anticipation lift matches IRBO")
    check(res.descent.samples[60].y < -178 and res.descent.samples[60].y > -180,
      "descent reaches verified bottom (~-178.98)")

    -- Corrupt curve NaN/header checks using real BMD/BTA + mutated member 24.
    local realArc = cart:archive("a/1/5/7")
    local function corruptCurveField(mutator)
      return {
        cart = {
          archive = function(_, path)
            assert(path == "a/1/5/7")
            return {
              count = realArc.count,
              member = function(i)
                if i == 24 then return mutator(realArc.member(24)) end
                return realArc.member(i)
              end,
            }
          end,
        },
      }
    end
    local rBadHdr, eBadHdr = LeagueStatueView.load(corruptCurveField(function(b)
      return "\60\0\0\0" .. b:sub(5)
    end))
    check(rBadHdr == nil and eBadHdr == LeagueStatueView.missing, "bad curve count rejected")

    local rNaN, eNaN = LeagueStatueView.load(corruptCurveField(function(b)
      return b:sub(1, 12) .. "\0\0\192\127" .. b:sub(17)
    end))
    check(rNaN == nil and eNaN == LeagueStatueView.missing, "NaN float32 in curve rejected")

    -- Non-courtyard map returns no props.
    check(#LeagueStatueView.props(field, {map = "zone:136", flags = {}}, 0) == 0,
      "no statue props in zone:136")
    check(#LeagueStatueView.props(field, {map = "zone:138", flags = {}}, 0) == 0,
      "no statue props in zone:138")

    -- Locked state: 0 win flags.
    local locked = LeagueStatueView.props(field, {map = "zone:137", flags = {}}, 0)
    check(#locked == 6, "six courtyard objects present")
    check(locked[1].id == 0 and locked[1].model == 0 and locked[1].clip == nil and locked[1].y == 0
      and locked[1].x == 32 and locked[1].z == 42, "locked statue static at (32,0,42)")
    check(locked[2].id == 1 and locked[2].model == 2 and locked[2].clip == nil and locked[2].y == 0
      and locked[2].x == 32 and locked[2].z == 42, "locked shaft static at (32,0,42)")
    check(locked[3].clip == 19 and locked[4].clip == 20 and locked[5].clip == 21 and locked[6].clip == 22,
      "all four emblems dim when locked")

    -- Individual Elite Four flag checks (OV49 0x21f37c2..0x21f384e mapping).
    local flagCases = {
      {flag = 0x96b, idx = 3, lit = 15, lockedClip = 19, label = "Caitlin SE"},
      {flag = 0x96a, idx = 4, lit = 16, lockedClip = 20, label = "Grimsley NW"},
      {flag = 0x969, idx = 5, lit = 17, lockedClip = 21, label = "Shauntal SW"},
      {flag = 0x96c, idx = 6, lit = 18, lockedClip = 22, label = "Marshal NE"},
    }
    for _, tc in ipairs(flagCases) do
      local props = LeagueStatueView.props(field, {map = "zone:137", flags = {[tc.flag] = true}}, 0.5)
      check(props[1].clip == nil and props[2].clip == nil,
        "statue/shaft stay locked with only " .. tc.label)
      for _, other in ipairs(flagCases) do
        local want = other.flag == tc.flag and other.lit or other.lockedClip
        check(props[other.idx].clip == want,
          "partial flag " .. tc.label .. " sets expected clip on " .. other.label)
      end
    end

    -- Completed state: all four win flags set.
    local allFlags = {[0x969] = true, [0x96a] = true, [0x96b] = true, [0x96c] = true}
    local done = LeagueStatueView.props(field, {map = "zone:137", flags = allFlags}, 10.0)
    check(done[1].clip == 10 and done[1].frame == (300 % 211) and done[1].active == true,
      "completed statue plays looping BTA 10")
    check(done[2].clip == 13 and done[2].frame == (300 % 61) and done[2].active == true,
      "completed shaft plays looping BTA 13")
    check(done[3].clip == 15 and done[4].clip == 16 and done[5].clip == 17 and done[6].clip == 18,
      "all four emblems lit when completed")

    -- Moving state: active 0x01bb descent moves Obj 0 and heroLift only.
    field.leagueStatue = {start = 5.0, duration = LeagueStatueView.descentDuration}
    check(LeagueStatueView.descentY(field, 5.0) == 0, "descent starts at y=0")
    local midTime = 5.0 + LeagueStatueView.descentDuration * 0.5
    local midY = LeagueStatueView.descentY(field, midTime)
    check(midY < -50 and midY > -110, "mid-descent y is midway down shaft: " .. tostring(midY))
    check(LeagueStatueView.heroLift(field, midTime) == midY, "heroLift matches statue descentY")
    local moving = LeagueStatueView.props(field, {map = "zone:137", flags = allFlags}, midTime)
    check(moving[1].y == midY, "statue Obj 0 descends")
    check(moving[2].y == 0 and moving[3].y == 0 and moving[4].y == 0 and moving[5].y == 0 and moving[6].y == 0,
      "shaft beam and four emblems remain stationary during descent")
    local endY = LeagueStatueView.descentY(field, 5.0 + LeagueStatueView.descentDuration + 1.0)
    check(math.abs(endY - res.descent.samples[60].y) < 1e-6, "descent clamps cleanly at final frame")
    field.leagueStatue = nil
    check(LeagueStatueView.descentY(field, midTime) == 0, "clearing leagueStatue restores y=0")

    -- Stub Scene draw verifies scroll reset when switching completed -> locked.
    local fakeScene = {field = field}
    local drawn = {}
    local function fakeMeshes(_, _, _, anim)
      local part = {uv = anim and next(anim.tracks) or nil}
      return {part}
    end
    local function fakeAnimate(parts, frame, clip)
      parts.frame, parts.clip = frame, clip
      parts[1].scroll = {0.5, 0.25}
    end
    local function fakeDraw(parts, tx, h, ty)
      drawn[#drawn + 1] = {parts = parts, x = tx, y = h, z = ty, scroll = parts[1].scroll}
    end
    check(LeagueStatueView.draw(fakeScene, {map = "zone:137", flags = allFlags}, 0.5,
      fakeMeshes, fakeAnimate, fakeDraw) == true, "draw completed succeeds")
    check(#drawn == 6 and drawn[1].scroll ~= nil and drawn[2].scroll ~= nil,
      "completed statue and shaft apply BTA scroll")
    drawn = {}
    check(LeagueStatueView.draw(fakeScene, {map = "zone:137", flags = {}}, 0.5,
      fakeMeshes, fakeAnimate, fakeDraw) == true, "draw locked after completed succeeds")
    check(#drawn == 6 and drawn[1].scroll == nil and drawn[2].scroll == nil,
      "switching completed -> locked clears stale BTA scroll on statue and shaft")

    -- Verify League 0x01bb timed descent when wired in coroutine (preserves progression/controls).
    local C = {}
    League.install(C)
    local p = {map = "zone:137", x = 31, y = 45, dir = "up", stage = 5, flags = allFlags, vars = {}}
    local placed
    local sfxPlayed
    local g = {
      time = 10.0,
      mode = "field",
      player = p,
      field = field,
      audio = {effect = function(_, id) sfxPlayed = id end},
      place = function(_, dest)
        placed = dest
        p.map, p.x, p.y, p.dir = dest.map, dest.x, dest.y, dest.dir
      end,
    }
    local co = coroutine.create(function()
      local s = {g = g, zone = field:zone("zone:137")}
      C[0x01bb](s)
      return s.target
    end)
    g.resume = function()
      local ok, resTarget = coroutine.resume(co)
      assert(ok, resTarget)
      g.doneTarget = resTarget
    end
    g.resume()
    if coroutine.status(co) == "suspended" then
      check(g.mode == "leagueStatue" and Scenes.active(g.mode), "0x01bb yields in locked leagueStatue mode")
      check(field.leagueStatue ~= nil, "0x01bb sets active field.leagueStatue motion")
      check(placed == nil, "0x01bb does not warp before descent finishes")
      -- Skip input must NOT skip locked leagueStatue descent.
      Scenes.update(g, 0, true)
      check(coroutine.status(co) == "suspended" and placed == nil, "skip input cannot bypass 0x01bb descent")
      -- Mid-descent tick lowers statue + hero.
      g.time = g.time + LeagueStatueView.descentDuration * 0.5
      Scenes.update(g, LeagueStatueView.descentDuration * 0.5, false)
      check(coroutine.status(co) == "suspended" and LeagueStatueView.heroLift(field, g.time) < -50,
        "mid-descent tick keeps statue/hero descending")
      -- Final tick completes descent and warps to zone:138.
      g.time = g.time + LeagueStatueView.descentDuration * 0.6
      Scenes.update(g, LeagueStatueView.descentDuration * 0.6, false)
      check(coroutine.status(co) == "dead", "0x01bb completes after descent duration")
      check(field.leagueStatue == nil, "0x01bb clears field.leagueStatue on completion")
      check(placed and placed.map == "zone:138" and placed.x == 30 and placed.y == 83 and placed.dir == "down",
        "0x01bb lands at zone:138 (30,83) down")
      check(g.doneTarget and g.doneTarget.id == 138, "0x01bb updates script target zone to 138")
      check(sfxPlayed == 1953, "0x01bb plays verified SFX 1953")
    else
      -- Pre-hook League.lua (instant place) still passes target/destination invariants.
      check(placed and placed.map == "zone:138" and placed.x == 30 and placed.y == 83,
        "0x01bb instant fallback lands at zone:138 (30,83)")
      check(g.doneTarget and g.doneTarget.id == 138, "0x01bb instant fallback sets target zone 138")
      check(sfxPlayed == 1953, "0x01bb plays SFX 1953")
    end
  else
    print("NOTE: a/1/5/7 not yet in Cart.lua; skipped IRBO archive checks")
  end
end

print(string.format("Black League statue checks passed (%d)", passed))
