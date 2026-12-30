-- What the upper screen says about a video: who fought it, where, the twelve
-- Pokémon, or the profile of its owner (vs_recorder_screen.c).
local Geonet = require("src.core.game4.field.Geonet")
local Chat = require("src.core.game4.field.Chat")
local Mail = require("src.core.game4.Mail")
local Recording = require("src.core.game4.battle.Recording")
local Widgets = require("src.core.game4.battle.Widgets")
local Info = {}
local months,countries=239,798

-- Where the Pokémon stand, six against six or four times three.
local rows={{},{}}
for i=0,5 do
  rows[1][i+1],rows[1][i+7]={88+24*i,104},{24+24*i,152}
  rows[2][i+1]=i<3 and {24+24*i,136} or {40+24*(i-3),160}
  rows[2][i+7]=i<3 and {144+24*i,136} or {160+24*(i-3),160}
end

local function number(n) return ("%05d"):format(n) end

local function cast(subject)
  if subject.video then return Recording.cast(subject.video) end
  local out,half={},subject.four and 3 or 6
  for side,mons in ipairs(subject.cast) do
    for i=1,half do out[(side-1)*half+i]=mons[i] or false end
  end
  return out,subject.four
end

-- The background, the text and the sprites of a video.
function Info.video(self,subject)
  local main,video=self.main,subject.video or subject
  local cast,four=cast(subject)
  main.panel=four and 81 or 82
  local streak=video.streak
  local owner,type=self:text(7,subject.name),self:text(132+video.type)
  local count,word=streak>0 and self:text(9,tostring(streak)),self:text(10)
  -- Only what was sent by Wi-Fi gets a number.
  local id=subject.number
  if id then id=self:text(11,id:sub(1,2),id:sub(3,7),id:sub(8,12)) else id=self:text(11,"00",number(0),number(0)) end
  main.lines={function(art)
    art:middle(owner,32,32,192)
    art:write(type,32,48,15,13)
    if count then
      art:middle(count,32,88,40)
      art:middle(word,32,104,40)
    end
    art:middle(id,32,168,192)
  end}
  local shown={}
  local half=four and 3 or 6
  for first=1,12,half do
    local at=first
    for i=first,first+half-1 do
      if cast[i] then
        local spot=rows[four and 2 or 1][at]
        shown[#shown+1],at={mon=cast[i],x=spot[1]-8,y=spot[2]-28},at+1
      end
    end
  end
  self.icons=self.icons or Widgets.new(self.cart)
  main.front=function() for i=#shown,1,-1 do self.icons:icon(shown[i].mon,shown[i].x,shown[i].y,0) end end
end

-- Regards, until the player writes something else at the Global Terminal.
function Info.greeting(p) return p.greeting or {bank=4,number=0,words={Mail.greetings+99}} end

-- What goes with everything that is sent.
function Info.card(p)
  local mon,card=p.favourite,{greeting=Info.greeting(p)}
  if mon and mon.species>0 and not mon.egg then card.favourite={species=mon.species,form=mon.form or 0} end
  return card
end

function Info.profile(self,subject)
  local main,p,text=self.main,self.p,self.game.dialogue
  if not subject.mine then
    local card=subject.profile or {}
    p={sprite=subject.sprite,favourite=card.favourite,greeting=card.greeting}
  end
  main.panel=80
  local place,region=self:text(21),nil
  if p.geonet and Geonet.valid(self.cart,p.geonet) and p.geonet.country~=0 then
    place=text:message(countries,p.geonet.country,nil,true)
    local all=self.cart.geonet and self.cart.geonet[p.geonet.country]
    region=all and p.geonet.region~=0 and text:message(all.bank,p.geonet.region,nil,true)
  end
  -- The month is the one in the DS's own settings.
  local name,month=self:text(13,subject.name),self:text(15,text:message(months,0,nil,true))
  local where,quote,line=self:text(16),self:text(17),Chat.text(self.game,Info.greeting(p))
  main.lines={function(art)
    art:middle(name,32,32,192)
    art:middle(month,128,64,104)
    art:middle(where,32,88,88)
    art:write(place,32,104,15,13)
    if region then art:write(region,36,120,15,13) end
    art:middle(quote,32,136,88)
    art:write(line,32,152,15,13)
  end}
  local mon=p.favourite
  local face=p.sprite==97
  self.icons=self.icons or Widgets.new(self.cart)
  main.front=function()
    self.art:person(face and 16 or 14,face and 15 or 13).draw(1,0,40,60,0)
    if mon and mon.species>0 then self.icons:icon(mon,60,44,0) end
  end
end

return Info
