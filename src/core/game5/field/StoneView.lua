-- Model 253 uses field effect 11. Its body and shadow are separate
-- meshes on the same actor, including during a push.
local Nitro=require("src.core.game4.Nitro")
local Joints=require("src.core.game4.title.Joints")
local StoneView={}

function StoneView.uses(p)
  return p.map=="zone:195" or p.map=="zone:196" or p.map=="zone:197"
end

-- Surface record 14 is the 16-unit shelf under every level-one stone.
function StoneView.height(field,p,x,y)
  x,y=math.floor(x+0.5),math.floor(y+0.5)
  local id=field:cell(p,math.floor(x/32),math.floor(y/32))
  local b=id and field:block(id)
  if b and b.grid and b.r.u32(b.grid+(x%32+y%32*32)*8)==0xe0000 then return 16 end
  return 0
end

local function load(cart,meshes)
  local archive=cart:archive("a/0/7/5")
  local body,shade=archive.member(78),archive.member(81)
  local idle,shake=Joints.new(archive.member(120)),Joints.new(archive.member(121))
  local textures=Nitro.textures(body)
  -- Keep separate buffers because the glow is drawn after all actors.
  return {
    still=meshes(body,textures),
    idle=meshes(body,textures,nil,idle),
    shake=meshes(body,textures,nil,shake),
    shadow=meshes(shade,Nitro.textures(shade)),
  }
end

function StoneView.draw(scene,p,time,meshes,animate,draw)
  local field=scene.field
  local motion=field.stoneMotion
  for _,a in ipairs(field:actors(p)) do
    if a.model==253 and a.stone~=nil and not a.hidden then
      local x,y,level=require("src.core.game5.field.Stones").position(field,a,time)
      local cache=scene.stoneMeshes or load(scene.cart,meshes)
      scene.stoneMeshes=cache
      local body=cache.still
      if motion and motion.failed and motion.index==a.stone then
        body=cache.shake
        local t=math.max(0,time-motion.started)/motion.duration
        animate(body,math.floor(t*body.anim.frames),body.anim)
      elseif not a.still then
        body=cache.idle
        animate(body,math.floor(time*60))
      end
      -- Overlay 21 subtracts 0x4000 from Y and adds 0x2800 to Z
      -- for the shadow transform. Its surface is 4.5 units high.
      draw(cache.shadow,x,level*16-4,y+2.5/16)
      draw(body,x,level*16,y)
    end
  end
end

return StoneView
