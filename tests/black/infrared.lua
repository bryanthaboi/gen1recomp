-- Two disposable field exports, C-Gear off. In this playthrough player
-- one has Sandile in position 4 (Nimbasa), player two Ducklett in position
-- 5 (Driftveil). Set BLACK_IR_DELAY to join from console two later.
local link=require("tests.black.cgear")
local both,press,touch=link.both,link.press,link.touch
local function party(a,b)
  both(function(i)
    T(0,c.BLACK_DETAILS)
    local id = core:inspect():match("party "..(i+2).." (%d+)")
    assert(tonumber(id)==(i==1 and a or b),"wrong species in party "..i)
  end)
end
link.start()
party(551,580)
link.activity(170,54)
for _=1,220 do
  if f.overlay==119 and peer.frame.overlay==119 then break end
  F(24)
end
F(1140)
radio()
both(function(i) D("^infrared");D("^text");S("ir-ready-"..i) end)
assert(f.overlay==119 and peer.frame.overlay==119,"missing trade room")
both(function(i)
  P("A");F(62)
  if i==1 then tap(141,59) else tap(109,86) end
  F(80);S("ir-selection-"..i);tap(185,156);F(80)
end)
F(70)
touch(191,155,150) -- both players have shown their Pokémon, now offer them
both(function(i)
  S("ir-trade-"..i)
  T(0,c.BLACK_DETAILS)
  assert(core:inspect():find("Trade "..(i==1 and "Sandile" or "Ducklett"),1,true))
end)
touch(196,133,98)
press(24);S("ir-transfer");press(52)
require("tests.black.finish_trade")()
F(680)
radio()
party(580,551)
both(function()
  assert(free() and f.radio_dropped==0)
  T(0,c.BLACK_LOAD)
  assert(f.save_status==3)
  F(540)
end)
party(580,551)
assert(f.zone==62 and peer.frame.zone==96)
print("C-Gear IR trade and both cartridge reloads passed")
