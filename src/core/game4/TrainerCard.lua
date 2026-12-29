-- The Trainer Card (overlay_trainer_card_main.c, a/0/4/9): the card itself on
-- the lower screen, with a back side that can be signed, and the case with the
-- badges on the upper one.
local Actors=require("src.core.game4.Actors")
local Art=require("src.core.game4.UiArt")
local Graphics=require("src.import.gen5.Graphics")
local Profile=require("src.core.game4.Profile")
local Records=require("src.core.game4.Records")
local Screen=require("src.core.game4.mail.Screen")
local Signature=require("src.core.game4.Signature")
local Ui=require("src.core.game4.dressup.Ui")
local TrainerCard=Screen.class()
local g=love and love.graphics
local path,bank="a/0/4/9",727
local opened,flipped,closed=1684,1685,2368
local gameClear,allEvents,allPuzzles="2404","241","388"
local floor,min=math.floor,math.min
local yield,inside=coroutine.yield,Screen.inside

-- ------- what the card tells

local mythical={[151]=true,[251]=true,[385]=true,[386]=true,[489]=true,[490]=true,[491]=true,[492]=true,[493]=true}
-- FieldSystem_GetTrainerCardStars: the Hall of Fame, the National Pokédex
-- without the mythical ones, a hundred wins on end somewhere in the Battle
-- Frontier, a record in all events of the Pokéathlon, and the flag 388 that a
-- script sets.
function TrainerCard.stars(p)
  local stars,caught,flags=0,0,p.flags or {}
  if flags[gameClear] then stars=stars+1 end
  for id=1,493 do if p.caught and p.caught[tostring(id)] and not mythical[id] then caught=caught+1 end end
  if caught>=484 then stars=stars+1 end
  local best=Profile.get(p,"frontier").stats or {}
  for id=0,8,2 do
    if (best[tostring(id)] or 0)>=100 then
      stars=stars+1
      break
    end
  end
  if flags[allEvents] then stars=stars+1 end
  if flags[allPuzzles] then stars=stars+1 end
  return stars
end

local months={Jan=1,Feb=2,Mar=3,Apr=4,May=5,Jun=6,Jul=7,Aug=8,Sep=9,Oct=10,Nov=11,Dec=12}
local function dated(text,year,month,day)
  return text:message(bank,22,{"","",("%02d"):format(year%100),text:message(239,month-1),("%02d"):format(day)})
end
local function clock(text,id,hours,minutes) return text:message(bank,id,{tostring(hours),("%02d"):format(minutes)},true) end

