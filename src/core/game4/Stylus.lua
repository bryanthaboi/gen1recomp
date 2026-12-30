-- Where the finger or the mouse that pressed last is now, in DS pixels of the
-- touch screen. Screens that are dragged need it: Game4 only reports presses.
local Preferences = require("src.core.game4.Preferences")
local Companion = require("src.core.ds.Companion")
local Stylus = {}
Stylus.__index = Stylus

function Stylus.new(game) return setmetatable({game=game},Stylus) end

local function place(self,x,y)
  local dual=self.game and self.game.dualScreen
  x,y=Preferences.touch(x,y,dual)
  if x then return x/2,y/2 end
end

-- A press at x, y. The touch that made it is the nearest one.
function Stylus:press(x,y)
  self.touch,self.x,self.y=nil,x,y
  local best
  if love and love.touch and love.touch.getTouches then
    for _,id in ipairs(love.touch.getTouches()) do
      local ok,tx,ty=pcall(love.touch.getPosition,id)
      local px,py
      if ok and tx then px,py=place(self,tx,ty) end
      local far=px and math.abs(px-x)+math.abs(py-y)
      if far and far<16 and (not best or far<best) then self.touch,best=id,far end
    end
  end
  self.down=true
end

-- Its place while it is held, or nothing once it has been let go. Off the
-- screen it stays where it was last.
function Stylus:held()
  if not self.down then return end
  local x,y
  if self.touch then
    local ok,tx,ty=pcall(love.touch.getPosition,self.touch)
    if not ok then self.down=false;return end
    x,y=tx,ty
  else
    local mouse=Companion.mouse()
    if not (mouse and mouse.isDown and mouse.isDown(1)) then self.down=false;return end
    x,y=mouse.getPosition()
  end
  x,y=place(self,x,y)
  if x then self.x,self.y=x,y end
  return self.x,self.y
end

return Stylus
