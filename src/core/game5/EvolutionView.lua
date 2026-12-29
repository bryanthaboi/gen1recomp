-- The stage of the evolution scene, ov195 0x02205c74 to 0x02208c3c. One step
-- is one frame of the original. Positions are in the units of its camera,
-- which stands 100 units away from the Pokémon.
local Model = require("src.core.game4.title.Model")
local Joints = require("src.core.game4.title.Joints")
local Materials = require("src.core.game4.title.Materials")
local Particles = require("src.core.game4.battle.Particles")
local Spl = require("src.core.game4.battle.anim.Spl")
local Scene3D = require("src.core.game5.field.Scene3D")
local View = {}
View.__index = View
local floor,min,max,sqrt = math.floor,math.min,math.max,math.sqrt
local path = "a/1/8/2"
local focal = 96*3850/1398 -- 0x020a1eb8
local side = 18
local size = 2.0220567 -- 0x40016961 as a float

-- 0x02206a5c: three rows of pieces share a turn of the cylinder.
local function pieces()
  local list={}
  for row=0,side-1 do
    for col=0,side-1 do
      local order=6*(col%9)+2*(row%3)+floor(col/9)
      local y=22-7.33333*floor(row/3)-0.1358*order
      local angle,radius=floor(order*65536/54),10+10*(y/22)^2
      local turn=angle*math.pi/32768
      local x0,y0=(col+0.5)*size-9*size,9*size-(row+0.5)*size
      list[#list+1]={row=row,col=col,state=0,x=x0,y=y0,z=0,hx=x0,hy=y0,angle=angle,radius=radius,height=y,
        tx=math.cos(turn)*radius,tz=math.sin(turn)*radius}
    end
  end
  return list
end

function View.new(cart)
  local function file(n) return cart:member(path,n) end
  local self=setmetatable({state=0,count=0,white=0,tint=0,front="old",tick=0,
    pieces=pieces(),part=0,angle=0,speed=0,time=0,fade=0,phase=0,hidden={},down={17,8},up={0,9},
    light=0,glow=0,wait=0,frame=0},View)
  local model={model=Model.new(file(8)),joints=Joints.new(file(6)),color=Materials.colorAnimation(file(7)),
    uv=Materials.textureAnimation(file(9)),meshes={}}
  self.last=model.joints.frames-1
  local joints,color,uv=model.joints,model.color,model.uv
  -- The scrolling runs by itself, the light opens and closes.
  model.joints={frames=math.huge,sample=function(_,_,...) return joints:sample(self.glow,...) end}
  model.color={sample=function(_,_,name) return color:sample(self.glow,name) end}
  model.uv={sample=function(_,_,name) return uv:sample(self.tick,name) end}
  self.scene={objects={model},painted=true,eye={0,0,100},focal=focal,frames=1,length=1}
  self.set=Particles.decode(file(10))
  self.sparks=Spl.new(cart,path,10,Spl.random(10))
  self.sparks.perspective,self.sparks.focal=0,focal
  self.sparks.camera={x=0,y=0,z=0xd000,tx=0,ty=0,tz=0}
  return self
end

-- ------- the pieces

local near = 0x11ac/4096
local function orbit(self,p)
  local turn=(p.angle+self.angle)*math.pi/32768
  return math.cos(turn)*p.radius,p.height,-math.sin(turn)*p.radius
end

-- 0x022078fa. Two pieces leave in each frame, row by row.
local function scatter(self)
  local leaving,done=2,true
  for _,p in ipairs(self.pieces) do
    if p.state==0 then
      if leaving>0 then p.state,leaving=1,leaving-1 p.moved=false end
      done=false
    elseif p.state==1 then
      local dx,dy,dz=p.tx-p.x,p.height-p.y,p.tz-p.z
      local flat=dx*dx+dz*dz
      if not p.moved then
        local long=max(1,sqrt(flat))
        p.x,p.y,p.z,p.moved=p.x+dx/long,p.y+dy/max(1,math.abs(dy)),p.z+dz/long,true
      elseif flat<near and dy*dy<near then
        p.x,p.y,p.z=orbit(self,p)
        p.state=2
      else
        if flat<near then p.x,p.z=p.tx,p.tz
        else
          local by=0.875/sqrt(flat)
          p.x,p.z=p.x+dx*by,p.z+dz*by
        end
        p.y=dy*dy<near and p.height or p.y+(dy<0 and -0.875 or 0.875)
      end
      done=false
    else p.x,p.y,p.z=orbit(self,p) end
  end
  if done then
    self.part,self.time=2,0
    if self.phase~=2 then self.phase=1 end
  end
end

local function hide(self,col,row)
  if col<side then self.hidden[row*side+col+1]=true end
end

