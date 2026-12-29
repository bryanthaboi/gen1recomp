-- DoorAnimation_Load and DoorTransition_WalkIntoDoor use the same prop
-- animation list. Match a placement, not every copy of a model in town.
local Binary = require("src.import.gen5.Binary")
local Model = require("src.core.game4.title.Model")
local Props = require("src.core.game4.Props")
local Movement = require("src.core.game4.field.Movement")
local Door = {}
Door.__index = Door
local sounds = {[1]={1540,1542},[2]={1543},[3]={1499},[4]={2325,2326}}

local function search(cart,cell,x,z,tag)
  if not cell or cart:member("a/0/4/2",cell.area):byte(7)==0 then return end
  local land=Binary.reader(cart:member("a/0/6/5",cell.model))
  local first=20+land.u16(18)+land.u32(0)
  -- Terrain_MakeTileRect(x, z, -1, 0, 3, 1). Hinges frequently sit
  -- just over the edge of the tile containing the warp.
  local left,top=(x-cell.cx*32-17)*65536,(z-cell.cz*32-16)*65536
  for offset=first,first+land.u32(4)-1,48 do
    local dx,dz=land.s32(offset+4)-left,land.s32(offset+12)-top
    if dx>=0 and dx<3*65536 and dz>=0 and dz<65536 then
      local id=land.u32(offset)
      local list=Binary.reader(cart:member("a/1/0/7",id))
      local kind=list.u8(4)
      if sounds[kind] and list.u8(7)>=2 then
        return setmetatable({cart=cart,cell=cell,offset=offset,id=id,tag=tag,
          sounds=sounds[kind],open=Props.load(cart,list.u32(8)),close=Props.load(cart,list.u32(12))},Door)
      end
    end
  end
end

function Door.load(game,map,x,z,tag)
  -- The gym warp is at the east edge of a cell. Its prop is stored
  -- in the next cell even though its center is on the warp itself.
  for cx=math.floor((x-1)/32),math.floor((x+1)/32) do
    local door=search(game.cart,game.world:cell(map,cx*32,z),x,z,tag)
    if door then return door end
  end
end

function Door:play(game,opening)
  self.clip=opening and self.open or self.close
  self:seek(0)
  local sound=self.sounds[opening and 1 or 2]
  if sound then game:effect(sound) end
end

function Door:seek(tick)
  self.tick=math.min(tick,self.clip.frames)
  self.frame=math.min(math.floor(self.tick+1e-6),self.clip.frames-1)
  -- MapPropAnimationPoolList_Update advances before drawing. On the gym
  -- closing track frame zero is the bind pose, frame one is fully open.
  if self.clip==self.close and not self.clip.count then self.frame=math.max(1,self.frame) end
end

function Door:matches(cell,offset)
  return self.clip and self.cell==cell and self.offset==offset
end

-- Doors swing, slide their picture or swap it. A pose has the name of the
-- picture to show in the last case.
function Door:sample(set)
  if self.lastClip==self.clip and self.lastFrame==self.frame then return self.poses end
  local model=self.model or Model.new(self.cart:member("a/0/4/0",self.id),set)
  self.model=model
  local anim=self.clip
  if anim.count then
    for i=0,model.count-1 do
      model:pose(i,anim:sample(self.frame,i,model.nodes[i].bind))
    end
  end
  self.poses=model:skin()
  for i,pose in ipairs(self.poses) do
    local change=not anim.count and anim:sample(self.frame,pose.material) or {}
    pose.shows,pose.colors=change.texture,change.palette
    for j,v in ipairs(pose.vertices) do
      if change.scaleU then
        local source=model.parts[i].vertices[j]
        local s,t=source[4],source[5]
        v[4]=s*change.scaleU+t*(change.skewU or 0)+change.offsetU
        v[5]=t*change.scaleV+s*(change.skewV or 0)+change.offsetV
      end
      if not v[10] then v[10],v[11],v[12]=0,0,0 end
    end
  end
  self.lastClip,self.lastFrame=anim,self.frame
  return self.poses
end

-- A regular entrance narrows the perspective by 12 angle units each
-- tick. Sprout Tower (KK_DOOR3) has its own 24-tick camera path.
function Door:camera(base)
  if not self.transition then return base end
  local t=self.transition
  if t.pan>0 and not t.entering then
    local f=math.min(1,t.tick/t.pan)
    return {inv=base.inv,near=base.near,far=base.far,angle=base.angle+(0xE882-base.angle)*f,
      y=93.297607421875*f,z=-35.983642578125*f}
  end
  local tick=math.max(0,t.tick)
  local delta=t.entering and math.max(0,96-tick*16) or math.min(96,tick*12)
  local angle=math.pi/32768
  return {inv=base.inv,near=base.near,far=base.far,angle=base.angle,view=0x5C1-delta,
    zoom=math.tan(0x5C1*angle)/math.tan((0x5C1-delta)*angle)}
end

-- One-shot field scripts load by chunk and local tile. Wait for the
-- current animation, then keep the final pose during the NPC movement.
function Door.command(s,op,a,b,c,d,e)
  local game=s.game
  local door=game.scriptDoor
  if op==307 then
    game.scriptDoor=Door.load(game,s.p.map,32*a+s:get(c),32*b+s:get(d),e)
  elseif door and door.tag==a then
    if op==308 and door.clip then
      local left=door.clip.frames-door.tick
      if left>0 then coroutine.yield("wait",left/Movement.rate) end
      door:seek(door.clip.frames)
    elseif op==309 then game.scriptDoor=nil
    elseif op==310 or op==311 then door:play(game,op==310) end
  end
end

return Door
