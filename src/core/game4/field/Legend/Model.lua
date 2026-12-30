-- The models of the legendary scenes, for the film and the field: meshes that
-- clips can move, in the format of Scene.lua. It makes the meshes itself.
local Binary = require("src.import.gen5.Binary")
local Nitro = require("src.core.game4.Nitro")
local Props = require("src.core.game4.Props")
local Art = require("src.core.game4.UiArt")
local Model = {}

-- Words that follow each display command.
local words = {[0x10]=1,[0x12]=1,[0x13]=1,[0x14]=1,[0x16]=16,[0x17]=12,[0x18]=16,[0x19]=12,[0x1a]=9,
  [0x1b]=3,[0x1c]=3,[0x20]=1,[0x21]=1,[0x22]=1,[0x23]=2,[0x24]=1,[0x25]=1,[0x26]=1,[0x27]=1,[0x28]=1,[0x40]=1}

-- Whether a shape draws before it sets a color or a normal, and how many
-- triangles each of its polygons became in Nitro.triangles.
local function look(r, at, length)
  local stop = at+length
  local shape, plain, kind, n = {}, nil, nil, 0
  local function close()
    local count = kind == 0 and n/3 or kind == 1 and n/4 or kind == 2 and n-2 or kind == 3 and (n-2)/2 or 0
    for _ = 1, count do shape[#shape+1] = kind%2 == 1 and 2 or 1 end
  end
  while at < stop do
    local commands = at
    at = at+4
    for i = 0, 3 do
      local op = r.u8(commands+i)
      if op == 0x40 then
        close()
        kind, n = r.u32(at)%4, 0
      elseif op == 0x20 or op == 0x21 then plain = plain or false
      elseif op >= 0x23 and op <= 0x28 then
        if plain == nil then plain = true end
        n = n+1
      end
      at = at+4*(words[op] or 0)
    end
  end
  close()
  shape.plain = plain or false
  return shape
end

-- The shapes in the order they are drawn, and whether each starts with the
-- color of its material (bit 15 of the diffuse color).
function Model.shapes(bytes)
  local r = Binary.reader(bytes)
  local block, m = r.u32(16)
  Nitro.dictionary(r, block+8, function(_, at, i) if i == 0 then m = block+r.u32(at) end end)
  local pc, stop, shp = m+r.u32(m+4), m+r.u32(m+8), m+r.u32(m+12)
  local shapes, list, dyes = {}, {}, nil
  local materials = Nitro.materials(r, m+r.u32(m+8), function(t, _, p) t.dyes = r.u16(p+4) >= 0x8000 end)
  Nitro.dictionary(r, shp, function(_, at, i)
    local s = shp+r.u32(at)
    shapes[i] = look(r, s+r.u32(s+8), r.u32(s+12))
  end)
  -- What each command of the scene takes, without the two optional bytes.
  local size = {[2]=2,[3]=1,[4]=1,[5]=1,[6]=3,[7]=1,[13]=2}
  while pc < stop do
    local code = r.u8(pc)
    local op = code%32
    if op == 1 then break end
    if op == 4 then dyes = materials[r.u8(pc+1)].dyes
    elseif op == 5 then
      local shape = shapes[r.u8(pc+1)]
      list[#list+1] = {polygons=shape, plain=shape.plain and dyes}
    end
    pc = pc+1+(op == 9 and 2+3*r.u8(pc+2) or size[op] or 0)
    if op == 6 or op == 7 then pc = pc+math.floor(code/32)%2+math.floor(code/64)%2 end
  end
  return list
end

-- The DS starts a shape with the diffuse color of its material.
local function paint(parts, bytes)
  local pose, list = parts.motion:pose(), Model.shapes(bytes)
  assert(#list == #parts and #parts == #pose.skinned, "A scene model lost a shape")
  for i, shape in ipairs(list) do
    local color = pose.skinned[i].diffuse
    parts[i].polygons = shape.polygons
    if shape.plain then
      for _, v in ipairs(pose.skinned[i].vertices) do v[6],v[7],v[8] = color[1],color[2],color[3] end
    end
  end
  -- A vertex without a normal isn't lit.
  for _, v in ipairs(pose.points) do
    if not v[10] then v.output[10],v.output[11],v.output[12] = 0,0,0 end
  end
end

-- build makes the meshes. Files of the film are compressed, those for the
-- field aren't. turn moves a vertex, for a model without clips for its joints.
-- skin is another file with the textures.
function Model.load(cart, archive, id, build, turn, skin)
  local files = {member=function(_,path,member) return Art.member(cart,path,member) end}
  local bytes = files:member(archive,id)
  local set = Nitro.textures(skin and files:member(archive,skin) or bytes)
  local parts = build(bytes,set)
  parts.motion = Props.new(files,set,bytes,archive)
  paint(parts,bytes)
  -- What a model without a clip for its joints looks like.
  local pose = parts.motion:pose()
  local skinned = pose:skin()
  if turn then for _, v in ipairs(pose.points) do turn(v.output) end end
  for i, part in ipairs(skinned) do parts[i].mesh:setVertices(part.vertices) end
  return parts
end

-- How near the middle of a part is to the camera.
function Model.depth(parts, i, back)
  local vertices, sum = parts.motion:pose().skinned[i].vertices, 0
  for _, v in ipairs(vertices) do sum = sum+v[1]*back[1]+v[2]*back[2]+v[3]*back[3] end
  return sum/#vertices
end

function Model.release(parts)
  for _, part in ipairs(parts) do part.mesh:release() end
  for _, image in pairs(parts.motion.set.images) do image:release() end
end

return Model
