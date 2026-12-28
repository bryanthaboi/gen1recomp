-- Run from subway-check-set3 (map) or the post-Institute save facing
-- the award (certificate). Both tests exercise the real dismiss touch.
local Single=require("src.core.game5.native.Single")
F(380)
assert(free())
local zone=f.zone
local overlay
if zone==67 then
  obj(12)
  F(100)
  P("A")
  overlay=224
else
  assert(zone==93 and f.x==11 and f.z==10 and f.direction==0)
  P("A")
  overlay=220
end
F(170)
T(0,c.BLACK_VIDEO)
assert(f.overlay==overlay)
local view=Single.get(host)
assert(view.index==1,"missing map or certificate")
local screen,x,y,action=Single.map(view.layout,128,95)
assert(screen==2 and not action)
tap(x,y)
F(165)
assert(free() and f.zone==zone,"tap did not close the display")

-- Ordinary Subway streaks do not populate the Wi-Fi history. Check its
-- hit rectangles directly from the English Black overlay's sTouchRects
-- and sCursorEntries tables using a separate frame, without a network.
local f69=require("ffi").new("BlackFrame")
f69.overlay=69
local test={native={frame=f69,top=core.top,bottom=core.bottom}}
local layout=Single.get(test).layout
assert(layout.base==2)
local file=assert(io.open(core.paths.data.."/overlays_dec/y9_0069.bin","rb"))
local bytes=file:read("*a")
file:close()
local function hitbox(offset)
  local top,bottom,left,right=bytes:byte(offset+1,offset+4)
  assert(top<bottom and bottom<192 and left<right)
  for _,u in ipairs({left,right}) do
    for _,v in ipairs({top,bottom}) do
      local lcd,sx,sy,key=Single.map(layout,u,v)
      assert(lcd==2 and sx==u and sy==v and not key,"covered history control")
    end
  end
end
for i=0,2 do hitbox(0x105c+4*i) end
for i=0,9 do hitbox(0x117c+12*i+8) end
assert(select(4,Single.map(layout,128,180))=="other")
Single.toggle(test)
assert(Single.get(test).index==1)
Single.toggle(test)
assert(Single.get(test).index==2)
print("Closed overlay "..overlay.." and checked the Wi-Fi history hitboxes")
