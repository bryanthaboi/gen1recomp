-- VOID FILL for the DS games: land past the edge of the outdoor map.
local Fade = require("src.render.VoidFade")
local Strings = require("src.core.Strings")
local VoidFill = {mode="fade"}
VoidFill.__index = VoidFill
local modes = {"fade", "water", "trees", "black"}
local labels = {fade="FADE", water="WATER", trees="TREES", black="BLACK"}
local keys = {[4]="heartgoldVoidFill", [5]="blackVoidFill"}
VoidFill.MODES = modes

function VoidFill.key(gen)
  return keys[gen or require("src.core.GameVersion").generation()] or keys[4]
end

function VoidFill.get(opts, gen)
  local mode = opts[VoidFill.key(gen)]
  return labels[mode] and mode or "fade"
end

function VoidFill.label(opts, gen)
  return Strings(labels[VoidFill.get(opts, gen)])
end

function VoidFill.apply(opts, gen)
  VoidFill.mode = VoidFill.get(opts, gen)
end

function VoidFill.step(opts, dir, gen)
  local at = 1
  for i, mode in ipairs(modes) do if mode == VoidFill.get(opts, gen) then at = i end end
  opts[VoidFill.key(gen)] = modes[(at - 1 + (dir or 1)) % #modes + 1]
end

-- kinds: {[land model]="trees", "water" or a kind only FADE uses}. at(x, y) answers a cell's model and map.
function VoidFill.new(kinds, width, height, at)
  local self = setmetatable({borders={}, near={}, models={}}, VoidFill)
  for y = 0, height - 1 do
    for x = 0, width - 1 do
      local model, map = at(x, y)
      if model then
        self.models[#self.models+1] = {x=x, y=y, model=model, map=map, kind=kinds[model]}
      end
    end
  end
  return self
end

local function apart(a, x, y) return math.max(math.abs(a.x - x), math.abs(a.y - y)) end

-- The filler closest to a map, and of those the most common one.
function VoidFill:border(map, mode)
  local key = mode .. "/" .. tostring(map)
  if self.borders[key] ~= nil then return self.borders[key] end
  local best, least, count, own = false, math.huge, {}, {}
  for _, cell in ipairs(self.models) do
    if cell.map == map and not cell.kind then own[#own+1] = cell end
  end
  for _, filler in ipairs(self.models) do
    if filler.kind and (mode == "fade" or filler.kind == mode) then
      local distance = math.huge
      for _, cell in ipairs(own) do distance = math.min(distance, apart(cell, filler.x, filler.y)) end
      if distance < least then best, least, count = filler, distance, {} end
      if distance == least and distance < math.huge then
        count[filler.model] = (count[filler.model] or 0) + 1
        if count[filler.model] > count[best.model] then best = filler end
      end
    end
  end
  self.borders[key] = best
  return best
end

-- The filler cell closest to an empty one, for its altitude.
function VoidFill:beside(x, y)
  local key = x .. "/" .. y
  local best = self.near[key]
  if best then return best end
  local least = math.huge
  for _, filler in ipairs(self.models) do
    local dx, dy = filler.x - x, filler.y - y
    if filler.kind and dx*dx + dy*dy < least then best, least = filler, dx*dx + dy*dy end
  end
  self.near[key] = best
  return best
end

-- Up to two fillers. A negative share is the rest of the other one's pixels.
function VoidFill:sheets(map, time)
  local mode = VoidFill.mode
  local fill = mode ~= "black" and self:border(map, mode)
  local passed = math.max(0, (time - (self.time or time)) * 60)
  self.time = time
  local from, share = Fade.crossfade(self, fill, fill and fill.model or "black", passed)
  local out = {}
  if from then out[1] = {fill=from, share=-share} end
  if fill then out[#out+1] = {fill=fill, share=from and share or 0} end
  return out
end

-- Goes into a pixel shader. The two shares never overlap.
VoidFill.dissolve = [[
  uniform highp float dissolve;
  highp float halves(highp vec2 at) { at = floor(at); return fract(at.x*0.5 + at.y*at.y*0.75); }
  bool dissolved(highp vec2 at) {
    at = mod(floor(at), 4.0);
    highp float level = halves(at*0.5)*0.25 + halves(at);
    return dissolve > 0.0 ? level >= dissolve : level < -dissolve;
  }
]]

return VoidFill
