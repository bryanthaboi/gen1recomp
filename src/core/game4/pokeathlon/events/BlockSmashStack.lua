-- The ten blocks of Block Smash, their weak spots and the pieces that fly off
-- (pokeathlon_block_smash_blocks.c).
local Sprite=require("src.core.game4.pokeathlon.events.BlockSmashSprite")
local floor=math.floor
local Stack={}
Stack.__index=Stack
local size=10
local spots={{-12,-12},{2,-13},{-16,-4},{-2,-4}}
-- How far a touch may be off a weak spot, by its kind: up, down, left, right.
-- The lower and right edges no longer count.
Stack.reach={[0]={{-2,2,-1,1},{-1,1,-2,2}},{{-2,2,-2,2},{-1,1,-3,3}},{{-2,2,-3,3},{-3,3,-2,2}}}
local sounds={spot=2235,broken=2233,hit=2232,ready=2237,land=2241}

function Stack.new(ui,sheet)
  local self=setmetatable({ui=ui,falling=true,left=0,score=0,wait=0,blocks={},pieces={}},Stack)
  for i=1,size do
    self.blocks[i]={sprite=Sprite.new(sheet,120,0,1,true),spot=Sprite.new(sheet,0,0,4,true),slot=0,floor=168-(i-1)*4,speed=0}
  end
  for i=1,16 do self.pieces[i]={sprite=Sprite.new(sheet,0,0,(i-1)%3+28,true),side=i%2==1 and 1 or -1} end
  self.flash,self.dust=Sprite.new(sheet,0,0,7,true),Sprite.new(sheet,0,0,18,true)
  return self
end

-- ------- a new stack

local function drop(self,block)
  local random=self.ui.random
  block.health,block.speed,block.state=100,0,"falling"
  block.sprite:play(1)
  block.sprite.x,block.sprite.y,block.sprite.shown=120,0,true
  -- The weak spot is never where it was on the block before.
  local slot=random(0,2)
  if slot>=block.slot then slot=slot+1 end
  block.slot=slot
  block.spotX,block.spotY=spots[slot+1][1]+random(0,15),spots[slot+1][2]+random(0,11)
  block.spot.x,block.spot.y,block.spot.shown=120+block.spotX,block.spotY,true
end
local function fall(block)
  if block.state~="falling" then return end
  block.speed=block.speed+20
  local y=block.sprite.y+block.speed
  if y>=block.floor then y,block.state=block.floor,"down" end
  block.sprite.y,block.spot.y=y,y+block.spotY
end

local function fly(piece)
  local s=piece.sprite
  if not s.shown then return end
  s.x=s.x+floor(piece.vx/4096)
  local vx=piece.vx*4/3
  piece.vx=vx<0 and math.ceil(vx) or floor(vx)
  s.y=s.y-floor(piece.vy/4096)
  piece.vy=piece.vy-4
  if s.x<0 or s.x>256 then s.shown=false end
end

function Stack:tick()
  if not self.falling then self.falling=self.left==0
  else
    if self.left>=size then
      local down=true
      for _,b in ipairs(self.blocks) do down=down and b.state~="falling" end
      if down then self.ui:effect(sounds.ready);self.falling=false end
    else
      self.wait=self.wait+1
      if self.wait>=3 then
        self.wait,self.left=0,self.left+1
        drop(self,self.blocks[self.left])
        self.ui:effect(sounds.land)
      end
    end
    for _,b in ipairs(self.blocks) do fall(b) end
  end
  for _,p in ipairs(self.pieces) do fly(p) end
end

-- ------- a hit

-- A block is drawn at an angle, so its ends slope.
function Stack:touched(x,y)
  if self.falling then return false end
  local top=self.blocks[self.left].sprite
  local dx,dy=x-top.x,y-top.y
  if dy<-18 or dy>12 or dx<-30 or dx>30 then return false end
  if dx<-16 then return dy>=12-(dx+30)*30/14 end
  if dx>16 then return dy<=12-(dx-16)*30/14 end
  return true
end
function Stack:onSpot(x,y,kind)
  local spot=self.blocks[self.left].spot
  local dx,dy=x-spot.x,y-spot.y
  for _,r in ipairs(Stack.reach[kind]) do
    if dy>=r[1] and dy<r[2] and dx>=r[3] and dx<r[4] then return true end
  end
  return false
end

local function burst(self,x,y)
  local random,n=self.ui.random,0
  for _,p in ipairs(self.pieces) do
    if not p.sprite.shown then
      p.vx,p.vy=(random(0,7)+4)*4096*p.side,(random(0,7)+8)*4096
      p.sprite.x,p.sprite.y,p.sprite.shown=x,y,true
      p.sprite:restart()
      n=n+1
      if n==4 then return end
    end
  end
end

-- What is left of the power after a block goes on to the one below. Returns
-- how many broke and whether they were the last.
function Stack:hit(x,y,power,spot,strong)
  local ui=self.ui
  self.flash.x,self.flash.y,self.flash.shown=x,y,true
  self.flash:play((spot or strong) and 18 or 7)
  if spot or strong then
    power=power+(strong and 150 or 160)
    ui:effect(sounds.spot)
  end
  local broken=0
  while self.left>0 and power>0 do
    local block=self.blocks[self.left]
    block.health=block.health-power
    if block.health>0 then break end
    self.left,self.score,broken=self.left-1,math.min(200,self.score+1),broken+1
    block.sprite:play(0)
    block.spot.shown=false
    power=-block.health
    burst(self,block.sprite.x,block.sprite.y)
  end
  if broken>0 then ui:effect(sounds.broken)
  else
    local block=self.blocks[self.left]
    self.dust.x,self.dust.y,self.dust.shown=x,y,true
    self.dust:play(6)
    if block.health<=20 then block.sprite:play(3) elseif block.health<=60 then block.sprite:play(2) end
    -- The first cracks sound a little different every time.
    ui:effect(sounds.hit,block.health>20 and block.health<=60 and 64-ui.random(0,127) or nil)
  end
  return broken,broken>0 and self.left==0
end

-- ------- the picture

function Stack:step()
  for _,b in ipairs(self.blocks) do b.sprite:step();b.spot:step() end
  for _,p in ipairs(self.pieces) do p.sprite:step() end
  self.flash:step();self.dust:step()
end
function Stack:draw()
  for _,b in ipairs(self.blocks) do b.sprite:draw();b.spot:draw() end
end
function Stack:drawEffects()
  for i=#self.pieces,1,-1 do self.pieces[i].sprite:draw() end
  self.dust:draw();self.flash:draw()
end

return Stack
