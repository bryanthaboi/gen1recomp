-- Oak's speech and the two optional guides. Original picture layers,
-- timings and messages are in
-- oaks_speech.c, oaks_speech_obj.c and message bank 219.
local Actors = require("src.core.game4.Actors")
local Art = require("src.core.game4.UiArt")
local Font = require("src.core.game4.Font")
local Animation = require("src.import.gen5.Animation")
local Graphics = require("src.import.gen5.Graphics")
local Input = require("src.core.Input")
local TextSpeed = require("src.core.game4.TextSpeed")
local Movement = require("src.core.game4.field.Movement")
local State = require("src.core.game4.State")
local DSSpeech = require("src.mods.DSSpeech")
local Intro = {}
Intro.__index = Intro
local path = "a/1/2/0"
local white = {1,1,1}
local text = {color=white,shadow={10/31,11/31,10/31}}
local guides = {{9,10,11,12,23,13,14,15,16,17,26},{28,29,30,31,32,33}}
local layouts = {[14]=5,[16]=6,[17]=7}
local floor = math.floor
-- OakSpeech_DoMainTask advances these effects independently of the text
-- printer. Count main-loop updates (two VBlanks), including the 48-frame NANR.
local slide, flash, release = 26, 30, 34
local land = release + 48
local cry = land + 16
local returnSlide = 16 + 30
local speechStart = {[6]=16,[34]=slide,[35]=cry+40,[36]=returnSlide+slide}
local shrinkStart = 6 + 30
local shrinkFade = shrinkStart + 4*9

function Intro.greeting(hour)
  if hour < 4 then return 5 end
  if hour < 11 then return 1 end
  if hour < 16 then return 2 end
  if hour < 19 then return 3 end
  return 4
end

local function setMode(self,mode,index)
  local title = self.title
  title.mode,title.index,title.since = mode,index or 1,self.game.time
end

local function message(self,id,layout)
  return assert(self.game.dialogue:message(219,id,self.name,layout))
end

function Intro.new(game,title)
  local self = setmetatable({game=game,title=title,images={}},Intro)
  self.opened=game.time
  game.audio:play(1009)
  setMode(self,"tutorial")
  return self
end

