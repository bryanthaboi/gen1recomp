-- The link trade room uses the lower LCD for the party, Boxes, messages
-- and all menus. The upper LCD compares the two Pokémon on offer.
local M={}

-- In the offer menu the grid is dimmed. Use the space to the left of the
-- menu, below the question, to show both cards. Tap to inspect at 1:1.
local offer={base=2,{screen=1,dy=56,dw=152,dh=114,action="other"}}

-- A standalone trade movie uses both LCDs. The upper one carries the
-- trainer and Pokémon names while the other animates the exchange.
-- The native marker excludes the regular link room and its menus.
local movie={base=0,
  {screen=1,dx=64,dw=128,dh=96,action="a"},
  {screen=2,dx=64,dy=96,dw=128,dh=96,action="a"},
}

function M.layout(game,f,view)
  if f.overlay~=119 then return end
  if f.sub==119 then return movie end
  -- The offer menu has a blue button beside a dimmed gray grid.
  -- The same button in the party picker sits beside the active grid.
  local x,y,z=view:pixel(2,24,130)
  local r,g,b=view:pixel(2,229,154)
  if x==y and y==z and x>104 and x<140 and b>r+12 and r<100 and g<115 then
    return offer
  end
  return 2
end

return M
