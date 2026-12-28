local M={}

-- The map and certificate fill the upper LCD. A touch anywhere on
-- the lower LCD closes them, including in the touch input mode.
local poster={base=1,{screen=2,hidden=true}}

local function details(game,_,_,p)
  game.options.buttons:draw("Details",p.dx,p.dy,p.dw,false)
end
-- The Wi-Fi Train history has five rows of two trainers, then page
-- arrows on the left and Back on the right. Keep all those hitboxes
-- on the original LCD and open the selected trainer's card in place.
local history={base=2,
  {draw=details,dx=92,dy=168,dw=72,dh=24,action="other"},
}

function M.layout(game,f)
  if f.overlay==69 then return history end
  if f.overlay==220 or f.overlay==224 then return poster end
end

return M
