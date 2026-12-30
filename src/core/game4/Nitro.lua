-- Static Nitro field models. Offsets in a dictionary are relative to its
-- enclosing resource, not the file (NNSG3dRes* in g3d/binres/res_struct.h).
local Binary = require("src.import.gen5.Binary")
local Nitro = {}
local floor = math.floor

local function dict(r, base, visit)
  local e = base + r.u16(base + 6)
  local stride, names = r.u16(e), e + r.u16(e + 2)
  for i = 0, r.u8(base + 1) - 1 do
    local name = r.sub(names + i * 16, 16):gsub("%z.*", "")
    visit(name, e + 4 + stride * i, i)
  end
end
Nitro.dictionary = dict

function Nitro.textures(bytes)
  local r = Binary.reader(bytes)
  local t = r.u32(12 + r.u16(14) * 4)
  assert(r.sub(t, 4) == "TEX0", "Missing field texture block")
  -- Model materials reference names, while field animations store zero-based
  -- dictionary indexes. Keep both views of the same entries.
  local set = { r = r, textures = {}, palettes = {}, images = {},
    textureByIndex = {}, paletteByIndex = {} }
  dict(r, t + r.u16(t + 14), function(name, at, i)
    local f = r.u16(at + 2)
    local tex = {
      offset = t + r.u32(t + 20) + r.u16(at) * 8,
      width = 8 * 2 ^ (floor(f / 16) % 8),
      height = 8 * 2 ^ (floor(f / 128) % 8),
      format = floor(f / 1024) % 8, clear = floor(f / 8192) % 2 == 1,
    }
    set.textures[name], set.textureByIndex[i] = tex, tex
  end)
  dict(r, t + r.u16(t + 52), function(name, at, i)
    local palette = t + r.u32(t + 56) + r.u16(at) * 8
    set.palettes[name], set.paletteByIndex[i] = palette, palette
  end)
  return set
end

local function color(v)
  return floor((v % 32) * 255 / 31 + 0.5)
end

-- Palette formats used by the land and prop banks, including A3I5/A5I3.
function Nitro.pixels(set, tex, palette, indices)
  local r, data, colors = set.r, {}, {}
  local f = tex.format
  local perByte = f == 2 and 4 or f == 3 and 2 or 1
  local count = ({32, 4, 16, 256, 0, 8})[f]
  assert(count and count > 0 and tex.width * tex.height <= 1024 * 1024, "Invalid map texture")
  local raw = indices or r.sub(tex.offset, tex.width * tex.height / perByte)
  for i = 0, tex.width * tex.height - 1 do
    local v = raw:byte(1 + floor(i / perByte))
    if perByte > 1 then v = floor(v / count ^ (i % perByte)) % count end
    if not colors[v] then
      local index = v % count
      local rgb = r.u16(palette + 2 * index)
      local a = (f == 1 or f == 6) and floor(255 * floor(v / count) / (256 / count - 1))
        or (tex.clear and index == 0 and 0 or 255)
      colors[v] = string.char(color(rgb), color(floor(rgb / 32)), color(floor(rgb / 1024)), a)
    end
    data[i + 1] = colors[v]
  end
  return table.concat(data)
end

local function signed10(v)
  return (v + 512) % 1024 - 512
end