-- The rows of both sides: {label,x,y,value,right edge of the value}.
function TrainerCard.rows(p,text)
  local function label(id) return text:message(bank,id) end
  local function number(id,value) return text:message(bank,id,{"","","","","",tostring(value)}) end
  local month,day,year=tostring(p.started):match("^(%a%a%a) (%d+), (%d+)$")
  local owned=0
  for _,caught in pairs(p.caught or {}) do if caught then owned=owned+1 end end
  local front={
    {label(0),16,24,("%05d"):format(p.trainerId or 0),112},
    {label(1),136,24,p.name,240},
    {label(2),16,48,number(19,p.money or 0),152},
    {label(4),16,104,tostring(min(999999999,Records.get(p,2))),152},
    {label(5),16,128},
    {label(6),16,144,months[month] and dated(text,tonumber(year),months[month],tonumber(day)) or p.started or label(12),240}}
  if p.dex then front[#front+1]={label(3),16,72,number(26,owned),152} end
  local function sum(...)
    local total=0
    for _,id in ipairs({...}) do total=total+Records.get(p,id) end
    return total
  end
  -- The first entry into the Hall of Fame. Saves from before the time was
  -- kept have at least the date of the oldest team.
  local first,when,at=Profile.get(p,"hallOfFame").teams[1],label(25),label(13)
  local y,m,d,rest=tostring(p.debut or first and first.date):match("^(%d+)-(%d+)-(%d+)(.*)$")
  if (p.flags or {})[gameClear] and tonumber(m) and tonumber(m)>=1 and tonumber(m)<=12 then
    when=dated(text,tonumber(y),tonumber(m),tonumber(d))
    local hours,minutes=rest:match("(%d+):(%d+)")
    if hours then at=clock(text,20,tonumber(hours),tonumber(minutes)) end
  end
  local back={
    {label(7),16,8,when,240},{nil,0,24,at,240},
    {label(8),16,48,number(27,min(999999,sum(33,26,21,25,92,20))),240},
    {label(9),16,64,tostring(min(9999,sum(22,27))),176},{label(23),128,64,tostring(min(9999,sum(23,28))),240},
    {label(24),192,64},
    {label(10),16,80,number(27,min(99999,sum(20,25))),240}}
  return front,back
end

-- ------- the run of it

local function time(self)
  local seconds=self.player.playtime or 0
  return clock(self.text,21,min(999,floor(seconds/3600)),floor(seconds/60)%60)
end

-- One frame in which the player may act, and the only ones that count for the
-- blinking colon.
local function idle(self)
  yield()
  if not self.back then
    if self.blink==0 then self.played,self.colon=time(self),true
    elseif self.blink==15 then self.colon=false end
  end
  self.blink=(self.blink+1)%30
end

-- The card is turned by squeezing it to nothing and drawing it out again.
-- The case is the third side with only one screen.
local function flip(self)
  self:effect(flipped)
  if self.above then
    self.above=nil
    return
  elseif self.back and not self.game.dualScreen then
    self.above,self.back,self.label=true,false,4
    self.played=time(self)
    return
  end
  local x,y,speed=4224,4224,8
  self.scale={x/4096,y/4096}
  yield()
  while true do
    x=x-2^(13-speed)
    if x<=0 then break end
    self.scale[1]=x/4096
    speed=math.max(1,speed-1)
    yield()
  end
  x,speed=36,1
  self.scale[1]=x/4096
  yield()
  self.back=not self.back
  yield()
  self.label=self.back and 2 or 4
  yield()
  while true do
    yield()
    speed=min(8,speed+1)
    x=x+2^(13-speed)
    if x>=4096 then break end
    self.scale[1]=x/4096
  end
  self.scale=nil
end

local function ask(self)
  self.pressed={3,self.tick}
  local text=self.text
  self:type(text:message(bank,17))
  self.bare=true
  local yes=self:ask(208,48)
  if yes and Signature.exists(self.player) then
    self:type(text:message(bank,18))
    yes=self:ask(208,48)
  end
  if not yes then self.message,self.bare,self.pressed=nil,nil,nil end
  return yes
end

-- Answers whether the player wants to sign the card.
local function look(self)
  self.front,self.rear=TrainerCard.rows(self.player,self.text)
  self.scale,self.message,self.bare,self.pressed,self.leaving=nil,nil,nil,nil,nil
  self.played,self.colon,self.blink,self.label=time(self),true,0,self.back and 2 or 4
  self:effect(opened)
  Ui.wipe(self,false,2)
  while true do
    idle(self)
    local touch,key=self.touch,self.key
    if touch and self.above or inside(touch,0,0,256,168) then flip(self)
    elseif inside(touch,191,168,65,24) or key=="x" or key=="escape" then
      self:effect(closed)
      self.leaving=self.tick
      return false
    elseif self.back and (inside(touch,0,168,113,24) or key=="z") then
      self:effect(Screen.select)
      if ask(self) then return true end
    elseif key=="left" or key=="right" then flip(self) end
  end
end

function TrainerCard:run()
  -- The music goes down as long as the card is out.
  local audio=self.audio
  if audio and audio.fadeMusic then audio:fadeMusic(42,0) end
  while look(self) do
    Ui.wipe(self,true,1)
    if audio and audio.fadeMusic then audio:fadeMusic(127,0) end
    Signature.open(self.game)
    repeat yield() until self.game.pc==self
    if audio and audio.fadeMusic then audio:fadeMusic(42,0) end
    self.back=true
  end
  Ui.wipe(self,true,1)
  if audio and audio.fadeMusic then audio:fadeMusic(127,0) end
end

-- Covers the start menu until it is put away.
function TrainerCard.open(game,done) return Screen.open(TrainerCard,game,{back=false},done) end

-- ------- drawing

-- The stars choose the colours of the card: rows 1 to 8 and 15 lie over the
-- plain ones (TrainerCardMain_LoadCardColorPalette).
function TrainerCard.palette(cart,p)
  local base,tint=Art.member(cart,path,0),Art.member(cart,path,p.dex and TrainerCard.stars(p) or 6)
  return base:sub(1,72)..tint:sub(73,328)..base:sub(329,520)..tint:sub(521)
end

local function build(self)
  local p,cart=self.player,self.cart
  local pal=TrainerCard.palette(cart,p)
  local colors=Graphics.nclr(pal).colors
  local function color(i) local c=colors[i+1] return {c.r/255,c.g/255,c.b/255} end
  local function part(tiles,map,opts) return Art.screen(cart,path,tiles,map,pal,opts) end
  return {ink={color=color(241),shadow=color(242)},label={color=color(245),shadow=color(244)},signed=color(1),
    front=part(41,47),back=part(41,48),portrait=part(44,p.sprite==Actors.male and 54 or 55),
    ground=part(42,49,{opaque=true,height=256})}
end

-- The case, where a whole region's badges bring out its plate. It comes from
-- a map of 14x9 tiles that holds both.
local function case(cart,kanto,badges)
  local map=Art.member(cart,path,kanto and 52 or 51)
  local row,from
  if not kanto and badges[1]==8 then row,from=7,0 elseif badges[1]+badges[2]==16 then row,from=14,7 end
  if row then
    local plate=Art.member(cart,path,53)
    for y=0,8 do
      local at,source=36+64*(row+y),36+28*y+2*from
      map=map:sub(1,at)..plate:sub(source+1,source+14)..map:sub(at+15)
    end
  end
  return Art.screen(cart,path,43,map,28)
end

local function ground(self,image)
  local at=floor(self.tick/2)%128
  for x=at-256,at,256 do for y=at-256,at,256 do g.draw(image,x,y) end end
end

local function drawRows(rows,font,ink)
  local right={color=ink.color,shadow=ink.shadow,align="right"}
  for _,row in ipairs(rows) do
    if row[1] then font:draw(row[1],row[2],row[3],ink) end
    if row[4] then font:draw(row[4],row[5],row[3],right) end
  end
end

local buttons={path=path,tiles=45,cells=56,anims=57,colors=29}
function TrainerCard:drawLower()
  local card=self:picture("card",function() return build(self) end)
  ground(self,card.ground)
  g.push()
  if self.scale then
    g.translate(128,96)
    g.scale(self.scale[1],self.scale[2])
    g.translate(-128,-96)
  end
  g.draw(self.back and card.back or card.front)
  local font=self:font(0)
  if self.back then
    drawRows(self.rear,font,card.ink)
    if self.label==2 then Signature.stamp(self,32,96,card.signed) end
  else
    if self.label==4 then g.draw(card.portrait) end
    drawRows(self.front,font,card.ink)
    font:draw(self.played,240,128,{color=card.ink.color,shadow=card.ink.shadow,align="right"})
    if self.colon then font:draw(self.text:message(bank,11),221,128,card.ink) end
  end
  g.pop()
  if not self.bare then
    local pressed,leaving=self.pressed,self.leaving
    self:sprite(buttons,pressed and 3 or self.label,0,168,self.tick-(pressed and pressed[2] or 0))
    self:sprite(buttons,leaving and 1 or 0,192,168,self.tick-(leaving or 0))
    local bold=self:font(4)
    if self.label==2 then
      local sign=self.text:message(bank,16)
      bold:draw(sign,8+floor((96-bold:width(sign))/2),172,card.label)
    else font:draw(self.text:message(bank,15),8,172,card.label) end
    local cancel=self.text:message(bank,14)
    bold:draw(cancel,200+floor((48-bold:width(cancel))/2),172,card.label)
  end
  g.push()
  g.translate(0,-144)
  local colors=self:colors("a/0/1/6",7)
  self:drawMessage(4,{color=colors[1],shadow=colors[2]})
  g.pop()
  self:drawPrompt()
  Ui.curtain(self,2)
end

local badges={path=path,tiles=46,cells=58,anims=59,colors=30,stride=4}
function TrainerCard:drawUpper()
  local p=self.player
  local kanto=(p.flags or {})[gameClear]==true
  ground(self,self:picture("sky",Art.screen,path,43,50,28,{opaque=true,height=256}))
  local count={0,0}
  for id=0,15 do
    if Profile.hasBadge(p,id) then count[id<8 and 1 or 2]=count[id<8 and 1 or 2]+1 end
  end
  g.draw(self:picture("case",case,kanto,count))
  for id=0,kanto and 15 or 7 do
    if Profile.hasBadge(p,id) then
      self:sprite(badges,id,96+48*(id%4),({48,88,136,176})[floor(id/4)+1]+(kanto and 0 or 40))
    end
  end
  Ui.curtain(self,1)
end

return TrainerCard
