-- The field zoom of the DS games, saved apart from options.zoom. Gen 1 to 3
-- count its steps in pixels, a DS game in window units.
local Engine = require("src.render.Zoom")
local Zoom = {}
local keys = {[4]="heartgoldZoom", [5]="blackZoom"}

function Zoom.key(gen)
  return keys[gen or require("src.core.GameVersion").generation()] or keys[4]
end

function Zoom.get(opts, gen)
  return math.floor(tonumber(opts[Zoom.key(gen)]) or 0)
end

function Zoom.label(opts, gen)
  return Engine.offsetLabel(Zoom.get(opts, gen))
end

function Zoom.apply(opts)
  Engine.applyOptions({zoom=Zoom.get(opts)})
end

-- One step of an options row, from one end round to the other.
function Zoom.nudge(opts, dir, gen)
  local fit = Engine.windowFitScale()
  local row = {zoom=Engine.clampOffset(Zoom.get(opts, gen), fit)}
  opts[Zoom.key(gen)] = Engine.nudgeOptions(row, dir, fit)
end

-- Without dir the levels cycle.
function Zoom.step(opts, dir)
  local fit = Engine.windowFitScale()
  Engine.offset = Engine.clampOffset(Zoom.get(opts), fit)
  opts[Zoom.key()] = dir and Engine.step(dir, fit) or Engine.cycle(fit)
end

return Zoom
