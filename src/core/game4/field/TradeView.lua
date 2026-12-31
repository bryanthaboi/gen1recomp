-- What the film of a trade shows (see TradeFilm.lua), in DS pixels. The Ball is
-- drawn on a canvas of its own first, for its outline and to fade as a whole.
local Animation = require("src.import.gen5.Animation")
local Art = require("src.core.game4.UiArt")
local Binary = require("src.import.gen5.Binary")
local Graphics = require("src.import.gen5.Graphics")
local Nitro = require("src.core.game4.Nitro")
local Portrait = require("src.core.game4.battle.Portrait")
local Shading = require("src.core.game4.field.Shading")
local ScreenCanvas = require("src.core.ds.ScreenCanvas")
local Shiny = require("src.core.game4.battle.Shiny")
local View = {}
local path, rate = "a/0/8/9", 30
local floor = math.floor

local function turn(n) return n%65536/65536*2*math.pi end
-- MTX_RotX33 to MTX_RotZ33: Z turns first, then Y, then X.
function View.axes(b)
  local sx,cx,sy,cy,sz,cz=math.sin(turn(b.rx)),math.cos(turn(b.rx)),math.sin(turn(b.ry)),math.cos(turn(b.ry)),
    math.sin(turn(b.rz)),math.cos(turn(b.rz))
  return {cy*cz,-cy*sz,sy},{sx*sy*cz+cx*sz,cx*cz-sx*sy*sz,-sx*cy},{sx*sz-cx*sy*cz,cx*sy*sz+sx*cz,cx*cy}
end

local format={{"VertexPosition","float",3},{"VertexTexCoord","float",2},{"VertexColor","byte",4},
  {"SurfaceNormal","float",3}}
-- Every scene resets the light to the library's own: white, from over the
-- right shoulder.
local solid=[[
  varying vec3 illumination;
  #ifdef VERTEX
  #if __VERSION__ >= 300
  layout(location = 4)
  #endif
  attribute vec3 SurfaceNormal;
  uniform vec3 rowX;
  uniform vec3 rowY;
  uniform vec3 rowZ;
  uniform vec4 place;  // and size
  uniform vec4 camera; // sine, cosine, height, depth
  uniform vec2 lens;   // focal length in pixels, or for a flat view with 1
  uniform vec3 diffuse;
  uniform vec3 ambient;
  vec4 position(mat4 tp, vec4 vertex) {
    vec3 n=vec3(dot(rowX,SurfaceNormal),dot(rowY,SurfaceNormal),dot(rowZ,SurfaceNormal));
    float light=max(0.0,(n.x+n.y+n.z)*0.578125);
    illumination=min(vec3(32.0),floor(31.0*ambient/32.0)+floor(31.0*light*diffuse/32.0));
    vec3 p=vertex.xyz*place.w;
    p=vec3(dot(rowX,p),dot(rowY,p),dot(rowZ,p))+place.xyz-vec3(0.0,camera.z,camera.w);
    float up=p.y*camera.y-p.z*camera.x;
    float depth=-(p.y*camera.x+p.z*camera.y);
    float d=lens.y>0.5 ? 1.0 : depth;
    vec4 clip=tp*vec4(vec2(128.0,96.0)*d+vec2(p.x,-up)*lens.x,0.0,d);
    clip.z=lens.y>0.5 ? depth/1000.0 : d-1.0;
    return clip;
  }
  #endif
  #ifdef PIXEL
  vec4 effect(vec4 color, Image tex, vec2 uv, vec2 px) {
    vec4 pixel=Texel(tex,uv);
    if (pixel.a<0.5) discard;
    vec3 texel=floor(pixel.rgb*31.0+0.5);
    return vec4(max(vec3(0.0),floor(((texel+1.0)*illumination-0.25)/32.0))/31.0,1.0);
  }
  #endif
]]
-- Edge marking: the outermost pixels of the Ball turn dark grey, but only
-- while it is opaque.
local outlined=[[
  uniform bool edge;
  uniform float glow;
  vec4 effect(vec4 color, Image tex, vec2 uv, vec2 px) {
    vec4 pixel=Texel(tex,uv);
    if (pixel.a<0.5) discard;
    if (edge) {
      vec2 one=vec2(1.0/256.0,1.0/192.0);
      if (Texel(tex,uv+vec2(one.x,0.0)).a<0.5 || Texel(tex,uv-vec2(one.x,0.0)).a<0.5
        || Texel(tex,uv+vec2(0.0,one.y)).a<0.5 || Texel(tex,uv-vec2(0.0,one.y)).a<0.5) pixel.rgb=vec3(4.0/31.0);
    }
    return vec4(pixel.rgb+(1.0-pixel.rgb)*glow,1.0)*color;
  }
]]
-- The rings are numbered pixels, and a pulse lights one number.
local ringed=[[
  uniform float lit[16];
  vec4 effect(vec4 color, Image tex, vec2 uv, vec2 px) {
    float id=floor(Texel(tex,uv).r*255.0+0.5);
    float on=0.0;
    for (int i=1; i<16; i++) if (abs(id-float(i))<0.5) on=lit[i];
    return vec4(vec3(1.0),on)*color;
  }
]]

