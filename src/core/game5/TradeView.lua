-- The stage of a Pokémon trade in the field, ov117 0x021d4bf4. One step is
-- one frame of the original.
local Art = require("src.core.game4.UiArt")
local Animation = require("src.import.gen5.Animation")
local Model = require("src.core.game4.title.Model")
local Joints = require("src.core.game4.title.Joints")
local Materials = require("src.core.game4.title.Materials")
local Particles = require("src.core.game4.battle.Particles")
local Spl = require("src.core.game4.battle.anim.Spl")
local Scene3D = require("src.core.game5.field.Scene3D")
local View = {}
View.__index = View
local floor,min,max = math.floor,math.min,math.max
local path,sprites = "a/1/0/4","a/1/0/3"
local focal = 96*3850/1398 -- 0x020a1eb8
local eye = 200 -- 0x021e7ca0
local rest = {0,-23,10} -- 0x021d51dc
local bursts = {[0x14]=2,[0xc8]=1,[0x15e]=0,[0x258]=2}
local balls = {[3]=true,[0x256]=true}
-- Start, frames, and whether the light covers or leaves the screens.
local flashes = {{0x82,20,true},{0xb4,25,false},{0x199,10,true},{0x1a4,25,false}}
View.length = 0x293

function View.new(cart)
  local function file(n) return cart:member(path,n) end
  local self=setmetatable({cart=cart,tick=0,ball=nil},View)
  self.camera=file(11)
  self.scene={objects={{model=Model.new(file(6)),joints=Joints.new(file(5)),
      uv=Materials.textureAnimation(file(7)),meshes={}}},
    painted=true,focal=focal,frames=View.length+1,length=1}
  self.set=Particles.decode(file(10))
  self.sparks=Spl.new(cart,path,10,Spl.random(10))
  self.sparks.perspective,self.sparks.focal=0,focal
  self.sparks.camera={x=0,y=0xa000,z=0x19000,tx=0,ty=0,tz=0}
  self.moves=Animation.nanr(cart:member(sprites,0))
  self.cells={}
  return self
end

-- The camera looks at the middle.
local function aim(self)
  local x,y,z=love.data.unpack("<fff",self.camera:sub(9+self.tick*12,20+self.tick*12))
  local far=math.sqrt(y*y+z*z)
  assert(x==0 and far>0,"unexpected camera")
  local scene=self.scene
  scene.eye,scene.up,scene.back={0,y,z},{0,z/far,-y/far},{0,y/far,z/far}
end

function View:step()
  self.tick=self.tick+1
  if bursts[self.tick] then self.sparks:emit(bursts[self.tick]) end
  if balls[self.tick] then self.ball=0
  elseif self.ball then self.ball=self.ball+1 end
  self.sparks:update()
end

-- How much of the white light covers both screens.
function View:light()
  local light=0
  for _,f in ipairs(flashes) do
    local age=self.tick-f[1]
    if age>=0 then
      local part=min(1,age/f[2])
      light=f[3] and part or 1-part
    end
  end
  return floor(light*16)/16
end

local pixels = [[
  uniform float whiteness;
  vec4 effect(vec4 tint, Image tex, vec2 uv, vec2 px) {
    vec4 c = Texel(tex,uv);
    if (c.a < 0.5) discard;
    return vec4(mix(c.rgb,vec3(1.0),whiteness),1.0);
  }
]]

-- Pictures stand in the space of their own camera, ov119 0x021e55bc.
function View:picture(art,g,mon,at,time,back,white)
  local depth=eye-at[3]
  local zoom=focal/depth
  self.flat=self.flat or love.graphics.newShader(pixels)
  love.graphics.setShader(self.flat)
  self.flat:send("whiteness",(white or 0)/16)
  local scale=(at[4] or 1)*(eye-rest[3])/depth
  local flip=not g.battle.data:personal(mon.id,mon.form).oneWay
  love.graphics.push()
  love.graphics.translate(floor(128+at[1]*zoom+0.5),floor(96-at[2]*zoom+0.5))
  if flip then love.graphics.scale(-1,1) end
  art:sprite(mon,0,0,scale,time,back,true)
  love.graphics.pop()
  love.graphics.setShader()
end

function View:draw()
  local lg=love.graphics
  aim(self)
  assert(Scene3D.draw(self.scene,1,self.tick))
  lg.setColor(1,1,1,1)
  if self.ball then
    local last=self.moves.animations[1].duration-1
    local at=Animation.frame(self.moves,0,min(self.ball,last))
    self.cells[at.index]=self.cells[at.index] or Art.cell(self.cart,sprites,2,1,at.index,3,nil,4)
    self.cells[at.index](0x80+(at.translate_x or 0),0x63+(at.translate_y or 0))
  end
end

function View:particles()
  self.transform=self.transform or love.math.newTransform()
  local list=self.sparks:list()
  if list then Particles.show(love.graphics,self.set,list,self.transform) end
end

function View:lower()
  self.glow=self.glow or Art.screen(self.cart,path,0,2,1)
  love.graphics.setColor(1,1,1,1)
  love.graphics.draw(self.glow,0,0)
end

function View:release()
  Scene3D.release(self.scene)
  if self.flat then self.flat:release() end
  if self.glow then self.glow:release() end
  for _,tex in pairs(self.set.textures) do
    if tex.image then tex.image:release() end
    for _,quad in pairs(tex.quads or {}) do quad:release() end
  end
end

View.rest=rest
return View