-- Four packed commands precede each group of parameter words. Keep the
-- previous vertex for the partial and relative position instructions.
local function triangles(r, at, length, scale, tex, state, base)
  local out, primitive, n, prev, before, first = {}, 0, 0
  local x, y, z, u, v = 0, 0, 0, 0, 0
  local red, green, blue = unpack(base or {1, 1, 1})
  local nx, ny, nz
  local function emit(a, b, c)
    out[#out + 1], out[#out + 2], out[#out + 3] = a, b, c
  end
  local function vertex()
    local point = {x * scale, y * scale, z * scale, u, v, red, green, blue, 1}
    if state then
      point.binding = state.slot
      point[10], point[11], point[12] = nx, ny, nz
    end
    n = n + 1
    if primitive == 0 then
      if n % 3 == 0 then emit(before, prev, point) end
    elseif primitive == 1 then
      if n % 4 == 1 then first = point end
      if n % 4 == 0 then emit(first, before, prev); emit(first, prev, point) end
    elseif primitive == 2 then
      if n >= 3 then
        if n % 2 == 0 then emit(prev, before, point) else emit(before, prev, point) end
      end
    elseif n >= 4 and n % 2 == 0 then
      emit(first, before, point); emit(first, point, prev)
    elseif n == 1 then first = point end
    if primitive == 3 and n % 2 == 0 then first = prev end
    before, prev = prev, point
  end
  local stop = at + length
  while at < stop do
    local commands = at
    at = at + 4
    for j = 0, 3 do
      local op = r.u8(commands + j)
      if op ~= 0 and op ~= 0x41 then
        local word = r.u32(at)
        if op == 0x40 then
          primitive, n = word % 4, 0
        elseif op == 0x14 and state and state.stack then
          state.slot = assert(state.stack[word % 32], "Missing model matrix")
        elseif op == 0x1b then
          -- Jointed shapes reapply POSSCALE after each matrix restore.
          -- This factor is already folded into the position decoder.
          assert(word == scale * 4096 * 4096 and word == r.u32(at+4) and word == r.u32(at+8),
            "Unexpected model display scale")
          at = at + 8
        elseif op == 0x20 then
          red, green, blue = word % 32 / 31, floor(word / 32) % 32 / 31, floor(word / 1024) % 32 / 31
          nx, ny, nz = nil, nil, nil
          if #out == 0 then out.painted = true end
        elseif op == 0x21 and state then
          nx, ny, nz = signed10(word)/512, signed10(floor(word/1024))/512, signed10(floor(word/1048576))/512
          red, green, blue = 1, 1, 1
        elseif op == 0x22 and tex then
          u, v = r.s16(at) / (16 * tex.width), r.s16(at + 2) / (16 * tex.height)
        elseif op >= 0x23 and op <= 0x28 then
          if op == 0x23 then
            x, y, z = r.s16(at), r.s16(at + 2), r.s16(at + 4)
            at = at + 4
          elseif op == 0x24 or op == 0x28 then
            local a, b, c = signed10(word), signed10(floor(word / 1024)), signed10(floor(word / 1048576))
            if op == 0x24 then x, y, z = a * 64, b * 64, c * 64
            else x, y, z = x + a, y + b, z + c end
          elseif op == 0x25 then x, y = r.s16(at), r.s16(at + 2)
          elseif op == 0x26 then x, z = r.s16(at), r.s16(at + 2)
          else y, z = r.s16(at), r.s16(at + 2) end
          vertex()
        elseif op ~= 0x21 and op ~= 0x22 and op ~= 0x14 then
          error(("Unsupported field display command %02x"):format(op))
        end
        at = at + 4
      end
    end
  end
  assert(at == stop, "Truncated field display list")
  return out
end
Nitro.triangles = triangles

-- Maya's texture transform for coordinates from 0 to 1, with the turn as
-- sine and cosine. The skews mix the two axes and stay away without a turn.
function Nitro.textureMatrix(out, s, t, sin, cos, moveS, moveT)
  if sin == 0 and cos == 1 then
    out.scaleU, out.scaleV = s, t
    out.offsetU, out.offsetV = -s * moveS, 1 - t + t * moveT
  else
    local ssin, scos, tsin, tcos = s * sin, s * cos, t * sin, t * cos
    out.scaleU, out.scaleV, out.skewU, out.skewV = scos, tcos, ssin, -tsin
    out.offsetU = (s - ssin - scos) / 2 - s * moveS
    out.offsetV = (tsin - tcos - t) / 2 + 1 + t * moveT
  end
  return out
end

-- The same as numbers for the shader.
function Nitro.uv(m)
  return {m.scaleU, m.scaleV, m.offsetU, m.offsetV, skew = m.skewU and {m.skewU, m.skewV}}
end

-- A material can hold a texture transform of its own. A texture animation
-- replaces it. effect is a matrix from world positions to coordinates.
local function ownMatrix(material, p, r)
  local flags, at = r.u16(p + 30), p + 44
  local function has(mask) return flags % (2 * mask) >= mask end
  if not has(1) then return end
  local s, t, sin, cos, moveS, moveT = 1, 1, 0, 1, 0, 0
  if not has(2) then s, t, at = r.s32(at) / 4096, r.s32(at + 4) / 4096, at + 8 end
  if not has(4) then sin, cos, at = r.s16(at) / 4096, r.s16(at + 2) / 4096, at + 4 end
  if not has(8) then moveS, moveT, at = r.s32(at) / 4096, r.s32(at + 4) / 4096, at + 8 end
  if has(0x2000) then
    material.effect = {}
    for i = 0, 15 do material.effect[i + 1] = r.s32(at + 4 * i) / 4096 end
  elseif s ~= 1 or t ~= 1 or sin ~= 0 or cos ~= 1 or moveS % 1 ~= 0 or moveT % 1 ~= 0 then
    material.ownUV = Nitro.uv(Nitro.textureMatrix({}, s, t, sin, cos, moveS, moveT))
  end
end

function Nitro.materials(r, mat, extend)
  local materials = {}
  dict(r, mat + 4, function(name, at, id)
    local p = mat + r.u32(at)
    materials[id] = {index = id, wrap = r.u8(p + 22), alpha = r.u8(p + 14) % 32 / 31,
      lights = r.u8(p + 12) % 16, polygonId = r.u8(p + 15) % 64,
      faces = floor(r.u8(p + 12) / 64)} -- 1 back, 2 front, 3 both
    -- The top bit makes the diffuse color that of the vertices too. It holds
    -- until a shape sets one of its own.
    local diffuse = r.u16(p + 4)
    if diffuse >= 32768 then
      materials[id].base = {diffuse % 32 / 31, floor(diffuse / 32) % 32 / 31, floor(diffuse / 1024) % 32 / 31}
    end
    ownMatrix(materials[id], p, r)
    if extend then extend(materials[id], name, p, r) end
  end)
  for offset = 0, 2, 2 do
    dict(r, mat + r.u16(mat + offset), function(name, at)
      for j = 0, r.u8(at + 2) - 1 do
        local index = r.u8(mat + r.u16(at) + j)
        materials[index][offset == 0 and "texture" or "palette"] = name
      end
    end)
  end
  return materials
end

-- What can be drawn of a shape: its picture, or plain color if the material
-- names none. A shape whose picture is missing from the bank stays out.
function Nitro.dressed(set, material, untextured)
  local tex, palette = set.textures[material.texture], set.palettes[material.palette]
  return (tex and palette or untextured and not material.texture) and true or false, tex, palette
end

-- Field models have one rigid root. Multi-part objects can request the
-- active node's transform record for each shape, and with `based` the color
-- of the material on vertices without their own. visit also hears whether the
-- shape turns towards the camera. Where joints mix or billboards turn, the
-- caller has to pose the vertices (title/Model.lua).
function Nitro.model(bytes, set, visit, options)
  local r = Binary.reader(bytes)
  assert(r.sub(0, 4) == "BMD0", "Invalid field model")
  local block = r.u32(16)
  local m
  dict(r, block + 8, function(_, at, index)
    if index == 0 then m = block + r.u32(at) end
  end)
  local mat, shp = m + r.u32(m + 8), m + r.u32(m + 12)
  local scale = r.s32(m + 28) / (4096 * 4096)
  local nodes, node
  if options and options.nodes then
    nodes = {}
    dict(r, m + 64, function(_, at, index)
      nodes[index] = {offset=m + 64 + r.u32(at), index=index}
    end)
  end
  local materials, shapes = Nitro.materials(r, mat, options and options.material), {}
  local state = options and options.normals and {}
  dict(r, shp, function(_, at, index) shapes[index] = shp + r.u32(at) end)
  local pc, active, billboard = m + r.u32(m + 4)
  while pc < mat do
    local code = r.u8(pc)
    local op = code % 32
    pc = pc + 1
    if op == 1 then break
    elseif op == 4 then active = materials[r.u8(pc)]; pc = pc + 1
    elseif op == 5 then
      local s = shapes[r.u8(pc)]
      local dressed, tex, palette = Nitro.dressed(set, active, options and options.untextured)
      if dressed then
        local vertices = triangles(r, s + r.u32(s + 8), r.u32(s + 12), scale, tex, state,
          options and options.based and active.base)
        visit(active, tex, palette, vertices, node, billboard)
      end
      pc = pc + 1
    elseif op == 6 then
      if nodes then node = nodes[r.u8(pc)] end
      billboard = false
      pc = pc + 3 + floor(code / 32) % 2 + floor(code / 64) % 2
    elseif op == 7 then
      if nodes then
        node = nodes[r.u8(pc)]
        node.billboard = true
      end
      billboard = true
      pc = pc + 1 + floor(code / 32) % 2 + floor(code / 64) % 2
    elseif op == 9 then pc = pc + 2 + 3 * r.u8(pc + 1)
    elseif op == 2 then pc = pc + 2
    elseif op == 3 then pc = pc + 1
    elseif op == 13 then -- coordinates come from the position
      active.projected = true
      pc = pc + 2
    elseif op ~= 0 and op ~= 11 then error("Unsupported field node " .. code) end
  end
end

return Nitro
