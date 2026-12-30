-- Big Stadium and Small Court daily schedule, trainer pool, dynamic actors
-- and repeat-limit script commands (IRBO OV10 0x0215F2F0..0x0215F62C, a/2/0/9).
local Binary = require("src.import.gen5.Binary")
local Stadium = {
  archive = "a/2/0/9",
  count = 107,
  recordSize = 8,
  visitorBase = 55, -- 0x37
  visitorPool = 52, -- 0x34 (records 55..106)
  missing = "Missing or damaged stadium data. Please re-import Black.",
}

local zones = {
  [79] = "lobby", [84] = "lobby",
  [81] = "field", [82] = "field", [83] = "field",
  [86] = "field", [87] = "field",
}

local cache = setmetatable({}, {__mode = "k"})

local function parse(cart)
  local arc = cart:archive(Stadium.archive)
  assert(arc and arc.count == 1, Stadium.missing)
  local bytes = cart:member(Stadium.archive, 0)
  assert(type(bytes) == "string" and #bytes == Stadium.count * Stadium.recordSize, Stadium.missing)
  local r = Binary.reader(bytes)
  local records = {}
  for i = 0, Stadium.count - 1 do
    local at = i * 8
    local slot = r.u16(at)
    local tier = r.u16(at + 2)
    local model = r.u16(at + 4)
    local trainer = r.u16(at + 6)
    assert(tier >= 1 and tier <= 4 and trainer >= 1 and trainer <= 615, Stadium.missing)
    records[i] = {slot = slot, tier = tier, model = model, trainer = trainer}
  end
  return records
end

function Stadium.load(cart)
  if not cart then return nil, Stadium.missing end
  local hit = cache[cart]
  if hit ~= nil then
    if hit then return hit end
    return nil, Stadium.missing
  end
  local ok, records = pcall(parse, cart)
  if not ok then
    cache[cart] = false
    return nil, Stadium.missing
  end
  cache[cart] = records
  return records
end

function Stadium.available(field)
  local records, err = Stadium.load(field and field.cart)
  if not records then return false, err end
  return true
end

-- OV10 0x0215F608: linear search over records 0..106 by (slot, tier);
-- falls back to index 0 when no pair matches.
function Stadium.lookup(records, slot, tier)
  for i = 0, Stadium.count - 1 do
    local rec = records[i]
    if rec.slot == slot and rec.tier == tier then return rec, i end
  end
  return records[0], 0
end

local function stageOverride(s, actorId, scriptId, modelId)
  local actor = assert(s.zone.actors and s.zone.actors[actorId], "missing stadium actor " .. actorId)
  s.stadiumPending = s.stadiumPending or {}
  local entry = s.stadiumPending[actor.id]
  if not entry then
    entry = {}
    s.stadiumPending[actor.id] = entry
  end
  if scriptId then entry.script = scriptId end
  if modelId then entry.model = modelId end
end

-- Reconstruct field overrides deterministically from the zone's own init
-- script (e1) and persisted player state (badges, 0x960, 0x411F..0x4124)
-- when Continue loads directly inside a Stadium/Court field.
local function reconstruct(field, p, z)
  local records = Stadium.load(field.cart)
  if not records or not z.script then return nil end
  local r = Binary.reader(field.cart:member("a/0/5/7", z.script))
  local pc = 4 + r.s32(0) -- entry 1
  local vars = p.vars or {}
  local flags = p.flags or {}
  local badges = p.badges or {}
  local overrides = {}
  local open = false
  local temp = {}
  local stack = {}
  local function readVal(id)
    if id >= 0x8000 then return temp[id] or 0 end
    if id >= 0x4000 then return vars[id] or 0 end
    return id
  end
  local function setEntry(actorId, scriptId, modelId)
    local o = overrides[actorId]
    if not o then o = {}; overrides[actorId] = o end
    if scriptId then o.script = scriptId end
    if modelId then o.model = modelId end
  end
  -- Walk entry 1 cleanly (pure read-only evaluation, no player mutation).
  for _ = 1, 256 do
    if pc + 2 > r.size then break end
    local op = r.u16(pc)
    pc = pc + 2
    if op == 0x02 or op == 0x1d then break
    elseif op == 0x08 then stack[#stack + 1] = r.u16(pc); pc = pc + 2
    elseif op == 0x09 then stack[#stack + 1] = readVal(r.u16(pc)); pc = pc + 2
    elseif op == 0x10 then stack[#stack + 1] = flags[r.u16(pc)] and 1 or 0; pc = pc + 2
    elseif op == 0x11 then
      local cmp = r.u16(pc); pc = pc + 2
      local b, a = table.remove(stack) or 0, table.remove(stack) or 0
      local res = cmp == 1 and a == b or cmp == 6 and (a ~= 0 or b ~= 0)
        or cmp == 7 and (a ~= 0 and b ~= 0) or false
      stack[#stack + 1] = res and 1 or 0
    elseif op == 0x1f then
      local cmp = r.u8(pc); local disp = r.s32(pc + 1); pc = pc + 5
      if cmp == 255 and (table.remove(stack) or 0) == 0 then pc = pc + disp end
    elseif op == 0x23 or op == 0x24 then pc = pc + 2
    elseif op == 0x28 then
      local dst, val = r.u16(pc), r.u16(pc + 2); pc = pc + 4
      if dst >= 0x8000 then temp[dst] = val end
    elseif op == 0xd5 then
      local dst, id = r.u16(pc), readVal(r.u16(pc + 2)); pc = pc + 4
      if dst >= 0x8000 then temp[dst] = badges[id + 1] and 1 or 0 end
    elseif op == 0x1f4 then open = true
    elseif op == 0x1f5 then open = false
    elseif op == 0x25c then pc = pc + 12
    elseif op == 0x1f6 then
      local slot, actorId, tier = readVal(r.u16(pc)), readVal(r.u16(pc + 2)), readVal(r.u16(pc + 4))
      pc = pc + 6
      if open then
        local rec = Stadium.lookup(records, slot, tier)
        setEntry(actorId, 3000 + rec.trainer)
      end
    elseif op == 0x1f3 then
      local slot, aA, aB, tier = readVal(r.u16(pc)), readVal(r.u16(pc + 2)),
        readVal(r.u16(pc + 4)), readVal(r.u16(pc + 6))
      pc = pc + 8
      if open then
        local rec = Stadium.lookup(records, slot, tier)
        setEntry(aA, 3000 + rec.trainer)
        setEntry(aB, 5000 + rec.trainer)
      end
    elseif op == 0x1f7 then
      local a1, a2, a3 = readVal(r.u16(pc)), readVal(r.u16(pc + 2)), readVal(r.u16(pc + 4))
      local r1, r2, r3 = readVal(r.u16(pc + 6)), readVal(r.u16(pc + 8)), readVal(r.u16(pc + 10))
      pc = pc + 12
      if open then
        local pairs3 = {{a1, r1}, {a2, r2}, {a3, r3}}
        for _, item in ipairs(pairs3) do
          local rec = records[item[2]]
          if rec then setEntry(item[1], 3000 + rec.trainer, rec.model) end
        end
      end
    else break end
  end
  return overrides
end

function Stadium.isZone(id)
  return zones[id] ~= nil
end

-- Apply dynamic script/model overrides to a Stadium/Court actor without
-- mutating the cached zone record. Safe during Continue and field renders.
function Stadium.applyActor(field, p, z, a)
  local kind = z and zones[z.id]
  if not kind then return a end
  if kind == "lobby" then
    if a.model == 162 and p.vars and p.vars[0x4020] then
      local model = p.vars[0x4020]
      local texture = field.models and field.models[model]
      if texture then
        local copy = {}
        for k, v in pairs(a) do copy[k] = v end
        copy.model, copy.texture = model, texture
        return copy
      end
    end
    return a
  end
  local active = field.stadiumActors
  if not active or active.map ~= p.map then
    local built = reconstruct(field, p, z)
    if not built then return a end
    active = {map = p.map, actors = built}
    field.stadiumActors = active
  end
  local o = active.actors[a.id]
  if not o then return a end
  local copy = {}
  for k, v in pairs(a) do copy[k] = v end
  if o.script then copy.script = o.script end
  if o.model then
    copy.model = o.model
    local texture = field.models and field.models[o.model]
    if texture then copy.texture = texture end
  end
  return copy
end

-- OV10 0x0215F52C: pick 6 distinct visitor record indices from 55..106.
function Stadium.drawVisitors(rng)
  local chosen = {}
  local used = {}
  local rand = rng or math.random
  for step = 1, 6 do
    local remaining = Stadium.visitorPool - (step - 1)
    local pick = rand(0, remaining - 1)
    local slot = 0
    while slot < Stadium.visitorPool do
      if not used[slot] then
        if pick == 0 then break end
        pick = pick - 1
      end
      slot = slot + 1
    end
    used[slot] = true
    chosen[step] = slot + Stadium.visitorBase
  end
  return chosen
end

function Stadium.install(C)
  -- OV10 0x0215F2F0: load a/2/0/9 (107 x 8-byte stadium trainer records).
  C[0x01f4] = function(s)
    local records, err = Stadium.load(s.g.cart)
    assert(records, err)
    s.stadium = records
    s.stadiumPending = nil
  end

  -- OV10 0x0215F318: commit staged actor overrides and release table handle.
  C[0x01f5] = function(s)
    if s.stadiumPending and s.g.field then
      s.g.field.stadiumActors = {map = s.g.player.map, actors = s.stadiumPending}
    end
    s.stadium = nil
    s.stadiumPending = nil
  end

  -- OV10 0x0215F4F4: clear defeated flags for all 107 stadium trainers.
  C[0x01f8] = function(s)
    local records = assert(s.stadium, "stadium table not loaded")
    local defeated = s.g.player.defeatedTrainers
    if not defeated then return end
    for i = 0, Stadium.count - 1 do
      defeated[records[i].trainer] = nil
    end
  end

  -- OV10 0x0215F52C: write 6 distinct random visitor indices (55..106).
  C[0x025c] = function(s)
    assert(s.stadium, "stadium table not loaded")
    local dests = {}
    for i = 1, 6 do dests[i] = s:word() end
    local picks = Stadium.drawVisitors()
    for i = 1, 6 do s:write(dests[i], picks[i]) end
  end

  -- OV10 0x0215F33C: bind single stadium trainer script (3000 + trainer).
  C[0x01f6] = function(s)
    local records = assert(s.stadium, "stadium table not loaded")
    local slot, actorId, tier = s:value(), s:value(), s:value()
    local rec = Stadium.lookup(records, slot, tier)
    stageOverride(s, actorId, 3000 + rec.trainer)
  end

  -- OV10 0x0215F3A4: bind doubles stadium pair scripts (3000 + tr, 5000 + tr).
  C[0x01f3] = function(s)
    local records = assert(s.stadium, "stadium table not loaded")
    local slot, actorA, actorB, tier = s:value(), s:value(), s:value(), s:value()
    local rec = Stadium.lookup(records, slot, tier)
    stageOverride(s, actorA, 3000 + rec.trainer)
    stageOverride(s, actorB, 5000 + rec.trainer)
  end

  -- OV10 0x0215F424: bind 3 daily visitors' models and scripts from indices.
  C[0x01f7] = function(s)
    local records = assert(s.stadium, "stadium table not loaded")
    local a1, a2, a3 = s:value(), s:value(), s:value()
    local r1, r2, r3 = s:value(), s:value(), s:value()
    for _, pair in ipairs({{a1, r1}, {a2, r2}, {a3, r3}}) do
      local rec = assert(records[pair[2]], "invalid stadium record " .. tostring(pair[2]))
      stageOverride(s, pair[1], 3000 + rec.trainer, rec.model)
    end
  end
end

return Stadium
