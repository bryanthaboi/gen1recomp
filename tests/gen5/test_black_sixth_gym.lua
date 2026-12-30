-- Isolated sixth Gym (zone:108) traversal, interruption, persistence, and
-- re-entry checks. Prepared fixture only; does not establish earned progress.
local T = require("tests.harness").suite("Black sixth Gym cannons")
local Cannons = require("src.core.game5.field.Cannons")

-- Synthetic fixture checks run without a cartridge or disk writes.
local function mockField(overrides)
  overrides = overrides or {}
  local walls, floors = {}, {}
  for i = 0, 9 do
    local c = Cannons.list[i]
    walls[c.x .. "," .. c.y] = true
  end
  for _, shot in ipairs(Cannons.launches) do
    floors[shot.entryX .. "," .. shot.entryY] = true
    walls[shot.stepX .. "," .. shot.stepY] = true
    floors[shot.landX .. "," .. shot.landY] = true
  end
  return {
    tile = function(_, _, x, y)
      local k = x .. "," .. y
      if overrides[k] ~= nil then return overrides[k] end
      if walls[k] then return "wall" end
      if floors[k] then return "floor" end
      return "wall"
    end,
  }
end

T.eq(#Cannons.launches, 14, "14 verified directional cannon launches")
local synthField = mockField()
T.check(Cannons.verify(synthField), "synthetic cannon geometry passes verification")

-- Direction selectivity: landing on (26,36) facing right from C6 must not auto-fire C7 (up).
local p = { map = "zone:108", x = 26, y = 36, dir = "right" }
T.eq(Cannons.at(p, "right"), nil, "C6 landing facing right does not trigger C7")
T.eq(Cannons.at(p, "left"), nil, "wrong direction at (26,36) does not trigger C7")
local c7 = Cannons.at(p, "up")
T.check(c7 and c7.cannon == 7 and c7.landX == 26 and c7.landY == 4, "C7 fires up from (26,36) to (26,4)")

-- Zone guard and rail guard.
T.eq(Cannons.at({ map = "zone:107", x = 15, y = 30, dir = "up" }), nil, "cannons inactive outside zone:108")
T.eq(Cannons.at({ map = "zone:108", x = 15, y = 30, dir = "up", rail = 0 }), nil, "cannons inactive on rail")

-- Blocked landing refuses launch rather than bypassing collision.
local blockedField = mockField({ ["15,19"] = "actor" })
local okLaunch, why = Cannons.launch(blockedField, { map = "zone:108", x = 15, y = 30, dir = "up" })
T.eq(okLaunch, nil, "refuses cannon launch when landing tile is occupied")
T.eq(why, "blocked landing", "reports blocked landing reason")

-- Motion descriptor & coroutine travel with SFX and clean interruption rollback.
local motion = Cannons.motion(synthField, { map = "zone:108", x = 15, y = 30, dir = "up" })
T.check(motion and motion.x == 15 and motion.y == 19 and motion.dx == 0 and motion.dy == -11,
  "motion descriptor computes exact landing delta")

local playedSfx = {}
local host = {
  time = 0,
  player = { map = "zone:108", x = 15, y = 30, dir = "up" },
  field = synthField,
  audio = { effect = function(_, id) playedSfx[#playedSfx + 1] = id end },
}
local ok, shot, from = Cannons.travel(host, "up")
T.check(ok and shot.cannon == 0, "C0 travel completes cleanly")
T.eq(host.player.x, 15, "landed X")
T.eq(host.player.y, 19, "landed Y")
T.eq(from.x, 15, "recorded pre-launch X")
T.eq(from.y, 30, "recorded pre-launch Y")
T.eq(playedSfx[1], 1688, "played load SFX")
T.eq(playedSfx[2], 1689, "played camera resume SFX")
T.eq(playedSfx[3], 1696, "played fire SFX")
T.eq(playedSfx[4], 1686, "played release SFX")
T.eq(playedSfx[5], 1687, "played land SFX")
T.eq(#playedSfx, 5, "no duplicate cues")
T.eq(host.cannonFlight, nil, "cleared host cannonFlight")
T.eq(host.field.cannonFlight, nil, "cleared field cannonFlight")

-- Interruption mid-flight rolls back cleanly to pre-launch entry tile.
local abortHost = {
  time = 0,
  player = { map = "zone:108", x = 15, y = 30, dir = "up" },
  field = synthField,
  audio = {
    effect = function(_, id)
      if id == 1696 then error("interrupted mid-flight") end
    end,
  },
}
local okAbort = pcall(Cannons.travel, abortHost, "up")
T.check(not okAbort, "propagates mid-flight interruption")
T.eq(abortHost.player.x, 15, "interruption keeps player at entry X")
T.eq(abortHost.player.y, 30, "interruption keeps player at entry Y")
T.eq(abortHost.cannonFlight, nil, "interruption clears host flight state")
T.eq(abortHost.field.cannonFlight, nil, "interruption clears field flight state")

-- Read-only verified player IRBO checks (in-memory only, zero disk writes).
local romPath = os.getenv("BLACK_ROM")
if romPath and romPath ~= "" then
  love = require("tests.love_stub")
  love.audio = nil
  local Cart = require("src.import.gen5.Cart")
  local Field = require("src.core.game5.Field")
  local Battle = require("src.core.game5.Battle")
  local Profile = require("src.core.game5.Profile")
  local Persistence = require("src.core.game5.Persistence")
  local SaveData = require("src.core.SaveData")
  assert(SaveData.persistenceFs() == love.filesystem, "memory-only save check")

  local f = assert(io.open(romPath, "rb"))
  local cart = Cart.open(f:read("*a"))
  f:close()
  require("src.core.GameVersion").set("black")

  local field = Field.new(cart)
  local battle = Battle.new(cart)
  local player = Profile.new()
  player.map, player.x, player.y, player.dir = "zone:108", 15, 39, "up"
  player.stage, player.name, player.starter, player.season = 5, "Test", 495, 1
  player.party[1] = battle:mon(495, 36)
  player.caught["495"], player.seen["495"] = true, true
  -- Flag 686 hides zone:107 actor 11 at (78,269), which opens the Gym door.
  player.flags[686] = true

  T.check(Cannons.verify(field, player), "all 10 cannons and 14 launches match IRBO zone:108")

  -- Helper: walk strictly along verified floor tiles (ordinary movement only).
  local function walkTo(pl, tx, ty)
    local q = { { x = pl.x, y = pl.y, steps = {} } }
    local seen = { [pl.x .. "," .. pl.y] = true }
    local head = 1
    while q[head] do
      local cur = q[head]
      head = head + 1
      if cur.x == tx and cur.y == ty then
        for _, step in ipairs(cur.steps) do
          pl.dir = step[1]
          pl.x, pl.y = step[2], step[3]
        end
        return #cur.steps
      end
      for _, d in ipairs({ { "up", 0, -1 }, { "down", 0, 1 }, { "left", -1, 0 }, { "right", 1, 0 } }) do
        local nx, ny = cur.x + d[2], cur.y + d[3]
        local k = nx .. "," .. ny
        if not seen[k] and field:tile(pl, nx, ny) == "floor" then
          seen[k] = true
          local ns = { unpack(cur.steps) }
          ns[#ns + 1] = { d[1], nx, ny }
          q[#q + 1] = { x = nx, y = ny, steps = ns }
        end
      end
    end
    error(("no walkable path in zone:108 from (%d,%d) to (%d,%d)"):format(pl.x, pl.y, tx, ty))
  end

  local sim = { time = 0, player = player, field = field, battle = battle, audio = { effect = function() end } }

  -- Full forward traversal from entrance (15,39) to Skyla-adjacent (15,6).
  local forwardRoute = {
    { 15, 30, "up",    15, 19 }, -- C0 up
    { 12, 19, "left",  3,  19 }, -- C1 left
    { 8,  19, "right", 21, 19 }, -- C1 right
    { 22, 29, "left",  10, 29 }, -- C2 left
    { 10, 27, "up",    10, 13 }, -- C3 up
    { 13, 13, "right", 25, 13 }, -- C4 right
    { 17, 13, "left",  5,  13 }, -- C4 left
    { 5,  6,  "down",  5,  34 }, -- C5 down
    { 5,  36, "right", 26, 36 }, -- C6 right
    { 26, 36, "up",    26, 4  }, -- C7 up
    { 26, 6,  "left",  15, 6  }, -- C8 left -> Skyla platform
  }
  for idx, leg in ipairs(forwardRoute) do
    walkTo(player, leg[1], leg[2])
    local launched, fired = Cannons.travel(sim, leg[3])
    T.check(launched and player.x == leg[4] and player.y == leg[5],
      ("forward leg %d (C%d) landed at (%d,%d)"):format(idx, fired and fired.cannon or -1, leg[4], leg[5]))
    -- Verify save + Continue mid-puzzle at C6 landing (26,36) and at Skyla (15,6).
    if idx == 9 or idx == 11 then
      T.check(Profile.valid(player, field, battle), "profile valid at landing leg " .. idx)
      local saved = Persistence.write(sim)
      T.check(saved, "save succeeds at landing leg " .. idx)
      local restored, hasFile = Persistence.read(sim)
      T.check(hasFile and restored and restored.map == "zone:108"
        and restored.x == leg[4] and restored.y == leg[5],
        "Continue restores exact zone:108 landing leg " .. idx)
    end
  end

  -- Confirm Skyla (actor 1) is directly north of (15,6).
  local skyla = field:objectAt(player, 15, 5)
  T.check(skyla and skyla.id == 1 and skyla.script == 5, "Skyla reachable at (15,5) from (15,6)")

  -- Return shortcut from (15,6) via C9 at (15,1) down -> (15,32) -> entrance (15,39).
  walkTo(player, 15, 1)
  local retOk = Cannons.travel(sim, "down")
  T.check(retOk and player.x == 15 and player.y == 32, "C9 return lands at (15,32)")
  walkTo(player, 15, 39)
  local exitWarp = field:tile(player, 15, 40)
  T.check(type(exitWarp) == "table" and exitWarp.map == "zone:107"
    and exitWarp.x == 78 and exitWarp.y == 269,
    "exit warp returns to Mistralton (zone:107) at (78,269)")

  -- Exit to zone:107 and re-enter zone:108 via the Gym door warp, verifying clean re-entry.
  player.map, player.x, player.y, player.dir = exitWarp.map, exitWarp.x, exitWarp.y, exitWarp.dir
  T.eq(Cannons.at(player, "up"), nil, "outside gym has no active cannons")
  local enterWarp = field:tile(player, 78, 268)
  T.check(type(enterWarp) == "table" and enterWarp.map == "zone:108",
    "Mistralton Gym door warps back into zone:108")
  player.map, player.x, player.y, player.dir = enterWarp.map, enterWarp.x, enterWarp.y, enterWarp.dir
  walkTo(player, 15, 30)
  local reOk = Cannons.travel(sim, "up")
  T.check(reOk and player.x == 15 and player.y == 19, "re-entry fires C0 cleanly")

  -- Verify optional branch launches: reach (15,26) legitimately via C1 + mid-south bridge,
  -- fire C0 down -> (15,35), and verify C3 right -> (20,25) (Trainer 5 sightline).
  walkTo(player, 12, 19)
  T.check(Cannons.travel(sim, "left") and player.x == 3 and player.y == 19, "C1 left on re-entry")
  walkTo(player, 8, 19)
  T.check(Cannons.travel(sim, "right") and player.x == 21 and player.y == 19, "C1 right on re-entry")
  walkTo(player, 15, 26)
  T.check(Cannons.travel(sim, "down") and player.x == 15 and player.y == 35, "C0 down returns to entrance")
  player.x, player.y = 8, 25
  local c3rOk, _, c3From = Cannons.travel(sim, "right")
  T.check(c3rOk and player.x == 20 and player.y == 25 and c3From.x == 8 and c3From.y == 25,
    "C3 right lands on (20,25) with exact pre-launch origin")
  local tr5 = field:objectAt(player, 22, 25)
  T.check(tr5 and tr5.id == 5 and tr5.sight == 2, "Trainer 5 watches C3 right landing at (20,25)")

  -- Clean in-memory save slots and assert zero legacy client loaded.
  local fn = SaveData.saveFilename("black")
  for _, ext in ipairs({ "", ".tmp", ".bak" }) do love.filesystem.remove(fn .. ext) end
  T.eq(package.loaded["src.core.game5.native.Client"], nil, "zero legacy client loaded")
end

T.finish()
