-- Fresh copies of entralink-check18c and entralink-check18c-b.
local mission=require("tests.black.entralink_mission")
local link=require("tests.black.cgear")
mission.open()
local visitor,hostMoney=f.money,peer.frame.money
swap()
local revives=mission.bag(28)
swap()
mission.begin(168,88) -- southeastern Item Mission
mission.nimbasa()
mission.expect("Revive")
swap()
assert(M(1200,"A",16,function()return has(c.BLACK_FIELD_CHOICE)end))
F(30)
mission.expect("Revive for $1980")
mission.display(1)
assert(f.choice_count==2 and f.choice_cursor==0)
P("A")
F(245)
mission.expect("received the Revive")
assert(f.money==hostMoney-1980)
swap()
for _=1,20 do
  if f.bgm==1324 then break end
  link.press(1)
end
F(168)
mission.finish(5)
assert(f.money==visitor)
swap()
assert(mission.bag(28)==revives+1 and f.money==hostMoney-1980)
swap()
print("Entralink Revive purchase, five orbs, Black Level, both saves and reload passed")
