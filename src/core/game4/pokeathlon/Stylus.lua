-- One finger for the events that are played by dragging on the touch screen,
-- moved by a real touch, by the mouse, or by the pad: the arrows move a hand
-- over the screen and A holds it down.
--
--   self.stylus=Stylus.new(ui,{x=128,y=96,speed=5})
--   in tick, once:  local pen=self.stylus:tick()
--     pen.x pen.y      where it is, 0-255 and 0-191
--     pen.down         held on the screen now
--     pen.began ended  true for the one tick it touched or left the screen
--     pen.dx pen.dy    how far it moved since the last tick, while down
--   at the end of bottom:  self.stylus:draw()   the hand, only with the pad
local Stylus={}
Stylus.__index=Stylus

function Stylus.new(ui,options)
  options=options or {}
  return setmetatable({ui=ui,x=options.x or 128,y=options.y or 96,speed=options.speed or 5,
    down=false,began=false,ended=false,dx=0,dy=0},Stylus)
end

function Stylus:tick()
  local ui,was=self.ui,self.down
  local x,y=self.x,self.y
  local down
  if ui.held then
    x,y,down,self.pad=ui.held.x,ui.held.y,true,false
  else
    local h=(ui:down("right") and 1 or 0)-(ui:down("left") and 1 or 0)
    local v=(ui:down("down") and 1 or 0)-(ui:down("up") and 1 or 0)
    down=ui:down("z")
    if h~=0 or v~=0 or down then self.pad=true end
    local step=h~=0 and v~=0 and self.speed*.7071 or self.speed
    x=math.max(0,math.min(255,x+h*step))
    y=math.max(0,math.min(191,y+v*step))
  end
  self.began,self.ended=down and not was,was and not down
  self.dx,self.dy=down and was and x-self.x or 0,down and was and y-self.y or 0
  self.x,self.y,self.down=x,y,down
  return self
end

function Stylus:draw()
  if not self.pad then return end
  local g=love.graphics
  local r=self.down and 5 or 8
  g.setColor(0,0,0);g.circle("line",self.x,self.y,r+1)
  g.setColor(1,1,1);g.circle("line",self.x,self.y,r)
  g.circle("fill",self.x,self.y,2)
end

return Stylus
