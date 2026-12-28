-- Celestial Tower, facing left at the foot of the ground-floor stairs.
assert(os.getenv("BLACK_CONTINUE")=="1")
F(380)
local function curved() return bit.band(f.map,0x40000000)~=0 end
assert(free() and f.zone==338 and curved() and f.x==0 and f.z==0)
local function aim(x,y,zone,at)
  Walk.tap(host,x,y)
  assert(host.route)
  for _=1,380 do
    T()
    if not host.route then break end
  end
  assert(not host.route,"stalled on stairs")
  F(35)
  if zone~=f.zone then F(166) end
  status()
  assert(free() and f.zone==zone and f.x==at,"unexpected stair landing")
end
-- The floor visible beneath the stairs must not win a tap above it.
aim(43,42,338,5)
aim(25,35,338,11)
aim(25,35,338,17)
-- The entrance spans three lanes. This tap is two lanes from its origin.
aim(25,35,339,16)
S("upstairs")
aim(164,113,338,22)
aim(208,120,338,14)
aim(204,123,338,9)
aim(205,123,338,4)
aim(193,112,338,0)
-- One tap crosses between curved and square ground, in either direction.
aim(161,84,338,15)
assert(not curved())
aim(47,54,338,3)
assert(curved())
S("stairs")
print("Celestial Tower stair taps passed")
