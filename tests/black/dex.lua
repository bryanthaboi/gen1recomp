-- Use a separate first-badge save with an unopened Pokédex and a
-- registered Snivy, e.g. after picking Tepig and fighting Cheren.
assert(os.getenv("BLACK_CONTINUE")=="1")
F(385)
assert(free())
P("X")
F(78)
tap(192,42)
F(430)
S("dex",0,c.BLACK_DETAILS)
assert(f.overlay==212 and core:inspect():find("scanlines 0 1"),"missing Pokédex gradient")
require("tests.black.compare")(240,"dex")
for _=1,3 do
  P("A")
  F(135)
  T(0,c.BLACK_VIDEO+c.BLACK_DETAILS)
  if core:inspect():find("scanlines 0 0") then break end
end
F(100)
S("entry",0,c.BLACK_DETAILS)
assert(f.overlay==212 and core:inspect():find("scanlines 0 0"),"list blend leaked into entry")
tap(122,178)
F(130)
S("area")
tap(155,178)
F(140)
S("cry")
tap(127,97)
F(22)
S("wave")
assert(f.bgm==0,"expected music paused during cry")
local peak=0
for _=1,20 do
  T()
  for i=0,2*f.samples-1 do peak=math.max(peak,math.abs(core.sound[i])) end
end
assert(peak>0,"empty cry PCM")
M(950,"B",15,free)
assert(free() and f.bgm~=0,"did not restore field")
print("Pokédex list, entry, habitat, cry and return passed")
