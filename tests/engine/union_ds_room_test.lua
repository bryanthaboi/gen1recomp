package.path = "./?.lua;./?/init.lua;" .. package.path
love = love or require("tests.love_stub")

local fails, count = 0, 0
local function check(cond, line)
  count = count + 1
  if not cond then
    fails = fails + 1
    print("FAIL " .. line)
  end
end

local Protocol2 = require("src.online.Protocol2")
local Wire = require("src.link.Wire")

local profile = { engine = 5, version = "black", fingerprint = "00", rulesetId = "union", kind = "vanilla" }
local join = Protocol2.plazaJoin("union", profile, { name = "A", version = "black" }, 40, { xgen = 2, caps = { gens = {} } })
check(join.xgen == 2, "a join keeps level 2")
check(join.profile.engine == 5, "a join keeps a Gen 5 profile")
check(Protocol2.lobbyHello({ profiles = {}, xgen = 2 }).xgen == 2, "a hello keeps level 2")
check(Wire.avatar({ name = "A", version = "black", gen = 5 }).gen == 5, "an avatar keeps Gen 5")
local snap = Wire.xgSnapshot({ mode = "battle", rev = 1, gens = { 4, 5 } })
check(snap.gens[1] == 4 and snap.gens[2] == 5, "a room keeps both generations")

do
  local Ui = require("src.ui.union.ds.Ui")
  local skin = setmetatable({ width = function(_, t) return #t * 6 end,
    wrap = function(_, t) return { t } end, rate = function() return 60 end, yesNoAt = function(_, x) return x < 50 and 1 or 2 end }, { __index = function() return function() end end })
  local function boxes()
    local ui = Ui.new({ dualScreen = true }, skin)
    local picked
    ui:menu("Hi", { "Battle", "Trade" }, function(i) picked = i end)
    for _ = 1, 200 do ui:update(0.1) end
    return ui, function() return picked end
  end
  local ui, picked = boxes()
  local menu = ui:top()
  check(menu.labels, "the menu is up")
  ui:pointer(menu.x + 4, menu.y + 4, 2)
  check(picked() == nil, "a tap on the lower screen leaves the upper screen's menu alone")
  ui:pointer(menu.x + 4, menu.y + 4, 1)
  check(picked() == 1, "a click on the upper screen picks the line")
  local answer
  ui = Ui.new({ dualScreen = true }, skin)
  ui:ask("OK?", function(yes) answer = yes == true and "yes" or "no" end)
  for _ = 1, 200 do ui:update(0.1) end
  ui:pointer(10, 10, 2)
  check(answer == nil, "a tap on the lower screen answers nothing")
  ui:pointer(10, 10, 1)
  check(answer == "yes", "a click on the upper screen answers")
end

local HOSTS = {
  { module = "src.ui.union.ds.Host4", entry = { 8, 14 }, x0 = 1, x1 = 15, y0 = 3, y1 = 14,
    fixed = { { 3, 3 }, { 1, 3 }, { 15, 3 }, { 1, 14 }, { 15, 14 } } },
  { module = "src.ui.union.ds.Host5", entry = { 11, 15 }, x0 = 1, x1 = 21, y0 = 2, y1 = 15, fixed = { { 4, 2 } } },
}

