-- Shared APP_TASKMENU_DrawWinFrame graphics. The ninth and tenth
-- zero-based tiles replace two interior cells for the return style.
local Art = require("src.core.game4.UiArt")
local common = "a/0/8/3"
local Buttons = {}
Buttons.__index = Buttons

function Buttons.new(cart,font)
  return setmetatable({cart=cart, font=font, palettes={}},Buttons)
end

local ink = {color={1,1,1},shadow={17/31,17/31,17/31}}
-- 0x02027bf4 moves one color between RGB555 3545 and 7b2c in 64 ticks.
local function glow(tick)
  local w=(1+math.sin(tick*math.pi/32))/2
  return (5+7*w)/31,(10+15*w)/31,(13+17*w)/31
end

function Buttons:draw(label,x,y,width,active,cancel,tick)
  local palette = active and 0 or 1
  local tiles = self.palettes[palette]
  if not tiles then
    tiles = {}
    for i=0,10 do
      tiles[i] = Art.tiles(self.cart,common,32,31,1,1,{first=i,palette=palette})
    end
    self.palettes[palette] = tiles
  end
  local cols = width/8
  local g = love.graphics
  g.setColor(1,1,1,1)
  for row=0,2 do
    for col=0,cols-1 do
      local n = row*3+(col==0 and 0 or col==cols-1 and 2 or 1)
      if cancel and row==1 then
        if col==cols-3 then n=9 elseif col==cols-2 then n=10 end
      end
      g.draw(tiles[n],x+8*col,y+8*row)
      if active and tick then
        self.edges=self.edges or {}
        self.edges[n]=self.edges[n] or Art.tiles(self.cart,common,32,31,1,1,{first=n,mask=6})
        g.setColor(glow(tick))
        g.draw(self.edges[n],x+8*col,y+8*row)
        g.setColor(1,1,1,1)
      end
    end
  end
  self.font:draw(label,x+10,y+6,ink)
end

return Buttons
