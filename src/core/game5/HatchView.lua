-- The stage of a hatching Egg, ov215 0x021f6720 to 0x021f7110. One step is
-- one frame of the original.
local Animation = require("src.import.gen5.Animation")
local Art = require("src.core.game4.UiArt")
local Model = require("src.core.game4.title.Model")
local Joints = require("src.core.game4.title.Joints")
local Materials = require("src.core.game4.title.Materials")
local Particles = require("src.core.game4.battle.Particles")
local Spl = require("src.core.game4.battle.anim.Spl")
local Scene3D = require("src.core.game5.field.Scene3D")
local View = {}
View.__index = View
local floor,min,max = math.floor,math.min,math.max
local path = "a/1/8/9"
local focal = 96*3850/1398 -- 0x020a1eb8

-- strange is the Egg of Manaphy, which opens sooner and has two more lights.
function View.new(cart,strange)
  local function file(n) return cart:member(path,n) end
  local self=setmetatable({tick=0,white=0,step16=0,glow=0,bands=0,hatched=false,strange=strange},View)
  self.life=strange and 0x12c or 0x17c
  self.bursts=strange and {[0]={3,4},[0x12c]={0,1,2}} or {[0x17c]={0,1,2}}
  local model={model=Model.new(file(8)),joints=Joints.new(file(6)),color=Materials.colorAnimation(file(7)),
    uv=Materials.textureAnimation(file(9)),meshes={}}
  self.last=model.joints.frames-1
  local joints,color,uv=model.joints,model.color,model.uv
  model.joints={frames=math.huge,sample=function(_,_,...) return joints:sample(self.glow,...) end}
  model.color={sample=function(_,_,name) return color:sample(self.glow,name) end}
  model.uv={sample=function(_,_,name) return uv:sample(self.tick,name) end}
  -- 0x021f7160
  local far=math.sqrt(10*10+100*100)
  self.scene={objects={model},painted=true,eye={0,10,100},up={0,100/far,-10/far},back={0,10/far,100/far},
    focal=focal,frames=1,length=1}
  self.set=Particles.decode(file(10))
  self.sparks=Spl.new(cart,path,10,Spl.random(10))
  self.sparks.perspective,self.sparks.focal=0,focal
  self.sparks.camera={x=0,y=0,z=0xd000,tx=0,ty=0,tz=0}
  self.moves=Animation.nanr(file(0))
  self.cart=cart
  return self
end

-- The Egg starts to move.
function View:start() self.age=0 end
function View:opened() return self.bands>=self.moves.animations[1].duration-1 end
function View:burst() return self.age~=nil and self.age>=self.life end
-- The light covers everything.
function View:lit() return self.glow>=self.last and self.white>=16 end
function View:show(mon) self.born,self.birth,self.clear=mon,nil,nil end
-- The light goes and shows the Pokémon.
function View:reveal() self.clear=0 end

function View:step()
  self.tick=self.tick+1
  self.bands=self.bands+1
  if self.age then
    for _,id in ipairs(self.bursts[self.age] or {}) do
      local e=self.sparks:emit(id)
      if e then e.y=e.y-0x800 end -- 0x021f73b4
    end
    self.age=self.age+1
    if self.age>self.life then
      if self.clear then
        self.clear=self.clear+1
        self.white=max(0,16-floor(self.clear/3))
        self.glow=max(0,self.glow-2)
        self.birth=(self.birth or 0)+1
      else
        self.white=min(16,self.white+1)
        self.glow=min(self.last,self.glow+5)
      end
    end
  end
  self.sparks:update()
end

local pixels = [[
  uniform float whiteness;
  vec4 effect(vec4 tint, Image tex, vec2 uv, vec2 px) {
    vec4 c = Texel(tex,uv);
    if (c.a < 0.5) discard;
    return vec4(mix(c.rgb,vec3(1.0),whiteness),1.0);
  }
]]

-- a/1/8/9 0 moves the black bands, 0x021f7124.
local function bands(self)
  local lg=love.graphics
  lg.setColor(1,1,1,1)
  if not self.frame then
    self.frame,self.band=Art.screen(self.cart,path,5,4,3),{}
  end
  for i=0,5 do
    local at=Animation.frame(self.moves,i,min(self.bands,self.moves.animations[i+1].duration-1))
    self.band[at.index]=self.band[at.index] or Art.cell(self.cart,path,2,1,at.index,3,nil,2)
    -- The objects have the doubled frame of a scaled object.
    lg.push()
    lg.translate(128+at.translate_x,96+at.translate_y)
    lg.scale(at.scale_x/4096,at.scale_y/4096)
    self.band[at.index](32,16)
    lg.pop()
  end
  lg.draw(self.frame,0,0)
end

-- The middle of a picture stands in the middle of the stage.
local function middle(self,art,id)
  if self.middles and self.middles[id] then return self.middles[id] end
  local lg=love.graphics
  local canvas=lg.newCanvas(128,128,{dpiscale=1})
  lg.push("all")
  lg.reset()
  lg.setCanvas(canvas)
  lg.clear(0,0,0,0)
  art:sprite(id,64,112,1,0,false,true)
  lg.pop()
  local data=canvas:newImageData()
  local left,right,top,bottom=128,-1,128,-1
  data:mapPixel(function(x,y,r,g,b,a)
    if a>0.5 then left,right,top,bottom=min(left,x),max(right,x),min(top,y),max(bottom,y) end
    return r,g,b,a
  end)
  data:release()
  canvas:release()
  self.middles=self.middles or {}
  self.middles[id]={x=floor((left+right+1)/2)-64,y=floor((top+bottom+1)/2)-112}
  return self.middles[id]
end

function View:draw(art)
  local lg=love.graphics
  lg.push("all")
  assert(Scene3D.draw(self.scene,1,0))
  self.flat=self.flat or lg.newShader(pixels)
  lg.setColor(1,1,1,1)
  if self.born or not self:lit() then
    local id=self.born or (self.strange and 651 or 650)
    local sequence=not self.born and self.age and 1 or nil
    local time=self.born and (self.birth or 0) or sequence and min(self.age,art:length(id,1)-1) or self.tick
    local at=middle(self,art,id)
    lg.setShader(self.flat)
    self.flat:send("whiteness",self.white/16)
    art:sprite(id,128-at.x,103-at.y,1,time/60,false,true,sequence)
  end
  lg.setShader()
  self.transform=self.transform or love.math.newTransform()
  local list=self.sparks:list()
  if list then Particles.show(lg,self.set,list,self.transform) end
  bands(self)
  lg.pop()
end

function View:release()
  Scene3D.release(self.scene)
  if self.flat then self.flat:release() end
  if self.frame then self.frame:release() end
  for _,tex in pairs(self.set.textures) do
    if tex.image then tex.image:release() end
    for _,quad in pairs(tex.quads or {}) do quad:release() end
  end
end

return View
