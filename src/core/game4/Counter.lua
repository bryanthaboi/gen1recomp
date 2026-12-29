-- The counter of every shop: the goods on the lower screen and what they are
-- for on the upper one (shop_menu.c and touch_mart_app.c). A shop says what it
-- has with a table of goods:
--   items, price(id), money(), pay(amount), room(id,n), take(id,n,i), owned(id)
--   name(id,many), icon(id) and about(id), gone(i) for what is sold out
--   single for one of a kind, points for Athlete Points, bonus(id,n)
--   full, thanks(id) and ask are messages of its own
local Art=require("src.core.game4.UiArt")
local Dialogue=require("src.core.game4.Dialogue")
local Flow=require("src.core.game4.Flow")
local Font=require("src.core.game4.Font")
local Menus=require("src.core.game4.frontier.Menus")
local Records=require("src.core.game4.Records")
local Sound=require("src.core.game4.field.Sound")
local Widgets=require("src.core.game4.battle.Widgets")
local floor,min,max=math.floor,math.min,math.max
local Counter={}
Counter.__index=Counter
Flow.into(Counter)
local path="a/0/6/0"
local changed,paid=1591,1603
local cancel=9 -- the cursor on CANCEL

-- src/overlay_03/shop_menu.c:570
local neighbors={[3]={
  {up=5,down=3,left="last",right=2},{up=cancel,down=4,left=1,right="next"},
  {up=1,down=5,left="last",right=4},{up=2,down=6,left=3,right="next"},
  {up=3,down=1,left="last",right=6},{up=4,down=cancel,left=5,right="next"},
  [cancel]={up=6,down=2}},
-- With one screen the description takes the place of the third row.
[2]={
  {up=3,down=3,left="last",right=2},{up=cancel,down=4,left=1,right="next"},
  {up=1,down=1,left="last",right=4},{up=2,down=cancel,left=3,right="next"},
  [cancel]={up=4,down=2}}}

-- src/field/touch_mart_app.c:190
local arrows={{88,111,120,151},{88,111,152,183},{136,159,120,151},{136,159,152,183},{168,191,96,173},
  {168,191,178,255}}
-- src/field/touch_mart_app.c:200
local buttons={{32,73,0,127},{32,73,128,255},{74,117,0,127},{74,117,128,255},{118,153,0,127},{118,153,128,255},
  {168,191,0,39},{168,191,40,79},{168,191,192,255}}
local names={[7]="last",[8]="next",[9]=cancel}

function Counter.new(cart,player,goods,done)
  local self=setmetatable({cart=cart,player=player,goods=goods,items=goods.items,onClose=done,text=Dialogue.new(cart),
    page="list",first=0,cursor=1,quantity=1,time=0,tick=0},Counter)
  self:run(function() self:serve() end)
  return self
end

local function rows(self) return self:dual() and 3 or 2 end
function Counter:size() return 2*rows(self) end
function Counter:chosen() return self.cursor~=cancel and self.first+self.cursor or nil end

local function poll(self)
  self.key,self.tap,self.again=nil,nil,nil
  coroutine.yield()
  local key,tap=self.key,self.tap
  if tap then return nil,tap[1],tap[2] end
  return key,nil,nil,self.again
end
local function pause(ticks) for _=1,ticks do coroutine.yield() end end

-- src/overlay_03/shop_menu.c:1476
local function press(self,name)
  self.lit=name
  pause(4)
  self.lit=nil
  pause(3)
end

-- Writes a message in the window over the whole width, or in the narrow one
-- beside the money.
local function say(self,id,values,narrow)
  local settings=self.player.settings or {}
  self.words=Menus.message({audio=self.audio},Dialogue.settle(self.text:message(435,id,values,{plain=true,inks="raw"})),{speed=settings[1],quick=true})
  self.words.narrow,self.notice=narrow,id
  repeat
    local key,x=poll(self)
    local part=self.words.part
    self.words:update({a=key=="z",b=key=="x",touch=x})
    -- src/field/touch_mart_app.c:1030
    if self.words.bell and part==1 and self.words.count>=#self.words.line then
      self.words.bell=nil
      Sound.effect(self,paid)
    end
    if self.ring then self.words.bell,self.ring=true,nil end
  until self.words.done
end
local function silence(self) self.words,self.notice=nil,nil end
local function read(self)
  repeat local key,x=poll(self) until key=="z" or key=="x" or x
