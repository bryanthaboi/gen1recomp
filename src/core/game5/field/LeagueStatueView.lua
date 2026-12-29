-- Pokémon League courtyard (zone:137) 3D statue, central shaft glow, four
-- Elite Four emblems, and 0x01bb descent renderer (#4471).
-- Verified from supplied IRBO data:
--   - OV49 (0x021f3714..0x021f3a08): six objects loaded from a/1/5/7
--       Obj 0: BMD 0 + BTA 10 (statue; anim active iff all 4 E4 flags set)
--       Obj 1: BMD 2 + BTA 13 (shaft light beam; anim active iff all 4 E4 flags set)
--       Obj 2: BMD 4 + BTA 19/15 (SE emblem, flag 0x96b / Caitlin)
--       Obj 3: BMD 5 + BTA 20/16 (NW emblem, flag 0x96a / Grimsley)
--       Obj 4: BMD 6 + BTA 21/17 (SW emblem, flag 0x969 / Shauntal)
--       Obj 5: BMD 7 + BTA 22/18 (NE emblem, flag 0x96c / Marshal)
--   - OV10 (0x0216c0e8..0x0216c1fe): 0x01bb descent uses a/1/5/7[24] (61
--     float32 (x, y, z) samples, 1 sample per 30 Hz tick) applied to both
--     Obj 0 (statue) and player Y while camera remains on the courtyard rim.
local Binary = require("src.import.gen5.Binary")
local Nitro = require("src.core.game4.Nitro")
local Model = require("src.core.game4.title.Model")
local Materials = require("src.core.game4.title.Materials")
local League = require("src.core.game5.field.League")
local floor = math.floor

local LeagueStatueView = {
  archive = "a/1/5/7",
  missing = "Missing or damaged League statue data. Please re-import Black.",
  descentTicks = 61,
  descentDuration = 61 / 30,
}

-- Verified IRBO a/1/5/7 member byte lengths (total NARC 51,428 bytes, 26 members).
local bmdMembers = {
  [0] = 12228,
  [2] = 5760,
  [4] = 1660,
  [5] = 1660,
  [6] = 1660,
  [7] = 1660,
}

local btaMembers = {
  [10] = {252, 211},
  [13] = {292, 61},
  [15] = {372, 31},
  [16] = {372, 31},
  [17] = {372, 31},
  [18] = {372, 31},
  [19] = {252, 31},
  [20] = {252, 31},
  [21] = {252, 31},
  [22] = {252, 31},
}

-- OV49 (+0x1e4..+0x228) world coordinates in 16-unit tiles, matching
-- RailCamera's 0.5-centered world space (grid tile (tx, ty) sits at
-- (tx + 0.5, ty + 0.5); no extra Scene offset needed).
local courtyardObjects = {
  {id = 0, model = 0, x = 32, z = 42, allFour = true, lit = 10, moves = true},
  {id = 1, model = 2, x = 32, z = 42, allFour = true, lit = 13},
  {id = 2, model = 4, x = 34, z = 44, flag = 0x96b, locked = 19, lit = 15},
  {id = 3, model = 5, x = 28, z = 39, flag = 0x96a, locked = 20, lit = 16},
  {id = 4, model = 6, x = 28, z = 44, flag = 0x969, locked = 21, lit = 17},
  {id = 5, model = 7, x = 34, z = 39, flag = 0x96c, locked = 22, lit = 18},
}

-- Pure-Lua IEEE-754 little-endian float32 reader (rejects NaN/Inf).
local function readFloat32(r, at)
  local bits = r.u32(at)
  local sign = bits >= 0x80000000 and -1 or 1
  local exp = floor(bits / 0x800000) % 256
  local frac = bits % 0x800000
  assert(exp ~= 255, "non-finite float32 in league statue curve")
  if exp == 0 then
    if frac == 0 then return 0 end
    return sign * math.ldexp(frac, -149)
  end
  return sign * math.ldexp(0x800000 + frac, exp - 150)
end

