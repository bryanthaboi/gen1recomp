-- Helpers for the original train scripts. Use tests/black/play.lua on
-- a private subway-* copy. Riding a Battle Train saves within the game.
assert(home:match("/subway%-") and os.getenv("BLACK_CONTINUE")=="1")
local station={}

function station.text()
  T(0,c.BLACK_DETAILS)
  return core:inspect():match("text ([^\n]*)") or ""
end

function station.find(pattern)
  T(0,c.BLACK_INSPECT)
  for line in core:inspect():gmatch("[^\n]+") do
    local id=line:match("^object (%d+) ")
    if id and line:match(pattern) then return tonumber(id) end
  end
  error("missing object "..pattern)
end

function station.warp(name,zone)
  obj(station.find(name),false)
  F(550)
  assert(free() and f.zone==zone,"expected zone "..zone..", got "..f.zone)
end

function station.start()
  F(355)
  assert(free())
  if f.zone==107 then
    -- Mistralton checkpoint, Ducklett knows Fly. Select Nimbasa on the map.
    P("X")
    F(62)
    tap(55,37)
    F(166)
    assert(f.overlay==91)
    tap(55,126)
    F(68)
    tap(194,106)
    F(159)
    assert(f.overlay==72)
    tap(132,91)
    F(36)
    P("A")
    F(590)
  end
  if f.zone==62 then
    obj(station.find("Gear Station"),false)
    F(350)
    if f.zone==62 then
      assert(auto(2300),"Vs. Recorder introduction")
      F(22)
      obj(station.find("Gear Station"),false)
    end
    F(680)
  end
  assert(free() and f.zone==66,"expected Gear Station")
  S("station")
end

function station.command()
  return f.battle_screen==1 and f.battle_busy==0
end

local function enter(slot)
  tap(55+(slot-1)%2*130,32+48*math.floor((slot-1)/2))
  F(30)
  tap(195,132)
  F(36)
end

function station.board(double,order)
  station.start()
  local kind=double and "Double" or "Single"
  station.warp("Platform for "..kind.." Trains$",double and 69 or 67)
  obj(station.find(" 12 15 "))
  assert(M(1500,"A",16,function() return f.overlay==91 end))
  F(155)
  order=order or (f.party>=5 and {1,5,3,4} or {1,4,3,2})
  for i=1,double and 4 or 3 do enter(order[i]) end
  S("team")
  tap(130,178)
  F(159)
  assert(station.text():find("save the game",1,true))
  assert(M(3700,"A",16,station.command))
  F(18)
  S("first-turn")
  T(0,c.BLACK_DETAILS)
  assert(core:inspect():match("side 2 %d+ 50 ") and core:inspect():match("side 3 %d+ 50 "))
end

return station