for _, h in ipairs(HOSTS) do
  local Host = require(h.module)
  local solid = {}
  local function put(x, y, what)
    check(not solid[x .. "," .. y], ("%s stands alone at %d,%d"):format(what, x, y))
    solid[x .. "," .. y] = true
  end
  put(Host.ATTENDANT.x, Host.ATTENDANT.y, "the attendant")
  put(Host.BOARD.x, Host.BOARD.y, "the board")
  for _, at in ipairs(h.fixed) do put(at[1], at[2], "a taken cell") end
  local spots = { Host.ATTENDANT, Host.BOARD }
  for slot = 1, 40 do
    local x, y, dir = Host.cell(nil, slot)
    check(x and dir, "slot " .. slot .. " has a place")
    put(x, y, "slot " .. slot)
    spots[#spots + 1] = { x = x, y = y }
  end
  check(Host.cell(nil, 41) == nil, "there is no slot 41")
  check(not solid[h.entry[1] .. "," .. h.entry[2]], "the way in stays free")
  local seen, queue = { [h.entry[1] .. "," .. h.entry[2]] = true }, { h.entry }
  while queue[1] do
    local at = table.remove(queue, 1)
    for _, d in ipairs({ { 0, 1 }, { 0, -1 }, { 1, 0 }, { -1, 0 } }) do
      local x, y = at[1] + d[1], at[2] + d[2]
      local key = x .. "," .. y
      if x >= h.x0 and x <= h.x1 and y >= h.y0 and y <= h.y1 and not solid[key] and not seen[key] then
        seen[key] = true
        queue[#queue + 1] = { x, y }
      end
    end
  end
  for i, at in ipairs(spots) do
    check(seen[at.x .. "," .. at.y + 1] or seen[at.x .. "," .. at.y - 1] or seen[at.x + 1 .. "," .. at.y]
      or seen[at.x - 1 .. "," .. at.y], ("a full room leaves a way to spot %d at %d,%d"):format(i, at.x, at.y))
  end
end

local Session = require("src.ui.union.ds.Session")
local Host4 = require("src.ui.union.ds.Host4")
do
  local GameVersion = require("src.core.GameVersion")
  local saved = GameVersion.get()
  GameVersion.set("heartgold")
  local p = { name = "LYRA", trainerId = 42, sprite = Host4.FEMALE }
  check(Host4.new({ version = "soulsilver", player = p }):ctx().version == "soulsilver",
    "the room advertises the host game's edition")
  check(Host4.new({ cart = { version = "soulsilver" }, player = p }):ctx().version == "soulsilver",
    "the room can also take its edition from the cartridge")
  GameVersion.set(saved)
end
local player = { map = 2, x = 5, z = 6, y = 0, dir = "up", actors = { 1 }, dynamicWarp = { map = 81, x = 9, z = 4 } }
local host = setmetatable({ game = { player = player } }, { __index = Host4 })
local seen
local wrote = Session.atOrigin({ host = host }, function()
  seen = { player.map, player.x, player.z, player.dynamicWarp }
  return true
end)
check(wrote == true, "a trade save reports back")
check(seen[1] == 81 and seen[2] == 9 and seen[3] == 4 and seen[4] == nil, "a trade saves at the door the player came from")
check(player.map == 2 and player.x == 5 and player.z == 6 and player.dynamicWarp.map == 81,
  "the player is still in the room after the save")

do
  local DSTradeAdapter = require("src.online.union.DSTradeAdapter")

  local function makeSession(p)
    local game = { player = p }
    local h = Host4.new(game)
    local session = Session.new(game, h, { client = {}, room = {} })
    game.unionRoom = session
    return session, game
  end

  local function checkRestored(p, want, label)
    check(p.map == want.map and p.x == want.x and p.z == want.z and p.y == want.y and p.dir == want.dir
      and p.actors == want.actors and p.travel == want.travel and p.dynamicWarp == want.dynamicWarp, label)
  end

  local function dirty(p)
    p.map, p.x, p.z, p.y, p.dir = 999, 1, 2, 32, "right"
    p.actors, p.travel, p.dynamicWarp = { 99 }, "surf", { map = 1, x = 1, z = 1 }
  end

  local function sessionAt(map, warp, populated)
    local p = { map = map, x = 5, z = 6, dir = "left", dynamicWarp = warp }
    if populated then p.y, p.actors, p.travel = 16, { 1 }, { mode = "bike" } end
    local expected = {}
    for key, value in pairs(p) do expected[key] = value end
    local session, game = makeSession(p)
    return session, game, function(label) checkRestored(p, expected, label) end
  end

  -- A warp number alone is valid in a profile, but it does not describe
  -- a location that can be copied into the player's saved coordinates.
  local door = { map = 81, warp = 0, x = 9, z = 4 }
  local function passthrough(map, back, label)
    local session, game, restored = sessionAt(map, back, true)
    local ok, why, wait = session:atOrigin(function()
      restored(label .. " during save")
      return false, "busy", true
    end)
    check(ok == false and why == "busy" and wait == true, label .. " preserves return values")
    game.write = function()
      restored(label .. " during trade")
      return true
    end
    check(DSTradeAdapter.write({ gen = 4, game = game }), label .. " passes through the trade adapter")
    restored(label .. " after trade")
  end
  passthrough(81, door, "outside the room")
  passthrough(Host4.map, nil, "missing origin")
  for i, back in ipairs({
    {}, { map = 81, warp = 0 }, { map = 81, warp = 0, x = 9 }, { map = 81, warp = 0, z = 4 },
    { map = 81, x = 9, z = "4" }, { map = 81, x = -1, z = 4 }, true,
    { map = 128, x = 9, z = 4 }, { map = 65535, x = 9, z = 4 },
  }) do
    passthrough(Host4.map, back, "incomplete origin " .. i)
  end

  -- Exercise the same restoration contract across successful writes,
  -- refused writes, retryable failures and exceptions. Keep table identity.
  local failure = { code = "io" }
  for _, case in ipairs({
    { "success", true, "ok", 3 }, { "busy", false, "already saving", true },
    { "refused", nil, "disk" }, { "exception", throws = true },
  }) do
    for _, populated in ipairs({ true, false }) do
      local session, game, restored = sessionAt(Host4.map, door, populated)
      local label = case[1] .. (populated and " with room state" or " with nil fields")
      local function save()
        checkRestored(game.player, { map = 81, x = 9, z = 4, dir = "down" }, label .. " sees only the door")
        dirty(game.player)
        if case.throws then error(failure, 0) end
        return case[2], case[3], case[4]
      end
      local ok, result, why, wait = pcall(session.atOrigin, session, save)
      if case.throws then
        check(not ok and result == failure, label .. " rethrows the original exception")
      else
        check(ok and result == case[2] and why == case[3] and wait == case[4], label .. " keeps the result")
      end
      restored(label .. " restores the room")
      game.write = save
      check(DSTradeAdapter.write({ gen = 4, game = game }) == (case[2] == true), label .. " trade result")
      restored(label .. " restores the room after trade")
    end
  end

  -- The outer save already cleared the warp, even if it led to the same map.
  for _, back in ipairs({ door, { map = Host4.map, x = 8, z = 14 } }) do
    local session, game, restored = sessionAt(Host4.map, back, true)
    local ok, result, why, wait = pcall(session.atOrigin, session, function()
      return session:atOrigin(function()
        checkRestored(game.player, { map = back.map, x = back.x, z = back.z, dir = "down" }, "nested origin")
        dirty(game.player)
        if back.map == Host4.map then error(failure, 0) end
        return false, "nested", true
      end)
    end)
    if back.map == Host4.map then check(not ok and result == failure, "nested exception")
    else check(ok and result == false and why == "nested" and wait == true, "nested refusal") end
    restored("nested save restores the room")
  end
end

local UnionRoom = require("src.core.game5.field.UnionRoom")
local back = { map = "zone:41", x = 4, y = 5, dir = "down" }
player = { map = "zone:422", x = 9, y = 7, dir = "left", unionReturn = back }
wrote = UnionRoom.atOrigin({ player = player }, function()
  seen = { player.map, player.x, player.y, player.dir, player.unionReturn }
  return true
end)
check(wrote == true, "a save in Black's room reports back")
check(seen[1] == "zone:41" and seen[2] == 4 and seen[3] == 5 and seen[4] == "down" and seen[5] == nil,
  "Black saves at the counter the player came from")
check(player.map == "zone:422" and player.x == 9 and player.y == 7 and player.dir == "left" and player.unionReturn == back,
  "Black's player is still in the room after the save")
local left
local visit = { player = player, event = function() left = true end }
player.x, player.y = UnionRoom.x, UnionRoom.y
check(not UnionRoom.pad(visit) and not left, "arriving on the pad doesn't lead out")
player.x = UnionRoom.x + 1
UnionRoom.pad(visit)
player.x = UnionRoom.x
check(UnionRoom.pad(visit) and left, "stepping back onto the pad leads out")

print(("%d checks, %d failures"):format(count, fails))
os.exit(fails == 0 and 0 or 1)
