local bit=require("bit")
local C=require("src.core.game5.native.Client").bind()
local M={}

-- Spin Trade keeps ov137 active across the lobby, Egg picker and wheel.
-- The lobby's upper LCD uses A and B. Its yes/no window starts at tile
-- (23,13). Route the lower row to B so it never accepts the default Yes.
local lobby={base=1,
  {hidden=true,action="a",dy=144,dh=48,dw=128},
  {hidden=true,action="b",dx=128,dy=144,dh=48,dw=128},
}
-- Only the leader can proceed. A member sees just the Cancel prompt.
local waiting={base=1,{hidden=true,action="b",dy=144,dh=48}}
local question={base=1,
  {hidden=true,action="none"},
  {hidden=true,action="a",dx=176,dy=100,dw=80,dh=20},
  {hidden=true,action="b",dx=176,dy=120,dw=80,dh=20},
}

-- The touch target is the circle of radius 64 at (128,96) on the other
-- LCD. Keep the timer and names on the wheel, with the swirl beside it.
local wheel={base=1,
  {screen=2,x=64,y=32,w=128,h=128,dx=196,dy=132,dw=56,dh=56},
}

function M.layout(game,f,view)
  -- Draw places the canvas, brush controls and quit menus on the pen LCD.
  if f.overlay==23 then return 2 end
  if f.overlay~=137 or bit.band(f.flags,C.BLACK_SUMMARY)~=0 then return end
  if f.bgm==1157 or f.bgm==1302 then return wheel end
  -- The party picker replaces the member list with a dark grid.
  if view:pixel(1,16,9)<32 and view:pixel(1,44,37)<32 and
     view:pixel(1,169,114)<32 then return 2 end
  if view:pixel(1,227,104)>240 and view:pixel(1,227,132)>240 then
    return question
  end
  return f.radio_state==10 and waiting or lobby
end

return M
