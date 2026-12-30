-- Red's battle begins under the outline of a Poké Ball made of bricks
-- (EncounterEffect_PkmnTrainerRed). The upper screen flashes black twice, the
-- lower one goes dark, and then black squares fall into place one at a time.
-- The original also has two wipes for the end that it never reaches.
local Art=require("src.core.game4.UiArt")
local Movement=require("src.core.game4.field.Movement")
local Intro={}
Intro.__index=Intro
local floor,min=math.floor,math.min

local RED,path=109,"a/1/0/9"
local ball={tiles=10,cells=12,colors=1}
-- Sixteenths of black from the fourth update on, once for each flash.
local flash={0,5,10,16,16,16,11,6,0,0}
local flashAt,squaresAt=4,26
local columns,squares=8,48
local blackAt=squaresAt+squares
-- Three black updates before the battle's own screen.
local finish=blackAt+3

-- The order comes from numbers of its own. The field's random numbers stay
-- as they are.
local function shuffled()
  local order={}
  for i=1,squares do
    local at=math.random(i)
    order[i]=order[at]
    order[at]=i-1
  end
  return order
end

-- nil for everybody else.
function Intro.new(game,trainer,snapshot)
  if trainer.class~=RED then return end
  -- What was drawn last still has his message in it. The script has just
  -- closed that, so the picture is taken without it.
  if game.canvas and game.world then
    local battle=game.battle
    game.battle,game.flat=nil,true
    game:draw()
    game.battle,game.flat=battle,nil
  end
  return setmetatable({game=game,tick=0,order=shuffled(),
    image=snapshot(game.canvas),lower=game.dualScreen and snapshot(game.bottom)},Intro)
end

-- How dark both screens are, in sixteenths, and how many squares lie there.
function Intro:look()
  local tick=floor(self.tick+1e-6)
  local n=tick-flashAt
  local upper=n>=0 and n<20 and flash[n%10+1] or 0
  return upper,math.max(0,min(16,2*(tick-2))),math.max(0,min(squares,tick-squaresAt))
end

function Intro:update(dt)
  self.tick=self.tick+dt*Movement.rate
  if self.tick+1e-6<finish then return false end
  if self.image then self.image:release() end
  if self.lower then self.lower:release() end
  self.image,self.lower=nil,nil
  return true
end

function Intro:draw()
  if not self.image then return end
  local g=love.graphics
  local upper,below,count=self:look()
  g.push("all")
  g.setColor(1,1,1)
  g.draw(self.image,0,0)
  g.scale(2)
  self.ball=self.ball or Art.cell(self.game.cart,path,ball.tiles,ball.cells,0,ball.colors)
  self.ball(128,96)
  g.setColor(0,0,0)
  for i=1,count do
    local at=self.order[i]
    g.rectangle("fill",at%columns*32,floor(at/columns)*32,32,32)
  end
  if upper>0 then
    g.setColor(0,0,0,upper/16)
    g.rectangle("fill",0,0,256,192)
  end
  if self.game.dualScreen then
    self.game:screen(2)
    if self.lower then
      g.setColor(1,1,1)
      g.draw(self.lower,0,0,0,0.5,0.5)
    end
    g.setColor(0,0,0,below/16)
    g.rectangle("fill",0,0,256,192)
    self.game:screen(1)
  end
  g.pop()
end

return Intro
