local Palette = require("src.render.Palette")
local PaletteFX = require("src.render.PaletteFX")
local Strings = require("src.core.Strings")
local Colors = {}
local keys = {[3]="gen3Colors", [4]="heartgoldColors", [5]="blackColors"}
local native = {[3]="GEN 3", [4]="GEN 4", [5]="GEN 5"}

local grays = PaletteFX.GRAYS
local modes = {
  {"ogred", "OG RED", PaletteFX.OG_RED_SOFT_BG}, {"ogblue", "OG BLUE", PaletteFX.GBC_BG_BLUE},
  {"og", "OG", grays}, {"og_inv", "OG INV", {grays[4], grays[3], grays[2], grays[1]}},
  {"classic", "CLASSIC", PaletteFX.CLASSIC},
}
local byId = {}
for _, mode in ipairs(modes) do byId[mode[1]] = mode end
Colors.PICTURE = {black=0.24, white=0.8, gamma=0.984, contrast=1.233, brightness=-0.022}
Colors.CUTS = {0.83, 0.46, 0.16}

function Colors.thresholds()
  local p, out = Colors.PICTURE, {}
  for i, cut in ipairs(Colors.CUTS) do
    local level = (cut - 0.5 - p.brightness) / p.contrast + 0.5
    out[i] = p.black + level ^ p.gamma * (p.white - p.black)
  end
  return out
end

function Colors.key(gen)
  return keys[gen or require("src.core.GameVersion").generation()] or keys[4]
end

function Colors.get(opts, gen)
  local id = opts[Colors.key(gen)]
  return type(id) == "string" and id or ""
end

function Colors.set(opts, id, gen)
  opts[Colors.key(gen)] = id ~= "" and id or nil
end

function Colors.ramp(id)
  return byId[id] and byId[id][3] or Palette.ramp(id)
end

function Colors.label(opts, gen)
  local id = Colors.get(opts, gen)
  if byId[id] then return Strings(byId[id][2]) end
  if Palette.ramp(id) then return Palette.label(id) end
  return native[gen or require("src.core.GameVersion").generation()] or native[4]
end

function Colors.modes(gen)
  local out = {{native[gen] or native[4], ""}}
  for _, mode in ipairs(modes) do out[#out+1] = {mode[2], mode[1]} end
  return out
end
function Colors.step(opts, dir, gen)
  local list, at = Colors.modes(gen), 1
  for i, mode in ipairs(list) do if mode[2] == Colors.get(opts, gen) then at = i end end
  Colors.set(opts, list[(at - 1 + dir) % #list + 1][2], gen)
end

local active
function Colors.apply(opts, gen)
  active = Colors.ramp(Colors.get(opts, gen))
end

function Colors.reset()
  active, Colors.raw, Colors.rawRect = nil, nil, nil
end
function Colors.active()
  return active ~= nil
end
function Colors.paper()
  if active then return active[1][1]/255, active[1][2]/255, active[1][3]/255 end
end

local shader
function Colors.shader()
  if not shader then
    shader = love.graphics.newShader([[
      extern vec3 c0; extern vec3 c1; extern vec3 c2; extern vec3 c3;
      extern vec3 cuts;
      extern float layer;
      vec4 effect(vec4 color, Image tex, vec2 tc, vec2 sc) {
        vec4 p = Texel(tex, tc);
        float cover = layer > 0.5 ? p.a : 1.0;
        float light = dot(p.rgb, vec3(0.299, 0.587, 0.114)) / max(cover, 0.001);
        vec3 mapped = light > cuts.x ? c0 : (light > cuts.y ? c1 : (light > cuts.z ? c2 : c3));
        return vec4(mapped * cover, p.a) * color;
      }
    ]])
    shader:send("cuts", Colors.thresholds())
  end
  return shader
end
function Colors.keepRaw(x, y, w, h)
  local canvas = love.graphics.getCanvas()
  if type(canvas) == "table" then canvas = canvas[1] end
  if type(canvas) == "table" then canvas = canvas[1] end
  Colors.raw, Colors.rawRect = canvas, {x, y, w, h}
end

function Colors.takeRaw(canvas)
  local rect = Colors.raw == canvas and Colors.rawRect or nil
  Colors.raw, Colors.rawRect = nil, nil
  return rect
end

function Colors.use(target, layer)
  local raw = Colors.raw == target
  if raw then Colors.raw = nil end
  if raw or not active then return false end
  local sh = Colors.shader()
  PaletteFX.sendShades(sh, active)
  sh:send("layer", layer and 1 or 0)
  love.graphics.setShader(sh)
  return true
end

local recolored = {}
function Colors.recolor(target, opts)
  opts = opts or {}
  local g = love.graphics
  g.push("all")
  if not Colors.use(target, opts.layer) then g.pop(); return target end
  local slot = opts.layer and "layer" or "main"
  local out = recolored[slot]
  local w, h, dpi = target:getWidth(), target:getHeight(), target:getDPIScale()
  if not out or out:getWidth() ~= w or out:getHeight() ~= h or out:getDPIScale() ~= dpi then
    if out then out:release() end
    out = g.newCanvas(w, h, {dpiscale=dpi})
    recolored[slot] = out
  end
  out:setFilter(opts.filter or "nearest", opts.filter or "nearest")
  local sh = g.getShader()
  local function pass(shader, rect)
    g.setShader(shader)
    if rect then g.setScissor(rect[1], rect[2], rect[3], rect[4]) else g.setScissor() end
    g.draw(target)
  end
  g.setCanvas(out)
  g.origin()
  g.setColor(1, 1, 1, 1)
  g.setBlendMode("replace", "premultiplied")
  if opts.region then pass(nil) end
  pass(sh, opts.region)
  if opts.keep then pass(nil, opts.keep) end
  g.pop()
  return out
end

return Colors
