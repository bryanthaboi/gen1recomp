-- The title and the opening on a GPU that drops the depth buffer whenever
-- the canvas changes, as phones do. A desktop GPU usually keeps it.
--   HG_TITLE_OUT=/out/title hg-driver tests/drivers/heartgold_title_depth.lua
return function(game)
  local out=assert(os.getenv("HG_TITLE_OUT"),"set HG_TITLE_OUT")
  local U=require("tests.drivers.util")
  local g=love.graphics
  local setCanvas=g.setCanvas
  g.setCanvas=function(target,...)
    setCanvas(target,...)
    if type(target)=="table" and target.depth then g.clear(false,false,0) end
  end
  local ok,err=pcall(function()
    if os.getenv("HG_KEEP_DEPTH_BUG") then
      game.screen=function(self,index)
        g.setCanvas({index==2 and self.dualScreen and self.bottom or self.canvas,depth=true})
      end
    end
    assert(love.window.updateMode(475,751,{resizable=true}))
    if not game.dualScreen then game:keypressed("f6") end
    U.wait(5)
    local title=assert(game.title)
    while title.opening do title:skipOpening(game) U.wait(1) end
    U.wait(150)
    U.shot(game,out.."/title.png"); U.wait(2)
    -- Ho-Oh and the sky fill the lower screen. Without them it is black.
    local image=game.bottom:newImageData()
    local lit,all=0,0
    for y=4,380,8 do for x=4,508,8 do
      local r,gr,b=image:getPixel(x,y)
      all=all+1
      if r+gr+b>0.05 then lit=lit+1 end
    end end
    print(("lower screen drawn: %d of %d points"):format(lit,all))
    assert(lit>all*0.95,"the 3D title is missing")
  end)
  g.setCanvas=setCanvas
  assert(ok,err)
end
