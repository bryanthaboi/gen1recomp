-- Use play.lua with a private subway-* copy of the unlocked platform
-- checkpoint. Boarding automatically saves the current challenge.
local station=dofile("tests/black/subway_station.lua")
local single=require("src.core.game5.native.Single")
local function touch(x,y,wait)
  T(0,c.BLACK_VIDEO+c.BLACK_DETAILS)
  local lcd,sx,sy=single.map(single.get(host).layout,x,y)
  assert(lcd==2,"control mapped away from the touch screen")
  tap(sx,sy,5,wait)
end

F(380)
local multi=f.zone==72
assert(free() and (f.zone==70 or multi),"start on the Super Double or Super Multi platform")
obj(station.find(" 12 15 "))
if multi then
  assert(M(850,"A",16,function()
    return f.choice_count==2 and station.text():find("communicate with a friend",1,true)
  end),"missing Multi partner choice")
  F(50)
  P("B") -- Play offline with Hilda.
end
assert(M(1500,"A",16,function()return f.overlay==91 end),"boarding unavailable")
F(166)
local team=multi and {1,5} or {1,6,5,4}
for _,i in ipairs(team) do
  local n=i-1
  touch(55+130*(n%2),32+48*math.floor(n/2),30)
  touch(195,132,36)
end
touch(130,178,159)
assert(station.text():find("save the game",1,true))
assert(M(6800,"A",16,station.command),"first command did not appear")
F(18)
T(0,c.BLACK_DETAILS)
assert(f.battle_rule==1 and core:inspect():find("side 2 500 50 ",1,true))
if multi then
  assert(core:inspect():match("side 4 %d+ 50 "),"missing partner")
else
  assert(core:inspect():find("side 4 642 50 ",1,true))
end

local function order(move,x)
  assert(station.command())
  touch(34,176,43)
  assert(f.battle_screen==2,"move grid missing")
  touch(move%2==1 and 62 or 193,move<3 and 144 or 176,50)
  assert(f.battle_screen==3,"target selection missing")
  touch(x,59,46)
end
order(3,187) -- Brick Break
if not multi then order(2,58) end -- Shock Wave
assert(M(4100,"B",16,function()
  return station.command() or f.battle_screen==198
end),"neither the next turn nor a replacement prompt appeared")
assert(has(c.BLACK_BATTLE))
print(multi and "Super Multi" or "Super Double","boarding, single-screen commands, targets and first turn passed")
