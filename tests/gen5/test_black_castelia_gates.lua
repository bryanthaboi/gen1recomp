-- Verify Castelia Gym (zone 29) gate collision predicates directly against
-- supplied IRBO map, event, script, and static-pole geometry. No profile writes.
local T = require("tests.harness")
local CasteliaGates = require("src.core.game5.field.CasteliaGates")
local Field = require("src.core.game5.Field")
local Maps = require("src.core.game5.field.Maps")
local Cart = require("src.import.gen5.Cart")
local Script = require("src.core.game5.script.Script")
local Nitro = require("src.core.game4.Nitro")
local Model = require("src.core.game4.title.Model")

local path = os.getenv("BLACK_ROM")
if not path then
  print("Black Castelia gates skipped (set BLACK_ROM)")
  return
end

local f = assert(io.open(path, "rb"))
local cart = Cart.open(f:read("*a"))
f:close()

local field = Field.new(cart)
local z = assert(field:zone("zone:29"))
local data = assert(CasteliaGates.load(field))

-- 1. Verify all 7 doorways, 10 dynamic gates, and 4 baked static poles.
local expectedWalls = {
  [0] = {x = 32, y = 33, gates = {}},
  [1] = {x = 38, y = 29, gates = {{id = 8, side = "left", sw = 6, cx = 36, cy = 29},
                                   {id = 9, side = "right", sw = 7, cx = 40, cy = 29}}},
  [2] = {x = 26, y = 29, gates = {{id = 7, side = "right", sw = 6, cx = 28, cy = 30}}},
  [3] = {x = 20, y = 25, gates = {{id = 6, side = "right", sw = 5, cx = 22, cy = 25}}},
  [4] = {x = 26, y = 21, gates = {{id = 2, side = "left", sw = 2, cx = 24, cy = 21},
                                   {id = 3, side = "right", sw = 3, cx = 28, cy = 21}}},
  [5] = {x = 38, y = 21, gates = {{id = 4, side = "left", sw = 3, cx = 36, cy = 21},
                                   {id = 5, side = "right", sw = 4, cx = 40, cy = 21}}},
  [6] = {x = 32, y = 17, gates = {{id = 0, side = "left", sw = 0, cx = 30, cy = 17},
                                   {id = 1, side = "right", sw = 1, cx = 34, cy = 17}}},
}

