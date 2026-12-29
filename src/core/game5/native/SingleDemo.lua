-- DEMO3D_DATA_IsDouble3dDisplay selects two camera offsets in these
-- scenes. The DS updates one LCD per frame and retains the other one.
-- Keep both in the same position while the castle rises out of the
-- lower LCD, even during the initial black cover on the upper LCD.
local M={}
local cruise={base=1,{hidden=true,action="a"}}
local panorama={base=0,
  {screen=1,dx=64,dw=128,dh=96,action="a"},
  {screen=2,dx=64,dy=96,dw=128,dh=96,action="a"},
}

function M.layout(_,f)
  if f.overlay~=203 then return end
  -- DEMO3D_CreateContext enables CheckSkip on the Royal Unova.
  if f.sub==1 then return cruise end
  -- The 2x canvas fits the entire 256x384 image at native resolution.
  if f.sub>=6 and f.sub<=12 then return panorama end
  return 1
end

return M