-- 0x02207c76. The old picture gives way from the middle.
local function whirl(self)
  local t=self.time
  if t<100 then self.speed=self.speed+0x20
  elseif t>=200 and t<240 then self.speed=self.speed-0x20 end
  for _,p in ipairs(self.pieces) do p.x,p.y,p.z=orbit(self,p) end
  local down,up=self.down,self.up
  if self.phase==3 and t>=30 then
    if down[2]>=0 then
      hide(self,down[1],down[2])
      down[1]=down[1]-1
      if down[1]<0 then down[1],down[2]=side,down[2]-1 end
    end
    if up[2]<side then
      hide(self,up[1],up[2])
      up[1]=up[1]+1
      if up[1]>=side then up[1],up[2]=0,up[2]+1 end
    end
  end
  if down[2]<0 and up[2]>=side and t>=240 then self.part=3
  else self.time=t+1 end
end

-- 0x02207e18, from the last piece to the first.
local function gather(self)
  local leaving,done=2,true
  for i=#self.pieces,1,-1 do
    local p=self.pieces[i]
    if p.state==2 then
      if leaving>0 then p.state,leaving,p.moved=3,leaving-1,false
      else p.x,p.y,p.z=orbit(self,p) end
      done=false
    elseif p.state==3 then
      if not p.moved then
        local x,y,z=orbit(self,p)
        local dx,dz=x-p.x,z-p.z
        local long=max(1,sqrt(dx*dx+dz*dz))
        p.x,p.y,p.z,p.moved=x+dx/long,y,z+dz/long,true
      else
        local dx,dy,dz=p.hx-p.x,p.hy-p.y,-p.z
        local flat=dx*dx+dz*dz
        if flat<near and dy*dy<near then p.x,p.y,p.z,p.state=p.hx,p.hy,0,4
        else
          local long=max(1,sqrt(flat))
          p.x,p.y,p.z=p.x+dx/long,p.y+dy/max(1,math.abs(dy)),p.z+dz/long
        end
      end
      done=false
    end
  end
  if done then self.part,self.phase=4,4 end
end

-- 0x02208430: phase 2 turns the pieces white, phase 5 shows their colors.
local function recolor(self)
  if self.phase==2 and self.tint==31 then self.phase=3
  elseif self.phase==5 and self.tint==0 then self.phase=0 end
  if self.phase==2 then self.tint=min(31,self.tint+1)
  elseif self.phase==5 then self.tint=max(0,self.tint-1) end
end

local function fly(self)
  if self.flying then
    self.angle=(self.angle+self.speed)%65536
    if self.part==0 then self.part,self.speed=1,0x600
    elseif self.part==1 then scatter(self)
    elseif self.part==2 then whirl(self)
    elseif self.part==3 then gather(self) end
    if self.phase==1 then self.phase=2 end
  end
  if self.cancelled and self.phase==3 then self.phase=4 end
  recolor(self)
end

-- ------- the Pokémon, 0x02205d50

local function after(self,ticks)
  self.count=self.count+1
  return self.count>ticks
end
local function go(self,state) self.state,self.count=state,0 end

local function perform(self)
  local s=self.state
  if s==1 then
    self.white=self.white+1
    if self.white>=16 then go(self,2) end
  elseif s==2 then
    if after(self,8) then
      self.broken,self.phase,self.tint=true,5,31
      go(self,3)
    end
  elseif s==3 then
    if self.phase==0 then
      self.flying=true
      go(self,4)
    end
  elseif s==4 then
    if self.phase==4 then go(self,5) end
  elseif s==5 then
    if self.cancelled or after(self,30) then
      self.peak=true
      go(self,6)
    end
  elseif s==6 then
    if self.lit then
      if not self.cancelled then self.front="new" end
      self.broken,self.flying=nil,nil
      go(self,7)
    end
  elseif s==7 then
    if self.dimmed then go(self,8) end
  elseif s==8 then
    self.count=self.count+1
    self.white=max(0,16-floor(self.count/2))
    if self.white==0 then go(self,9) self.still=nil end
  elseif s==9 then
    if self.cancelled or after(self,30) then go(self,10) end
  end
end

-- ------- the light, 0x0220878c

local bursts = {[0]={1,0,2,3,4},[500]={5,6},[755]={7},[783]={8}} -- 0x02208ed0
local function shine(self)
  if self.light==2 then
    self.glow=min(self.last,self.glow+5)
    if self.glow==self.last then
      self.light,self.wait,self.clear=3,3,0
    end
  elseif self.light==3 then
    if self.wait==0 then self.light=4 else self.wait=self.wait-1 end
  elseif self.light==4 then
    self.glow=max(0,self.glow-2)
    if self.glow==0 then self.light=5 end
  end
  if self.emitting then
    for _,id in ipairs(bursts[self.frame] or {}) do self.sparks:emit(id) end
    self.frame=self.frame+1
  end
  if self.clear then
    if self.clear==0 then
      self.clear=nil
      for i=#self.sparks.emitters,1,-1 do self.sparks:remove(self.sparks.emitters[i]) end
    else self.clear=self.clear-1 end
  end
  self.sparks:update()
end

function View:start()
  self.state,self.count,self.still,self.light,self.emitting=1,0,true,1,true
end

-- 0x02206078. Too early and too late there is nothing to stop.
function View:cancel()
  if self.cancelled or self.state~=4 or self.part==0 or self.part==4 then return false end
  self.cancelled,self.emitting,self.clear,self.light=true,nil,30,2
  if self.phase~=2 and self.phase~=3 then self.phase=1 end
  return true
