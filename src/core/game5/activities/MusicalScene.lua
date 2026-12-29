-- Draws the set, performers, spotlights and curtain of a Musical from
-- a/0/4/7. MusicalStage decides where everything is.
local Art=require("src.core.game4.UiArt")
local Joints=require("src.core.game4.title.Joints")
local Materials=require("src.core.game4.title.Materials")
local Model=require("src.core.game4.title.Model")
local Body=require("src.core.game5.activities.MusicalBody")
local Scene={}
Scene.__index=Scene
local path=require("src.core.game5.activities.MusicalStage").archive
local format={
  {"VertexPosition","float",3},{"VertexTexCoord","float",2},{"VertexColor","byte",4},
}
-- ov112 +4d58 scales the set by 819/4096 and moves it to (16,3,-6). The
-- orthographic camera at ov132 +5f4 shows 16x12 units at 16 pixels each.
local shader=[[
  #ifdef VERTEX
  uniform float scroll;
  vec4 position(mat4 tp, vec4 v) {
    vec3 p=v.xyz*(819.0/4096.0)+vec3(16.0,3.0,-6.0);
    vec4 clip=tp*vec4(p.x*16.0-scroll,192.0-p.y*16.0,0.0,1.0);
    clip.z=(-p.z/64.0)*clip.w;
    return clip;
  }
  #endif
  #ifdef PIXEL
  uniform vec4 uvTransform;
  vec4 effect(vec4 tint, Image tex, vec2 uv, vec2 px) {
    vec4 c=Texel(tex,uv*uvTransform.xy+uvTransform.zw)*tint;
    if (c.a<0.01) discard;
    return c;
  }
  #endif
]]
-- Outside the spotlights' object window ov132 +6b4 blends the stage at
-- 10/16. Cell 0 of member 20 mirrors one 64x64 quarter into a circle.
local dim=[[
  uniform vec2 spots[4];
  uniform int count;
  vec4 effect(vec4 tint, Image tex, vec2 uv, vec2 px) {
    vec2 p=floor(uv*vec2(256.0,192.0));
    for (int i=0;i<4;i++) {
      if (i<count) {
        vec2 d=p-spots[i];
        vec2 q=vec2(d.x<0.0?d.x+64.0:63.0-d.x,d.y<0.0?d.y+64.0:63.0-d.y);
        if (q.x>=0.0&&q.y>=0.0&&Texel(tex,(q+0.5)/64.0).a>0.5) discard;
      }
    }
    return vec4(0.0,0.0,0.0,6.0/16.0);
  }
]]

-- set is byte 0 of the show's member 0 and picks each kind of resource.
function Scene.new(cart,set)
  local bytes=cart:member(path,30+set)
  local model=Model.new(bytes)
  local joints=Joints.new(cart:member(path,46+set))
  assert(joints.count==model.count)
  return setmetatable({cart=cart,body=Body.new(cart),model=model,joints=joints,meshes={},
    uv=Materials.textureAnimation(cart:member(path,36+set)),
    pattern=Materials.texturePattern(cart:member(path,41+set))},Scene)
end

local function drawSet(self,tick,scroll)
  local lg,model,set=love.graphics,self.model,self.model.set
  local image=require("src.core.game5.field.Scene").image
  self.shader=self.shader or lg.newShader(shader)
  self.shader:send("scroll",scroll)
  if self.tick~=tick then
    local t=tick%self.joints.frames
    for i=0,model.count-1 do model:pose(i,self.joints:sample(t,i,model.nodes[i].bind)) end
    self.parts=model:skin()
    for i,part in ipairs(self.parts) do
      if #part.vertices>0 then
        local mesh=self.meshes[i]
        if mesh then mesh:setVertices(part.vertices)
        else self.meshes[i]=lg.newMesh(format,part.vertices,"triangles","stream") end
      end
    end
    self.tick=tick
  end
  lg.setShader(self.shader)
  for pass=1,2 do
    lg.setDepthMode("lequal",pass==1)
    for i,part in ipairs(self.parts) do
      local mesh=self.meshes[i]
      local pattern=self.pattern:sample(tick,part.material)
      local tex=set.textures[pattern.texture or part.texture]
      local blended=part.alpha<1 or tex.format==1 or tex.format==6
      if mesh and part.alpha>0 and blended==(pass==2) then
        mesh:setTexture(image(set,tex,set.palettes[pattern.palette or part.palette],part.wrap))
        local uv=self.uv:sample(tick,part.material)
        self.shader:send("uvTransform",{uv.scaleU or 1,uv.scaleV or 1,uv.offsetU or 0,uv.offsetV or 0})
        lg.setMeshCullMode(part.faces==2 and "back" or part.faces==1 and "front" or "none")
        lg.setColor(1,1,1,part.alpha)
        lg.draw(mesh)
      end
    end
  end
  lg.setMeshCullMode("none")
  lg.setDepthMode()
  lg.setShader()
end

local function drawCast(self,g,stage,moving)
  local lg=love.graphics
  for _,i in ipairs(moving:cast()) do
    local a,actor=moving.actors[i],stage.actors[i]
    lg.push()
    lg.translate(math.floor(a.x-moving.scroll+0.5),math.floor(a.y-a.rise+0.5))
    self.body:draw(i==stage.player and stage.mon or actor.species,g.time or 0,not a.front,
      math.rad(a.angle),a.flip,actor.props)
    lg.pop()
  end
end

function Scene:draw(g,stage)
  local lg,moving=love.graphics,stage.moving
  local x,y=lg.transformPoint(0,0)
  local right,bottom=lg.transformPoint(256,192)
  lg.push("all")
  lg.intersectScissor(x,y,right-x,bottom-y)
  lg.setColor(0,0,0,1)
  lg.rectangle("fill",0,0,256,192)
  drawSet(self,moving.tick,moving.scroll)
  drawCast(self,g,stage,moving)
  self.dim=self.dim or lg.newShader(dim)
  self.spot=self.spot or Art.tiles(self.cart,path,10,4,8,8)
  local spots=moving:spots()
  self.dim:send("count",#spots)
  if #spots>0 then self.dim:send("spots",unpack(spots)) end
  lg.setShader(self.dim)
  lg.setColor(1,1,1,1)
  lg.draw(self.spot,0,0,0,4,3)
  lg.setShader()
  if moving.curtain<224 then
    self.drape=self.drape or Art.screen(self.cart,path,9,15,3,{width=512,height=512,blocks=true})
    lg.draw(self.drape,-moving.scroll,-moving.curtain)
  end
  lg.pop()
end

function Scene:release()
  for _,mesh in pairs(self.meshes) do mesh:release() end
  for _,name in ipairs({"shader","dim","spot","drape"}) do
    if self[name] then self[name]:release() end
    self[name]=nil
  end
  self.body:release()
  self.meshes,self.tick={},nil
end

return Scene
