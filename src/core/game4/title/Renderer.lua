-- Original title models share a depth buffer and camera. Each 3D
-- animation follows its own loop, independent of the logo and prompt.
local Flight=require("src.core.game4.title.Flight")
local Joints=require("src.core.game4.title.Joints")
local Materials=require("src.core.game4.title.Materials")
local Model=require("src.core.game4.title.Model")
local Nitro=require("src.core.game4.Nitro")
local Renderer={}
Renderer.__index=Renderer
local archive="a/0/4/6"
local format={
  {"VertexPosition","float",3}, {"VertexTexCoord","float",2},
  {"VertexColor","byte",4},
}
local shader=[[
  #ifdef VERTEX
  uniform vec3 eye;
  uniform vec3 rightAxis;
  uniform vec3 upAxis;
  uniform vec3 backAxis;
  uniform vec3 viewport;
  vec4 position(mat4 tp, vec4 v) {
    vec3 p=v.xyz-eye;
    vec2 screen=vec2(dot(p,rightAxis),-dot(p,upAxis));
    float d=-dot(p,backAxis);
    vec4 clip=tp*vec4(viewport.xy*d+screen*viewport.z,0.0,d);
    clip.z=d-32.0;
    return clip;
  }
  #endif
  #ifdef PIXEL
  uniform vec4 uvTransform;
  vec4 effect(vec4 color,Image tex,vec2 uv,vec2 px) {
    vec4 pixel=Texel(tex,uv*uvTransform.xy+uvTransform.zw)*color;
    if (pixel.a<0.01) discard;
    return pixel;
  }
  #endif
]]
local function wrap(bits)
  if bits%2==0 then return "clamp" end
  return bits%8>=4 and "mirroredrepeat" or "repeat"
end

local function texture(set,part,anim)
  local name=anim.texture or part.texture
  if not name then return end
  local pal=anim.palette or part.palette
  local key=name.."/"..pal.."/"..part.wrap
  local tex=assert(set.textures[name],"Missing title texture "..name)
  if not set.images[key] then
    local palette=assert(set.palettes[pal],"Missing title palette "..pal)
    local data=love.image.newImageData(tex.width,tex.height,"rgba8",Nitro.pixels(set,tex,palette))
    local image=love.graphics.newImage(data)
    data:release()
    image:setFilter("nearest","nearest")
    image:setWrap(wrap(part.wrap),wrap(math.floor(part.wrap/2)))
    set.images[key]=image
  end
  return set.images[key],tex.format==1 or tex.format==6
end

local function object(cart,id)
  local model=Model.new(cart:member(archive,id))
  local joints=Joints.new(cart:member(archive,id+1))
  assert(joints.count==model.count,"Mismatched title joints")
  return {model=model,joints=joints,materials=Materials.new(cart,id),batches={}}
end

function Renderer.new(cart)
  local ss = cart and cart.version == "soulsilver"
  -- SoulSilver's lugia_efct (41) is an empty 0-shape placeholder without TEX0.
  local objects = ss and {object(cart,20)} or {object(cart,25),object(cart,38)}
  return setmetatable({objects=objects,version=cart.version,
    shader=love.graphics.newShader(shader),opaque={},blended={}},Renderer)
end

-- The two vertical white lights from TitleScreenAnim_SetCameraInitialPos
-- are signed GX 1.9 values. The first wraps from +1 to -1 when packed.
local function illuminate(part,v)
  if not v[11] or part.lights==0 then return end
  local ny=v[11]
  local strength=math.max(0,ny)
  local ambient=1
  if part.lights==3 then
    strength=strength+math.max(0,-ny)*244/512
    ambient=2
  end
  for i=1,3 do
    v[5+i]=math.min(1,part.diffuse[i]*strength+part.ambient[i]*ambient+part.emission[i])
  end
end

