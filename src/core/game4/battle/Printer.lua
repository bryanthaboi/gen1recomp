-- Battle text advances at the configured VBlank interval. The battle
-- controller runs every second VBlank, including its waits between lines.
local Input = require("src.core.Input")
local Printer = {}

function Printer.start(b, delay, previous)
  if not b.animated or not b.message or b.message=="" then return end
  local ends = {}
  for i in b.message:gmatch("[%z\1-\127\194-\244][\128-\191]*()") do
    ends[#ends+1] = i-1
  end
  local speed = b.player.settings and b.player.settings[1] or 1
  b.printer={ends=ends,elapsed=-delay,interval=({[0]=4,2,.5})[speed] or 2,
    previous=previous,visible=0}
end

function Printer.visible(b)
  local p=b.printer
  if not p or p.done then return b.message end
  if p.previous and p.elapsed < -5 then return p.previous end
  return b.message:sub(1,p.ends[p.visible] or 0)
end

-- A button during printing speeds up the current line. It cannot confirm
-- a choice, dismiss the next message, or advance through a move.
function Printer.press(b)
  local p=b.printer
  if not p or p.done then return false end
  if p.elapsed>=0 then p.fast=true end
  return true
end

function Printer.advance(b,dt)
  local p=b.printer
  if not p or p.done then return dt end
  local frames=dt*30
  if p.elapsed<0 then
    local wait=math.min(frames,-p.elapsed)
    frames=frames-wait
    p.elapsed=p.elapsed+wait
    if p.elapsed < -1e-6 then return 0 end
  end
  local fast=p.fast or (Input.state and (Input:isDown("a") or Input:isDown("b")))
  local rate=fast and 2 or 1/p.interval
  p.elapsed=math.max(0,p.elapsed)+frames*rate
  p.visible=math.floor(p.elapsed+1e-6)+1
  if p.visible<#p.ends then return 0 end
  p.done=true
  return math.max(0,(p.elapsed-#p.ends+1)/rate/30)
end

return Printer
