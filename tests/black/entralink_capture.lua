-- The northeast support challenge reverses the tutorial interaction.
-- Leave the visitor in front of the host and talk from the host's game.
local mission=require("tests.black.entralink_mission")
local link=require("tests.black.cgear")
mission.open()
mission.begin(168,25)
mission.warp()
go(406,469)
F(120) -- allow both games to publish the visitor's new position
swap()
if f.direction~=1 then F(1,"D") F(12) end
assert(f.z==468 and f.direction==1)
P("A")
F(240)
mission.display(1)
swap()
mission.expect("Capture Power S")
mission.display(1)
for _=1,38 do
  if f.bgm==1324 then break end
  link.press(1)
end
F(170)
mission.finish(5)
print("Entralink host-initiated Capture Power S and five orbs passed")
