-- Singles choreography in Black a/0/6/6. CmdSetupCamera, CmdWaitEffects
-- and CmdWaitFrames gate the move scripts. The contact flash is part of
-- the move, while damage, the silhouette and HP loss follow its return.
-- Columns in ticks: pan length, script action, return pan start, damage.
local moves={
  [1]  ={25,25, 45, 70}, -- Pound
  [22] ={25,20, 40, 99}, -- Vine Whip leaves falling leaves during the pan
  [33] ={25,35, 58, 87}, -- Tackle, including the SPL load after the pan
  [35] ={25,25,170,195}, -- Wrap runs twice, 60 frames apart
  [39] ={ 0, 0, 70, 70}, -- Tail Whip
  [43] ={25,25, 49,112}, -- Leer, including 24 ticks to restore the field
  [44] ={13, 0, 26, 45}, -- Bite
  [45] ={25,25, 59, 78}, -- Growl
  [46] ={31, 0, 70, 95}, -- Roar
  [52] ={25,25, 67, 92}, -- Ember
  [55] ={21, 0, 84,109}, -- Water Gun
  [116]={25,25, 85,110}, -- Focus Energy
  [117]={25,25, 80,105}, -- Bide
  [165]={25, 0,104,129}, -- Struggle
  [316]={ 0, 0, 68, 68}, -- Odor Sleuth
  [346]={ 0, 0,145,145}, -- Water Sport
}
local Timing={}
function Timing.shown(e) return e.move.shown or e.move.id end
local function track(e)
  return moves[Timing.shown(e)] or moves[33]
end

function Timing.pan(e) return track(e)[1]/60 end
function Timing.start(e) return track(e)[2]/60 end
function Timing.retract(e) return track(e)[3]/60 end
function Timing.impact(e,noScene) return noScene and 0 or track(e)[4]/60 end
function Timing.duration(e,noScene)
  local blink=e.kind=="hit" and (noScene and 30 or 36) or 0
  return Timing.impact(e,noScene)+blink/60
end
return Timing
