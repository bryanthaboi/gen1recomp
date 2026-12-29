-- The Battle Tower's own connection (nintendo_wfc_connect.c): it asks for a
-- room on the number pad and gets its trainers or leaders, or sends what the
-- last visit came to. Closes with 0 when that worked and otherwise with 1.
local Art = require("src.core.game4.UiArt")
local Avatar = require("src.core.game4.field.Avatar")
local Dialogue = require("src.core.game4.Dialogue")
local Font = require("src.core.game4.Font")
local Info = require("src.core.game4.recorder.Info")
local Link = require("src.core.game4.global.Link")
local Page = require("src.core.game4.frontier.Page")
local Rooms = require("src.online.global.Rooms")
local Save = require("src.core.game4.frontier.Save")
local Sound = require("src.core.game4.field.Sound")
local TextSpeed = require("src.core.game4.TextSpeed")
local Widgets = require("src.core.game4.battle.Widgets")
local Wifi = require("src.core.game4.frontier.Wifi")
local WifiClub = require("src.core.game4.field.WifiClub")
local Desk = {ENTER=0,SEND=1,LEADERS=2}
Desk.__index = Desk
local floor, yield = math.floor, coroutine.yield

local backs, pad, question = "a/0/8/8", "a/2/3/6", "a/2/3/7"
local refused, music = 1522, 1149
local BACK, OK, QUIT, UNSENT = 10, 11, 12, 5
local TOWER, GENERAL, YES = 774, 800, 46

-- asm/nintendo_wfc_connect_data.s:126
local digitsAt = {[true]={96,128,160},[false]={80,112,144}}
local keysAt = {[0]={32,81},{80,81},{128,81},{174,81},{224,81},{32,128},{80,128},{128,128},{174,128},{224,128},
  {40,176},{128,176},{216,176}}
local flashes = {[0]=1,7,13,19,25}
local touched = {[0]={12,60,51,99},{60,60,99,99},{108,60,147,99},{158,60,195,99},{204,60,243,99},
  {12,108,51,147},{60,108,99,147},{108,108,147,147},{158,108,195,147},{204,108,243,147},
  {4,164,75,187},{92,164,163,187},{180,164,251,187}}
local ways = {"up","down","left","right"}
local neighbors = {[0]={10,5,4,1},{10,6,0,2},{11,7,1,3},{12,8,2,4},{12,9,3,0},{0,10,9,6},{1,10,5,7},{2,11,6,8},
  {3,12,7,9},{4,12,8,5},{13,14,12,11},{7,2,10,12},{15,16,11,10}}
local columns = {[13]={1,5,6},[14]={1,0,1},[15]={2,8,9},[16]={2,3,4}}
local answersAt = {{128,72},{128,120}}
local answersTouched = {{3,50,251,92},{3,99,251,140}}

-- src/nintendo_wfc_connect.c:2323
local function neighbor(self,key,way)
  local to=neighbors[key][way]
  local column=columns[to]
  if column then return column[2+self.column[column[1]]] end
  if to==BACK and key<BACK then self.column[1]=key%5 elseif to==QUIT and key<BACK then self.column[2]=key%5-3 end
  return to
end

-- src/nintendo_wfc_connect.c:2350
local function entered(input,digit)
  local sum,started=0,false
  for i=1,3 do
    local value=digit and i==input.at and digit or input.digits[i]
    if not (input.digits[i]==0 and not started or value<0) then
      started=true
      sum=sum*10+value
    end
  end
  return sum<=input.most and sum or nil
end

function Desk.open(game,kind,done)
  local self=Page.open(Desk,game,{kind=kind,text=Dialogue.new(game.cart),clock=0},done)
  self.net=Rooms.new(Link.terminal(game),4,game,function(mon) return Wifi.clean(game.cart,mon) end)
  if game.audio and game.audio.play then game.audio:play(music,true) end
  self.thread=coroutine.create(self.run)
  self:fade(false,1)
  return self
end

-- ------- what is said