-- The layer of the one who comes is still set to blend with what is behind it
-- since the cable, so half the background shines through.
local mixed=[[
  uniform Image behind;
  vec4 effect(vec4 color, Image tex, vec2 uv, vec2 px) {
    vec4 pixel=Texel(tex,uv);
    if (pixel.a<0.5) discard;
    return vec4(min(vec3(1.0),pixel.rgb+Texel(behind,px/love_ScreenSize.xy).rgb*0.5),1.0);
  }
]]

local function picture(w,h,pixels,wrapped)
  local data=love.image.newImageData(w,h,"rgba8",pixels)
  local image=love.graphics.newImage(data)
  data:release()
  image:setFilter("nearest","nearest")
  if wrapped then image:setWrap("repeat","repeat") end
  return image
end

-- The big round background of the cable. Only its left quarter is ever seen.
local function heaven(cart,id,period)
  local tiles=Graphics.ncgr(Art.member(cart,path,2))
  local colors=Graphics.nclr(Art.member(cart,path,3)).colors
  local data,rows,out=Art.member(cart,path,id),{},{}
  local function color(i)
    local c=i>0 and colors[i+1+(i>=16 and period*32 or 0)]
    return c and string.char(c.r,c.g,c.b,255) or "\0\0\0\255"
  end
  for y=0,1023 do
    for x=0,31 do
      local tile=data:byte(37+floor(y/8)*128+x)
      local row=tile*8+y%8
      if not rows[row] then
        local line={}
        for i=0,7 do line[i+1]=color(tiles:getPixel(tile,i,y%8)) end
        rows[row]=table.concat(line)
      end
      out[#out+1]=rows[row]
    end
  end
  return picture(256,1024,table.concat(out),true)
end

local function rings(cart)
  local tiles=Graphics.ncgr(Art.member(cart,path,5))
  local sections,r=Binary.sections(Art.member(cart,path,4),"RCSN")
  local start,out=sections.NRCS.dataOffset+12,{}
  for y=0,255 do
    for x=0,255 do
      local entry=r.u16(start+2*(floor(y/8)*32+floor(x/8)))
      local u,v=x%8,y%8
      local index=tiles:getPixel(entry%1024,entry%2048>=1024 and 7-u or u,entry%4096>=2048 and 7-v or v)
      out[#out+1]=string.char(index,0,0,255)
    end
  end
  return picture(256,256,table.concat(out),true)
end

local function model(cart)
  local bytes=cart:member(path,27)
  local set,result=Nitro.textures(bytes)
  Nitro.model(bytes,set,function(mat,tex,palette,vertices)
    result={mesh=love.graphics.newMesh(format,vertices,"triangles","static"),diffuse=mat.diffuse,ambient=mat.ambient}
    result.mesh:setTexture(picture(tex.width,tex.height,Nitro.pixels(set,tex,palette),true))
  end,{normals=true,based=true,material=Shading.material})
  return result
end

-- These palettes keep only the banks they use, so the size in the header is
-- larger than the data that follows it.
local function ink(cart,id)
  local data=Art.member(cart,path,id)
  local size=data:byte(21)+data:byte(22)*256-24
  return data:sub(1,32)..string.char(size%256,floor(size/256)).."\0\0"..data:sub(37)
end

local function load(self)
  local g,cart=love.graphics,self.game.cart
  local period,flash,streak=self.period,ink(cart,10),ink(cart,14)
  local art={model=model(cart),solid=g.newShader(solid),outlined=g.newShader(outlined),ringed=g.newShader(ringed),
    mixed=g.newShader(mixed),
    stage=Art.screen(cart,path,22,21,ink(cart,23),{opaque=true}),between=Art.screen(cart,path,19,18,ink(cart,20),{opaque=true}),
    open=Art.screen(cart,path,16,15,ink(cart,17),{opaque=true,height=512,bank=-period}),
    heaven={[0]=heaven(cart,0,period),heaven(cart,1,period)},rings=rings(cart),
    quad=g.newQuad(0,0,1,1,1,1),cells={},streak={}}
  art.mixed:send("behind",art.between)
  for i=0,14 do art.cells[i]=Art.cell(cart,path,9,7,i,flash,0) end
  for i=0,1 do art.streak[i]=Art.cell(cart,path,13,11,i,streak,0) end
  -- A Pokémon that may be mirrored looks the other way as it comes.
  art.turned=(cart:member("a/0/0/2",self.come.species):byte(26) or 0)<128
  self.art=art
end

local function cover(g,level)
  if level==0 then return end
  local shade=level>0 and 1 or 0
  g.setColor(shade,shade,shade,math.abs(level)/16)
  g.rectangle("fill",0,0,256,192)
  g.setColor(1,1,1)
end

local function render(self,g)
  local b,c,art=self.ball,self.camera,self.art
  if not b or not b.visible or b.alpha<=0 then return end
  art.canvas=ScreenCanvas.ensure(art.canvas,self.game.modelDpi)
  g.push("all")
  g.setCanvas({art.canvas,depthstencil=self.game.depth})
  g.clear(0,0,0,0,0,1)
  g.origin()
  g.scale(2)
  g.setDepthMode("lequal",true)
  g.setBlendMode("replace")
  g.setShader(art.solid)
  local x,y,z=View.axes(b)
  art.solid:send("rowX",x)
  art.solid:send("rowY",y)
  art.solid:send("rowZ",z)
  art.solid:send("place",{b.x/4096,b.y/4096,b.z/4096,b.scale/4096})
  art.solid:send("camera",{c.sin,c.cos,c.y,c.z})
  art.solid:send("lens",{96/c.tan/(c.flat and 300 or 1),c.flat and 1 or 0})
  art.solid:send("diffuse",art.model.diffuse)
  art.solid:send("ambient",art.model.ambient)
  g.draw(art.model.mesh)
  g.pop()
end

local function drawBall(self,g)
  local b,art=self.ball,self.art
  if not b or not b.visible or b.alpha<=0 then return end
  g.setShader(art.outlined)
  art.outlined:send("edge",self.view~="stage" and b.alpha>=31)
  art.outlined:send("glow",self.view=="stage" and self.glow/16 or 0)
  g.setColor(1,1,1,b.alpha/31)
  g.draw(art.canvas,0,0,0,.5)
  g.setColor(1,1,1)
  g.setShader()
end

local function drawMon(self,g,record,x,y,pose,flip)
  local cart,female=self.game.cart,record.gender==1
  g.draw(Portrait.get(cart,Portrait.of(record),false,pose,female,Shiny.of(self.game.player,record)),
    floor(x+pose.x+.5),floor(y+pose.y+.5),pose.rotation,pose.sx*(flip and -1 or 1),pose.sy,40,40)
end
local function still(level)
  return {frame=1,x=0,y=0,sx=1,sy=1,rotation=0,fade=level,color=0x7fff}
end

local function drawSprite(self,name)
  local sprite=self.sprites[name]
  if not sprite then return end
  local cell=Animation.frame(self.anims[name],sprite.seq,sprite.tick).cell_id
  self.art.cells[cell](sprite.x,sprite.y)
end

local draw={}
function draw.stage(self,g,main)
  g.draw(self.art.stage)
  if not main then return end
  drawSprite(self,"stand")
  local mon=self.mon
  if mon then
    local cart,record=self.game.cart,mon.record
    local pose=mon.at and Portrait.pose(cart,record.species,false,(self.tick-mon.at)/rate) or still(self.glow)
    drawMon(self,g,record,128,80+Portrait.lift(cart,Portrait.of(record),false,record.gender==1),pose)
  end
  drawBall(self,g)
  drawSprite(self,"flash")
  if self.text then
    local settings=self.game.player.settings
    self.game.hud:message(self.text,settings and settings[6] or 0)
  end
end

function draw.cable(self,g,main)
  local sky,art=self.sky,self.art
  local scale=sky.scale/4096
  local top=main and sky.main or sky.sub
  art.quad:setViewport((0-128)*scale+128,(top-sky.center)*scale+sky.center,256*scale,192*scale,256,1024)
  g.draw(art.heaven[sky.map],art.quad,0,0,0,1/scale)
  if self.lights and next(self.lights.on) and (sky.rings=="main")==main then
    local lit={}
    for i=0,15 do lit[i+1]=self.lights.on[i] and 1 or 0 end
    art.ringed:send("lit",unpack(lit))
    art.quad:setViewport(0,sky.ringsY,256,192,256,256)
    g.setBlendMode("add")
    g.setShader(art.ringed)
    g.setColor(1,1,1,.5)
    g.draw(art.rings,art.quad)
    g.setColor(1,1,1)
    g.setShader()
    g.setBlendMode("alpha")
  end
  -- The screens are 40 lines apart for what falls from one to the other.
  for _,s in ipairs(self.streaks or {}) do
    if s.visible then
      local y=s.y-(main and 0 or 232)
      art.streak[0](s.x,y)
      art.streak[1](s.x,y+56)
    end
  end
  if main then drawBall(self,g) end
end

function draw.sky(self,g,main)
  self.art.quad:setViewport(0,main==self.upper and 0 or 256,256,192,256,512)
  g.draw(self.art.open,self.art.quad)
  if not main then return end
  if self.scene==5 then drawSprite(self,"flash") end
  drawBall(self,g)
  if self.scene==3 then drawSprite(self,"flash") end
end

function draw.pass(self,g,main)
  local art,pass=self.art,self.pass
  g.draw(art.between)
  local pose=still(0)
  if main then
    g.setShader(art.mixed)
    local y=-pass.received%512
    if y>=432 then y=y-512 end
    drawMon(self,g,self.come,56,y+40,pose,art.turned)
    g.setShader()
  end
  local y=-(pass.sent+(main and 0 or 192))%512
  if y>=432 then y=y-512 end
  drawMon(self,g,self.sent,200,y+40,pose)
end

function View.draw(self)
  local g,game=love.graphics,self.game
  if self.field then
    g.push("all")
    g.origin()
    if game.dualScreen then game:screen(1) end
    game:field()
    g.pop()
  elseif not self.art then load(self) end
  local function screen(main)
    if not self.field and self.view then
      g.push("all")
      g.setColor(1,1,1)
      draw[self.view](self,g,main)
      g.pop()
    end
    cover(g,main and self.level.main or self.level.sub)
  end
  if not self.field then render(self,g) end
  if game.dualScreen then
    game:screen(2)
    screen(not self.upper)
    game:screen(1)
    screen(self.upper)
  else screen(true) end
end

return View
