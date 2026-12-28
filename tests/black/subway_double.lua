-- Start from a copy of the Gear Station save made by subway_team.lua.
local station=dofile("tests/black/subway_station.lua")
station.board(true,{6,5,1,3})
assert(f.battle_rule==1)
for i=2,5 do assert(core:inspect():match("side "..i.." %d+ 50 ")) end
assert(core:inspect():match("side 2 245 ") and core:inspect():match("side 4 243 "))
for index,slot in ipairs({1,4}) do
  assert(station.command())
  tap(124,90)
  assert(M(120,0,16,function() return f.battle_screen==2 and f.battle_busy==0 end))
  tap(58+130*((slot-1)%2),56+48*math.floor((slot-1)/2))
  F(55)
  assert(f.battle_screen==3)
  S("target-"..index)
  tap(index==1 and 58 or 187,59)
  F(55)
end
assert(M(4000,"B",16,function() return station.command() or f.battle_screen==198 end))
F(22)
S("second-turn")
T(0,c.BLACK_DETAILS)
assert(has(c.BLACK_BATTLE) and f.battle_rule==1)
print("Double Train boarding, both move menus, target selection and first turn passed")
