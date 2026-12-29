-- Reuse the BW multicell compositor, caching a small atlas per pose map.
-- The NMAR track selects maps and transforms the entire MCSS actor.
local Bw = require("src.import.gen5.BwImport")
local Lz = require("src.import.gen5.Lz")
local Graphics = require("src.import.gen5.Graphics")
local Animation = require("src.import.gen5.Animation")
local Cells = require("src.import.gen5.Cells")
local Lighting = require("src.core.game5.battle.Lighting")
local Art = {}
Art.__index = Art

function Art.new(cart)
  return setmetatable({cart=cart,atlases={}},Art)
end

-- arm9/pokegra.c POKEGRA_GetTrainerArcID and ov094/btlv_mcss.c.
local trainers={boy=0,girl=1,juniper=2,cheren=37,bianca=38}
local function trainer(cart,kind)
  local base = (trainers[kind] or assert(tonumber(kind:match("^class(%d+)$"))))*8
  local path = trainers[kind] and trainers[kind]<3 and "a/0/7/3" or "a/0/7/2"
  local function read(offset)
    return Lz.decode(cart:member(path,base+offset))
  end
  return {graphics=Graphics.ncgr(read(1)),normal=Graphics.nclr(read(7)),
    cells=Cells.parse(read(2)),nanr=assert(Animation.nanr(read(3))),
    nmcr=assert(Animation.nmcr(read(4))),nmar=assert(Animation.nmar(read(5)))}
end

local function image(data,filter)
  local texture=love.graphics.newImage(data)
  data:release()
  texture:setFilter(filter,filter)
  return texture
end

local function poseMap(sprite,index)
  sprite.map=index
  local poses=Bw.poses(sprite)
  local data,meta=Bw.image(poses,sprite.normal)
  local width,height=data:getDimensions()
  local atlas={image=image(data,"nearest"),frames={},ticks=poses.ticks,
    origin=-poses.min_x,baseline=-poses.min_y,height=poses.height,width=poses.width}
  for i,ticks in ipairs(poses.durations) do
    local x=(i-1)%meta.columns*poses.width
    local y=math.floor((i-1)/meta.columns)*poses.height
    local quad=love.graphics.newQuad(x,y,poses.width,poses.height,width,height)
    for _=1,ticks do atlas.frames[#atlas.frames+1]=quad end
  end
  return atlas
end

-- Consecutive keys can move or rotate a map without resetting its limbs.
-- Start local NANR time at a map change. The parent track often exceeds
-- the 240-frame limit of a single exported pose (e.g. Oshawott runs 690).
function Art.track(bank,index)
  local keys,previous,start={},nil,0
  for _,frame in ipairs(bank.animations[index+1].frames) do
    if frame.map_index~=previous then start=#keys end
    previous=frame.map_index
    for _=1,frame.duration do
      keys[#keys+1]={frame=frame,age=#keys-start}
    end
  end
  return keys
end

function Art:pose(id,time,back,speaking)
  local isTrainer=type(id)=="string"
  local key=isTrainer and id or back and -id or id
  local actor=self.atlases[key]
  if not actor then
    local sprite=isTrainer and trainer(self.cart,id)
      or Bw.readPokemon(self.cart:archive("a/0/0/4"),id,back and "back" or "front",false)
    actor={sprite=sprite,maps={},tracks={}}
    self.atlases[key]=actor
  end
  -- Effect 63 asks for sequence 2 while speaking. Cheren has only
  -- the first two sequences, so he rests in pose 0 during his line.
  local sequences=#actor.sprite.nmar.animations
  local seq=isTrainer and (speaking and (sequences>=3 and 2 or 0) or math.min(1,sequences-1)) or 0
  actor.tracks[seq]=actor.tracks[seq] or Art.track(actor.sprite.nmar,seq)
  local track=actor.tracks[seq]
  local tick=math.max(0,math.floor((time or 0)*60+1e-6))
  local step=track[(isTrainer and math.min(tick,#track-1) or tick%#track)+1]
  local frame=step.frame
  local index=frame.map_index
  local map=actor.maps[index]
  if not map then
    map=poseMap(actor.sprite,index)
    actor.maps[index]=map
  end
  local age=isTrainer and math.min(step.age,map.ticks-1) or step.age%map.ticks
  return map,map.frames[age+1],frame
end

function Art:shadow(id,x,y,scale,time,back,speaking,sx,sy)
  local atlas,quad,frame=self:pose(id,time,back,speaking)
  self.lighting:shadow(atlas,quad,frame,type(id)=="string",back,x,y,scale,sx,sy)
end

function Art:sprite(id,x,y,scale,time,back,bottom,speaking,sink)
  local atlas,quad,frame=self:pose(id,time,back,speaking)
  local ox=bottom and atlas.origin or atlas.width/2
  local oy=bottom and atlas.baseline or atlas.height/2
  if sink and sink>0 then
    local u,v,w,h=quad:getViewport()
    local fall=math.floor(h*sink)
    if fall>=h then return end
    atlas.clip=atlas.clip or love.graphics.newQuad(u,v,w,h,atlas.image:getDimensions())
    atlas.clip:setViewport(u,v,w,h-fall)
    quad,oy=atlas.clip,oy-fall
  end
  x,y=x+scale*frame.translate_x,y+scale*frame.translate_y
  love.graphics.draw(atlas.image,quad,math.floor(x+0.5),math.floor(y+0.5),
    frame.rotation*math.pi/32768,scale*frame.scale_x/4096,scale*frame.scale_y/4096,ox,oy)
end

function Art:background(inside,time,camera,season,battle)
  -- The view survives between encounters. Sample the area's light at
  -- battle start, keeping it fixed through the rest of the fight.
  if self.inside~=inside or not self.lighting or (not inside and time<self.time) then
    local clock=os.date("*t")
    self.inside=inside
    self.lighting=Lighting.new(self.cart,inside,season or (clock.month-1)%4+1,clock)
  end
  self.time=time
  self.lighting:draw(time,camera,battle)
end

return Art
