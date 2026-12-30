-- The two of your team that wait, on the upper screen of Pennant Capture and
-- Relay Run: big front pictures that move down when somebody is relieved.
--   local pictures=Pictures.new(ui,mons)
--   if pictures:slide(member) then ... end     every tick; member is leaving
--   pictures:draw()
-- The other teams have no pictures, but wait as long: pictures:wait(team).
local Portrait -- loaded late, it needs the graphics
local Pictures={}
Pictures.__index=Pictures

function Pictures.new(ui,mons)
  -- The lower picture is the next one.
  return setmetatable({ui=ui,mons=mons,shown={2,3},y={136,48},slot=1,step=0,name=2,waits={}},Pictures)
end

function Pictures:slide(member)
  local slot=self.slot
  if self.step==0 then
    self.y[slot]=self.y[slot]+32
    if self.y[slot]>=224 then self.y[slot],self.step=-40,1 end
  elseif self.step==1 then
    self.shown[slot]=member
    self.slot,self.step=3-slot,2
  else
    local stop=self.step==2 and 136 or 48
    self.y[slot]=math.min(stop,self.y[slot]+32)
    if self.y[slot]==stop then
      self.slot=3-slot
      if self.step==3 then self.step,self.name=0,(member+1)%3+1;return true end
      self.step=3
    end
  end
  return false
end

function Pictures:wait(team)
  local n=(self.waits[team] or 0)+1
  self.waits[team]=n<9 and n or 0
  return n>=9
end

local function portrait(self,member)
  self.images=self.images or {}
  if not self.images[member] then
    Portrait=Portrait or require("src.core.game4.battle.Portrait")
    local mon=self.mons[member]
    self.images[member]=Portrait.get(self.ui.cart,Portrait.of(mon),false,1,mon.gender==1,mon.shiny)
  end
  return self.images[member]
end
-- mark is called for each picture with its member and place.
function Pictures:draw(mark)
  for slot=2,1,-1 do
    love.graphics.draw(portrait(self,self.shown[slot]),0,self.y[slot]-40)
    if mark then mark(self.shown[slot],40,self.y[slot]) end
  end
end
-- Who comes next.
function Pictures:caption()
  local ui=self.ui
  ui:write(ui:text(309,154,{self.mons[self.name].nickname}),0,176,{ink=15,shade=14})
end

return Pictures
