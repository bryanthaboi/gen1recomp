-- Start with a Nimbasa save before the first Anville trip.
local station=dofile("tests/black/subway_station.lua")
station.start()
station.warp("Platform for Trains to Anville Town$",74)
obj(station.find(" 12 15 "))
F(100)
assert(station.text():find("board the train to Anville Town",1,true))
P("A")
F(130)
assert(auto(1900))
F(60)
assert(free() and f.zone==418)
S("anville")
obj(station.find(" 20 38 "))
F(145)
S("bridge")
assert(M(850,"B",14,free))
F(20)
station.warp("house, the lower right one$",421)
obj(station.find(" man$"))
F(22)
local received=false
local last
for _=1,130 do
  if free() then break end
  if last~=f.message then
    last=f.message
    if station.text():find("obtained a Rare Candy",1,true) then
      F(56)
      S("rare-candy")
      received=true
    end
  end
  P("A")
end
assert(received and free())
F(22)
station.warp("Anville Town$",418)
obj(station.find(" 22 52 "))
F(145)
assert(station.text():find("Nimbasa City",1,true))
P("A A A",5,108)
F(650)
assert(free() and f.zone==74,"return to Anville platform")
station.warp("Gear Station$",66)
save()
print("Gear Station, Anville trip, bridge, lost-and-found Rare Candy and return passed")