end

-- src/yes_no_prompt.c:170
local function answer(self)
  local prompt={lit=true}
  self.prompt=prompt
  local yes
  repeat
    local key,x,y=poll(self)
    if x and x>=208 and x<256 and y>=48 and y<112 then yes=y<80
    elseif key=="z" then yes=not prompt.no
    elseif key=="x" then yes=false
    elseif key=="up" or key=="down" then
      prompt.no=not prompt.no
      Sound.effect(self,Sound.select)
    end
  until yes~=nil
  Sound.effect(self,Sound.prompt)
  prompt.no=not yes
  for i=0,7 do
    prompt.lit=floor(i/2)%2==0
    pause(1)
  end
  self.prompt=nil
  return yes
end

-- src/overlay_03/shop_menu.c:810, src/ui_util.c:112
local keys={up=1,down=-1,left=-10,right=10}
local function byKey(n,most,by)
  if by==1 then return n%most+1 elseif by==-1 then return (n-2)%most+1 end
  return max(1,min(most,n+by))
end
-- src/overlay_03/shop_menu.c:1534
local touches={10,1,-10,-1}
local function byTouch(n,most,by)
  if by>0 then return n==most and 1 or min(most,n+by) end
  return n==1 and most or max(1,n+by)
end

local function count(self)
  while true do
    local key,x,y,again=poll(self)
    local spot=x and Flow.hit(arrows,x,y)
    local to
    if keys[key] then
      to=byKey(self.quantity,self.most,keys[key])
      if to==self.quantity then to=nil end
    elseif spot and touches[spot] then
      if self.most>=math.abs(touches[spot]) and self.most>1 then
        to=byTouch(self.quantity,self.most,touches[spot])
        self.pushed={spot,self.tick}
      end
    elseif not again and (key=="z" or spot==5) then
      Sound.effect(self,Sound.select)
      press(self,"buy")
      return true
    elseif not again and (key=="x" or spot==6) then
      Sound.effect(self,Sound.cancel)
      press(self,"cancel")
      return false
    end
    if to then
      self.quantity=to
      Sound.effect(self,changed)
    end
  end
end

-- src/overlay_03/shop_menu.c:732
local function buy(self,i)
  local goods,id=self.goods,self.items[i]
  self.quantity=1
  local cost=goods.price(id)
  local gone=goods.gone and goods.gone(i)
  local refused=gone or goods.money()<cost and (goods.points and 48 or 11)
    or goods.single and not goods.room(id,1) and 16
  if refused then
    say(self,refused)
    return read(self)
  end
  self.most=min(99,floor(goods.money()/cost))
  self.item=id
  if goods.single then self.page="ask"
  else
    self.page="quantity"
    say(self,12,{goods.name(id)},true)
    if not count(self) then return end
    self.page="confirm"
    if not goods.room(id,self.quantity) then
      say(self,goods.full or 16)
      return read(self)
    end
  end
  if goods.single then say(self,46,{goods.name(id,"a")},true)
  else say(self,14,{self.quantity,self.quantity*cost},true) end
  if not answer(self) then return end
  local n=self.quantity
  self.ring=true
  say(self,goods.thanks(id),{goods.name(id,n>1),goods.pocket and goods.pocket(id)})
  goods.take(id,n,i)
  goods.pay(n*cost)
  Records.add(self.player,36,n*cost)
  read(self)
  if goods.bonus and goods.bonus(id,n) then
    say(self,20)
    read(self)
  end
end

local function turn(self,where)
  local to=self.first+(where=="last" and -1 or 1)*self:size()
  if to<0 or to>=#self.items then return end
  Sound.effect(self,Sound.select)
  press(self,where)
  self.first=to
end

