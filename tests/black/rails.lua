-- Start with a checkpoint at either end of Skyarrow Bridge. Exercise
-- real screen coordinates, not an object ID or navigation coordinates.
assert(os.getenv("BLACK_CONTINUE")=="1")
F(380)
assert(free() and bit.band(f.map,0x40000000)~=0,"expected a curved route")
local function aim(x,y)
  local zone,x0,z0,h0=f.zone,f.x,f.z,f.height
  Walk.tap(host,x,y)
  assert(host.route,"camera unavailable")
  T()
  local selected=assert(host.route,"nothing projected at the tap")
  print("target",x,y,"world",selected.wx,selected.wy,selected.wz,"rail",selected.h,selected.x,selected.z)
  assert(selected.wx,"tap did not hit a curved tile")
  local sx,sy,size=Walk.destination(host)
  assert(sx and math.abs(sx-x)<=size and math.abs(sy-y)<=size,"unexpected projection")
  for _=1,610 do
    if not host.route then break end
    T()
  end
  assert(not host.route,"failed to finish the route")
  F(24)
  S("after")
  assert(f.zone==zone and free() and (f.x~=x0 or f.z~=z0 or f.height~=h0),"no movement")
  assert(f.x==selected.x and f.z==selected.z and f.height==selected.h,"unexpected destination")
end
S("before")
if f.zone==249 then aim(128,62)
elseif f.zone==28 then aim(102,146)
else error("use the bridge entrance or the eastern Castelia checkpoint") end
print("Curved walk passed",f.zone)
