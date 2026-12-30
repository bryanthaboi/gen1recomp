-- Optional setup for the long Singles test. Use a copy of the Nimbasa
-- post4 save with two open party slots and no previous local event cards.
local station=dofile("tests/black/subway_station.lua")
local gifts=require("src.core.game5.native.Gifts")
F(355)
assert(free() and f.zone==62 and f.party==4)
for _,i in ipairs({3,5}) do
  core:card(gifts.card(i))
  T(0,c.BLACK_GIFT)
  assert(f.gift_status>=0)
end
save()
T(0,c.BLACK_LOAD)
assert(f.save_status==3)
F(355)
station.warp("Pokémon Center$",65)
for _=1,2 do
  obj(station.find(" 5 18 "))
  F(30)
  assert(M(2200,"B",14,free))
  F(25)
  if f.party==6 then break end
end
assert(f.party==6)
T(0,c.BLACK_DETAILS)
assert(core:inspect():find("party 4 243 30 ",1,true))
assert(core:inspect():find("party 5 245 30 ",1,true))
station.warp("Nimbasa City$",62)
station.start()
save()
print("Raikou and Suicune collected, team is at Gear Station")
