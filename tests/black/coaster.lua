-- Continue at the entrance of the Nimbasa Gym, before touching any
-- switches. Let a car leave first. One tap must wait, ride and get off.
assert(os.getenv("BLACK_CONTINUE")=="1")
F(380)
assert(free() and f.zone==63)
go(14,39)
F(226)
assert(free())
local x,y=Walk.project(f,14,38,32)
S("platform")
Walk.tap(host,x,y)
local moving,wait,down=0,0,0
for i=1,1950 do
  T()
  if has(c.BLACK_CART_MOVING) then moving=moving+1 end
  if r.buttons==64 then wait=wait+1 end
  if r.buttons==128 then down=down+1 end
  if not host.route and free() then break end
end
F(40)
S("arrival")
print("Wait, ride and dismount",wait,moving,down,f.x,f.z,f.flags)
assert(free() and f.x==22 and f.z==39 and moving>1 and down>0)
print("Nimbasa coaster tap passed")
