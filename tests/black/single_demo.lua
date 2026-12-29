-- Muted play.lua with BLACK_CONTINUE=1 on a private champion-entry copy.
-- Go directly to the castle reveal. No battle, save or capture required.
local Single=require("src.core.game5.native.Single")
local Demo=require("src.core.game5.native.SingleDemo")
local function column(layout)
  assert(layout.base==0 and #layout==2)
  for i=1,2 do
    local p=layout[i]
    assert(p.screen==i and p.dx==64 and (p.dy or 0)==96*(i-1))
    assert(p.dw==128 and p.dh==96 and not p.hidden)
    assert(not (p.x or p.y or p.w or p.h),"cropped camera")
    local screen,x,y,key=Single.map(layout,128,(i-1)*96+48)
    assert(screen==i and x==128 and y==96 and key=="a")
  end
end
-- Check the layout against the supplied English cartridge's ov203 camera
-- table. Each 20-byte row starts with a pointer to a Cam record.
local function read(path)
  local file=assert(io.open(core.paths.data.."/"..path,"rb"))
  local data=file:read("*a")
  file:close()
  return data
end
local function word(s,offset)
  local a,b,c,d=s:byte(offset+1,offset+4)
  return a+256*b+65536*c+16777216*d
end
local base=word(read("y9.bin"),203*32+4)
local overlay=read("overlays_dec/y9_0203.bin")
for id=1,18 do
  local cam=word(overlay,0x021c185c-base+20*id)-base
  local layout=Demo.layout(host,{overlay=203,sub=id})
  if bit.band(overlay:byte(cam+7),2)~=0 then column(layout)
  elseif id==1 then assert(layout.base==1 and select(4,Single.map(layout,128,96))=="a")
  else assert(layout==1,"ordinary demo unexpectedly split") end
end

local function visible(view,screen)
  local n=0
  for y=2,191,8 do
    for x=2,255,8 do
      local r,g,b=view:pixel(screen,x,y)
      if r+g+b>30 then n=n+1 end
    end
  end
  return n
end
local function scene(delay)
  F(delay)
  T(0,c.BLACK_VIDEO)
  assert(f.overlay==203 and f.sub==6,"expected castle camera")
  local view=Single.get(host)
  column(view.layout)
  return visible(view,1),visible(view,2)
end
F(360)
assert(free() and f.zone==144 and f.x==16 and f.z==29)
F(310,"U")
assert(M(3600,"A",16,function()return f.overlay==203 end))
local upper,lower=scene(86)
assert(upper==0 and lower>550,"expected lower-only opening")
local sky,walls=scene(390)
assert(sky>300 and walls>300,"missing half of castle reveal")
print("Single-screen castle and ov203 camera table passed",upper,lower,sky,walls)