-- A line scroll retains the preceding bottom line. A new page clears
-- both lines. The final explicit page terminator adds no blank page.
local function paginate(self,id)
  local pages,typed,lines,kept = {},{},{},0
  local function push()
    pages[#pages+1],typed[#typed+1]=table.concat(lines,"\n"),kept
    kept=0
  end
  local whole = message(self,id,true)
  local raw = whole:gsub("[\r\n\f]+$","")
  for line,control in (raw.."\r"):gmatch("([^\r\n\f]*)([\r\n\f])") do
    for _,part in ipairs(self.game.hud.font:wrap(line,216)) do
      if #lines==2 then push();lines={} end
      lines[#lines+1]=part
    end
    if control~="\n" then
      push()
      lines=control=="\f" and {lines[#lines]} or {}
      kept=lines[1] and #lines[1]+1 or 0
    end
  end
  return pages,whole~=raw,typed
end

local function print(self,text,shown)
  self.line,self.shown,self.idle=text,shown or 0,nil
end

function Intro:isPrinting()
  return self.line~=nil and self.shown<#self.line
end

local function printed(self)
  local count=math.min(#self.line,floor(self.shown))
  while count>0 and (self.line:byte(count+1) or 0)>=128 and self.line:byte(count+1)<192 do count=count-1 end
  return self.line:sub(1,count)
end

local function speak(self,id)
  setMode(self,"oak")
  self.pages,self.waits,self.typed = paginate(self,id)
  self.page,self.id = 1,id
  if id<=5 then self.speech=DSSpeech.start(self.game) end
  if self.speech then self.speech:step(id,table.concat(self.pages,"\f")) end
  print(self,self.pages[1])
  self.ballSound,self.cry,self.naming = nil,nil,nil
  if id==6 then self.game.audio:play(1010) end
end

function Intro:lastPage(id)
  local pages=paginate(self,id)
  return pages[#pages]
end

function Intro:ask(id)
  print(self,self:lastPage(id))
  if not self.game.dualScreen then self.shown=math.huge end
end

-- src/oaks_speech.c:1899 and 1974
local fade=6
local function turn(self,middle,done)
  if not self.game.dualScreen then
    middle()
    return done()
  end
  self.turning={at=self.game.time,middle=middle,done=done}
end

function Intro.shade(tick)
  if tick<=fade then return tick/fade end
  return math.min(1,math.max(0,(2*fade+1-tick)/fade))
end

local function turningTick(self)
  return floor((self.game.time-self.turning.at)*Movement.rate+1e-6)
end

local function turned(self)
  local turning,tick=self.turning,turningTick(self)
  if turning.middle and tick>fade then
    turning.middle()
    turning.middle=nil
  end
  if tick>2*fade+1 then
    self.turning=nil
    turning.done()
  end
end

local function leave(self,id)
  self.line=nil
  turn(self,function()
    setMode(self,"oak")
    self.id=id
  end,function() speak(self,id) end)
end

-- src/oaks_speech.c:1974
function Intro:askAgain()
  leave(self,37)
end

function Intro:askName(sprite)
  self.sprite=sprite
  if self.speech then self.speech:answer("gender",sprite==Actors.female and 1 or 0) end
  speak(self,40)
end

function Intro:confirmName()
  if self.speech then self.speech:answer("name",self.name) end
  leave(self,43) -- src/oaks_speech.c:2065
end

local function finish(self)
  local name,gender=self.name,nil
  if self.speech then name,gender=self.speech:finish() end
  local sprite=gender and (gender==1 and Actors.female or Actors.male) or self.sprite
  self.game.title=nil
  self.game:newGame(sprite,name)
end

local function frames(self)
  return floor((self.game.time-self.title.since)*Movement.rate+1e-6)
end

-- src/oaks_speech.c:1897 and 2004
local function unattended(self,tick)
  if self:isPrinting() or self.waits or self.page<#self.pages then return end
  self.idle=self.idle or tick
  if self.id==37 then turn(self,function() setMode(self,"trainer",self.title.trainer) end,function() end)
  elseif self.id==40 and tick-self.idle>=40 and not self.naming and not self.game.namingScreen then
    self.naming=true
    self.game:naming("player",{sprite=self.sprite},function(name)
      self.naming=nil
      self.name,self.named = name,true
      setMode(self,"confirmName")
      local id = self.title.trainer==1 and 41 or 42
      self.title.nameQuestion = message(self,id)
      self:ask(id)
    end)
  end
end

function Intro:update()
  local tick,now = frames(self),self.game.time
  local dt = now-(self.clock or now)
  self.clock = now
  if self.turning then return turned(self) end
  if self:isPrinting() and (self.title.mode~="oak" or tick>=(speechStart[self.id] or 0)) then
    self.shown=self.shown+dt*(Input:isDown("b") and 180 or TextSpeed())
  end
  if self.title.mode=="shrink" then
    if tick>=shrinkStart and not self.shrinkSound then
      self.shrinkSound=true
      self.game:effect(2328)
    end
    if tick>=shrinkFade+6 then finish(self) end
  elseif self.title.mode=="oak" and self.id==35 then
    if tick>=flash and not self.ballSound then
      self.ballSound=true
      self.game:effect(1798)
    end
    if tick>=cry and not self.cry then
      self.cry=true
      self.game.audio:cry(183)
    end
  end
  if self.title.mode=="oak" then unattended(self,tick) end
end

local function advance(self)
  local id = self.id
  if self.page<#self.pages then
    self.page=self.page+1
    print(self,self.pages[self.page],self.typed[self.page])
  elseif id<=5 then speak(self,6)
  elseif id==6 then speak(self,34)
  elseif id==34 then speak(self,35)
  elseif id==35 then
    self.fadeFrom=frames(self)
    speak(self,36)
  elseif id==36 then speak(self,37)
  elseif id==43 then setMode(self,"shrink") end
end

function Intro:action(key)
  local mode,choice = self.title.mode,self.title.index
  local ok,back = key=="z",key=="x" or key=="escape"
  if mode=="tutorial" or mode=="understood" then
    local count = mode=="tutorial" and 3 or 2
    if key=="up" or key=="down" then
      self.title.index=(choice-1+(key=="up" and -1 or 1))%count+1
    elseif key=="escape" and mode=="tutorial" then
      State.close(self.game)
      setMode(self,self.title.save and "menu" or "title",self.title.save and 2 or 1)
      self.game.audio:play("title")
    elseif mode=="understood" and (back or ok) then
      self.step=1
      setMode(self,ok and choice==1 and "tutorial" or "guide")
    elseif mode=="tutorial" and (key=="x" or ok and choice==3) then -- src/oaks_speech.c:1317
      speak(self,Intro.greeting(os.date("*t").hour))
    elseif ok then
      self.guide,self.step=choice,1
      setMode(self,"guide")
    else return end
  elseif mode=="guide" then
    if key=="escape" then setMode(self,"tutorial",self.guide)
    elseif not ok and key~="x" then return -- src/oaks_speech.c:1041
    else
      self.step=self.step+1
      local nextId=guides[self.guide][self.step]
      if not nextId then setMode(self,"tutorial")
      elseif nextId==26 then setMode(self,"understood") end
    end
  elseif mode=="oak" and (ok or back) then
    if frames(self)<(speechStart[self.id] or 0) then return end
    if self:isPrinting() then self.shown=math.huge return end
    if self.page==#self.pages and not self.waits then return end
    advance(self)
  else return end
  self.game:effect(1500)
end

local function topicLayout(self)
  if self.game.dualScreen then return 32,56 end
  return 63,46
end

function Intro:pointer(x,y)
  local mode = self.title.mode
  if mode=="tutorial" then
    local first,gap=topicLayout(self)
    -- The label starts eight pixels above the center of the button.
    local offset=y-(first+8-16)
    if x<46 or x>=218 or offset<0 or offset>=gap*2+32 or offset%gap>=32 then return end
    self.title.index=floor(offset/gap)+1
  elseif mode=="understood" then
    if x<208 or y<80 or y>=144 then return end
    self.title.index=y<112 and 1 or 2
  end
  self:action("z")
end

local function screen(self,tiles,map,pal)
  -- src/oaks_speech.c:1165
  if self.game.version=="soulsilver" and (pal==1 or pal==30) then pal=pal+1 end
  if not self.images[tiles] then self.images[tiles]={} end
  local images = self.images[tiles]
  if not images[map] then images[map]=Art.screen(self.game.cart,path,tiles,map,pal) end
  return images[map]
end

-- src/oaks_speech.c:1179 and 1780
local function backdrop(self)
  love.graphics.draw(screen(self,0,self.named and 4 or 3,1),0,0)
end

-- src/oaks_speech.c:775
local function marks(self)
  self.game.hud:focusIndicator(floor((self.game.time-self.opened)*Movement.rate))
end

function Intro:drawQuestion()
  backdrop(self)
  love.graphics.draw(screen(self,10,9,11))
  if not self.line then return end
  self.game.hud:message(printed(self),0)
  if not self:isPrinting() then marks(self) end
end

function Intro:drawTurning()
  if not self.turning or not self.game.dualScreen then return end
  self.game:screen(2)
  love.graphics.setColor(0,0,0,Intro.shade(turningTick(self)))
  love.graphics.rectangle("fill",0,0,256,192)
end

-- src/oaks_speech.c:1021
local function topicInk(self)
  if not self.ink then
    local c=Graphics.nclr(self.game.cart:member("a/0/1/6",7)).colors[3]
    self.ink={color=white,shadow={c.r/255,c.g/255,c.b/255}}
    self.centered={color=white,shadow=self.ink.shadow,align="center"}
  end
  return self.ink
end

-- src/oaks_speech.c:1141
function Intro:drawLabel(label,left,width,y)
  self.bold=self.bold or Font.new(self.game.cart,4)
  self.bold:draw(label,left+floor((width-self.title.font:width(label))/2),y,text)
end

local function drawTopics(self)
  local g = love.graphics
  local ink=topicInk(self)
  local first,gap=topicLayout(self)
  local intro=message(self,7,true)
  if self.game.dualScreen then
    g.draw(screen(self,0,4,1))
    self.title.font:draw(intro,32,48,ink)
    self.game:screen(2)
    g.setColor(white)
  end
  g.draw(screen(self,32,44,30),0,0)
  if not self.game.dualScreen then
    self.title.font:draw(intro:match("^[^\n]+\n[^\n]+").."\nTouch a topic to learn more.",128,0,self.centered)
  end
  self.buttons=self.buttons or g.newQuad(40,12,184,44,256,192)
  for i=0,2 do
    local y=first+i*gap
    g.setColor(white)
    g.draw(screen(self,37,47,33),self.buttons,40,y-20)
    if i+1==self.title.index then g.draw(screen(self,42,49,30),0,y-32) end -- src/oaks_speech.c:1173 and 1267
    self:drawLabel(message(self,i+44),56,144,y)
  end
end

local function touchScreen(self)
  self.game:screen(2)
  love.graphics.setColor(white)
  love.graphics.draw(screen(self,32,44,30))
end

local function nextButton(self)
  self.nextButton = self.nextButton or Art.cell(self.game.cart,path,60,61,0,59)
  self.nextButton(256,192)
  self.bold:draw(message(self,60),192,160,text)
end

local function drawGuide(self)
  local g = love.graphics
  local id = guides[self.guide][self.step]
  g.draw(screen(self,0,self.guide==2 and 8 or layouts[id] or 4,1),0,0)
  if self.title.mode=="understood" then
    self.game.hud:message(message(self,26),0)
    if self.game.dualScreen then touchScreen(self) end
    self.game.hud:yesNo(self.title.index==2)
    return
  end
  local info = message(self,id,true)
  local _,n = info:gsub("\n","")
  local left = layouts[id] and 64 or 32
  local top = math.min(96-8*(n+1),148-16*(n+1))
  self.title.font:draw(info,left,top,self.guide==1 and topicInk(self) or nil)
  if self.game.dualScreen then touchScreen(self) end
  nextButton(self)
end

local function overlay(shade,alpha)
  if alpha<=0 then return end
  local g=love.graphics
  g.setColor(shade,shade,shade,math.min(1,alpha))
  g.rectangle("fill",0,0,256,192)
  g.setColor(white)
end

local function marill(self,tick,opacity)
  local g,cart = love.graphics,self.game.cart
  if not self.animation then
    self.animation=assert(Animation.nanr(Art.member(cart,path,66)))
    self.sprites={}
    for i=0,2 do self.sprites[i]=Art.cell(cart,path,64,65,i,63) end
    -- The DS applies maximum brightness to the sprite alone until it
    -- lands. Preserve its transparency and whiten only the first palette.
    local pal=Art.member(cart,path,63)
    local bright=pal:sub(1,40)..string.rep("\255\127",16)..pal:sub(73)
    self.silhouette=Art.cell(cart,path,64,65,0,bright)
  end
  local sequence = tick<release and 3 or tick<cry and 1 or 2
  local t = tick-(sequence==2 and cry or sequence==1 and release or 0)
  local f = Animation.frame(self.animation,sequence,t)
  g.push("all")
  g.translate(160+f.translate_x,80+f.translate_y)
  g.scale(f.scale_x/4096,f.scale_y/4096)
  g.setColor(1,1,1,opacity or 1)
  self.sprites[f.cell_id](0,0)
  if sequence==1 then
    g.setColor(1,1,1,math.min(1,(cry-tick)/(cry-land)))
    self.silhouette(0,0)
  end
  g.pop()
  if tick>=flash and tick<release then overlay(1,(release-tick)/(release-flash)) end
end

local function drawSpeech(self,tick)
  local g,id = love.graphics,self.id
  if id<=5 then
    g.setColor(0,0,0)
    g.rectangle("fill",0,0,256,192)
    g.setColor(white)
  else
    backdrop(self)
    local offset = id==34 and math.min(slide,tick)*2 or id==35 and 52
      or id==36 and math.max(0,52-math.max(0,tick-returnSlide)*2) or 0
    g.draw(screen(self,10,9,11),offset,0)
    if id==6 then overlay(0,1-tick/16)
    elseif id==35 then marill(self,tick)
    elseif id==36 and tick<16 then
      marill(self,self.fadeFrom+tick,1-tick/16)
    end
    if tick<(speechStart[id] or 0) then return end
  end
  if not self.line then return end
  self.game.hud:message(printed(self),0)
  if self:isPrinting() then return end
  if self.waits or self.page<#self.pages then self.game.hud:arrow(tick/30,0)
  elseif id==37 then marks(self) end
end

local function drawShrink(self,tick)
  local g = love.graphics
  local male = self.sprite==Actors.male
  if tick<6 then
    drawSpeech(self,tick)
    overlay(0,tick/6)
    return
  end
  local stage = tick<shrinkStart and 0 or math.min(4,1+floor((tick-shrinkStart)/9))
  local tiles = stage==0 and (male and 12 or 17) or (male and 21 or 25)+stage
  backdrop(self)
  g.draw(screen(self,tiles,9,male and 16 or 21),0,0)
  overlay(0,math.max(1-(tick-6)/6,(tick-shrinkFade)/6))
end

function Intro:draw()
  local mode = self.title.mode
  self.bold=self.bold or Font.new(self.game.cart,4)
  if mode=="tutorial" then drawTopics(self)
  elseif mode=="guide" or mode=="understood" then drawGuide(self)
  elseif mode=="oak" then
    drawSpeech(self,frames(self))
    if self.game.dualScreen and self.id~=40 then
      touchScreen(self)
      if self.line and frames(self)>=(speechStart[self.id] or 0) then nextButton(self) end
    end
  elseif mode=="shrink" then drawShrink(self,frames(self)) end
end

return Intro
