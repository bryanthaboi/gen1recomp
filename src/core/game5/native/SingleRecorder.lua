-- The Vs. Recorder runs its browser and the nested battle under ov187.
-- The green startup prompt and the browse menus are on the touch LCD.
local bit=require("bit")
local C=require("src.core.game5.native.Client").bind()
local M={}

-- Keep the teams, battle number and video ID at native resolution. The
-- same three controls stay live while the Trainer profile is displayed.
local video={base=1,
  {screen=1,y=26,h=160,action="none"},
  {screen=2,x=56,y=16,w=144,h=32,dy=160,dw=128},
  {screen=2,x=90,y=62,w=76,h=52,dx=128,dy=160,dw=46,dh=32},
  {screen=2,x=78,y=151,w=100,h=34,dx=174,dy=160,dw=82,dh=32},
}

-- Leave both HP gauges and the full two-line message visible. The turn
-- counter and the three playback buttons retain their native pixel size.
local playback={base=0,
  {screen=1,dx=20,dw=216,dh=162,action="none"},
  {screen=2,x=90,y=33,w=76,h=30,dy=162,action="none"},
  {screen=2,x=8,y=153,w=60,h=30,dx=76,dy=162},
  {screen=2,x=98,y=161,w=60,h=30,dx=136,dy=162},
  {screen=2,x=186,y=153,w=60,h=30,dx=196,dy=162},
}

local function playButton(view)
  -- The large green triangle sits on the darker green details panel.
  -- Sample the point, base and background, away from localized labels.
  local r,g,b=view:pixel(2,96,68)
  if r~=40 or g~=211 or b~=65 then return false end
  local _,tip=view:pixel(2,159,88)
  local _,base=view:pixel(2,104,107)
  local _,panel=view:pixel(2,172,90)
  return tip==211 and base==211 and panel==170
end

function M.layout(game,f,view)
  if f.overlay~=187 then return end
  if bit.band(f.flags,C.BLACK_BATTLE)~=0 then
    return f.battle_screen==6 and playback or 1
  end
  return playButton(view) and video or 2
end

return M
