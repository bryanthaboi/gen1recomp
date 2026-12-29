-- Overlay 62: the ship moored at Liberty Garden, model and water line in
-- a/2/1/7. Command 0x23c takes it away (overlay 10 +0x17ae0).
local Nitro=require("src.core.game4.Nitro")
local Materials=require("src.core.game4.title.Materials")
local Harbor={}

-- Overlay 62 +0xd0, in world units.
local x,level,z=5160/16-0.5,8,12280/16-0.5

function Harbor.uses(p)
  return p.map=="zone:235" and not (p.services and p.services.shipGone)
end

function Harbor.draw(scene,_,time,meshes,animate,draw)
  if not scene.shipParts then
    local body=scene.cart:member("a/2/1/7",0)
    scene.shipParts=meshes(body,Nitro.textures(body),nil,
      Materials.textureAnimation(scene.cart:member("a/2/1/7",1)))
  end
  animate(scene.shipParts,math.floor(time*30+1e-6))
  draw(scene.shipParts,x,level,z)
end

function Harbor.install(C)
  C[0x23c]=function(s)
    require("src.core.game5.Services").care(s.g.player).shipGone=true
  end
end

return Harbor
