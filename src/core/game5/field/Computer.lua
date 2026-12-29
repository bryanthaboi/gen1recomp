-- The screen of a PC, overlay 21 +0x417cc (on), +0x418b8 (lit) and
-- +0x41954 (off). Prop 0 of every indoor bank holds one clip for each.
local Scenes=require("src.core.game5.Scenes")
local Computer={}

local function sound(g,id)
  g.audio:effect(id)
  for _=1,600 do
    if not g.audio:effectPlaying(id) then return end
    Scenes.timed(g,"wipe",1/60)
  end
end

local function play(g,clip)
  local p=g.player
  g.field.computer={map=p.map,x=p.x,y=p.y,clip=clip,started=g.time}
end

function Computer.on(g)
  play(g,1)
  sound(g,0x55b)
  g.audio:effect(0x55c)
  play(g,2)
end

function Computer.off(g,quiet)
  play(g,3)
  if not quiet then sound(g,0x55d) end
end

-- Only the PC within one tile of the player lights up. Clip 2 repeats,
-- the others hold their last frame.
function Computer.frame(field,p,x,y,clips,time)
  local at=field.computer
  if at and at.map~=p.map then
    field.computer=nil
    at=nil
  end
  if not at or math.abs(x-at.x)>1.5 or math.abs(y-at.y)>1.5 then return clips[1],0 end
  local clip=clips[at.clip]
  local frame=math.floor(30*math.max(0,time-at.started))
  return clip,at.clip==2 and frame%clip.frames or math.min(frame,clip.frames-1)
end

return Computer