function Counter:serve()
  local choose=function(spot)
    if spot=="last" or spot=="next" then return turn(self,spot) end
    if spot==cancel then
      self.cursor=cancel
      Sound.effect(self,Sound.cancel)
      press(self,"cancel")
      return true
    end
    if not self.items[self.first+spot] then return end
    self.cursor=spot
    Sound.effect(self,Sound.select)
    -- src/overlay_03/shop_menu.c:397
    self.blink=self.tick
    pause(9)
    self.blink=nil
    buy(self,self.first+spot)
    self.page,self.item=("list"),nil
    silence(self)
  end
  while true do
    local key,x,y,again=poll(self)
    local over
    if again then
    elseif x then
      local spot=Flow.hit(buttons,x,y)
      if spot and (spot>6 or spot<=self:size()) then over=choose(names[spot] or spot) end
    elseif key=="z" then over=choose(self.cursor)
    elseif key=="x" then
      Sound.effect(self,Sound.cancel)
      press(self,"cancel")
      over=true
    elseif key then
      local to=neighbors[rows(self)][self.cursor][key]
      if type(to)=="number" then
        self.cursor=to
        Sound.effect(self,Sound.select)
      elseif to then turn(self,to) end
    end
    if over then break end
  end
  self.closed=true
  self.onClose()
end

function Counter:keypressed(key)
  if key=="escape" then key="x" end
  Flow.keypressed(self,key)
end

-- ------- drawing

local function load(self)
  local cart,g=self.cart,love.graphics
  local dark,light=Widgets.colors(cart,"a/0/1/6",8),Widgets.colors(cart,"a/0/1/6",7)
  local function cell(id) return {[0]=Art.cell(cart,path,23,24,id,22,0),Art.cell(cart,path,23,24,id,22,1)} end
  self.art={font=Font.new(cart),
    speech=Font.new(cart,1),
    list=Art.screen(cart,path,16,17,15,{opaque=true}),
    quantity=Art.screen(cart,path,16,19,15,{opaque=true}),
    ask=Art.screen(cart,path,16,20,15,{opaque=true}),
    cards=Art.screen(cart,path,16,18,15),
    upper=Art.screen(cart,path,0,self.goods.icon and 2 or 3,1),
    about=g.newQuad(0,136,256,56,256,192),
    edge={[0]=g.newQuad(0,152,128,8,256,192),g.newQuad(128,152,128,8,256,192)},
    column={[0]={},{}},
    cursor=cell(0),leave=cell(7),cancel=cell(6),last=cell(2),next=cell(3),up=cell(12),pushedUp=cell(13),
    down=cell(14),pushedDown=cell(15),buy=cell(20),quit=cell(22),
    word={color=light[1],shadow=light[2]},plate={color=light[15],shadow=light[14]},
    label={color=dark[1],shadow=dark[2],inks=dark},money={color=dark[15],shadow=dark[14]}}
  for side=0,1 do
    for n=1,3 do self.art.column[side][n]=g.newQuad(128*side,32,128,40*n+(n==3 and 8 or 0),256,192) end
  end
  self.ui=Widgets.new(cart)
end

-- src/string_util.c:24
local function pad(n,digits) return (("%"..digits.."d"):format(n):gsub(" ","\226\128\137")) end

