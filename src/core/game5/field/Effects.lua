-- Animated prop clips and billboard effects for the six starting zones.
local Joints = require("src.core.game4.title.Joints")
local Materials = require("src.core.game4.title.Materials")
local Effects = {}
local floor = math.floor

-- Each AB entry starts with a 16-byte building descriptor. The clip
-- offsets are relative to the small directory immediately following it.
function Effects.clips(r,at,index,indoor)
  local function read(slot)
    local pos=at+r.u32(at+4+4*slot)
    return r.sub(pos,r.u32(pos+8))
  end
  if indoor then
    if index==140 then return {motion=Joints.new(read(0)),color=Materials.colorAnimation(read(1))} end
  elseif index==164 or index==165 then
    local open=Joints.new(read(0))
    return {motion=open,door={open=open,close=Joints.new(read(1))}}
  elseif index==6 then
    return {motion=Joints.new(read(0))} -- weather vane
  elseif index==193 or index>=295 and index<=302 then
    -- Sparkles on the water and the two halves of the seasonal foliage.
    return {motion=Materials.textureAnimation(read(index==193 and 1 or 0))}
  end
end

-- FIELD_DOOR_ANIME_OpenTask holds the final open pose until CloseTask.
-- Limit it to one doorway even though several houses share a model.
function Effects.door(pose,x,y)
  if not pose or not pose.doorTime or pose.doorX~=x or pose.doorY~=y then return end
  local elapsed = pose.time-pose.doorTime
  if elapsed<0 then return end
  if pose.doorClose and pose.time>=pose.doorClose then
    return "close",floor((pose.time-pose.doorClose)/2)
  end
  return "open",floor(elapsed/2)
end

-- FLDEFF_GRASS_Start uses the destination grid cell at the start of
-- the step. The short grass command list holds each image three ticks,
-- then settles on image 3 until the actor leaves. Keep the rustle at
-- the original tile even when another step starts before it finishes.
function Effects.new()
  return {patches={},active={}}
end

function Effects.step(state,field,p,key,x,y,time,moving)
  local old=state.active[key]
  if old and old.x==x and old.y==y then return end
  if old then old.left=true end
  if not x then state.active[key]=nil return end
  local patch={x=x,y=y}
  state.active[key]=patch
  if field:tile(p,x,y)=="grass" then
    patch.start=time-(moving and 0 or 0.15)
    state.patches[#state.patches+1]=patch
  end
end

function Effects.grass(state,time,draw)
  for i=#state.patches,1,-1 do
    local patch=state.patches[i]
    local age=(time-patch.start)*60
    if patch.left and age>=13 then
      table.remove(state.patches,i)
    else
      draw(patch.x,patch.y,math.min(3,floor(age/3+1e-6)))
    end
  end
end

return Effects
