-- Where a Pokémon lives: a map above, and below the list of places, the time
-- of day and the region.
local Rows = require("src.core.game4.dex.Rows")
local Gear = require("src.core.game4.Gear")
local Maps = require("src.core.game4.Maps")
local Area = {}

-- The marks by width and height, in squares of 8 pixels.
local shapes={[0]={1,1},{2,1},{3,1},{4,1},{5,1},{6,1},{1,2},{1,3},{1,4},{1,5},{2,2},{3,2}}
local function shapeOf(w,h)
  if w==1 then return h==1 and 0 or h+4 end
  if w==2 then return h==1 and 1 or 10 end
  if w==3 then return h==1 and 2 or 11 end
  return w<=6 and w-1 or 0
end
local ruins={[113]=true,[315]=true,[490]=true,[491]=true,[492]=true}
local victory={[124]=true,[178]=true,[179]=true}
-- The other ends of three caves.
local ends={[106]={{148,76}},[120]={{236,76}},[237]={{236,76}},[238]={{236,76}},[239]={{236,76}},
  [123]={{228,92},{220,124}},[176]={{228,92},{220,124}}}

local function markOf(area,region)
  local at,shape=area.at,0
  local x,y
  if area.kind=="overworld" then
    local left,top,w,h=at.x,at.y,at.w,at.h
    if area.map==10 or area.map==414 then left,top,w,h=32,4,1,3
    elseif area.map==24 or area.map==422 then left,top,w,h=35,8,2,1
    elseif area.map==18 then w,h=1,2 end
    x,y=(left-22*region)*8+w*4+64,top*8+h*4+40
    shape=shapeOf(w,h)
  else
    x,y=(at.x-22*region)*8+68,at.y*8+44
    if victory[area.map] or ruins[area.map] then shape,y=6,y+4
    elseif area.map==96 or area.map==487 then x,y=x+4,y+4 end
  end
  return {x=x,y=y,shape=shape}
end

