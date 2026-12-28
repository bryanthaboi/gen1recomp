-- Use two isolated field profiles with C-Gear off. Set BLACK_PARTNER to
-- the second profile and BLACK_IR_DELAY to the join delay in frames.
-- Stops before either player offers a Pokémon. The full exchange and
-- reloaded party checks live in infrared.lua and controls_trade.lua.
local link = require("tests.black.cgear")
link.start()
link.activity(170, 54)

local history = {{}, {}}
local function observe(i, frame)
  local h = history[i]
  local value = ("%d/%d"):format(frame.overlay, frame.radio_state)
  if h.last ~= value then
    print(("P%d tick %d overlay/WM %s"):format(i, frame.frame, value))
    h.last = value
  end
  if frame.overlay == 100 then
    h.match = true
    if frame.radio_state == 5 then h.scan = true end
    if frame.radio_state == 6 then h.connect = true end
    if h.connect and frame.radio_state == 5 then
      error("scan restarted during wireless connection")
    end
  end
end

for _ = 1, 5200 do
  T()
  observe(1, f)
  observe(2, peer.frame)
  if f.overlay == 119 and peer.frame.overlay == 119 then break end
end
F(60)
radio()
local payload = {}
link.both(function(i)
  if os.getenv("BLACK_TRACE_TRANSITIONS")=="1" then
    S("ir-end-" .. i, 0, c.BLACK_DETAILS)
  else
    T(0,c.BLACK_DETAILS)
  end
  local _, sent, read = core:inspect():match("infrared (%d+) (%d+) (%d+)")
  payload[i] = tonumber(sent) > 0 and tonumber(read) > 0
  print(("P%d infrared sent %s received %s"):format(i, sent, read))
end)
assert(history[1].match and history[2].match and f.overlay == 119 and peer.frame.overlay == 119,
       "failed to enter the trade room")
assert(payload[1] and payload[2], "missing infrared exchange")
assert(f.radio_dropped == 0 and peer.frame.radio_dropped == 0, "dropped link traffic")
local parent, child = f, peer.frame
if f.radio_state == 10 then parent, child = child, parent end
assert(parent.radio_state == 9 and child.radio_state == 10 and parent.radio_children ~= 0,
       "missing wireless parent and child")
assert(history[1].scan or history[2].scan, "did not observe the wireless scan")
print("IR handshake, wireless handoff and trade room passed")
