local function noop() end
local function data(w)
  local d={writes=0}
  function d:setPixel(x,y,r,g,b,a)
    self.writes=self.writes+1
    self[y*w+x]={r,g,b,a}
  end
  return d
end
local function texture()
  return {setFilter=noop,count=0,replacePixels=function(self,d)
    if self.fail then error("upload") end
    self.count=self.count+1
    self.pixels={}
    for i,v in pairs(d) do self.pixels[i]=v end
  end}
end
local modes={}
_G.love={image={newImageData=data},graphics={newImage=texture,newCanvas=texture,
  newShader=function() return {send=function(_,k,v)
    if k=="lineMode" then table.insert(modes,v) end
  end} end,setShader=noop,setCanvas=noop,clear=noop,draw=noop}}
local p=require("src.core.game3.gba_ppu").new()
local g=p:_ensureGpu()
local pal,lines=p.palette.pltt,{}
for i=0,1 do p.bg[i].layer={image={},w=8,h=8,bpp=8} end
local function render(i,mode)
  p:_uploadPalette(g)
  p:_renderBg(g,i,lines,mode and {i,mode})
end
local function check(n)
  assert(g.palImage.count==n and g.lineImage.count==n,
    ("uploads %d/%d expected %d"):format(g.palImage.count,g.lineImage.count,n))
  for i=0,511 do
    local c,v=pal[i] or 0,g.palImage.pixels[i]
    assert(v[1]==c%32/31 and v[2]==math.floor(c/32)%32/31 and v[3]==math.floor(c/1024)%32/31 and v[4]==1)
  end
  for i=0,159 do
    local c,v=(lines[i] or 0)%512,g.lineImage.pixels[i]
    assert(v[1]==c%256/255 and v[2]==math.floor(c/256)/255 and v[3]==0 and v[4]==1)
  end
end
render(0,1)
render(0,1)
check(1)
assert(g.palData.writes==512 and g.lineData.writes==160)
lines[0]=512
render(0)
render(1,2)
check(1)
assert(table.concat(modes,",")=="1,1,0,2")
pal[0],lines[0]=12345,300
render(0,1)
check(2)
pal[511],lines[159]=32767,511
render(0,1)
check(3)
pal[511],lines[159]=nil,nil
render(0,1)
check(4)
p.gpu=nil
g=p:_ensureGpu()
render(0,1)
check(1)
pal[0],lines[0]=2,3
for _,tex in ipairs({g.palImage,g.lineImage}) do
  tex.fail=true
  assert(not pcall(render,0,1))
  tex.fail=false
end
render(0,1)
check(2)