for id = 0, 6 do
  local exp = expectedWalls[id]
  local w = data.walls[id]
  T.check(w ~= nil, "doorway " .. id .. " present")
  T.eq(w.x, exp.x, "doorway " .. id .. " x")
  T.eq(w.y, exp.y, "doorway " .. id .. " y")
  T.eq(#w.gates, #exp.gates, "doorway " .. id .. " gate count")
  for i, eg in ipairs(exp.gates) do
    local g = w.gates[i]
    T.eq(g.id, eg.id, "gate id")
    T.eq(g.side, eg.side, "gate side")
    T.eq(g.switch, eg.sw, "gate switch")
    T.eq(g.var, 0x4000 + eg.sw, "gate var")
    T.eq(g.camera.x, eg.cx, "gate camera x")
    T.eq(g.camera.y, eg.cy, "gate camera y")
    T.eq(g.x, w.x + (eg.side == "left" and -2 or 2), "gate pillar x")
    T.eq(g.y, w.y, "gate pillar y")
  end
end

-- Confirm the 4 remaining pillar slots match the static c03_pole2_1 meshes in blocks 519 & 538.
local texSet = Nitro.textures(cart:member("a/0/1/4", z.area))
local poleTiles = {}
for _, cell in ipairs({{0, 0}, {0, 1}}) do
  local cx, cy = cell[1], cell[2]
  local bid = Maps.cell(z, cx, cy)
  local b = field:block(bid)
  local bmd = b.r.sub(b.r.u32(4), b.r.u32(8) - b.r.u32(4))
  local mdl = Model.new(bmd, texSet)
  for _, part in ipairs(mdl:skin()) do
    if part.material == "c03_pole2_1" then
      for _, v in ipairs(part.vertices) do
        local tx = math.floor(cx * 32 + 15.5 + v[1] / 16)
        local tz = math.floor(cy * 32 + 15.5 + v[3] / 16)
        poleTiles[tx .. "," .. tz] = true
      end
    end
  end
end
local staticSlots = 0
for id = 0, 6 do
  local w = data.walls[id]
  for _, side in ipairs({"left", "right"}) do
    if not w.sides[side] then
      staticSlots = staticSlots + 1
      local px = w.x + (side == "left" and -2 or 2)
      T.check(poleTiles[px .. "," .. w.y],
        ("static pole at (%d,%d) for doorway %d %s"):format(px, w.y, id, side))
    end
  end
end
T.eq(staticSlots, 4, "4 static poles + 10 dynamic gates = 14 doorway sides")

-- 2. Verify hidden actor predicate touches ONLY zone 29 doorway markers 0..6.
local p = {map = "zone:29", x = 32, y = 42, dir = "up", stage = 5, flags = {}, vars = {}}
for id = 0, 6 do
  T.eq(CasteliaGates.hidden(p, z.actors[id]), true, "hide doorway actor " .. id)
end
for id = 7, 12 do
  T.eq(CasteliaGates.hidden(p, z.actors[id]), false, "keep non-doorway actor " .. id)
end
T.eq(CasteliaGates.hidden({map = "zone:31"}, z.actors[0]), false, "other zones unaffected")

-- 3. Initial state (all switches 0): only actor 0 (32,33) is open; actors 1..6 blocked both ways.
local function checkDirections(wallId, expectedOpen, label)
  local w = data.walls[wallId]
  T.eq(CasteliaGates.blocked(field, p, w.x, w.y), not expectedOpen, label .. " blocked")
  -- South -> doorway (northbound) and North -> doorway (southbound)
  T.eq(CasteliaGates.canCross(field, p, w.x, w.y + 1, w.x, w.y), expectedOpen, label .. " S->door")
  T.eq(CasteliaGates.canCross(field, p, w.x, w.y - 1, w.x, w.y), expectedOpen, label .. " N->door")
  -- Doorway -> North / South exit when standing on doorway
  T.eq(CasteliaGates.canCross(field, p, w.x, w.y, w.x, w.y - 1), true, label .. " door->N")
  T.eq(CasteliaGates.canCross(field, p, w.x, w.y, w.x, w.y + 1), true, label .. " door->S")
  -- Static flanks (x-1, y) and (x+1, y) are always solid walls, never passable
  T.eq(CasteliaGates.canCross(field, p, w.x - 1, w.y, w.x, w.y), expectedOpen and false, label .. " W->door rejected")
  T.eq(CasteliaGates.canCross(field, p, w.x + 1, w.y, w.x, w.y), expectedOpen and false, label .. " E->door rejected")
  T.eq(CasteliaGates.canCross(field, p, w.x, w.y, w.x - 1, w.y), false, label .. " door->W solid")
  T.eq(CasteliaGates.canCross(field, p, w.x, w.y, w.x + 1, w.y), false, label .. " door->E solid")
end

checkDirections(0, true, "init actor 0 (no gates)")
for id = 1, 6 do checkDirections(id, false, "init actor " .. id) end

-- 4. Single-gate vs dual-gate partial switch activation and trap vars 0x4008/0x4009.
-- Trap vars must NEVER open any doorway.
p.vars[0x4008] = 1
p.vars[0x4009] = 1
for id = 1, 6 do checkDirections(id, false, "trap vars do not open actor " .. id) end
p.vars[0x4008], p.vars[0x4009] = 0, 0

-- Switch 6 (0x4006) opens Gate 7 (sole gate on Actor 2) AND Gate 8 (left gate on Actor 1).
p.vars[0x4006] = 1
checkDirections(2, true, "sw6 opens single-gate actor 2")
checkDirections(1, false, "sw6 alone leaves dual-gate actor 1 closed")
local gSnap = CasteliaGates.gates(field, p)
T.eq(#gSnap, 10, "10 gate snapshots")
T.eq(gSnap[8].id, 7, "gate 7 index")
T.eq(gSnap[8].open, true, "gate 7 open on sw6")
T.eq(gSnap[9].id, 8, "gate 8 index")
T.eq(gSnap[9].open, true, "gate 8 open on sw6")
T.eq(gSnap[10].id, 9, "gate 9 index")
T.eq(gSnap[10].open, false, "gate 9 still closed")

-- Switch 7 (0x4007) opens Gate 9 -> now Actor 1 opens in both directions.
p.vars[0x4007] = 1
checkDirections(1, true, "sw6+sw7 open actor 1")

-- Switch 5 (0x4005) opens single-gate Actor 3.
p.vars[0x4005] = 1
checkDirections(3, true, "sw5 opens single-gate actor 3")

-- Switch 3 (0x4003) opens right of Actor 4 AND left of Actor 5 -> BOTH stay closed!
p.vars[0x4003] = 1
checkDirections(4, false, "sw3 alone leaves actor 4 closed")
checkDirections(5, false, "sw3 alone leaves actor 5 closed")

-- Switch 4 (0x4004) completes Actor 5 while Actor 4 stays closed until Switch 2.
p.vars[0x4004] = 1
checkDirections(5, true, "sw3+sw4 open actor 5")
checkDirections(4, false, "actor 4 still needs sw2")

p.vars[0x4002] = 1
checkDirections(4, true, "sw2+sw3 open actor 4")

-- Switch 0 alone leaves Actor 6 (Burgh doorway) closed; Switch 0 + Switch 1 opens it.
p.vars[0x4000] = 1
checkDirections(6, false, "sw0 alone leaves actor 6 closed")
p.vars[0x4001] = 1
checkDirections(6, true, "sw0+sw1 open actor 6")

local wSnap = CasteliaGates.walls(field, p)
T.eq(#wSnap, 7, "7 wall snapshots")
for i = 1, 7 do T.eq(wSnap[i].open, true, "all doorways open once all switches set") end

-- 5. Drive real script #58 switches & init #59 re-entry reset via Script.run / Script.enter!
local Scenes = require("src.core.game5.Scenes")
local Text = require("src.core.game5.Text")
local game = {
  time = 0,
  cart = cart,
  field = field,
  text = Text.new(cart),
  player = {map = "zone:29", x = 32, y = 47, dir = "up", stage = 5, flags = {}, vars = {}, badges = {}, name = "A"},
  audio = {
    effect = function() end,
    stopEffect = function() end,
    effectPlaying = function() return false end,
    fanfare = function() end,
    fanfarePlaying = function() return false end,
  },
  say = function(self) self.mode = "dialogue"; coroutine.yield() end,
  music = function() end,
  place = function(self, target)
    self.player.map, self.player.x, self.player.y, self.player.dir =
      target.map, target.x, target.y, target.dir or self.player.dir
  end,
}
function game:resume(answer)
  local ok, err = coroutine.resume(self.script, answer)
  assert(ok, err)
  if coroutine.status(self.script) == "dead" then self.script = nil end
end
function game:runScript(fn, ...)
  local args = {...}
  local ok, err
  self.script = coroutine.create(function() ok, err = fn(unpack(args)) end)
  self:resume()
  for _ = 1, 320 do
    if not self.script then break end
    if Scenes.active(self.mode) then Scenes.update(self, 1 / 60, true)
    else self:resume() end
  end
  assert(not self.script, "script did not complete")
  return ok, err
end
p = game.player

-- Entering zone 29 runs init #59 -> e17, resetting all switches to 0.
local ok, err = game:runScript(Script.enter, game, z)
T.check(ok, err or "zone 29 entry script")
for sw = 0, 7 do T.eq(p.vars[0x4000 + sw], 0, "init resets switch " .. sw) end
checkDirections(0, true, "post-init actor 0 open")
for id = 1, 6 do checkDirections(id, false, "post-init actor " .. id .. " closed") end

-- Simulate realistic room-by-room puzzle progression using real trigger scripts!
local function pressAt(x, y)
  local trig = assert(field:triggerAt(p, x, y), ("trigger at %d,%d"):format(x, y))
  local sok, serr = game:runScript(Script.run, game, z, trig.script, trig)
  T.check(sok, serr or ("switch script at %d,%d"):format(x, y))
end

-- Room 7: press Switch 6 (32,29) and Switch 7 (44,29) -> opens Actor 1 & Actor 2.
pressAt(32, 29)
checkDirections(2, true, "script sw6 opens actor 2")
checkDirections(1, false, "script sw6 keeps actor 1 closed")
pressAt(44, 29)
checkDirections(1, true, "script sw6+sw7 opens actor 1")

-- Room 4: press Switch 5 (26,25), Switch 3 (32,21), Switch 4 (44,21).
pressAt(26, 25)
checkDirections(3, true, "script sw5 opens actor 3")
pressAt(32, 21)
checkDirections(4, false, "script sw3 keeps actor 4 closed")
checkDirections(5, false, "script sw3 keeps actor 5 closed")
pressAt(44, 21)
checkDirections(5, true, "script sw3+sw4 opens actor 5")

-- Room 5 (reached via Actor 2 -> Room 6 -> Actor 3): press Switch 2 (20,21).
pressAt(20, 21)
checkDirections(4, true, "script sw2+sw3 opens actor 4")

-- Room 2 (26,17) & Room 3 (38,17): press Switch 0 & Switch 1 -> opens Actor 6 to Burgh.
pressAt(26, 17)
checkDirections(6, false, "script sw0 keeps actor 6 closed")
pressAt(38, 17)
checkDirections(6, true, "script sw0+sw1 opens actor 6")

-- Mid-gym save/reload simulation: clear in-memory field.gates; p.vars preserves open state!
field.gates = nil
for id = 0, 6 do checkDirections(id, true, "p.vars survives clearing field.gates for actor " .. id) end

-- Leaving and re-entering zone 29 runs init #59 -> e17, resetting switches & closing actors 1..6.
ok, err = game:runScript(Script.enter, game, z)
T.check(ok, err or "zone 29 re-entry script")
for sw = 0, 7 do T.eq(p.vars[0x4000 + sw], 0, "re-entry resets switch " .. sw) end
checkDirections(0, true, "re-entry keeps actor 0 open")
for id = 1, 6 do checkDirections(id, false, "re-entry closes actor " .. id) end

-- Non-zone-29 maps and non-doorway tiles are never blocked.
T.eq(CasteliaGates.blocked(field, {map = "zone:31", vars = {}}, 38, 29), false, "other map not blocked")
T.eq(CasteliaGates.blocked(field, p, 32, 34), false, "open chamber floor not blocked")
T.eq(CasteliaGates.walls(field, {map = "zone:31", vars = {}}), nil, "walls nil outside zone 29")
T.eq(CasteliaGates.gates(field, {map = "zone:31", vars = {}}), nil, "gates nil outside zone 29")

-- 6. Damaged script member fails closed on doorway markers without blanket passability.
local damagedCart = {
  archive = function(_, pth) return cart:archive(pth) end,
  member = function(_, pth, idx)
    if pth == "a/0/5/7" and idx == z.script then return string.rep("\0", 32) end
    return cart:member(pth, idx)
  end,
}
local damagedField = Field.new(damagedCart)
local dData, dErr = CasteliaGates.load(damagedField)
T.eq(dData, nil, "damaged script rejected")
T.eq(dErr, "Missing or damaged Castelia Gym gate data.", "clear error message")
local openedP = {map = "zone:29", vars = {[0x4000]=1,[0x4001]=1,[0x4002]=1,[0x4003]=1,[0x4004]=1,[0x4005]=1,[0x4006]=1,[0x4007]=1}}
T.eq(CasteliaGates.blocked(damagedField, openedP, 38, 29), true, "damaged data fails closed on doorway")
T.eq(CasteliaGates.blocked(damagedField, openedP, 32, 34), false, "damaged data leaves ordinary floor alone")

T.finish("Black Castelia gates")
