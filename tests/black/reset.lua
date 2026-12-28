-- Start in the field with a disposable copy of a raw exported game.
-- Exercise the game's OS_ResetSystem path independently of F2.
assert(os.getenv("BLACK_CONTINUE")=="1")
F(380)
assert(free())
local zone,x,z,badges,slot=f.zone,f.x,f.z,f.badges,f.slot
local sent=false
for i=1,680 do
  T(i<=45 and "LB RB Start Select" or 0)
  if f.save_status==4 then sent=true;break end
end
assert(sent,"no game reset notification")
F(540)
S("opening")
for i=1,90 do
  if has(c.BLACK_TITLE_MENU) then break end
  P("A",4,24)
end
assert(has(c.BLACK_TITLE_MENU) and f.slot==slot)
S("continue-card")
P("A");F(317)
for _=1,6 do
  if free() then break end
  P("B");F(82)
end
if not free() then P("A");F(320) end
S("continued")
assert(free() and f.zone==zone and f.x==x and f.z==z and f.badges==badges and f.slot==slot)
print("Game reset, title menu and same-slot Continue passed")
