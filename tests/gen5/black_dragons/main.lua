-- Isolated LÖVE 11.5 frame checks for eighth Gym (Opelucid, zone:121) dragon
-- visuals via DragonView.lua + Dragons.lua on verified player IRBO (a/1/6/2).
-- Prepared fixture only; no Scene.lua edits, no playthrough or save writes.
local g = love.graphics
local floor, sin, cos, tan, sqrt = math.floor, math.sin, math.cos, math.tan, math.sqrt

local format = {
  {"VertexPosition","float",3},{"VertexTexCoord","float",2},
  {"VertexColor","float",4},
}

local shaderCode = [[
extern vec3 offset;
extern vec2 turn;
extern vec3 camera;
vec4 position(mat4 transform_projection, vec4 p) {
  vec3 w = offset + vec3(dot(p.xz, turn), p.y, dot(p.xz, vec2(-turn.y, turn.x)));
  float d = dot(w.yz, camera.xy);
  float q = 1.0 - d * camera.z;
  vec2 screen = vec2(w.x, w.z * camera.x - w.y * camera.y);
  vec4 clip = transform_projection * vec4(screen, 0.0, q);
  clip.z = -d / 1024.0;
  return clip;
}
]]

local function makeRenderer()
  local Nitro = require("src.core.game4.Nitro")
  local Model = require("src.core.game4.title.Model")
  local shader = g.newShader(shaderCode)
  local pitch = floor(9688/16)*math.pi/2048
  local focal = 96/tan(floor(3640/16)*math.pi/2048)
  local rise, run = 237*sin(pitch)-4, 237*cos(pitch)
  local distance = sqrt(rise^2+run^2)
  local s, c = rise/distance, run/distance
  local inv = 1/(distance+4/s)
  local scale = focal/(distance+4/s) * 2

  local function image(set, tex, palette, wrap)
    set.images = set.images or {}
    local key = tostring(tex.name) .. "|" .. tostring(palette or "") .. "|" .. (wrap or "")
    if not set.images[key] then
      local data = love.image.newImageData(tex.width, tex.height, "rgba8", Nitro.pixels(set, tex, palette))
      local img = g.newImage(data)
      img:setFilter("nearest", "nearest")
      img:setWrap("repeat", "repeat")
      set.images[key] = img
    end
    return set.images[key]
  end

  local function meshes(bytes, set, _, anim)
    local parts = {}
    local model = Model.new(bytes, set)
    if anim then parts.anim, parts.model = anim, anim.count and model end
    for _, part in ipairs(model:skin()) do
      if #part.vertices > 0 then
        local joint = anim and anim.count and (part.node ~= 0 or anim.count == 1)
        local mesh = g.newMesh(format, part.vertices, "triangles", joint and "dynamic" or "static")
        local tex = set.textures[part.texture]
        if tex then mesh:setTexture(image(set, tex, set.palettes[part.palette], part.wrap)) end
        parts[#parts+1] = {
          mesh = mesh, alpha = part.alpha or 1,
          cull = part.faces == 2 and "back" or part.faces == 1 and "front" or "none",
          joint = joint,
        }
      end
    end
    return parts
  end

  local function animate(parts, tick, clip)
    local anim, model = clip or parts.anim, parts.model
    if not anim then return end
    local frame = clip and math.min(tick, anim.frames - 1) or tick % anim.frames
    if parts.frame == frame and parts.clip == clip then return end
    parts.frame, parts.clip = frame, clip
    if model then
      for i = 0, model.count - 1 do
        model:pose(i, anim:sample(frame, i, model.nodes[i].bind))
      end
      local posed = model:skin()
      for i, part in ipairs(parts) do
        if part.joint then part.mesh:setVertices(posed[i].vertices) end
      end
    end
  end

  return shader, s, c, inv, scale, meshes, animate
end

local function contrast(data)
  local lo, hi, nonZero = 3, 0, 0
  for y = 0, data:getHeight() - 1, 4 do
    for x = 0, data:getWidth() - 1, 4 do
      local r, gr, b = data:getPixel(x, y)
      local v = r + gr + b
      if v > 0.05 then nonZero = nonZero + 1 end
      if v < lo then lo = v end
      if v > hi then hi = v end
    end
  end
  return hi - lo, nonZero
end