local white={1,1,1}
local sides={{0,0,1,-1},{1,0,128,0},{-1,0,128,0},{0,1,96,0},{0,-1,96,0}}
local function clip(poly,side)
  local out,count={},#poly
  for i=1,count do
    local p,q=poly[i],poly[i%count+1]
    local a=p[1]*side[1]+p[2]*side[2]+p[3]*side[3]+side[4]
    local b=q[1]*side[1]+q[2]*side[2]+q[3]*side[3]+side[4]
    if a>=0 then out[#out+1]=p end
    if (a>=0)~=(b>=0) then
      local t=a/(a-b)
      out[#out+1]={p[1]+(q[1]-p[1])*t,p[2]+(q[2]-p[2])*t,p[3]+(q[3]-p[3])*t}
    end
  end
  return out
end

-- see-through polygons go by their lowest line on the screen, then their highest
local function reach(vertices,first,camera)
  local eye,right,up,back=camera.eye,camera.right,camera.up,camera.back
  local top,bottom=192,0
  for corner=first,first+3,3 do
    local poly={}
    for i=corner,corner+2 do
      local v=vertices[i]
      local x,y,z=v[1]+30-eye[1],v[2]+95-eye[2],v[3]-eye[3]
      poly[#poly+1]={(x*right[1]+y*right[2]+z*right[3])*Flight.focal,
        (x*up[1]+y*up[2]+z*up[3])*Flight.focal,-(x*back[1]+y*back[2]+z*back[3])}
    end
    for _,side in ipairs(sides) do poly=clip(poly,side) end
    for _,p in ipairs(poly) do
      local line=96-p[2]/p[3]
      top,bottom=math.min(top,line),math.max(bottom,line)
    end
  end
  return math.floor(bottom),math.floor(top)
end

local function queue(self,obj,part,index,tick,camera)
  local vertices=part.vertices
  if #vertices==0 then return end
  local anim=obj.materials:sample(tick,part.material)
  local alpha=anim.alpha or part.alpha
  if alpha<=0 then return end
  local image,blended=texture(obj.model.set,part,anim)
  local batch=obj.batches[index]
  if not batch then
    batch={mesh=love.graphics.newMesh(format,#vertices,"triangles","stream"),uv={},tint={},
      cull=part.faces==2 and "back" or "none"}
    obj.batches[index]=batch
  end
  if batch.image~=image then
    batch.mesh:setTexture(image)
    batch.image=image
  end
  for _,v in ipairs(vertices) do illuminate(part,v) end
  batch.mesh:setVertices(vertices)
  local uv=batch.uv
  uv[1],uv[2],uv[3],uv[4]=anim.scaleU or 1,anim.scaleV or 1,anim.offsetU or 0,anim.offsetV or 0
  local color=anim.color or white
  local tint=batch.tint
  -- The title's palette pulse is confined to the sub-screen BG.
  -- The 3D sky and its translucent clouds keep their own colors.
  tint[1],tint[2],tint[3]=color[1],color[2],color[3]
  tint[4]=alpha
  if not blended and alpha==1 then
    self.opaque[#self.opaque+1]={batch=batch,first=1,count=#vertices}
    return
  end
  for first=1,#vertices,6 do
    local bottom,top=reach(vertices,first,camera)
    self.blended[#self.blended+1]={batch=batch,first=first,count=6,bottom=bottom,top=top,order=#self.blended}
  end
end

local function upperFirst(a,b)
  if a.bottom~=b.bottom then return a.bottom<b.bottom end
  if a.top~=b.top then return a.top<b.top end
  return a.order<b.order
end

function Renderer:prepare(tick,cameraTick)
  if self.tick==tick and self.cameraTick==cameraTick then return end
  local camera=Flight.camera(cameraTick,self.version)
  self.camera=camera
  self.opaque,self.blended={},{}
  for _,obj in ipairs(self.objects) do
    local parts=Flight.pose(obj.model,obj.joints,tick,camera)
    for index,part in ipairs(parts) do
      queue(self,obj,part,index,tick,camera)
    end
  end
  table.sort(self.blended,upperFirst)
  self.tick,self.cameraTick=tick,cameraTick
end

function Renderer:draw(tick,cameraTick,dual)
  self:prepare(tick,cameraTick)
  local g,program,camera=love.graphics,self.shader,self.camera
  g.push("all")
  g.setShader(program)
  -- Both models have the same (30,95,0) translation.
  program:send("eye",{camera.eye[1]-30,camera.eye[2]-95,camera.eye[3]})
  program:send("rightAxis",camera.right)
  program:send("upAxis",camera.up)
  program:send("backAxis",camera.back)
  program:send("viewport",Flight.viewport(camera,dual))
  local function pass(parts,writes)
    if #parts==0 then return end
    g.setDepthMode("lequal",writes)
    for _,piece in ipairs(parts) do
      local batch=piece.batch
      batch.mesh:setDrawRange(piece.first,piece.count)
      g.setMeshCullMode(batch.cull)
      g.setColor(batch.tint)
      program:send("uvTransform",batch.uv)
      g.draw(batch.mesh)
    end
  end
  pass(self.opaque,true)
  pass(self.blended,false)
  g.pop()
end

return Renderer