-- Marks for all places or for the chosen one, and whether the player is there.
local function marks(self)
  local a=self.area
  a.marks={}
  local far={}
  local function add(mark,area) mark.timed,mark.other=area.timed,area.other;a.marks[#a.marks+1]=mark end
  for i,area in ipairs(a.list) do
    if a.rows.at==0 or a.rows.at==i then
      add(markOf(area,a.region),area)
      for _,at in ipairs(area.kind=="dungeon" and ends[area.map] or {}) do
        local key=at[1]..","..at[2]
        far[key]=far[key] or {x=at[1],y=at[2],shape=0,timed=true,other=true}
        far[key].timed,far[key].other=far[key].timed and area.timed,far[key].other and area.other
      end
    end
  end
  for _,mark in pairs(far) do a.marks[#a.marks+1]=mark end
  a.inside=false
  for _,mark in ipairs(a.marks) do
    local w,h=shapes[mark.shape][1]*4,shapes[mark.shape][2]*4
    if a.x>=mark.x-w and a.x<mark.x+w and a.y>=mark.y-h and a.y<mark.y+h then a.inside=true end
  end
end

local function gather(self)
  local a=self.area
  a.list=self.data:areas(self.species,a.time,a.region)
  a.rows=Rows.new(#a.list+1,96,255)
end

local function scroll(region) return region==0 and -72 or 104 end

function Area.setup(self)
  local x,y=Gear.location(self.player)
  local home=x>=23 and 1 or 0
  self.area={time=0,region=0,scroll=scroll(0),blink=0,phase=0,home=home,x=(x-22*home)*8+68,y=y*8+44}
  gather(self)
  marks(self)
end

-- What is only found at this time and what is found otherwise blink in turn.
local function blink(self)
  local a=self.area
  if not a.falling then
    a.blink=a.blink+1
    if a.blink==15 then a.falling=true end
  else
    a.blink=a.blink-1
    if a.blink==0 then a.falling,a.phase=nil,1-a.phase end
  end
end

local page={}
Area.page=page
function page.lower(self,kit)
  local g=love.graphics
  local a,both=self.area,self.player.nationalDex
  kit:back(2)
  g.draw(kit:layer(83,82,2))
  local rows=a.rows
  for i=-3,3 do
    local index=rows.at+i
    if index>=0 and index<rows.count then
      local area=a.list[index]
      local text=not area and self:message(134+a.region)
        or self:message(133,{kit.text:message(279,Maps.all[area.map] and Maps.all[area.map].section or 0,nil,true)})
      kit:print(text,152,88+24*i+rows.shift,2,1,15,12,"center",4)
    end
  end
  g.draw(kit:layer(83,both and 81 or 80,2,{key=both and "region"..a.region,at=both and function(col,row,entry)
    if row<1 or row>2 then return end
    if col>=9 and col<16 then return entry%4096+(a.region==0 and 12 or 10)*4096 end
    if col>=24 and col<31 then return entry%4096+(a.region==1 and 12 or 10)*4096 end
  end}))
  kit:print(self:message(132),32,40,2,1,5,9,"center")
  if both then
    kit:print(self:message(65),100,8,2,1,15,12,"center",4)
    kit:print(self:message(66),220,8,2,1,15,12,"center",4)
  else kit:print(self:message(65),172,8,2,1,5,9,"center") end
  kit:sprite("main",26,32,108,{pal=3})
  kit:sprite("main",27,32,76+32*a.time)
  rows:draw(self,kit)
end

function page.upper(self,kit)
  local g=love.graphics
  local a=self.area
  kit:back(18)
  local map=kit:layer(87,86,18,{w=64})
  local wide=map:getWidth()
  for x=-a.scroll-wide,255,wide do if x>-wide then g.draw(map,x,0) end end
  g.draw(kit:layer(85,84,18))
  kit:icon(self.species,(self.data:first(self.species)),20,96)
  if not a.changing then
    g.setBlendMode("add") -- src/application/pokedex/pokedex_main_seq.c:3708
    g.setColor(1,1,1,a.blink/16)
    for _,mark in ipairs(a.marks) do
      if a.phase==0 and mark.timed or a.phase==1 and mark.other then
        kit:sprite("marker",mark.shape,mark.x,mark.y,{pal=a.phase,tick=self.tick})
      end
    end
    g.setBlendMode("alpha")
    g.setColor(1,1,1)
    if a.home==a.region then
      kit:sprite("player",(self.player.sprite==1 and 1 or 0)+(a.inside and 2 or 0),a.x,a.y,{tick=self.tick})
    end
    if #a.list==0 then
      g.draw(kit:layer(85,88,18),80,88)
      kit:print(self:message(128),160,96,18,1,2,1,"center")
    end
  end
  kit:print(self:message(142),16,0,18,2,2,1,nil,4)
  kit:print(self:message(129+a.time),36,24,18,1,2,1,"center")
  kit:print(self:name(self.species),36,128,18,1,2,1,"center")
end

-- Another time or region: the marks go, the map slides over and the list is
-- read again.
local function change(self,name,to,touched)
  local a=self.area
  if a[name]==to or name=="region" and not self.player.nationalDex then return end
  self:effect(touched and self.open or self.move)
  a[name],a.changing=to,true
  local target,frame=scroll(a.region),0
  while frame<17 or a.scroll~=target do
    frame=frame+1
    if a.scroll<target then a.scroll=a.scroll+8 elseif a.scroll>target then a.scroll=a.scroll-8 end
    if frame==9 then gather(self) end
    self:wait()
  end
  marks(self)
  a.blink,a.phase,a.falling,a.changing=0,0,nil,nil
end

local boxes={{40,55,82,221},{64,79,82,221},{136,151,82,221},{112,127,82,221},{6,25,70,129},{6,25,190,247}}
function Area.input(self,key,x,y)
  local a=self.area
  blink(self)
  local function moved() marks(self) end
  if x then
    if a.rows:press(self,x,y,moved) then a.rows.y=nil;return end
    for time=0,2 do
      if (x-33)^2+(y-77-32*time)^2<=13^2 then return change(self,"time",time,true) end
    end
    local box=self.hit(boxes,x,y)
    if not box then return self:missed() end
    if box<=4 then a.rows:step(self,({-2,-1,2,1})[box],true,moved) else change(self,"region",box-5,true) end
  elseif key=="up" or key=="down" then a.rows:step(self,key=="up" and -1 or 1,nil,moved)
  elseif key=="z" then change(self,"time",(a.time+1)%3)
  elseif key=="select" then change(self,"region",1-a.region)
  elseif key=="r" and a.region==0 then change(self,"region",1)
  elseif key=="l" and a.region==1 then change(self,"region",0)
  elseif key=="left" then return 4
  elseif key=="right" then return self.data:caught(self.species) and 2 or 3 end
end

return Area