end

function View:step()
  self.tick=self.tick+1
  if self.peak and self.light==1 then self.light=2 end
  self.lit=self.lit or self.light==3
  self.dimmed=self.dimmed or self.light==3 and self.wait<=1 or self.light==4
  perform(self)
  fly(self)
  shine(self)
end

function View:done() return self.state==10 end

-- ------- drawing

local pixels = [[
  uniform float whiteness;
  vec4 effect(vec4 tint, Image tex, vec2 uv, vec2 px) {
    vec4 c = Texel(tex,uv);
    if (c.a < 0.5) discard;
    return vec4(mix(c.rgb,vec3(1.0),whiteness),1.0);
  }
]]
local depth = [[
  uniform float focal;
  vec4 position(mat4 tp, vec4 p) {
    float d = 100.0-p.z;
    vec4 clip = tp*vec4(vec2(128.0,96.0)*d+vec2(p.x,-p.y)*focal,0.0,d);
    clip.z = d-1.0;
    return clip;
  }
]]
local format = {{"VertexPosition","float",3},{"VertexTexCoord","float",2}}

-- The picture of a Pokémon and where its middle is.
local function portrait(self,art,which)
  local out=self[which.."Art"]
  if out then return out end
  local lg=love.graphics
  local canvas=lg.newCanvas(128,128,{dpiscale=1})
  canvas:setFilter("nearest","nearest")
  lg.push("all")
  lg.reset()
  lg.setCanvas(canvas)
  lg.clear(0,0,0,0)
  art:sprite(self[which],64,112,1,0,false,true)
  lg.pop()
  local data=canvas:newImageData()
  local left,right,top,bottom=128,-1,128,-1
  data:mapPixel(function(x,y,r,g,b,a)
    if a>0.5 then left,right,top,bottom=min(left,x),max(right,x),min(top,y),max(bottom,y) end
    return r,g,b,a
  end)
  data:release()
  if right<0 then left,right,top,bottom=16,111,16,111 end
  out={canvas=canvas,x=floor((left+right+1)/2),y=floor((top+bottom+1)/2)}
  self[which.."Art"]=out
  return out
end

local function drawPieces(self,art,which)
  local lg=love.graphics
  local picture=portrait(self,art,which)
  local vertices={}
  local half,cell=size/2,96/side
  for i,p in ipairs(self.pieces) do
    if (self.hidden[i]==true)==(which=="new") then
      local u,v=(picture.x-48+p.col*cell)/128,(picture.y-48+p.row*cell)/128
      local w=cell/128
      local x,y=p.x,p.y-0.5
      local a,b={x-half,y+half,p.z,u,v},{x+half,y+half,p.z,u+w,v}
      local c,d={x+half,y-half,p.z,u+w,v+w},{x-half,y-half,p.z,u,v+w}
      for _,vertex in ipairs({a,b,c,a,c,d}) do vertices[#vertices+1]=vertex end
    end
  end
  if #vertices==0 then return end
  local key=which.."Mesh"
  self[key]=self[key] or lg.newMesh(format,6*side*side,"triangles","stream")
  self[key]:setVertices(vertices)
  self[key]:setDrawRange(1,#vertices)
  self[key]:setTexture(picture.canvas)
  lg.draw(self[key])
end

-- a/1/8/2 0 keeps the black bands shut for 50 frames, then opens them.
local function bands(self)
  local lg=love.graphics
  local open=min(30,max(0,self.tick-50))
  local edge=96-floor(72*open/30+0.5)
  lg.setColor(0,0,0,1)
  lg.rectangle("fill",0,0,256,edge)
  lg.rectangle("fill",0,192-edge,256,edge)
end

function View:draw(art)
  local lg=love.graphics
  lg.push("all")
  assert(Scene3D.draw(self.scene,1,0))
  self.flat=self.flat or lg.newShader(pixels)
  self.deep=self.deep or lg.newShader(pixels,depth)
  lg.setColor(1,1,1,1)
  if self.broken then
    lg.clear(false,false,true)
    lg.setShader(self.deep)
    lg.setDepthMode("lequal",true)
    self.deep:send("focal",focal)
    self.deep:send("whiteness",self.tint/31)
    drawPieces(self,art,"old")
    drawPieces(self,art,"new")
    lg.setDepthMode()
  else
    local picture=portrait(self,art,self.front)
    if self.still then self.held=self.held or self.tick
    elseif self.held then self.held,self.resumed=nil,self.tick-self.held end
    local tick=self.held or self.tick-(self.resumed or 0)
    lg.setShader(self.flat)
    self.flat:send("whiteness",self.white/16)
    art:sprite(self[self.front],128+64-picture.x,97+112-picture.y,1,tick/60,false,true)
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
  for _,name in ipairs({"flat","deep","oldMesh","newMesh"}) do
    if self[name] then self[name]:release() end
  end
  for _,name in ipairs({"oldArt","newArt"}) do
    if self[name] then self[name].canvas:release() end
  end
  for _,tex in pairs(self.set.textures) do
    if tex.image then tex.image:release() end
    for _,quad in pairs(tex.quads or {}) do quad:release() end
  end
end

return View
