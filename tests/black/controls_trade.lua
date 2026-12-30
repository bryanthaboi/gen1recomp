-- Two isolated copies, each with C-Gear off. The first has caught
-- Virizion and received the optional Local Event Keldeo. The second
-- offers Sandile and Lillipup. Use BLACK_IR_DELAY=80 for the second
-- player's C-Gear confirmation. The cartridge saves after each trade.
assert(home:find("/controls%-") and peer and peer.paths.profile:find("/controls%-"))
local link=require("tests.black.cgear")
local both,press,touch=link.both,link.press,link.touch

local function checkParty(traded)
  both(function(i)
    T(0,c.BLACK_DETAILS)
    local data=core:inspect()
    local function expect(slot,species)
      assert(data:find("party "..(slot-1).." "..species.." ",1,true),"unexpected party")
    end
    if i==1 then
      expect(4,traded and 551 or 640)
      expect(5,traded and 506 or 647)
    else
      expect(4,traded and 640 or 551)
      expect(2,traded and 647 or 506)
    end
  end)
end

link.start()
checkParty(false)
link.activity(170,54)
for _=1,220 do
  if f.overlay==119 and peer.frame.overlay==119 then break end
  F(24)
end
F(1140)
radio()
assert(f.overlay==119 and peer.frame.overlay==119,"missing trade room")
both(function() P("A");F(62) end)

local function trade(name,first,second)
  both(function(i)
    local slot=(i==1 and first or second)-1
    tap(109+32*(slot%2),32+27*math.floor(slot/2))
    F(80)
    tap(185,156)
    F(80)
  end)
  F(70)
  touch(191,155,150)
  both(function(i)
    T(0,c.BLACK_DETAILS)
    local text=core:inspect()
    assert(text:find("Trade ",1,true) and text:find(name,1,true),"trade not offered")
    S("offer-"..name.."-"..i)
  end)
  touch(196,133,98)
  press(24)
  S("transfer-"..name)
  press(52)
end
trade("Virizion",4,4)
F(365)
trade("Keldeo",5,2)
require("tests.black.finish_trade")()
F(680)
radio()
checkParty(true)
both(function()
  assert(free() and f.radio_dropped==0)
  T(0,c.BLACK_LOAD)
  assert(f.save_status==3)
  F(540)
end)
checkParty(true)
print("Consecutive IR trades and both saves passed")
