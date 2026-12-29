-- The records of the five places (frontier_records_app.c) and those of the
-- Wi-Fi rooms (battle_room_results.c). The Hall's are asked for by letter
-- and species first. All of it is on the touch screen.
local Art = require("src.core.game4.UiArt")
local Binary = require("src.import.gen5.Binary")
local Dialogue = require("src.core.game4.Dialogue")
local Font = require("src.core.game4.Font")
local Page = require("src.core.game4.frontier.Page")
local Save = require("src.core.game4.frontier.Save")
local Sound = require("src.core.game4.field.Sound")
local Widgets = require("src.core.game4.battle.Widgets")
local Wifi = require("src.core.game4.frontier.Wifi")
local Board = {}
Board.__index = Board
local floor = math.floor
local rooms, props, entries = "a/1/8/3", "a/1/8/4", "a/1/1/8"
local decide, refused, flip = 1501, 1522, 1504
local TOWER, FACTORY, CASTLE, HALL, ARCADE = 1, 2, 4, 5, 6
local LETTERS, PER_PAGE = 26, 8

-- mode is 0 single, 1 double, 2 with a partner. place is the script's number.
function Board.open(game,mode,place,species,done)
  local self=Page.open(Board,game,{mode=mode,place=place,species=species,text=Dialogue.new(game.cart)},done)
  self:fade(false,3)
  self.state=place==HALL and "letters" or "records"
  self.letter,self.at,self.page=0,0,0
  if place==HALL then
    self.groups={}
    for letter=0,LETTERS-1 do
      local list,r={},Binary.reader(game.cart:member("a/0/7/4",letter+18))
      for at=0,r.size-2,2 do
        if Save.species(self.p,mode,r.u16(at))>0 then list[#list+1]=r.u16(at) end
      end
      self.groups[letter]=list
    end
  end
  return self
end

-- What the Wi-Fi rooms remember of the player.
function Board.results(game,done)
  local self=Page.open(Board,game,{wifi=true,state="records",text=Dialogue.new(game.cart)},done)
  self:fade(false,1)
  return self
end

-- The ones who won all of a room's battles, as they were last looked up. Where
-- they live isn't known, so every home is an unregistered one.
function Board.leaders(game,done)
  local self=Page.open(Board,game,{wifi=true,pair=true,state="leaders",at=0,page=0,list=Wifi.of(game.player).leaders,
    text=Dialogue.new(game.cart)},done)
  self:fade(false,1)
  return self
end

-- ------- input

local function effect(self,id) Sound.effect(self,id) end
local function flash(self,what,next) self.flash={what=what,next=next,time=0} end
local function last(self) return floor((#self.groups[self.letter]-1)/PER_PAGE) end

-- Where the D-pad leads. The return button goes back to where one came from.
local function letterStep(at,key)
  local row,col=floor(at/7),at%7
  if at==LETTERS then return nil end
  if key=="left" then return col>0 and at-1 or at end
  if key=="right" then return col<6 and at<LETTERS-1 and at+1 or at end
  if key=="up" then return row>0 and at-7 or at end
  return at+7<LETTERS and at+7 or LETTERS
end
local function speciesStep(at,key)
  if key=="left" then return at-at%2 elseif key=="right" then return at-at%2+1 end
  if key=="up" then return at>1 and at-2 or at end
  return at<6 and at+2 or PER_PAGE
end

-- Answers the button that was chosen, "cancel" or nil.
local function grid(self,keys,button,step,exit,hit)
  if keys.touch then
    for i=0,exit-1 do if hit(i,keys.touch) then self[button]=i return i end end
    if Page.within(keys.touch,193,164,254,187) then self[button]=exit return "cancel" end
    return
  end
  for _,key in ipairs({"up","down","left","right"}) do
    if keys[key] then
      local at=self[button]
      local to
      if at==exit then to=key=="up" and (self.from or exit-1) or at
      else to=step(at,key) end
      if to==at then return nil,key end
      self.from=to==exit and at or nil
      self[button]=to
      effect(self,Sound.select)
      return
    end
  end
  if keys.a then return self[button]==exit and "cancel" or self[button] end
  if keys.b then return "cancel" end
end

local function letterAt(i,at)
  local x,y=24+i%7*32,40+floor(i/7)*32
  return Page.within(at,x,y,x+15,y+15)
end
local function speciesAt(i,at)
  local x,y=i%2==0 and 40 or 144,32+floor(i/2)*32
  return Page.within(at,x,y,x+87,y+31)
end

local function turn(self,by) self.page=(self.page+by)%(last(self)+1) end

local states={}
local NAMES,SHEETS=12,3
-- src/application/battle_room_results.c:551
function states.leaders(self,keys)
  local function sheet(by,sound)
    self.page=(self.page+by)%SHEETS
    effect(self,sound)
    flash(self,by<0 and "back" or "ahead")
  end
  local function leave()
    effect(self,decide)
    flash(self,"return","exit")
  end
  if keys.touch then
    for i=0,NAMES-1 do
      local x,y=21+i%3*72,56+floor(i/3)*24
      if Page.within(keys.touch,x,y,x+69,y+15) then
        self.at=i
        return effect(self,Sound.select)
      end
    end
    if Page.within(keys.touch,193,164,254,187) then self.at=NAMES return leave() end
    for i=0,1 do
      if Page.within(keys.touch,18+i*32,162,45+i*32,189) then return sheet(i*2-1,flip) end
    end
    return
  end
  if keys.b or keys.a and self.at==NAMES then return leave() end
  local at,to=self.at,nil
  if at==NAMES then to=keys.up and (self.from or NAMES-1)
  elseif keys.up then to=at>=3 and at-3
  elseif keys.down then
    to=at+3<NAMES and at+3 or NAMES
    if to==NAMES then self.from=at end
  elseif keys.left or keys.right then
    local column=at%3+(keys.right and 1 or -1)
    self.at=at-at%3+column%3
    if column~=column%3 then return sheet(keys.right and 1 or -1,Sound.select) end
    return effect(self,Sound.select)
  end
  if to then
    self.at=to
    effect(self,Sound.select)
  end
end
function states.records(self,keys)
  if keys.a or keys.b or Page.within(keys.touch,193,164,254,187) then
    effect(self,decide)
    flash(self,"return",self.place==HALL and "species" or "exit")
  end
end
function states.letters(self,keys)
  local pick=grid(self,keys,"letter",letterStep,LETTERS,letterAt)
  if pick=="cancel" then
    effect(self,decide)
    return flash(self,"return","exit")
  elseif not pick then return end
  if #self.groups[pick]==0 then return effect(self,refused) end
  effect(self,decide)
  self.at,self.page=0,0
  flash(self,"letter","species")
end
function states.species(self,keys)
  local pick,edge=grid(self,keys,"at",speciesStep,PER_PAGE,speciesAt)
  if pick=="cancel" then
    effect(self,decide)
    return flash(self,"return","letters")
  elseif pick then
    local species=self.groups[self.letter][self.page*PER_PAGE+pick+1]
    if not species then return effect(self,refused) end
    self.species=species
    effect(self,decide)
    return flash(self,"species","records")
  end
  if last(self)==0 then return end
  if edge=="left" or edge=="right" then
    turn(self,edge=="left" and -1 or 1)
    effect(self,Sound.select)
  end
  for i=0,1 do
    if Page.within(keys.touch,18+i*32,162,45+i*32,189) then
      effect(self,flip)
      flash(self,i==0 and "back" or "ahead")
      self.flash.turn=i==0 and -1 or 1
    end
  end
end

function Board:frame(keys)
  if self.leaving then
    if not self.fading then self:close() end
    return
  end
  local lit=self.flash
  if lit then
    lit.time=lit.time+1
    if lit.time<7 then return end
    self.flash=nil
    if lit.turn then turn(self,lit.turn) end
    if lit.next=="exit" then
      self.leaving=true
      self:fade(true,1)
    elseif lit.next then self.state=lit.next end
    if self.state=="letters" and self.letter==LETTERS then self.letter=0 end
    return
  end
  if not self.fading then states[self.state](self,keys) end
end

-- ------- drawing

local places={
  [TOWER]={title=21,streak=function(mode) return 2*mode+1 end,best=function(mode) return 2*mode end},
  [FACTORY]={title=22},[CASTLE]={title=23},[HALL]={title=24},[ARCADE]={title=25},
}

-- One line of a page: message, column and row of its window, x within it,
-- how it is aligned and a number.
local function write(self,id,col,row,x,align,value,color)
  local text=type(id)=="string" and id or self.text:message(self.wifi and 28 or 19,id,value and {value})
  self.fonts.regular:draw(text,col*8+x,row*8,{align=align,color=self.ink[color or 1],shadow=self.ink[2]})
end
local function digits(value) return ("%4d"):format(value) end

local function going(on) return on and 30 or 29 end

local function records(self)
  local p,mode,place=self.p,self.mode,places[self.place] or places[ARCADE]
  local function stat(id) return digits(Save.stat(p,id)) end
  local function streak(row,label,id,value,width)
    write(self,label,2,row,0)
    write(self,id,2,row,112,"center",value)
  end
  write(self,place.title,2,1,0,nil,nil,15)
  write(self,26+math.min(mode,2),2,1,224,"right",nil,15)
  if self.place==TOWER then
    if mode<=1 then
      streak(7,going(Save.flag(p,8+mode)),50,stat(2*mode+1))
      streak(10,43,50,stat(2*mode))
    else
      write(self,44,2,4,0)
      streak(7,going(Save.flag(p,8+mode)),50,stat(2*mode+1))
      streak(9,43,50,stat(2*mode))
      write(self,45,2,12,0)
      streak(15,going(Save.flag(p,11)),50,stat(7))
      streak(17,43,50,stat(6))
    end
  elseif self.place==FACTORY or self.place==FACTORY+1 then
    for level=0,1 do
      local y,base=level*8,10+mode*8+level*4
      write(self,46+level,2,4+y,0)
      write(self,48,2,4+y,224,"right")
      streak(7+y,going(Save.going(p,"factory",level*4+mode)),50,stat(base+1))
      write(self,52,2,7+y,224,"right",stat(base+3))
      streak(9+y,43,50,stat(base))
      write(self,52,2,9+y,224,"right",stat(base+2))
    end
  elseif self.place==HALL then
    write(self,51,2,7,0,nil,self.text:message(237,self.species))
    local id=34+mode*12
    streak(10,29,50,digits(Save.stat(p,id+2)==self.species and Save.stat(p,id+1) or 0))
    streak(13,43,50,digits(Save.species(p,mode,self.species)))
  elseif self.place==CASTLE then
    local id=70+mode*8
    write(self,49,16,7,112,"right")
    streak(11,going(Save.going(p,"castle",mode)),54,stat(id+1))
    write(self,53,2,11,224,"right",stat(id+2))
    streak(14,43,54,stat(id))
    write(self,53,2,14,224,"right",stat(id+4))
  else
    local id=94+mode*2
    streak(7,going(Save.going(p,"arcade",mode)),55,stat(id+1))
    streak(10,43,55,stat(id))
  end
end

local function wifi(self)
  write(self,2,5,1,88,"center",nil,15)
  write(self,5,1,6,0)
  write(self,8,1,13,0)
  write(self,12,11,7,0)
  write(self,14,20,7,16,"right",tostring(Wifi.rank(self.p)))
  write(self,Save.flag(self.p,12) and 10 or 9,11,13,0)
  write(self,15,18,13,48,"center",digits(Save.stat(self.p,9)))
  write(self,11,11,16,0)
  write(self,15,18,16,48,"center",digits(Save.stat(self.p,8)))
end

local function leaders(self)
  local list=self.list
  local function put(text,x,y,color,align,shadow)
    self.fonts.regular:draw(text,x,y,{align=align,color=self.ink[color],shadow=self.ink[shadow or 2]})
  end
  put(self.text:message(28,17,{tostring(list.rank)}),40,8,15)
  put(self.text:message(28,18,{"",("%03d"):format(list.room)}),164,8,15,"center")
  put(self.text:message(28,19),40,24,15)
  put(tostring(self.page+1),128,168,1,"right")
  put(self.text:message(28,21),136,168,1,"center")
  put(tostring(SHEETS),144,168,1)
  for i=0,NAMES-1 do
    local one=list.list[self.page*NAMES+i+1]
    if one then put(one.name,24+i%3*72,56+floor(i/3)*24,one.gender==0 and 7 or 3,nil,one.gender==0 and 8 or 4) end
  end
end

-- src/application/battle_room_results.c:902
local function about(self,g)
  self.views.upper=self.views.upper or Art.screen(self.cart,entries,8,9,10,{opaque=true})
  g.draw(self.views.upper,0,0)
  local one=self.at<NAMES and self.list.list[self.page*NAMES+self.at+1]
  if not one then return end
  write(self,one.gender==0 and 22 or 23,2,7,0,nil,one.name)
  write(self,28,2,10,0)
  write(self,31,2,12,0)
  write(self,32,2,17,0)
  local y=152
  for line in (Wifi.greeting(self.cart,one).."\n"):gmatch("(.-)\n") do
    write(self,line,2,y/8,0)
    y=y+16
  end
end

local function load(self)
  local cart=self.cart
  self.fonts={regular=Font.new(cart,0),bold=Font.new(cart,4)}
  self.ui=Widgets.new(cart)
  self.ink=Widgets.colors(cart,"a/0/1/6",7) -- LoadFontPal0
  self.back=Art.screen(cart,rooms,0x8E,0x8D,0xC4,{opaque=true})
  self.views={}
  self.button=self.wifi and Page.sprites(cart,entries,0,1,2,3) or Page.sprites(cart,props,51,49,50,64)
  self.arrows=not self.wifi and Page.entries(cart,rooms,0x8F)
end

-- The background with the palettes of what is lit up or can't be chosen.
local function ground(self)
  if self.state=="leaders" then
    self.views.leaders=self.views.leaders or Art.screen(self.cart,entries,4,5,7,{opaque=true})
    return self.views.leaders
  end
  if self.wifi then
    self.views.wifi=self.views.wifi or Art.screen(self.cart,entries,4,6,7,{opaque=true})
    return self.views.wifi
  end
  local lit=self.flash and self.flash.time<5 and self.flash.what
  local key,col,row,patches=self.state,0,0,{}
  if self.state=="letters" then
    row=32
    key=key..(lit=="letter" and self.letter or "")
    for i=0,LETTERS-1 do
      local bank=lit=="letter" and i==self.letter and 2 or #self.groups[i]==0 and 1
      if bank then patches[#patches+1]={3+i%7*4,5+floor(i/7)*4,2,2,bank} end
    end
  elseif self.state=="species" then
    col,row=32,32
    local count=#self.groups[self.letter]-self.page*PER_PAGE
    key=table.concat({key,math.min(count,PER_PAGE),last(self)>0 and "pages" or "",tostring(lit),lit=="species" and self.at or ""}," ")
    for i=0,1 do
      local block,tiles=last(self)==0 and 2 or i,{}
      for at=1,16 do tiles[at]=self.arrows[block*16+at] end
      patches[#patches+1]={2+i*4,20,4,4,tiles=tiles}
      if lit==(i==0 and "back" or "ahead") then patches[#patches+1]={2+i*4,20,4,4,2} end
    end
    for i=0,PER_PAGE-1 do
      patches[#patches+1]={6+i%2*13,5+floor(i/2)*4,9,2,lit=="species" and i==self.at and 2 or i>=count and 1 or 0}
    end
  end
  self.views[key]=self.views[key] or Page.view(self.cart,rooms,0x8C,0x8B,0xC3,col,row,patches,{opaque=true})
  return self.views[key]
end

local function bold(self,text,x,y)
  self.fonts.bold:draw(text,x,y,{align="center",color=self.ink[15],shadow=self.ink[1]})
end

function Board:main(g)
  if not self.fonts then load(self) end
  g.draw(ground(self),0,0)
  local x,y,seq=224,176,self.wifi and 2 or 1
  if self.state=="records" then
    if self.wifi then wifi(self) else records(self) end
  elseif self.state=="leaders" then
    leaders(self)
    g.setColor(1,1,1)
    for i=0,1 do
      local lit=self.flash and self.flash.time<5 and self.flash.what==(i==0 and "back" or "ahead")
      self.button.draw(3+2*i,self.time,40+32*i,176,lit and 1 or nil)
    end
    if self.at<NAMES then x,y,seq=56+self.at%3*72,64+floor(self.at/3)*24,7 end
  elseif self.state=="letters" then
    for i=0,LETTERS-1 do bold(self,self.text:message(19,56+i),32+i%7*32,40+floor(i/7)*32) end
    if self.letter<LETTERS then x,y,seq=32+self.letter%7*32,48+floor(self.letter/7)*32,2 end
  else
    local list=self.groups[self.letter]
    bold(self,self.text:message(19,56+self.letter),24,16)
    for i=0,PER_PAGE-1 do
      local species=list[self.page*PER_PAGE+i+1]
      if species then bold(self,self.text:message(237,species),84+i%2*104,40+floor(i/2)*32) end
    end
    write(self,40,15,21,8,"right",tostring(self.page+1))
    write(self,41,15,21,16,"center")
    write(self,40,15,21,32,"right",tostring(last(self)+1))
    if self.at<PER_PAGE then x,y,seq=84+self.at%2*104,48+floor(self.at/2)*32,3 end
  end
  g.setColor(1,1,1)
  self.button.draw(0,self.time,224,176,self.flash and self.flash.what=="return" and self.flash.time<5 and 1 or nil)
  bold(self,self.text:message(self.wifi and 28 or 19,self.wifi and 24 or 39),224,168)
  g.setColor(1,1,1)
  self.button.draw(seq,self.time,x,y)
end

function Board:upper(g)
  if not self.fonts then load(self) end
  if self.state=="leaders" then return about(self,g) end
  g.draw(self.back,0,0)
  if self.state=="letters" or self.state=="species" then
    self.ui:partyMessage(self.text:message(19,42,nil,true),self.p.settings and self.p.settings[6] or 0,27,4)
  end
end

return Board
