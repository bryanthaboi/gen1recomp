-- Wild encounter effects 0/1 and 4/5. Grass uses mirrored rows.
-- Cave-floor tiles in Sprout Tower use two interleaved diagonal passes.
local Movement = require("src.core.game4.field.Movement")
local ScreenCanvas = require("src.core.ds.ScreenCanvas")
local Transition = {}
Transition.__index = Transition
local floor = math.floor

-- WildEffectCellGrid_UpdateDiagonals pairs the even and odd diagonals
-- in order, traversing each from its top-right corner to bottom-left.
local diagonals = {[0]={},[1]={}}
for d=0,12 do
  local cells=diagonals[d%2]
  for y=math.max(0,d-7),math.min(5,d) do
    cells[#cells+1]=8*y+(d-y)
  end
end

local function pair(index,cave,night)
  if cave then
    local a,b=diagonals[0][index+1],diagonals[1][index+1]
    if night then return 47-a,47-b end
    return a,b
  end
  local row,col=floor(index/8),index%8
  if (row%2==1) ~= night then col=7-col end
  local cell=8*row+col
  return cell,47-cell
end

function Transition.snapshot(source)
  local g=love and love.graphics
  if not (source and g and g.newCanvas) then return end
  -- The next draw clears the game's canvas. Copy it on the GPU now.
  local image=ScreenCanvas.ensure(nil,source.getDPIScale and source:getDPIScale())
  g.push("all")
  g.setCanvas(image)
  g.origin()
  g.setShader()
  g.setScissor()
  g.setBlendMode("replace","premultiplied")
  g.setColor(1,1,1,1)
  g.draw(source,0,0)
  g.pop()
  return image
end

-- Both screens as they are when a battle begins, the lower one only if there
-- are two. What was drawn last still has the message in it that the script has
-- just closed, so the field is drawn once more.
function Transition.still(game)
  if game.draw and game.canvas and game.world then
    local battle=game.battle
    game.battle,game.flat=nil,true
    game:draw()
    game.battle,game.flat=battle,nil
  end
  return Transition.snapshot(game.canvas),game.dualScreen and Transition.snapshot(game.bottom) or nil
end

function Transition.new(game)
  local p=game.player
  local b=game.battle
  local tile=b and b.tile or game.world:tile(p.map,p.x,p.z) or 0
  local hour=os.date("*t").hour
  local cave=(b and b.terrain==5) or tile%256==8
  local image,lower=Transition.still(game)
  return setmetatable({game=game,image=image,lower=lower,tick=0,cave=cave,
    night=hour>=20 or hour<4},Transition)
end

-- Task_EncounterEffectFlash interpolates integer brightness over three
-- updates, holding at each end while the next interpolator starts.
local brightness={0,5,10,16,16,16,11,6,0,0}
local gridStart=25
-- The last expanding cell makes the field black 47 ticks after the
-- first visible flash. Leave three black ticks for the scene handoff.
local blackAt=gridStart+24+3
local finish=blackAt+3

function Transition:update(dt)
  self.tick=self.tick+dt*Movement.rate
  if self.tick+1e-6<finish then return false end
  if self.image then self.image:release(); self.image=nil end
  if self.lower then self.lower:release(); self.lower=nil end
  return true
end

local function cell(g,index,w,h)
  local x,y=(index%8)*32+16,floor(index/8)*32+16
  g.rectangle("fill",x-w/2,y-h/2,w,h)
end

function Transition:draw()
  if not self.image then return end
  local g=love.graphics
  local tick=floor(self.tick+1e-6)
  g.push("all")
  g.setColor(1,1,1,1)
  g.draw(self.image,0,0)
  g.scale(2)
  local color=self.night and 0 or 1
  if self.game.dualScreen and tick<blackAt then
    -- The lower screen takes eight updates to go, and stays that way.
    self.game:screen(2)
    if self.lower then g.draw(self.lower,0,0,0,.5) end
    g.setColor(color,color,color,math.max(0,math.min(8,tick-2))/8)
    g.rectangle("fill",0,0,256,192)
    self.game:screen(1)
  end
  if tick>=4 and tick<24 then
    g.setColor(color,color,color,brightness[(tick-4)%10+1]/16)
    g.rectangle("fill",0,0,256,192)
  elseif tick>gridStart then
    -- One mirrored pair starts per field update. Cells grow in place
    -- over four updates, advancing by eight original pixels per tick.
    g.setColor(0,0,0,1)
    local age=tick-gridStart
    for i=0,math.min(23,age-1) do
      local w=math.min(32,8*(age-i))
      local h=self.cave and w or 32
      local a,b=pair(i,self.cave,self.night)
      cell(g,a,w,h)
      cell(g,b,w,h)
    end
  end
  g.pop()
end

return Transition
