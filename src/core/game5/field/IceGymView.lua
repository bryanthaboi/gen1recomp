local Nitro=require("src.core.game4.Nitro")
local Model=require("src.core.game4.title.Model")
local Materials=require("src.core.game4.title.Materials")
local Joints=require("src.core.game4.title.Joints")
local IceGymView={}
local sizes={[0]=23476,28572,1876,1240,1240,1728,2076,188,188}

local function decode(field)
  local archive=field.cart:archive("a/1/5/3")
  assert(archive.count==9)
  local out={}
  for i=0,8 do
    local bytes=archive.member(i)
    assert(#bytes==sizes[i])
    if i<3 then
      local set=Nitro.textures(bytes)
      local model=Model.new(bytes,set)
      assert(model.count==(i==2 and 1 or 7))
      local parts=model:skin()
      assert(#parts>0)
      for _,part in ipairs(parts) do
        Nitro.pixels(set,set.textures[part.texture],set.palettes[part.palette])
      end
      out[i]={bytes=bytes,set=set}
    elseif i<7 then
      local anim=Joints.new(bytes)
      assert(anim.count==7 and anim.frames==60)
      out[i]=anim
    else
      local anim=Materials.textureAnimation(bytes)
      -- Both switch clips scroll the top face, but one track is
      -- named after its texture instead of the model's material.
      if i==8 then anim.tracks.lambert3=anim.tracks.ice_s_02_1 end
      assert(anim.frames==10 and anim.tracks.lambert3)
      for frame=0,9 do anim:sample(frame,"lambert3") end
      out[i]=anim
    end
  end
  return out
end

function IceGymView.load(field)
  if field.iceResources then return field.iceResources end
  local ok,resources=pcall(decode,field)
  if not ok then return nil,"Missing or damaged Gym switch data. Please re-import Black." end
  field.iceResources=resources
  return resources
end

-- Ramp pivots and switches from the three pairs in overlay 45. The
-- first and last use the mirrored assembly. The button changes first.
local fixtures={
  [0]={x=18,y=54,level=0,bx=23,by=53,model=1,clip=5},
  [1]={x=55,y=43,level=48,bx=59,by=41,model=0,clip=3},
  [2]={x=17,y=33,level=96,bx=15,by=29,model=1,clip=5},
}

function IceGymView.draw(scene,p,time,meshes,animate,draw)
  local resources=IceGymView.load(scene.field)
  if not resources then return end
  local turn=scene.field.iceTurn
  scene.iceMeshes=scene.iceMeshes or {}
  local function render(id,model,clip,frame,x,h,y)
    local parts=scene.iceMeshes[id]
    if not parts then
      local asset=resources[model]
      parts=meshes(asset.bytes,asset.set,nil,resources[clip])
      scene.iceMeshes[id]=parts
    end
    animate(parts,frame,resources[clip])
    draw(parts,x,h,y)
  end
  for index=0,2 do
    local a=fixtures[index]
    local moved=p.vars and p.vars[0x4001+index]==1
    local ramp,button=a.clip,8
    local frame,surface=moved and 59 or 0,moved and 9 or 0
    if turn and turn.index==index then
      local tick=math.max(0,math.floor((time-turn.started)*30))
      if turn.clip>=7 then
        button,surface=turn.clip,tick
      else
        ramp,frame=turn.clip,tick
        surface=turn.clip==a.clip and 9 or 0
      end
    end
    render(index,a.model,ramp,frame,a.x,a.level,a.y)
    render(index+3,2,button,surface,a.bx,a.level,a.by)
  end
end

return IceGymView
