-- A fade of a full-screen scene (BeginNormalPaletteFade): steps updates that
-- change the brightness, and one more until it says that it is done.
local Fade = {}
Fade.__index = Fade

-- out ends covered. Otherwise the scene comes in from black, or from white.
function Fade.new(steps,out,white)
  return setmetatable({steps=steps,out=out or false,white=white,step=0,done=false},Fade)
end

function Fade:tick()
  if self.step < self.steps then self.step = self.step+1 else self.done = true end
end

-- How much of the screen the colour covers, 0 to 1 in the DS's 16 levels.
function Fade:cover()
  local part = math.floor(self.step*16/self.steps)/16
  return self.out and part or 1-part
end

function Fade:draw(g)
  local cover = self:cover()
  if cover <= 0 then return end
  local c = self.white and 1 or 0
  g.setColor(c,c,c,cover)
  g.rectangle("fill",0,0,256,192)
  g.setColor(1,1,1)
end

return Fade