local function pages(text)
  local out={}
  for words,stop in (text.."\n"):gmatch("([^\r\f]*)([\r\f]?)") do
    local said=words:gsub("^\n+",""):gsub("\n+$","")
    if said~="" then out[#out+1]={words=said,wait=stop~=""} end
  end
  return out
end
local function pressed(keys) return keys.a or keys.b or keys.touch end

function Desk:say(bank,id,values)
  for _,page in ipairs(pages(assert(self.text:message(bank,id,values,true)))) do
    self.words,self.shown,self.arrow=page.words,0,nil
    local count=#page.words
    repeat
      yield()
      self.shown=self.shown+TextSpeed(self.p.settings)/30*(self.keys.a and 8 or 1)
    until self.shown>=count
    if page.wait then
      self.arrow=true
      repeat yield() until pressed(self.keys)
      self:effect(Sound.select)
      self.arrow=nil
    end
  end
end

function Desk:effect(id) Sound.effect(self,id) end
function Desk:rest(frames) for _=1,frames do yield() end end

local function veiled(self,out)
  for i=1,4 do
    self.dark=(out and i or 4-i)/4
    yield()
  end
end

-- ------- the number pad

local function set(input,digit)
  if not entered(input,digit) then return false end
  input.digits[input.at]=digit
  input.at=math.min(3,input.at+1)
  local full=input.digits[2]>=0 and input.digits[3]>=0 and (not input.wide or input.digits[1]>=0)
  input.cursor=full and OK or digit
  return true
end

-- Answers a number from 1 to most, or nil for Quit.
function Desk:number(most)
  local wide=most>=100
  local input={digits={-1,-1,-1},most=most,wide=wide,at=wide and 1 or 2,cursor=0,since=0}
  veiled(self,true)
  self.input,self.column=input,{0,1}
  veiled(self,false)
  self.other=not self.game.dualScreen
  while true do
    yield()
    input.since=input.since+1
    local keys,key=self.keys,nil
    for at=0,12 do
      local box=touched[at]
      if keys.touch and Page.within(keys.touch,box[1],box[2],box[3],box[4]) then key=at end
    end
    if not key and not keys.touch then
      for way,name in ipairs(ways) do
        if keys[name] then
          input.cursor=neighbor(self,input.cursor,way)
          self:effect(Sound.select)
          break
        end
      end
      key=keys.a and input.cursor or keys.b and BACK or nil
    end
    if key and key<BACK then
      if set(input,key) then
        self:effect(Sound.select)
        self.lit=key
        self:rest(5)
        self.lit=nil
        self:rest(2)
      else self:effect(refused) end
    elseif key==BACK then
      input.digits[input.at]=-1
      input.at=math.max(wide and 1 or 2,input.at-1)
      input.pushed,input.since=BACK,0
      self:effect(Sound.select)
    elseif key then
      input.cursor,input.pushed,input.since=key,key,0
      self:effect(Sound.select)
      veiled(self,true)
      self.input=nil
      veiled(self,false)
      if key==QUIT then return nil end
      return math.max(1,entered(input) or 1)
    end
  end
end

function Desk:yes(id)
  self:say(TOWER,id)
  local ask={no=false,time=0}
  self.ask=ask
  while not ask.over do
    yield()
    ask.time=ask.time+1
    local keys=self.keys
    for i=1,2 do
      local box=answersTouched[i]
      if Page.within(keys.touch,box[1],box[2],box[3],box[4]) then ask.no,ask.over=i==2,true end
    end
    if not keys.touch then
      if keys.up or keys.down then
        ask.no=keys.down==true
        self:effect(Sound.select)
      elseif keys.a then ask.over=true
      elseif keys.b then ask.no,ask.over=true,true end
    end
  end
  self:effect(Sound.select)
  ask.time=0
  self:rest(8)
  self.ask=nil
  return not ask.no
end

-- ------- the server

function Desk:wait(work)
  self.waiting=0
  local ran,a,b=pcall(work)
  self.waiting=nil
  if not ran then error(a,0) end
  return a,b
end

local function two(n) return ("%02d"):format(n) end
local function three(n) return ("%03d"):format(n) end

-- src/nintendo_wfc_connect.c:2073
local function trouble(self,why)
  self:say(TOWER,why=="rate_limited" and 14 or why=="offline" and 15 or 17)
  self:say(TOWER,18)
  self:say(TOWER,19)
  self:rest(30)
  return 1
end
local function goodbye(self,result)
  self:say(GENERAL,26)
  self:say(GENERAL,27)
  self:rest(30)
  return result
end

-- Asks for a room among those that a rank has. Answers it, or nil and why;
-- the reason is absent if the player gave up.
local function room(self,rank,few,many)
  local count,why=self:wait(function() return self.net:count(rank) end)
  if not count then return nil,why end
  self:say(TOWER,count>=100 and many or few,{count>=100 and three(count) or two(count)})
  return self:number(count)
end

function Desk:keep(change)
  local own=Wifi.of(self.p)
  local before={}
  for key,value in pairs(own) do before[key]=value end
  local flag=Save.flag(self.p,UNSENT)
  change()
  if Link.write(self.game) then return true end
  for key in pairs(own) do own[key]=nil end
  for key,value in pairs(before) do own[key]=value end
  Save.setFlag(self.p,UNSENT,flag)
  return false
end

local function enter(self)
  local p,rank=self.p,Wifi.rank(self.p)
  while true do
    local pick,why=room(self,rank,0,11)
    if why then return trouble(self,why) end
    if not pick then
      if self:yes(4) then return goodbye(self,1) end
    elseif Wifi.marked(p,rank,pick) then self:say(TOWER,2)
    else
      self:say(TOWER,1,{three(pick),two(rank)})
      local visitors
      visitors,why=self:wait(function() return self.net:enter(rank,pick) end)
      if visitors then
        if not self:keep(function()
          Wifi.enter(p,rank,pick,Wifi.fill(self.cart,rank,visitors,function() return math.random(0,65535) end))
        end) then return trouble(self,"offline") end
        self:say(TOWER,3)
        return goodbye(self,0)
      elseif why=="already" then self:say(TOWER,2)
      elseif why~="no_room" then return trouble(self,why) end
    end
  end
end

local function send(self)
  local p=self.p
  local result=Wifi.of(p).result
  if not result then return trouble(self,"nothing") end
  self:say(TOWER,7)
  local body={look=Avatar.type(p),lines=Wifi.lines(),line=Info.greeting(p)}
  for key,value in pairs(result) do body[key]=value end
  local sent,why=self:wait(function() return self.net:send(body) end)
  -- One that the server will never take isn't offered again.
  local useless=why=="not_entered" or why=="bad_record"
  if not sent and not useless then return trouble(self,why) end
  if not self:keep(function() Save.setFlag(p,UNSENT,false) Wifi.of(p).result=nil end) then return trouble(self,"offline") end
  if useless then return trouble(self,why) end
  self:say(TOWER,8)
  return goodbye(self,0)
end

local function leaders(self)
  while true do
    self:say(TOWER,5)
    local rank=self:number(Wifi.ranks)
    if not rank then
      if self:yes(9) then return goodbye(self,1) end
    else
      while true do
        local pick,why=room(self,rank,6,10)
        if why then return trouble(self,why) end
        if not pick then break end
        self:say(TOWER,1,{three(pick),two(rank)})
        local list
        list,why=self:wait(function() return self.net:leaders(rank,pick) end)
        if list then
          if not self:keep(function() Wifi.of(self.p).leaders={rank=rank,room=pick,list=list} end) then
            return trouble(self,"offline")
          end
          self:say(TOWER,3)
          return goodbye(self,0)
        elseif why~="no_room" then return trouble(self,why) end
      end
    end
  end
end

local kinds={[Desk.ENTER]=enter,[Desk.SEND]=send,[Desk.LEADERS]=leaders}
function Desk:run()
  while self.fading do yield() end
  local result=kinds[self.kind](self)
  self:fade(true,1)
  while self.fading do yield() end
  return result
end

function Desk:frame(keys)
  self.keys,self.clock=keys,self.clock+1
  if self.waiting then self.waiting=self.waiting+1 end
  local ran,result=coroutine.resume(self.thread,self)
  if not ran then error(debug.traceback(self.thread,result),0) end
  if coroutine.status(self.thread)=="dead" then
    local audio=self.game.audio
    if audio and audio.play then audio:play(self.p.map) end
    self:close(result)
  end
end

-- With one screen the first press after a question only brings up the pad.
function Desk:action(key)
  if self.other and key~="select" then self.other=nil return end
  self.pair=self.input~=nil
  Page.methods.action(self,key)
end

-- ------- drawing

local function load(self)
  self.ui=Widgets.new(self.cart)
  self.bold=Font.new(self.cart,4)
  self.ink=Widgets.colors(self.cart,"a/0/1/6",7)
  self.views={}
  self.digits=Page.sprites(self.cart,pad,1,2,3,0)
  self.buttons=Page.sprites(self.cart,pad,5,6,7,4)
  self.choice=Page.sprites(self.cart,question,12,13,14,11)
end

local function screen(self,name,tiles,map)
  local back=WifiClub.background
  self.views[name]=self.views[name] or back({game=self.game},tiles,map)
  WifiClub.drawBackground({time=self.clock/30},self.views[name])
end

local function message(self,g)
  if not self.words then return end
  local hud=self.game.hud
  hud.frameId=self.p.settings and self.p.settings[6] or 0
  local count=math.min(#self.words,floor(self.shown))
  while count>0 and (self.words:byte(count+1) or 0)>=128 and self.words:byte(count+1)<192 do count=count-1 end
  hud:message(self.words:sub(1,count))
  if self.arrow then hud:arrow(self.clock/30) end
  if self.waiting then WifiClub.icon(self,hud,self.waiting/30) end
  g.setColor(1,1,1)
end

local function label(self,id,bank,x,y,shadow,align)
  self.bold:draw(self.text:message(bank,id),x,y,{align=align,color=self.ink[15],shadow=self.ink[shadow]})
end

local function numberPad(self,g)
  local input,lit=self.input,self.lit
  local key="pad"..(lit or "")
  self.views[key]=self.views[key] or Page.view(self.cart,pad,9,10,8,0,0,
    lit and {{flashes[lit%5],lit<5 and 7 or 13,6,6,1}} or {},{opaque=true})
  g.setColor(1,1,1)
  g.draw(self.views[key],0,0)
  local places=digitsAt[input.wide]
  for i=input.wide and 1 or 2,3 do self.digits.draw(input.digits[i]+1,0,places[i],29) end
  for i=0,2 do
    self.buttons.draw(input.pushed==BACK+i and 5 or 3,input.pushed==BACK+i and input.since or 0,40+88*i,176)
  end
  for i,x in ipairs({8,96,184}) do label(self,19+i,TOWER,x,168,2) end
  g.setColor(1,1,1)
  self.buttons.draw(0,self.clock,places[input.at],41)
  local at=keysAt[input.cursor]
  self.buttons.draw(input.cursor<BACK and 1 or 2,self.clock,at[1],at[2])
end

function Desk:main(g)
  if not self.ui then load(self) end
  if not self.input and not self.ask and not self.game.dualScreen then return self:upper(g) end
  if self.input then numberPad(self,g)
  else
    screen(self,"lower",11,12)
    if self.ask then
      self.views.ask=self.views.ask or Art.screen(self.cart,question,1,10,0)
      g.draw(self.views.ask,0,0)
      local at=answersAt[self.ask.no and 2 or 1]
      self.choice.draw(self.ask.over and 3 or 1,self.ask.time,at[1],at[2])
      label(self,YES,191,128,64,1,"center")
      label(self,YES+1,191,128,112,1,"center")
      if not self.game.dualScreen then message(self,g) end
    end
  end
  if (self.dark or 0)>0 then
    g.setColor(0,0,0,self.dark)
    g.rectangle("fill",0,0,256,192)
  end
  g.setColor(1,1,1)
end

function Desk:upper(g)
  if not self.ui then load(self) end
  screen(self,"upper",2,6)
  self.game.hud.font:draw(self.text:message(TOWER,12),128,9,{align="center",color=self.ink[15],shadow=self.ink[14]})
  message(self,g)
end

return Desk
