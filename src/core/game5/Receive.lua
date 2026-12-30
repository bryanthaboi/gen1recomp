-- FLD3D_CI sequences 29, 35, 50, 51 and 52. The item and the glow
-- each have one joint and a 71-frame material animation. Both tracks
-- start with the star emitter on the first frame.
local Model = require("src.core.game4.title.Model")
local Joints = require("src.core.game4.title.Joints")
local Materials = require("src.core.game4.title.Materials")
local Nitro = require("src.core.game4.Nitro")
local Particles = require("src.core.game4.battle.Particles")
local Receive = {duration=71/30}
local archive = "a/1/1/5"
local cache = setmetatable({},{__mode="k"})
local models = {[442]=138,[621]=182,[626]=143}

local function track(cart,model,animation,scale)
  return {model=Model.new(cart:member(archive,model)),scale=scale,
    joint=Joints.new(cart:member(archive,animation)),
    material=Materials.colorAnimation(cart:member(archive,animation+1)),meshes={}}
end

local function load(cart)
  local set=Particles.decode(cart:member(archive,8))
  local emitter=set.emitters[0]
  local stars={set=set,e=emitter,origin={x=128,y=96},at=0,untilFrame=emitter.span+emitter.life}
  local scene={glow=track(cart,9,11,1.67),stars={clouds={stars}}}
  cache[cart]=scene
  return scene
end

local function texture(set,part)
  local tex=set.textures[part.texture]
  local bytes=Nitro.pixels(set,tex,set.palettes[part.palette])
  local data=love.image.newImageData(tex.width,tex.height,"rgba8",bytes)
  local image=love.graphics.newImage(data)
  image:setFilter("nearest","nearest")
  data:release()
  return image
end

local function drawTrack(obj,tick)
  local model=obj.model
  model:pose(0,obj.joint:sample(tick,0,model.nodes[0].bind))
  for i,part in ipairs(model:skin()) do
    local alpha=obj.material:sample(tick,part.material).alpha
    if alpha>0 then
      local mesh=obj.meshes[i]
      if not mesh then
        mesh=love.graphics.newMesh(#part.vertices,"triangles","stream")
        obj.image=obj.image or texture(model.set,part)
        mesh:setTexture(obj.image)
        obj.meshes[i]=mesh
      end
      -- Each mesh is parallel to the screen at a constant Z. Project
      -- its animated XY positions with the scale at that depth.
      for j,v in ipairs(part.vertices) do
        mesh:setVertex(j,128+obj.scale*v[1],96-obj.scale*v[2],v[4],v[5],1,1,1,1)
      end
      love.graphics.setColor(1,1,1,alpha)
      love.graphics.draw(mesh)
    end
  end
end

function Receive.draw(cart,item,gender,seconds)
  local id=item=="dex" and (gender=="girl" and 181 or 180) or models[item]
  if not id or seconds>=Receive.duration then return end
  local scene=cache[cart] or load(cart)
  local tick=math.max(0,math.floor(seconds*30))
  if not scene[id] then scene[id]=track(cart,id,13,2) end
  drawTrack(scene.glow,tick)
  drawTrack(scene[id],tick)
  scene.stars.frame=tick
  Particles.draw(love.graphics,scene.stars)
end

return Receive
