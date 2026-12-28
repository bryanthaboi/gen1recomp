-- The list of places and the list of forms: six rows round the chosen one,
-- which moves by whole rows, and a scroll bar beside them.
local Rows = {}
Rows.__index = Rows
local floor = math.floor
local lengths={86,78,70,62,54,46,38,30,22}
local left,right=231,252

-- centre: the middle of the bar. last: how many rows make the shortest bar.
function Rows.new(count,centre,last)
  local self=setmetatable({at=0,count=count,centre=centre,shift=0},Rows)
  self.kind=1
  for i,limit in ipairs({1,4,7,10,13,16,20,24,last}) do
    if count<=limit then self.kind=i;break end
  end
  return self
end

function Rows:track()
  local length=lengths[self.kind]
  return self.centre-43+floor(length/2),self.centre+43-floor(length/2),length
end

function Rows:bar(at)
  local low,high=self:track()
  if at==self.count-1 then return high end
  return low+floor(floor((high-low)*256/(self.count-1))*at/256)
end

function Rows:draw(dex,kit)
  local tick=dex.tick
  kit:sprite("main",63,242,self.centre,{pal=1})
  local up,down=self.moving==-1,self.moving==1
  kit:sprite("main",up and 6 or self.at==0 and 7 or 5,242,self.centre-52,{pal=1,tick=tick})
  kit:sprite("main",down and 9 or self.at>=self.count-1 and 10 or 8,242,self.centre+52,{pal=1,tick=tick})
  kit:sprite("main",13+self.kind,242,self.y or self:bar(self.at),{pal=1})
end

-- Whole rows, each in three frames.
function Rows:step(dex,by,touched,each)
  if self.at+by<0 or self.at+by>=self.count then return end
  dex:effect(touched and dex.open or dex.move)
  local way=by<0 and -1 or 1
  for _=1,math.abs(by) do
    local from=self:bar(self.at)
    self.at,self.moving=self.at+way,way
    local step=floor(math.abs(self:bar(self.at)-from)/3)
    for i=1,3 do
      self.shift,self.y=way*(24-8*i),from+way*step*i
      dex:wait()
    end
  end
  self.shift,self.y,self.moving=0,nil,nil
  if each then each() end
end

local function drag(self,dex,y,each)
  local low,high=self:track()
  y=math.max(low,math.min(high,floor(y)))
  self.y=y
  if self.count<2 then return end
  local at=math.min(self.count-1,floor((y-low)*256/floor((high-low)*256/(self.count-1))))
  if at==self.at then return end
  self.at=at
  if each then each() end
  dex:effect(dex.move)
end

-- The boxes of the arrows and of the bar. True if the press was for them.
function Rows:press(dex,x,y,each)
  if x<left or x>right then return end
  local c=self.centre
  if y>=c-59 and y<=c-44 then self:step(dex,-1,true,each)
  elseif y>=c+43 and y<=c+58 then self:step(dex,1,true,each)
  elseif y>=c-43 and y<=c+42 then
    local _,_,length=self:track()
    if math.abs(y-(self.y or self:bar(self.at)))<=floor(length/2) then
      while dex.stylus and dex.stylus:held() do
        local _,to=dex.stylus:held()
        if to then drag(self,dex,to,each) end
        dex:wait()
      end
    else drag(self,dex,y,each) end
  else return end
  return true
end

return Rows
