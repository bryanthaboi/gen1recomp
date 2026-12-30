-- The Hall of Fame spans both displays, and STAFF_ROLL_ScrollWindows
-- shifts the credits from the lower LCD into the upper one. Keep the
-- column fixed through fades and the alternating 3D capture frames.
-- Game draws at 2x, so the 128x192 column retains every 256x384 pixel.
local M={}
local advance={hidden=true,action="a"}
local column={base=0,
  {screen=1,dx=64,dw=128,dh=96},
  {screen=2,dx=64,dy=96,dw=128,dh=96},
  advance}
local final={base=1,advance}

function M.layout(_,f)
  if f.overlay==180 or f.overlay==181 then return column end
  -- The End uses only BG1 on the main engine, switched to the upper
  -- display. The cartridge decides when A can advance each scene.
  if f.overlay==182 then return final end
end
return M