local lines={43,84,123}
local function drawList(self)
  local g,art,text,goods=love.graphics,self.art,self.text,self.goods
  local size=self:size()
  local shown=max(0,min(size,#self.items-self.first))
  -- src/field/touch_mart_app.c:273
  for side=0,1 do
    local n=math.ceil((shown-side)/2)
    if n>0 then
      g.draw(art.cards,art.column[side][n],128*side,32)
      if n<3 then g.draw(art.cards,art.edge[side],128*side,32+40*n) end
    end
  end
  art.cancel[self.lit=="cancel" and 1 or 0](224,176)
  for i=1,shown do
    local id,x,y=self.items[self.first+i],32+128*((i-1)%2),40*math.ceil(i/2)
    art.font:draw(goods.name(id),x,y,art.word)
    if not (goods.gone and goods.gone(self.first+i)) then
      art.font:draw(text:message(435,goods.points and 19 or 18,{goods.price(id)}),x+36,y+16,art.word)
    end
    local icon=goods.icon and goods.icon(id)
    if icon then g.draw(icon,i%2==1 and 6 or 136,lines[math.ceil(i/2)]) end
  end
  local pages=max(1,math.ceil(#self.items/size))
  art.font:draw(text:message(435,43,{pad(self.first/size+1,2),pad(pages,2)},true),80,168,art.plate)
  local word=text:message(435,17)
  art.font:draw(word,200+floor((48-art.font:width(word))/2),168,art.plate)
  if self.first>0 then art.last[self.lit=="last" and 1 or 0](24,176) end
  if self.first+size<#self.items then art.next[self.lit=="next" and 1 or 0](64,176) end
  if self.cursor==cancel then art.leave[1](224,176)
  elseif not (self.blink and floor((self.tick-self.blink)/2)%2==1) then
    art.cursor[1](48+128*((self.cursor-1)%2),16+40*math.ceil(self.cursor/2))
  end
end

-- src/field/touch_mart_app.c:1110
local function drawChoice(self)
  local g,art,text,goods=love.graphics,self.art,self.text,self.goods
  local font,id=art.font,self.item
  font:draw(goods.name(id),96,56,art.word)
  local cost=goods.price(id)
  font:draw(text:message(435,goods.points and 19 or 18,{cost}),132,72,art.word)
  font:draw(text:message(435,35),8,108,art.label)
  font:draw(text:message(435,36,{pad(goods.owned(id),3)},true),72,124,
    {color=art.label.color,shadow=art.label.shadow,align="right"})
  if self.page~="ask" then
    font:draw(tostring(floor(self.quantity/10)),128,116,art.word)
    font:draw(tostring(self.quantity%10),160,116,art.word)
    font:draw(text:message(435,38,{pad(self.quantity*cost,6)},true),248,116,
      {color=art.word.color,shadow=art.word.shadow,align="right"})
  end
  local icon=goods.icon and goods.icon(id)
  if icon then g.draw(icon,70,60) end
  if self.page~="quantity" then return end
  art.buy[self.lit=="buy" and 1 or 0](136,176)
  art.quit[self.lit=="cancel" and 1 or 0](224,176)
  font:draw(text:message(435,42),116,168,art.plate)
  font:draw(text:message(435,17),197,168,art.plate)
  if self.most<2 then return end
  for i,x in ipairs({136,168,136,168}) do
    if i%2==0 or self.most>=10 then
      local down=self.pushed and self.pushed[1]==i and self.tick-self.pushed[2]<2
      art[(i<3 and (down and "pushedUp" or "up") or down and "pushedDown" or "down")][0](x,i<3 and 104 or 152)
    end
  end
end

-- src/overlay_03/shop_menu.c:527
local function describe(self)
  local g,art,two=love.graphics,self.art,self:dual()
  local up=two and 0 or 28
  if two then self.game:screen(1) end
  g.draw(art.upper,art.about,0,136-up)
  local at=self:chosen()
  local id=at and self.items[at] or not at and 0xFFFF
  local icon=id and self.goods.icon and self.goods.icon(id)
  if icon then g.draw(icon,6,156-up) end
  if at and id then art.font:draw(self.goods.about(id) or "",self.goods.icon and 40 or 8,144-up,art.plate) end
  if two then self.game:screen(2) end
end

local function drawWords(self)
  local words,g=self.words,love.graphics
  local n=min(#words.line,floor(words.count))
  while n>0 and n<#words.line and words.line:byte(n+1)>=128 and words.line:byte(n+1)<192 do n=n-1 end
  local frame=self.player.settings and self.player.settings[6] or 0
  g.push()
  g.translate(words.narrow and 80 or 0,-144)
  self.ui:partyMessage(words.line:sub(1,n),frame,words.narrow and 17 or 27,4,words.narrow and self.art.word or self.art.label)
  if words.waiting then self.game.hud:arrow((words.time-words.arrow)/30,frame) end
  g.pop()
end

function Counter:draw()
  if not self.art then load(self) end
  local g,art,text,goods=love.graphics,self.art,self.text,self.goods
  g.setColor(1,1,1,1)
  g.draw(self.page=="list" and art.list or self.page=="ask" and art.ask or art.quantity)
  if self.page=="list" then drawList(self) else drawChoice(self) end
  if self:dual() or self.page=="list" then describe(self) end
  art.font:draw(text:message(435,goods.points and 33 or 30),8,0,art.money)
  art.font:draw(text:message(435,goods.points and 32 or 31,{pad(goods.money(),6)},true),80,16,
    {color=art.money.color,shadow=art.money.shadow,align="right"})
  if self.words then drawWords(self) end
  if self.prompt then
    self.answers=self.answers or {}
    for i=0,1 do
      local id=2+2*i+((self.prompt.lit and (i==1)==(self.prompt.no or false)) and 1 or 0)
      self.answers[id]=self.answers[id] or Art.screen(self.cart,"a/1/5/2",1,id,0,{bank=-i})
      g.draw(self.answers[id],208,48+32*i)
    end
  end
end

return Counter
