-- Damage, the silhouette and the HP loss follow the move's own script.
-- Ticks from the script's end to the gauges, and on to the blink.
local Timing={gauges=1,settle=4}
function Timing.shown(e) return e.move.shown or e.move.id end
function Timing.impact(e,noScene)
  return (noScene or e.follow or not e.scene) and 0 or (e.scene.length+Timing.settle)/60
end
function Timing.restored(e,noScene)
  local at=Timing.impact(e,noScene)
  return at>0 and at-(Timing.settle-Timing.gauges)/60 or 0
end
function Timing.duration(e,noScene)
  local blink=e.kind=="hit" and 33 or 0
  return Timing.impact(e,noScene)+blink/60
end
return Timing
