-- Dedicated visual module for Opelucid Gym (zone:121, #2297).
-- Decodes NARC a/1/6/2 (19 members: 5 BMD0, 12 BCA0, 1 BTP0, 1 BTA0) and
-- exposes prop/pose/draw helpers matching LiftView and IceGymView so Scene.lua
-- needs only a narrow hook. Older caches missing a/1/6/2 fail cleanly via pcall.
local Nitro=require("src.core.game4.Nitro")
local Model=require("src.core.game4.title.Model")
local Materials=require("src.core.game4.title.Materials")
local Joints=require("src.core.game4.title.Joints")
local Dragons=require("src.core.game5.field.Dragons")
local floor=math.floor

local DragonView={archive="a/1/6/2",missing=Dragons.missing}

-- Verified IRBO a/1/6/2 member byte lengths (total NARC 71,316 bytes).
local sizes={
  [0]=8868,9012,8560,26892,
  1476,1476,1476,1476,2120,2120,2120,2120,
  312,312,312,312,
  976,200,972,
}

-- IRBO ov46 +0xab0 (arms), +0xad4 (heads), +0xa48 (yaw), +0xb44 (switches), +0xaf8 (arch).
-- Coordinates are centered tile indices (add 0.5 for world/Scene tile-origin offsets) and
-- heights are signed field units (16 units per tile).
local dragons={
  [0]={hx=12,hz=30.5,ax=12,az=28.5,y=0,angle=math.pi},
  [1]={hx=42,hz=20.5,ax=42,az=22.5,y=0,angle=0},
  [2]={hx=27,hz=25.5,ax=27,az=27.5,y=96,angle=0},
}
local switchPos={
  [0]={[0]={x=17,z=29,y=0},[1]={x=7,z=29,y=0}},
  [1]={[0]={x=37,z=22,y=0},[1]={x=47,z=22,y=0}},
  [2]={[0]={x=22,z=27,y=96},[1]={x=32,z=27,y=96}},
}
-- IRBO ov46 +0x236 jump table: final frame (80) of each clip holds that resting state.
local headRestClip={[0]=5,[1]=9,[2]=6,[3]=4}
-- IRBO ov46 +0x936..+0x95a: actors hidden with upper dragon when player is underneath.
local foregroundActors={[4]=true,[5]=true,[6]=true,[9]=true}

local function decode(field)
  local okArc,archive=pcall(field.cart.archive,field.cart,DragonView.archive)
  assert(okArc and archive and archive.count==19)
  local out={}
  for i=0,18 do
    local bytes=archive.member(i)
    assert(#bytes==sizes[i])
    if i<4 or i==16 then
      local set=Nitro.textures(bytes)
      local model=Model.new(bytes,set)
      local parts=model:skin()
      assert(#parts>0)
      for _,part in ipairs(parts) do
        Nitro.pixels(set,set.textures[part.texture],set.palettes[part.palette])
      end
      out[i]={bytes=bytes,set=set}
    elseif i<16 then
      local anim=Joints.new(bytes)
      local expectedBones=i<12 and 4 or 2
      local expectedFrames=i<12 and 81 or 41
      assert(anim.count==expectedBones and anim.frames==expectedFrames)
      out[i]=anim
    elseif i==17 then
      local anim=Materials.texturePattern(bytes)
      assert(anim.frames==27 and anim.tracks.gym08_b_1)
      local set=out[16].set
      for frame=0,anim.frames-1 do
        local s=anim:sample(frame,"gym08_b_1")
        assert(set.textures[s.texture] and set.palettes[s.palette])
      end
      out[i]=anim
    else
      local anim=Materials.textureAnimation(bytes)
      assert(anim.frames==121)
      out[i]=anim
    end
  end
  return out
end

function DragonView.load(field)
  if field.dragonResources then return field.dragonResources end
  local ok,resources=pcall(decode,field)
  if not ok then return nil,DragonView.missing end
  field.dragonResources=resources
  return resources
end

local function playerWorld(field,p)
  if p.rail~=nil then
    local wx,wy,wz=Dragons.world(field,p,p.x,p.y,p.rail)
    if wx then return wx,wy,wz end
  end
  local h=Dragons.height(field,p,p.x,p.y,p.upper==true)/16
  return p.x+0.5,h,p.y+0.5
end

function DragonView.foregroundHidden(field,p)
  if p.map~=Dragons.map then return false end
  local px,py,pz=playerWorld(field,p)
  return Dragons.foregroundHidden(px,py,pz)
end

-- IRBO ov46 +0x936..+0x95a: hide upper-floor actors 4, 5, 6, 9 when player is
-- under the upper dragon at entrance ground level.
function DragonView.actorHidden(field,p,actor)
  if not actor or p.map~=Dragons.map then return false end
  return foregroundActors[actor.id]==true and DragonView.foregroundHidden(field,p)
end

-- Build the ordered list of visible prop descriptors for zone:121.
function DragonView.props(field,p,time)
  if p.map~=Dragons.map then return {} end
  local st=Dragons.getState(p)
  local anim=field.dragonAnim
  local hideUpper=DragonView.foregroundHidden(field,p)
  local list={}
  for d=0,2 do
    if not (hideUpper and d==2) then
      local cfg=dragons[d]
      local ds=st[d]
      local base=d*5

      local headClip=headRestClip[ds.state] or 4
      local headFrame=80
      if anim and anim.kind=="head" and anim.dragon==d and anim.clip then
        headClip=4+anim.clip
        headFrame=math.min(80,math.max(0,floor(((time or 0)-(anim.start or 0))*30)))
      end
      list[#list+1]={id=base,model=0,clip=headClip,frame=headFrame,
        x=cfg.hx,y=cfg.y,z=cfg.hz,angle=cfg.angle}

      local arm0Clip=14+ds.side0
      local arm0Frame=40
      if anim and anim.kind=="arm" and anim.dragon==d and anim.side==0 then
        if anim.value~=nil then arm0Clip=14+anim.value end
        arm0Frame=math.min(40,math.max(0,floor(((time or 0)-(anim.start or 0))*30)))
      end
      list[#list+1]={id=base+1,model=1,clip=arm0Clip,frame=arm0Frame,
        x=cfg.ax,y=cfg.y,z=cfg.az,angle=cfg.angle}

      local arm1Clip=12+ds.side1
      local arm1Frame=40
      if anim and anim.kind=="arm" and anim.dragon==d and anim.side==1 then
        if anim.value~=nil then arm1Clip=12+anim.value end
        arm1Frame=math.min(40,math.max(0,floor(((time or 0)-(anim.start or 0))*30)))
      end
      list[#list+1]={id=base+2,model=2,clip=arm1Clip,frame=arm1Frame,
        x=cfg.ax,y=cfg.y,z=cfg.az,angle=cfg.angle}

      for side=0,1 do
        local sp=switchPos[d][side]
        local swFrame=0
        if anim and anim.kind=="switch" and anim.dragon==d and anim.side==side then
          swFrame=math.min(26,math.max(0,floor(((time or 0)-(anim.start or 0))*30)))
        end
        list[#list+1]={id=base+3+side,model=16,pattern=17,frame=swFrame,
          x=sp.x,y=sp.y,z=sp.z,angle=0}
      end
    end
  end
  if not hideUpper then
    list[#list+1]={id=15,model=3,clip=18,frame=floor((time or 0)*30)%121,
      x=31.5,y=0,z=31.5,angle=0}
  end
  return list
end

local function switchTexture(set,sample)
  set.dragonImages=set.dragonImages or {}
  local key=sample.texture.."|"..sample.palette
  if not set.dragonImages[key] then
    local tex,pal=set.textures[sample.texture],set.palettes[sample.palette]
    local data=love.image.newImageData(tex.width,tex.height,"rgba8",Nitro.pixels(set,tex,pal))
    local img=love.graphics.newImage(data)
    img:setFilter("nearest","nearest")
    set.dragonImages[key]=img
  end
  return set.dragonImages[key]
end

-- Signature matches LiftView.draw / IceGymView.draw; optional 5th argument
-- `angle` on `draw(parts, x, y, z, angle)` rotates Dragon 0 by 180 degrees.
function DragonView.draw(scene,p,time,meshes,animate,draw)
  local field=scene.field
  local resources=DragonView.load(field)
  if not resources then return end
  scene.dragonMeshes=scene.dragonMeshes or {}
  for _,item in ipairs(DragonView.props(field,p,time)) do
    local parts=scene.dragonMeshes[item.id]
    local asset=resources[item.model]
    if not parts then
      parts=meshes(asset.bytes,asset.set,nil,item.clip and resources[item.clip] or nil)
      scene.dragonMeshes[item.id]=parts
    end
    if item.clip then
      animate(parts,item.frame,resources[item.clip])
    elseif item.pattern and parts[1] and parts[1].mesh and love.graphics and love.image then
      local sample=resources[item.pattern]:sample(item.frame,"gym08_b_1")
      if sample and sample.texture and sample.palette and parts.patternKey~=sample.texture.."|"..sample.palette then
        parts[1].mesh:setTexture(switchTexture(asset.set,sample))
        parts.patternKey=sample.texture.."|"..sample.palette
      end
    end
    draw(parts,item.x,item.y,item.z,item.angle)
  end
end

return DragonView
