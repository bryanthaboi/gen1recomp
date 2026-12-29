-- The Frontier record (vs_recorder_frontier_record.c): the prints that the
-- five Brains gave, in silver or gold, and the Battle Points.
local Profile = require("src.core.game4.Profile")
local Prints = {}
local yield,floor=coroutine.yield,math.floor
local rad,sin,cos=math.rad,math.sin,math.cos

-- Tower, Factory, Arcade, Castle, Hall: how far the player got (1 the Brain is
-- waiting, 2 and 3 the silver print, more the gold one), its picture, its
-- Brain, and where it comes to rest.
local places={
  {var=16461,anim=0,chars=126,colors=125,x=128,y=42,radius=64},
  {var=16462,anim=1,chars=292,colors=291,x=189,y=87,radius=64},
  {var=16465,anim=4,chars=298,colors=297,x=172,y=134,radius=52},
  {var=16464,anim=3,chars="castle",x=83,y=134,radius=52},
  {var=16463,anim=2,chars=294,colors=293,x=66,y=87,radius=64},
}
local spots={{80,152,176,176,96,168,name="exit"}}
local own={{8,156,104,188,24,172,name="exit"}}

local function sprites(self,g)
  local art,girl=self.art,self.p.sprite==97
  local me=art:person(girl and 16 or 14,girl and 15 or 13)
  for _,at in ipairs(self.prints) do
    local place=at.place
    local function put(set,anim,x,y,bank)
      g.push()
      g.translate(x,y)
      g.scale(at.scale)
      set.draw(anim,0,0,0,bank)
      g.pop()
    end
    if place.got<2 then put(art:sprite("prints"),5,at.x,at.y,5)
    else
      put(place.got<4 and art:silver() or art:sprite("prints"),place.anim,at.x,at.y,place.anim)
      put(me,1,at.x-32,at.y-2)
      put(art:person(place.chars,place.colors),place.chars=="castle" and 0 or 1,at.x+16,at.y-2)
    end
  end
end

local function digits(self,x,y)
  local set=self.art:sprite("digits")
  local text=("%4d"):format(math.min(9999,self.points))
  for i=1,4 do
    local n=tonumber(text:sub(i,i))
    if n then set.draw(n,0,x+16*i-16,y,0) end
  end
  set.draw(10,0,x+64,y,0)
end

local function spin(self,out)
  local angle,scale=0,out and 1 or .2
  repeat
    angle=(angle+20)%360
    scale=angle==0 and (out and scale or 1) or scale+(out and -.05 or .05)
    for i,at in ipairs(self.prints) do
      local turn,r=rad((i-1)*72+angle),at.place.radius
      at.x,at.y=floor(128+sin(turn)*r*(out and -1 or 1)),floor(106-cos(turn)*r)
      at.scale=scale
    end
    for _=1,2 do self:glaze(self.main,out) self:glaze(self.sub,out) end
    self.fadeLevel=math.max(0,math.min(16,self.fadeLevel+(out and 2 or -2)))
    self:blend(self.sub,"rows",self.fadeLevel)
    self:blend(self.sub,"extra",self.fadeLevel)
    if angle==0 then
      if out then self.main.front=nil
      else for _,at in ipairs(self.prints) do at.x,at.y=at.place.x,at.place.y end end
    end
    yield()
  until angle==0
end

-- The prints end where the buttons of the lower screen begin.
local function alone(self,g)
  local art,sub=self.art,self.sub
  self:backdrop(g,self.main)
  if sub.panel then
    self.tag=self.tag or g.newQuad(56,38,136,11,256,192)
    self.plain=self.plain or g.newQuad(56,60,136,27,256,192)
    self:panel(g,sub,self.tag,110,154)
    self:panel(g,sub,self.plain,110,165)
  end
  self:swing(g,self.main)
  if sub.buttons then
    self:row(g,sub,{text=sub.buttons[1].text,anim=0,sheet="leave",x=8,y=172})
    art:with(sub.tint.extra,nil,digits,self,142,178)
  end
  self:front(g,self.main)
  self:dots(g,sub)
end

function Prints.run(self)
  local Menu=require("src.core.game4.recorder.Menu")
  local main,sub,p=self.main,self.sub,self.p
  self:effect(1401)
  Menu.away(self)
  self.points,self.fadeLevel=Profile.get(p,"frontier").points,16
  self.prints={}
  for i,place in ipairs(places) do
    place.got=p.vars[tostring(place.var)] or 0
    self.prints[i]={place=place,scale=.2,x=0,y=256}
  end
  sub.panel=68
  sub.buttons={{text=self:text(3),anim=0,sheet="leave",x=80,y=168}}
  sub.front=function() digits(self,88,72) end
  self:blend(sub,"rows",16)
  self:blend(sub,"extra",16)
  main.front=function(g) sprites(self,g) end
  self.alone=alone
  spin(self,false)
  repeat yield() until self:press(self.game.dualScreen and spots or own)
  self:effect(1402)
  if self.keyed then sub.cursor:hide() end
  spin(self,true)
  yield()
  self.prints,sub.front,sub.panel,sub.buttons=nil,nil,nil,nil
  sub.cursor:hide()
  self:wait(2)
  Menu.home(self)
end

return Prints
