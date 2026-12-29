-- Animated prop clips and billboard effects.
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
    if index==0 then
      local screens={}
      for slot=0,2 do screens[slot+1]=Materials.textureAnimation(read(slot)) end
      return {motion=screens[1],screens=screens}
    end
    if index==140 then return {motion=Joints.new(read(0)),color=Materials.colorAnimation(read(1))} end
    if index==114 then return {motion=Materials.textureAnimation(read(0)),scripted=index} end
  elseif index==294 then
    -- The gate's palette and UV tracks retain their initial values.
    return {motion=Joints.new(read(0)),scripted=index}
  elseif index==290 or index==162 or index>=168 and index<=174 then
    return {motion=Joints.new(read(0)),scripted=index}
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

function Effects.propFrame(p,prop,id,frames,time)
  if id==294 or id==114 then
    return require("src.core.game5.field.League").propFrame(p,prop,id,frames,time)
  end
  if prop and prop.map==p.map and prop.id==id then
    return math.max(0,math.min(frames-1,floor(30*(time-prop.started))))
  end
  -- The gate script records completion before starting the clip.
  -- The live animation takes precedence until its handle is released.
  if id~=290 then
    local gate=id==162 and 0 or id-167
    if p.map=="zone:"..(356+gate) and p.flags and p.flags[136+gate] then return frames-1 end
  end
  return 0
end

-- The tower roof has a lower walkway and a raised bell platform.
-- Sample the two sloped cells where their centers meet the mesh.
function Effects.roof(field,p,x,y)
  x,y=floor(x+0.5),floor(y+0.5)
  local id=field:cell(p,floor(x/32),floor(y/32))
  local b=id and field:block(id)
  if b and b.grid then
    local at=b.grid+(x%32+y%32*32)*8
    if b.r.u16(at+2)==586 then return 112 end
    if b.r.u16(at)==8 and b.r.u16(at+2)==68 then return y==18 and 99.2 or 86.4 end
  end
  return 80
end

-- FIELD_DOOR_ANIME_OpenTask holds the final open pose until CloseTask.
-- Limit it to one doorway even though several houses share a model.
function Effects.door(pose,x,y)
  if not pose or not pose.doorTime or pose.doorX~=x or pose.doorY~=y then return end
  local elapsed = pose.time-pose.doorTime
  if elapsed<0 then return end
  if pose.doorClose and pose.time>=pose.doorClose then
    return "close",floor(pose.time-pose.doorClose)
  end
  return "open",floor(elapsed)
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
    patch.start=time-(moving and 0 or 0.3)
    state.patches[#state.patches+1]=patch
  end
end

function Effects.grass(state,time,draw)
  for i=#state.patches,1,-1 do
    local patch=state.patches[i]
    local age=(time-patch.start)*30
    if patch.left and age>=13 then
      table.remove(state.patches,i)
    else
      draw(patch.x,patch.y,math.min(3,floor(age/3+1e-6)))
    end
  end
end

return Effects
