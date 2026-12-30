-- How tall and how heavy a Pokémon is beside the player. The scales below
-- swing, tip over or throw the lighter one off.
local Binary = require("src.import.gen5.Binary")
local Species = require("src.core.game4.Species")
local Size = {}
local floor = math.floor

local function measure(self,index)
  local r=Binary.reader(self.cart:member(self.data.path,index))
  local n=r.u16(Species.base(self.species)*2)
  return n>=32768 and n-65536 or n
end

-- By the difference in kilograms: up to which one it is, then either how it
-- swings, {speed, slowing down, speed at the end}, or how it tips and throws,
-- {tip, throw}. A throw without a fall leaves the screen.
local swings={{0},{1,0x100,-32,-224},{2,0x120,-32,-256},{3,0x140,-32,-288},{4,0x160,-32,-320},{5,0x180,-32,-352},
  {6,0x1C0,-64,-320},{7,0x200,-64,-384}}
local throws={{15,0x300,nil,2283},{30,0x300,-4,2284},{50,0x400,-8,2284},{75,0x400,-12,2284},{105,0x500,-14,2285},
  {155,0x500,-18,2285},{235,0x600,-21,2285},{350,0x700,-24,2285},{math.huge,0x800,-24,2286,true}}

-- RotatePoint: 56 pixels from the pivot, by the table of sines.
local function pan(turn)
  local angle=floor(turn%65536/16)*math.pi/2048
  local sine,cosine=math.floor(math.sin(angle)*4096+.5),math.floor(math.cos(angle)*4096+.5)
  return 128+floor(sine*56/4096),104+floor(cosine*56/4096)
end

local function place(self)
  local s=self.scales
  s.leftX,s.leftY=pan(-0x4000-s.angle)
  s.rightX,s.rightY=pan(0x4000-s.angle)
end

-- The left figure is the Pokémon and the right one is the player.
local function weigh(self)
  local s=self.scales
  self:effect(2180)
  local fall=0
  while true do
    fall=fall+0x400
    s.monY=s.monY+floor(fall/4096)
    s.manY=s.monY
    if s.monY>=88 then s.monY,s.manY=88,88;break end
    coroutine.yield()
  end
  coroutine.yield()
  local function rest() place(self);s.monX,s.manX,s.monY,s.manY=s.leftX,s.rightX,s.leftY-16,s.rightY-16 end
  local man,mon=self.player.sprite==1 and 410 or 400,self.data:measure("weight",self.species)
  local way=mon<man and 1 or -1
  local apart=floor(math.abs(man-mon)/10)
  if apart<=7 then
    local swing=swings[apart+1]
    self:effect(2283)
    if apart==0 then return end
    local speed=swing[2]
    repeat
      s.angle=s.angle+way*speed
      rest()
      speed=speed+swing[3]
      coroutine.yield()
    until speed==swing[4]
    return
  end
  local throw
  for _,row in ipairs(throws) do if apart<=row[1] then throw=row;break end end
  self:effect(throw[4])
  while true do
    s.angle=s.angle+way*throw[2]
    if math.abs(s.angle)>0xA00 then s.angle=way*0xA00;rest();break end
    rest()
    coroutine.yield()
  end
  local speed=throw[3]
  if not speed then return end
  local who=way>0 and "monY" or "manY"
  s.thrown=who
  while true do
    s[who]=s[who]+speed
    if throw[5] then
      if s[who]<=-256 then return end
    else
      speed=speed+1
      local down=(way>0 and s.leftY or s.rightY)-16
      if s[who]>=down then s[who]=down;s.thrown=nil;return end
    end
    coroutine.yield()
  end
end

function Size.setup(self)
  local woman=self.player.sprite==1
  local first=woman and 3 or 5
  self.scales={angle=0,monX=72,manX=184,monY=-16,manY=-16,
    man=256/measure(self,first),mon=256/measure(self,first+1),
    manDown=measure(self,first+4),monDown=measure(self,first+5)}
  place(self)
  self.scales.flow=coroutine.create(function() weigh(self) end)
end

local page={}
Size.page=page
local function man(self,kit,x,y) kit:sprite(self.player.sprite==1 and "girl" or "boy",0,x,y,{tick=self.tick}) end
local function mon(self,kit,x,y) kit:icon(self.species,(self.data:first(self.species)),x-16,y-16) end

function page.lower(self,kit)
  local s=self.scales
  kit:back(2)
  love.graphics.draw(kit:layer(90,89,2))
  kit:print(self:message(137),128,8,2,1,5,9,"center")
  for x=0,1 do kit:print(self:message(11),32+120*x,136,2,1,15,5,"center") end
  kit:print(kit.text:message(self.data.origin and 812 or 813,self.species,nil,true),88,136,2,1,15,5,"center")
  kit:print(self:message(self.player.sprite==1 and 141 or 140),208,136,2,1,15,5,"center")
  kit:sprite("main",33,128,104,{pal=1})
  kit:sprite("main",32,s.leftX,s.leftY,{pal=1})
  kit:sprite("main",32,s.rightX,s.rightY,{pal=1})
  kit:sprite("main",31,128,104,{pal=1,angle=s.angle*math.pi/32768})
  mon(self,kit,s.monX,s.monY)
  man(self,kit,s.manX,s.manY)
end

function page.upper(self,kit)
  local g=love.graphics
  local s=self.scales
  kit:back(18)
  g.draw(kit:layer(92,91,18))
  local form,female=self.data:first(self.species)
  if self.species==172 then form,female=form==2 and 1 or 0,form>0 end
  -- src/application/pokedex/pokedex_forms.c:539
  g.setColor(kit:palette(18)[15*16+1])
  g.draw(kit:picture(self.species,form,false,female,nil,nil,self.player.spinda),72,112+s.monDown,0,s.mon,s.mon,40,40)
  g.setColor(1,1,1)
  kit:sprite(self.player.sprite==1 and "bigGirl" or "bigBoy",0,184,112+s.manDown,{scale=s.man})
  if s.thrown=="monY" then mon(self,kit,s.monX,s.monY+192) elseif s.thrown then man(self,kit,s.manX,s.manY+192) end
  kit:print(self:message(143),16,0,18,2,2,1,nil,4)
  kit:print(self:name(self.species),64,24,18,1,2,1,"center")
  kit:print(self.player.name or "",192,24,18,1,2,1,"center")
  kit:print(self:message(136),128,48,18,1,2,1,"center")
  for x=0,1 do kit:print(self:message(10),32+120*x,168,18,2,2,1,"center") end
  kit:print(kit.text:message(self.data.origin and 814 or 815,self.species,nil,true),88,168,18,2,2,1,"center")
  kit:print(self:message(self.player.sprite==1 and 139 or 138),208,168,18,2,2,1,"center")
end

function Size.input(self,key,x)
  local flow=self.scales.flow
  if coroutine.status(flow)=="suspended" then
    local ok,problem=coroutine.resume(flow)
    if not ok then error(debug.traceback(flow,problem),0) end
  end
  if key=="left" then return 1 elseif key=="right" then return 3 end
  -- Once more from the start.
  if key=="z" or x then return 2,x~=nil end
end

return Size
