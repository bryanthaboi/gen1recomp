-- luajit tests/gen4/plaza_test.lua
-- What the server says about a room of the Wi-Fi Plaza. It needs no ROM.
local T=require("tests.harness").suite("Wi-Fi Plaza rooms")
local Plaza=require("src.online.global.Plaza")

local function room(more)
  local out={room=("a"):rep(24),rev=3,slot=0,kind=1,season=2,at=5000,over=1206000,plan={{720000,"NEON_A1"}},news={},
    visitors={{slot=0,look=0,number=1,toy=2,types={},plays=0,talks=false,name="ETHAN",gender=0}}}
  for k,v in pairs(more or {}) do out[k]=v end
  return out
end
local sent
local function answer(data,why)
  local plaza=Plaza.new({},4,{})
  plaza.ask=function(_,route,body) sent={route,body} return data,why end
  return plaza:wait("x",3,50)
end
local view=answer(room())
T.eq(view.visitors[1].name,"ETHAN","a room is read")
T.eq(sent[2].hold,50,"the server hears how long it may wait")
T.eq(answer({waiting=true}),false,"nothing new is false")
T.eq(select(2,answer(nil,"gone")),"gone","a reason is passed on")
for what,bad in pairs({look={slot=0,look=18},toy={slot=0,toy=27},slot={slot=20},types={types={3,18}},name={name=("x"):rep(100)}}) do
  local one=room().visitors[1]
  for k,v in pairs(bad) do one[k]=v end
  T.check(not answer(room({visitors={one}})),"a visitor with a wrong "..what.." is refused")
end
T.check(not answer(room({plan={{1,"RAIN"}}})),"an unknown event is refused")
local talk={id=("b"):rep(12),mine=true,with=4,stage="talk",turns={{1,0},{0,126}}}
view=answer(room({talk=talk}))
T.check(view.talk.turns[1][1] and not view.talk.turns[2][1],"whose turn it was")
talk.turns={{0,127}}
T.check(not answer(room({talk=talk})),"nothing but the known answers can be said")
T.finish()
