-- The Kimono Girls' battles (encounter_effect_kimono_girl.c): sliding doors
-- shut over the field and open again on black.
local Kit=require("src.core.game4.battle.IntroKit")
local ease,wait=Kit.ease,Kit.wait
local floor=math.floor
local step=coroutine.yield

local function play(self)
  step()
  self:flash(-1,-1,2)
  self:flashed()
  local shut,open=ease(128,0,5,18),ease(0,128,5,18)
  self.gap=128
  step()
  for f=0,18 do self.gap=floor(shut(f));step() end
  self.gap=0
  wait(6)
  self.gone=true
  step()
  step()
  for f=0,18 do self.gap=floor(open(f));step() end
  self:finish()
end

local function paint(self,g)
  if self.gone then
    g.setColor(0,0,0)
    g.rectangle("fill",0,0,256,192)
    g.setColor(1,1,1)
  else self:field(g) end
  if not self.gap then return end
  local door=self:screen({166,167,168},{width=128})
  g.draw(door,-self.gap,0)
  -- The other door is a mirror image, but only in its upper half: the
  -- original turns half as many rows as there are.
  self.upper=self.upper or g.newQuad(0,0,128,96,128,192)
  self.under=self.under or g.newQuad(0,96,128,96,128,192)
  g.draw(door,self.upper,256+self.gap,0,0,-1,1)
  g.draw(door,self.under,128+self.gap,96)
end

local Intro={}
function Intro.new(game) return Kit.new(game,play,paint) end
return Intro
