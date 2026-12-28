-- A picture of Block Smash or Goal Roll that keeps its own place in its
-- animation, since what it shows decides what comes next. Time counts in the
-- cartridge's own ticks; speed is how many pass in a frame.
local Animation=require("src.import.gen5.Animation")
local floor=math.floor
local Sprite={}
Sprite.__index=Sprite

-- sheet is one of ui:sprites.
function Sprite.new(sheet,x,y,seq,hidden)
  return setmetatable({sheet=sheet,x=x,y=y,seq=seq,at=0,speed=2,moving=true,shown=not hidden},Sprite)
end
function Sprite:play(seq) self.seq,self.at=seq,0 end
-- Goes on with it if it already plays.
function Sprite:keep(seq) if seq~=self.seq then self:play(seq) end end
function Sprite:restart() self.at=0 end
function Sprite:step() if self.moving then self.at=self.at+self.speed end end
function Sprite:active()
  local kind=self.sheet.moves.animations[self.seq+1].playback_type
  return kind==2 or kind==4 or self.at<Animation.duration(self.sheet.moves,self.seq)
end
-- Where the animation has moved the picture to.
function Sprite:place()
  local pose=Animation.frame(self.sheet.moves,self.seq,floor(self.at))
  return self.x+pose.translate_x,self.y+pose.translate_y
end
local flat={speed=1}
function Sprite:draw()
  if self.shown then self.sheet:draw(self.seq,self.at,self.x,self.y,self.look or flat) end
end

return Sprite
