-- A standing player spends the first tap turning. Tap once so that the
-- next tap steps.
local Press=require("src.core.game5.battle.Press")
local dirs={up=true,down=true,left=true,right=true}
return function(g,dir)
  while g.mode=="battle" and g.dualScreen and Press.busy(g.battle) do g:update(1/60) end
  if not dirs[dir] or g.mode~="field" or g.motion or g.script or g.player.dir==dir then return end
  g:keypressed(dir)
  g:keyreleased(dir)
  g:update(1/60)
end
