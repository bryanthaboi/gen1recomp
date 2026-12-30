-- Start in the Driftveil Gym lobby, or on its first underground lift
-- directly after the trainer in front of it has been defeated.
assert(os.getenv("BLACK_CONTINUE")=="1")
F(380)
local function aim(x,y,zone,height,lever)
  Walk.tap(host,x,y)
  T()
  local route=assert(host.route)
  if lever then assert(route.use and not route.person,"wrong lever") end
  for _=1,340 do
    if not host.route then break end
    T()
  end
  assert(not host.route)
  F(lever and 360 or 35)
  status()
  assert(free() and f.zone==zone and f.height==height,"unexpected lift landing")
end
if f.zone==98 then
  assert(f.x==7 and f.z==15)
  aim(127,34,98,0)
  -- The downstairs story guide shares this tile with the real lever.
  aim(157,15,97,800,true)
  S("mine")
  aim(61,74,98,0,true)
else
  assert(f.zone==97 and f.x==20 and f.z==25 and f.height==800)
  aim(163,70,97,640,true)
  S("down")
  aim(59,75,97,800,true)
end
S("up")
print("Driftveil lift taps passed")