local function decodeCurve(bytes, expectedCount)
  assert(#bytes == 8 + expectedCount * 12, "invalid league statue curve size")
  local r = Binary.reader(bytes)
  assert(r.u32(0) == expectedCount and r.u32(4) == 0x10000, "invalid league statue curve header")
  local samples = {}
  for i = 0, expectedCount - 1 do
    local off = 8 + i * 12
    samples[i] = {
      x = readFloat32(r, off),
      y = readFloat32(r, off + 4),
      z = readFloat32(r, off + 8),
    }
  end
  return {count = expectedCount, samples = samples}
end

local function decode(field)
  local okArc, archive = pcall(field.cart.archive, field.cart, LeagueStatueView.archive)
  assert(okArc and archive and archive.count == 26, "invalid league statue archive")
  local out = {bmd = {}, bta = {}}
  for id, size in pairs(bmdMembers) do
    local bytes = archive.member(id)
    assert(#bytes == size, "invalid league statue model " .. id)
    local set = Nitro.textures(bytes)
    local model = Model.new(bytes, set)
    local parts = model:skin()
    assert(#parts > 0, "empty league statue model " .. id)
    for _, part in ipairs(parts) do
      Nitro.pixels(set, set.textures[part.texture], set.palettes[part.palette])
    end
    out.bmd[id] = {bytes = bytes, set = set}
  end
  for id, spec in pairs(btaMembers) do
    local bytes = archive.member(id)
    assert(#bytes == spec[1], "invalid league statue texture anim " .. id)
    local anim = Materials.textureAnimation(bytes)
    assert(anim.frames == spec[2], "unexpected league statue texture anim frames " .. id)
    out.bta[id] = anim
  end
  out.descent = decodeCurve(archive.member(24), LeagueStatueView.descentTicks)
  return out
end

function LeagueStatueView.load(field)
  if not field or not field.cart then return nil, LeagueStatueView.missing end
  if field.leagueStatueResources ~= nil then
    if field.leagueStatueResources then return field.leagueStatueResources end
    return nil, LeagueStatueView.missing
  end
  local ok, res = pcall(decode, field)
  field.leagueStatueResources = ok and res or false
  if ok then return res end
  return nil, LeagueStatueView.missing
end

function LeagueStatueView.available(field)
  local res, err = LeagueStatueView.load(field)
  if not res then return nil, err end
  return true
end

-- Sample verified a/1/5/7[24] Y displacement (field units) for an active
-- 0x01bb descent. Returns 0 at rest or if visual resources are unavailable.
function LeagueStatueView.descentY(field, time)
  local state = field and field.leagueStatue
  if not state then return 0 end
  local res = LeagueStatueView.load(field)
  if not res or not res.descent then return 0 end
  local curve = res.descent
  local last = curve.count - 1
  local f
  if state.frame ~= nil then
    f = math.max(0, math.min(last, state.frame))
  else
    local elapsed = math.max(0, (time or 0) - (state.start or 0))
    local duration = state.duration or LeagueStatueView.descentDuration
    if duration <= 0 then
      f = last
    else
      f = math.min(last, (elapsed / duration) * last)
    end
  end
  local i0 = floor(f)
  local i1 = math.min(last, i0 + 1)
  local alpha = f - i0
  local y0, y1 = curve.samples[i0].y, curve.samples[i1].y
  return y0 + (y1 - y0) * alpha
end

-- Vertical lift applied to the player sprite in Scene.draw while descending
-- with the statue during 0x01bb (matches OV10 0x0216c182..0x0216c19e).
function LeagueStatueView.heroLift(field, time)
  return LeagueStatueView.descentY(field, time)
end

-- Build the ordered list of courtyard statue/shaft/emblem draw descriptors
-- for zone:137. Pure and testable without LÖVE graphics.
function LeagueStatueView.props(field, p, time)
  if not p or p.map ~= League.zones.courtyard then return {} end
  local res = LeagueStatueView.load(field)
  if not res then return {} end
  local flags = type(p.flags) == "table" and p.flags or {}
  local unlocked = League.allDefeated(p)
  local statueY = LeagueStatueView.descentY(field, time)
  local tick = floor(math.max(0, time or 0) * 30)
  local list = {}
  for _, spec in ipairs(courtyardObjects) do
    local clip
    if spec.allFour then
      clip = unlocked and spec.lit or nil
    else
      clip = flags[spec.flag] and spec.lit or spec.locked
    end
    local anim = clip and res.bta[clip] or nil
    list[#list + 1] = {
      id = spec.id,
      model = spec.model,
      defaultClip = spec.lit,
      clip = clip,
      frame = anim and (tick % anim.frames) or nil,
      x = spec.x,
      y = spec.moves and statueY or 0,
      z = spec.z,
      active = spec.allFour and unlocked or (spec.flag and flags[spec.flag] == true) or false,
    }
  end
  return list
end

local function resetScroll(parts)
  if parts.frame ~= nil or parts.clip ~= nil then
    parts.frame, parts.clip = nil, nil
  end
  for _, part in ipairs(parts) do
    if part.scroll then part.scroll = nil end
  end
end

-- Signature matches CoasterView.draw / DragonView.draw for Scene.lua.
function LeagueStatueView.draw(scene, p, time, meshes, animate, drawModel)
  local field = scene.field
  local res = LeagueStatueView.load(field)
  if not res then return false end
  local items = LeagueStatueView.props(field, p, time)
  if #items == 0 then return false end

  scene.leagueStatueMeshes = scene.leagueStatueMeshes or {}
  local cache = scene.leagueStatueMeshes
  for _, item in ipairs(items) do
    local parts = cache[item.id]
    if not parts then
      local asset = res.bmd[item.model]
      parts = meshes(asset.bytes, asset.set, nil, res.bta[item.defaultClip])
      cache[item.id] = parts
    end
    if item.clip then
      animate(parts, item.frame, res.bta[item.clip])
    else
      resetScroll(parts)
    end
    drawModel(parts, item.x, item.y, item.z)
  end
  return true
end

return LeagueStatueView
