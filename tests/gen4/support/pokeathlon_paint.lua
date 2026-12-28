-- A love.graphics that paints into memory, for looking at the Pokéathlon's
-- screens where there is no window: flat pictures only, no shaders.
--   local Paint=require(...)  before anything that keeps love.graphics
--   Paint.begin(512,384);ui:draw();Paint.png("x.png")
local ffi=require("ffi")
local bit=require("bit")
local floor,min,max=math.floor,math.min,math.max
local Paint={draws=0}
local g={}
local target,tw,th
local color={1,1,1,1}
local t={1,0,0,1,0,0} -- a b c d x y: x'=a*x+c*y+e
local stack,clip={},nil

local function data(w,h,_,bytes)
  local self={w=w,h=h,p=ffi.new("uint8_t[?]",w*h*4)}
  if type(bytes)=="string" then ffi.copy(self.p,bytes,min(#bytes,w*h*4)) end
  local function at(x,y) return (y*w+x)*4 end
  function self:setPixel(x,y,r,gr,b,a)
    local i=at(x,y);self.p[i],self.p[i+1],self.p[i+2],self.p[i+3]=r*255,gr*255,b*255,(a or 1)*255
  end
  function self:getPixel(x,y) local i=at(x,y);return self.p[i]/255,self.p[i+1]/255,self.p[i+2]/255,self.p[i+3]/255 end
  function self:getWidth() return w end
  function self:getHeight() return h end
  function self:getDimensions() return w,h end
  function self:release() end
  return self
end
function g.newImage(d)
  return {w=d.w,h=d.h,p=d.p,setFilter=function() end,release=function() end,setWrap=function() end,
    getWidth=function() return d.w end,getHeight=function() return d.h end,getDimensions=function() return d.w,d.h end}
end
function g.newQuad(x,y,w,h) return {quad=true,x=x,y=y,w=w,h=h} end

function g.setColor(r,gr,b,a)
  if type(r)=="table" then r,gr,b,a=r[1],r[2],r[3],r[4] end
  color={r,gr,b,a or 1}
end
function g.getColor() return color[1],color[2],color[3],color[4] end
function g.push() stack[#stack+1]={t[1],t[2],t[3],t[4],t[5],t[6]} end
function g.pop() t=table.remove(stack) end
function g.origin() t={1,0,0,1,0,0} end
function g.translate(x,y) t[5],t[6]=t[5]+t[1]*x+t[3]*y,t[6]+t[2]*x+t[4]*y end
function g.scale(x,y) y=y or x;t[1],t[2],t[3],t[4]=t[1]*x,t[2]*x,t[3]*y,t[4]*y end
function g.rotate(r)
  local c,s=math.cos(r),math.sin(r)
  t[1],t[2],t[3],t[4]=t[1]*c+t[3]*s,t[2]*c+t[4]*s,t[3]*c-t[1]*s,t[4]*c-t[2]*s
end
function g.transformPoint(x,y) return t[1]*x+t[3]*y+t[5],t[2]*x+t[4]*y+t[6] end
function g.setScissor(x,y,w,h) clip=x and {x,y,w,h} or nil end
function g.getScissor() if clip then return clip[1],clip[2],clip[3],clip[4] end end
function g.intersectScissor(x,y,w,h)
  if not clip then return g.setScissor(x,y,w,h) end
  local x1,y1=max(x,clip[1]),max(y,clip[2])
  clip={x1,y1,max(0,min(x+w,clip[1]+clip[3])-x1),max(0,min(y+h,clip[2]+clip[4])-y1)}
end

local function blend(i,r,gr,b,a)
  if a>=1 then target[i],target[i+1],target[i+2],target[i+3]=r*255+.5,gr*255+.5,b*255+.5,255
  else
    local k=255*a
    target[i],target[i+1],target[i+2],target[i+3]=target[i]*(1-a)+r*k+.5,target[i+1]*(1-a)+gr*k+.5,
      target[i+2]*(1-a)+b*k+.5,255
  end
end
-- Every pixel whose middle lies in the w by h box at the current transform.
local function fill(w,h,paint)
  local x1,y1,x2,y2=1e9,1e9,-1e9,-1e9
  for _,c in ipairs{{0,0},{w,0},{0,h},{w,h}} do
    local x,y=g.transformPoint(c[1],c[2])
    x1,y1,x2,y2=min(x1,x),min(y1,y),max(x2,x),max(y2,y)
  end
  x1,y1,x2,y2=max(0,floor(x1)),max(0,floor(y1)),min(tw,math.ceil(x2)),min(th,math.ceil(y2))
  if clip then x1,y1,x2,y2=max(x1,clip[1]),max(y1,clip[2]),min(x2,clip[1]+clip[3]),min(y2,clip[2]+clip[4]) end
  local det=t[1]*t[4]-t[2]*t[3]
  if det==0 then return end
  for y=y1,y2-1 do
    for x=x1,x2-1 do
      local dx,dy=x+.5-t[5],y+.5-t[6]
      local u,v=(dx*t[4]-dy*t[3])/det,(dy*t[1]-dx*t[2])/det
      if u>=0 and v>=0 and u<w and v<h then paint((y*tw+x)*4,u,v) end
    end
  end
end
function g.draw(image,quad,x,y,r,sx,sy,ox,oy)
  assert(image and image.p,"nothing to draw")
  if type(quad)~="table" then quad,x,y,r,sx,sy,ox,oy=nil,quad,x,y,r,sx,sy,ox end
  Paint.draws=Paint.draws+1
  if not target then return end
  local qx,qy,w,h=0,0,image.w,image.h
  if quad then qx,qy,w,h=quad.x,quad.y,quad.w,quad.h end
  g.push()
  g.translate(x or 0,y or 0);if r and r~=0 then g.rotate(r) end
  g.scale(sx or 1,sy or sx or 1);g.translate(-(ox or 0),-(oy or 0))
  local cr,cg,cb,ca=color[1]/255,color[2]/255,color[3]/255,color[4]/255
  local p,iw=image.p,image.w
  fill(w,h,function(i,u,v)
    local at=((qy+floor(v))*iw+qx+floor(u))*4
    if p[at+3]>0 then blend(i,p[at]*cr,p[at+1]*cg,p[at+2]*cb,p[at+3]*ca) end
  end)
  g.pop()
end
function g.rectangle(mode,x,y,w,h)
  if not target or mode~="fill" then return end
  g.push();g.translate(x,y)
  fill(w,h,function(i) blend(i,color[1],color[2],color[3],color[4]) end)
  g.pop()
end
function g.circle(mode,x,y,r)
  if not target then return end
  g.push();g.translate(x-r-1,y-r-1)
  fill(2*r+2,2*r+2,function(i,u,v)
    local d=((u-r-1)^2+(v-r-1)^2)^.5
    if d<=r+.5 and (mode=="fill" or d>r-.5) then blend(i,color[1],color[2],color[3],color[4]) end
  end)
  g.pop()
end
setmetatable(g,{__index=function(_,name) return error("the painter has no "..tostring(name),2) end})
-- Shaders are left out: such a picture keeps its own colours.
function g.newShader() return {} end
for _,name in ipairs{"setBlendMode","setLineWidth","setLineStyle","setShader"} do g[name]=function() end end

function Paint.begin(w,h)
  tw,th,target=w,h,ffi.new("uint8_t[?]",w*h*4)
  t,stack,clip,color={1,0,0,1,0,0},{},nil,{1,1,1,1}
end
function Paint.stop() target=nil end
-- Draws a panel, both screens one below the other or the way one screen shows them.
function Paint.panel(ui,dual)
  Paint.begin(256,dual and 384 or 192)
  ui.game.dualScreen=dual
  ui.game.screen=function(_,i) local y=i==2 and 192 or 0;g.origin();g.translate(0,y);g.setScissor(0,y,256,192) end
  ui:draw()
end
-- How many colours a part of the picture has: an empty screen has one.
function Paint.colors(x,y,w,h)
  local seen,n={},0
  for v=y,y+h-1 do for u=x,x+w-1 do
    local i=(v*tw+u)*4
    local c=target[i]*65536+target[i+1]*256+target[i+2]
    if not seen[c] then seen[c]=true;n=n+1 end
  end end
  return n
end
local crcs
local function crc(s)
  if not crcs then
    crcs={}
    for n=0,255 do local c=n;for _=1,8 do c=c%2==1 and bit.bxor(0xedb88320,bit.rshift(c,1)) or bit.rshift(c,1) end;crcs[n]=c end
  end
  local c=-1
  for i=1,#s do c=bit.bxor(crcs[bit.band(bit.bxor(c,s:byte(i)),255)],bit.rshift(c,8)) end
  return bit.bxor(c,-1)
end
local function be(v) return string.char(bit.band(bit.rshift(v,24),255),bit.band(bit.rshift(v,16),255),bit.band(bit.rshift(v,8),255),bit.band(v,255)) end
local function chunk(name,s) return be(#s)..name..s..be(crc(name..s)) end
function Paint.png(path)
  local rows={}
  for y=0,th-1 do rows[y+1]="\0"..ffi.string(target+y*tw*4,tw*4) end
  local raw,a,b,parts=table.concat(rows),1,0,{"\120\1"}
  for i=1,#raw do a=(a+raw:byte(i))%65521;b=(b+a)%65521 end
  for at=1,#raw,65535 do
    local s=raw:sub(at,at+65534)
    parts[#parts+1]=string.char(at+65535>#raw and 1 or 0,#s%256,floor(#s/256),255-#s%256,255-floor(#s/256))..s
  end
  parts[#parts+1]=be(b*65536+a)
  local f=assert(io.open(path,"wb"))
  f:write("\137PNG\r\n\26\n",chunk("IHDR",be(tw)..be(th).."\8\6\0\0\0"),chunk("IDAT",table.concat(parts)),chunk("IEND",""))
  f:close()
end

rawset(_G,"love",{graphics=g,image={newImageData=data}})
return Paint