local function verify()
  local romPath = assert(os.getenv("BLACK_ROM"), "BLACK_ROM required")
  local f = assert(io.open(romPath, "rb"))
  local cart = require("src.import.gen5.Cart").open(f:read("*a"))
  f:close()

  local Field = require("src.core.game5.Field")
  local Dragons = require("src.core.game5.field.Dragons")
  local DragonView = require("src.core.game5.field.DragonView")
  local field = Field.new(cart)
  assert(Dragons.available(field))
  assert(DragonView.load(field))

  local canvas = g.newCanvas(512, 384, {dpiscale = 1})
  local depth = g.newCanvas(512, 384, {format = "depth24stencil8", readable = false, dpiscale = 1})
  local shader, s, c, inv, scale, meshes, animate = makeRenderer()
  local scene = {field = field}

  local function renderAt(p, camX, camY, camElev, time)
    g.setCanvas({canvas, depthstencil = depth})
    g.clear(0.05, 0.05, 0.08, 1, false, true)
    g.push("all")
    g.translate(256, 192)
    g.scale(scale, scale)
    g.setDepthMode("lequal", true)
    g.setShader(shader)
    shader:send("camera", {s, c, inv})
    local count = 0
    DragonView.draw(scene, p, time, meshes, animate, function(parts, tx, h, ty, angle)
      count = count + 1
      local turn = angle and {cos(angle), sin(angle)} or {1, 0}
      shader:send("offset", {(tx - camX) * 16, h - camElev, (ty - camY) * 16})
      shader:send("turn", turn)
      for _, part in ipairs(parts) do
        g.setMeshCullMode(part.cull)
        g.setColor(1, 1, 1, part.alpha)
        g.draw(part.mesh)
      end
    end)
    g.pop()
    g.setCanvas()
    local data = canvas:newImageData()
    local diff, nonZero = contrast(data)
    local hash = love.data.hash("sha256", data:getString())
    data:release()
    return hash, diff, nonZero, count
  end

  local function makeP(x, y, upper, states)
    local p = {map = "zone:121", x = x, y = y, upper = upper or nil, dir = "up", flags = {}, vars = {}}
    Dragons.setState(p, states or Dragons.initial())
    return p
  end

  -- 1. Dragon 1 pose changes: initial state=1 vs state=2 (D1-R) vs state=0 (solved)
  -- Aim camera at Dragon 1's neck junction n10 (42, 12) where head/neck swings.
  local st1 = Dragons.initial()
  local st2 = Dragons.initial(); st2[1] = {state = 2, side0 = 1, side1 = 0}
  local st0 = Dragons.initial(); st0[1] = {state = 0, side0 = 0, side1 = 0}
  local h1, c1, nz1, n1 = renderAt(makeP(42, 22, false, st1), 42, 12, 0, 0)
  local h2, c2, nz2, n2 = renderAt(makeP(42, 22, false, st2), 42, 12, 0, 0)
  local h0, c0, nz0, n0 = renderAt(makeP(42, 22, false, st0), 42, 12, 0, 0)
  assert(n1 == 16 and n2 == 16 and n0 == 16, "all 16 props drawn at Dragon 1")
  assert(c1 > 0.3 and nz1 > 200 and c2 > 0.3 and c0 > 0.3, "Dragon 1 frames non-blank")
  assert(h1 ~= h2 and h2 ~= h0 and h1 ~= h0, "Dragon 1 states 1/2/0 render distinct frames")

  -- 2. Live 0x199 head transition animation (state 1 -> 2, clip 6) changes across ticks
  field.dragonAnim = {kind = "head", dragon = 1, from = 1, to = 2, clip = 6, start = 0, duration = 81/30}
  local ha0 = renderAt(makeP(42, 22, false, st1), 42, 12, 0, 0)
  local ha1 = renderAt(makeP(42, 22, false, st1), 42, 12, 0, 1.0)
  local ha2 = renderAt(makeP(42, 22, false, st1), 42, 12, 0, 2.7)
  field.dragonAnim = nil
  assert(ha0 ~= ha1 and ha1 ~= ha2, "Dragon 1 head animation changes pixels over time")

  -- 3. Switch BTP0 texture swap (rest frame 0 vs pressed frame 15)
  local hs0 = renderAt(makeP(47, 22, false, st1), 47, 22, 0, 0)
  field.dragonAnim = {kind = "switch", dragon = 1, side = 1, start = 0, duration = 27/30}
  local hs1 = renderAt(makeP(47, 22, false, st1), 47, 22, 0, 0.5)
  field.dragonAnim = nil
  assert(hs0 ~= hs1, "Switch BTP0 press swaps visible texture")

  -- 4. Dragon 0 rotated 180 deg: aim at neck junction n30 (12, 40)
  local d0_0 = Dragons.initial(); d0_0[0] = {state = 0, side0 = 0, side1 = 0}
  local hd3, cd3, nzd3 = renderAt(makeP(12, 29, false, st1), 12, 40, 0, 0)
  local hd0, cd0, nzd0 = renderAt(makeP(12, 29, false, d0_0), 12, 40, 0, 0)
  assert(cd3 > 0.3 and nzd3 > 200 and cd0 > 0.3 and nzd0 > 200, "Dragon 0 frames non-blank")
  assert(hd3 ~= hd0, "Dragon 0 states 3 vs 0 render distinct frames")

  -- 5. Foreground upper-dragon hiding (entrance ground vs upper bridge at same XY)
  local heGround, _, _, ng = renderAt(makeP(27, 49, false, st1), 27, 26, 48, 0)
  local heUpper, _, _, nu = renderAt(makeP(27, 49, true, st1), 27, 26, 48, 0)
  assert(ng == 10 and nu == 16, "foreground hiding toggles 10 vs 16 props")
  assert(heGround ~= heUpper, "foreground hiding visibly removes upper dragon & arch")

  assert(package.loaded["src.core.game5.native.Client"] == nil, "no legacy runtime loaded")
  print(string.format("PASS LOVE DragonView visual check (D1 states 1/2/0 distinct, head anim 3f distinct, switch BTP0 distinct, D0 180-deg distinct, fg-hide %d vs %d props distinct)", ng, nu))
end

function love.load()
  local ok, err = pcall(verify)
  g.setCanvas()
  if not ok then
    io.stderr:write("FAIL: " .. tostring(err) .. "\n")
    love.event.quit(1)
    return
  end
  love.event.quit(0)
end
