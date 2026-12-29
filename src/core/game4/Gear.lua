-- Pokégear's phone list, Map Card and Radio Card. On one display the caller view
-- temporarily occupies the viewport, on two it stays above the list.
local Art = require("src.core.game4.UiArt")
local Calls = require("src.core.game4.Calls")
local Dialogue = require("src.core.game4.Dialogue")
local Font = require("src.core.game4.Font")
local GearMap = require("src.core.game4.GearMap")
local Maps = require("src.core.game4.Maps")
local Phone = require("src.core.game4.field.Phone")
local Radio = require("src.core.game4.Radio")
local Settings = require("src.core.game4.GearSettings")
local Sound = require("src.core.game4.field.Sound")
local Ui = require("src.core.game4.dressup.Ui")
local Widgets = require("src.core.game4.battle.Widgets")
local Gear = {}
Gear.__index = Gear
local gear,phone="a/1/4/3","a/1/4/6"
local white={color={1,1,1},shadow={0.48,0.48,0.48}}
local centered={color=white.color,shadow=white.shadow,align="center"}
local menus={
  contact={base=0,count=3,x=104,y=72},
  sort={base=3,count=5,x=104,y=24},
  -- What a call can ask.
  savings={base=8,count=2,x=56,y=88},
  dex={base=10,count=2,x=56,y=88},
  bothDex={base=12,count=3,x=56,y=72},
  nationalDex={base=15,count=2,x=56,y=88},
  yesNo={base=18,count=2,x=104,y=88},
}
-- Return the map marker coordinates and the display name index in msg 279.
-- Outdoors the marker is on the square the player is in, inside on the one in
-- the header. The Safari Zone and a few closed rooms have none there: like the
-- original, they show where the player went in (FieldSystem_InitPokegearArgs).
function Gear.location(p)
  local row,x,z=Maps.all[p.map],p.x,p.z
  if not row then return 14,8,128 end
  if row.matrix~=0 then
    if row.worldX~=0 or row.worldY~=0 then return row.worldX,row.worldY,row.section end
    local entry=type(p.ropeExit)=="table" and p.ropeExit or {}
    x,z=entry.x,entry.z
  end
  return math.floor((x or 0)/32),math.floor((z or 0)/32),row.section
end

-- The player's contacts in their order. Registrations since the last visit
-- append without discarding earlier moves or sort choices.
function Gear.listed(cart,p)
  local list,known={},{}
  local function add(id)
    if known[id] or not (p.contacts or {})[tostring(id)] then return end
    known[id],list[#list+1]=true,id
  end
  for _,id in ipairs(p.phoneOrder or {}) do add(id) end
  for id=0,Calls.count(cart)-1 do add(id) end
  return list
end

function Gear.new(cart,p,onClose)
  local self=setmetatable({cart=cart,player=p,onClose=onClose,cursor=1,first=1,time=0,
    contacts={},book={},text=Dialogue.new(cart),font=Font.new(cart),bold=Font.new(cart,4)},Gear)
  self.contacts=Gear.listed(cart,p)
  for _,id in ipairs(self.contacts) do self:entry(id) end
  self.radio=Radio.new(self)
  return self
end

function Gear.role(text,class)
  if class<200 then return text:message(730,class)
  elseif class>200 then return text:message(271,class-201+38) end
end

function Gear:entry(id)
  if self.book[id] then return self.book[id] end
  local r=Calls.entry(self.cart,id)
  if not r then return end
  local role=Gear.role(self.text,r.class)
  self.book[id]={name=self.text:message(r.bank,0),role=role,map=r.map,trainer=r.trainer,
    greeting=r.greeting,unpack(r.order)}
  return self.book[id]
end

function Gear.callerName(game,id) return game.dialogue:message(Calls.entry(game.cart,id).bank,0) end

local function addPages(self,raw)
  -- The phone has two lines. A clear starts fresh, a scroll carries the
  -- previous bottom line up. Keep those stops when using one display.
  for page in raw:gmatch("[^\r]+") do
    local last
    for part in page:gmatch("[^\f]+") do
      self.lines[#self.lines+1]=last and last.."\n"..part or part
      last=part:match("([^\n]*)$")
    end
  end
end

-- Everything up to the next question or the end of the call.
local function follow(self,answer)
  self.asking=nil
  local event=self.talk:next(answer)
  while event do
    if event.menu then
      self.asking=event.menu
      return
    end
    if event.sound then self.jingles[#self.lines+1]=event.sound end
    addPages(self,event.text)
    event=self.talk:next()
  end
end

local function connect(self,how)
  self.lines,self.jingles,self.page,self.printed={},{},1,0
  self.talk=Calls.new(self.cart,self.player,how,self.text)
  follow(self)
end

local function turnPage(self)
  self.page,self.printed=self.page+1,0
  local jingle=self.jingles[self.page]
  if jingle and self.audio and self.audio.fanfare then self.audio:fanfare(jingle) end
end

-- An answered call. The caller speaks at once, without a dial tone.
function Gear:receive(ring)
  for i,id in ipairs(self.contacts) do if id==ring.contact then self.cursor=i end end
  self.first=math.min(self.cursor,math.max(self.first,self.cursor-5))
  self.map,self.submenu,self.moving=nil,nil,nil
  self.started,self.tuning=true,true
  self.caller,self.rung=ring.contact,true
  connect(self,Phone.incoming(ring))
end

local function call(self)
  local id=self.contacts[self.cursor]
  self.caller=id
  local row=Maps.all[self.player.map]
  if row and not row.callOut then
    -- Dots without a tone, clicks, and then nobody is there.
    self.lines,self.jingles,self.page,self.printed={},{},1,0
    addPages(self,self.text:message(271,37))
    self.nowhere=0
    return
  end
  connect(self,{contact=id})
  self.dial=1
  Sound.effect(self,2168)
end

local function finish(self)
  self.lines,self.jingles,self.talk,self.asking,self.caller=nil,nil,nil,nil,nil
  self.dial,self.hangup,self.nowhere,self.rung=nil,nil,nil,nil
end

local function advance(self)
  if self.dial or self.hangup or self.nowhere and self.nowhere<66 then return end
  Sound.effect(self,Sound.select)
  if self.page<#self.lines then turnPage(self)
  elseif self.asking then
    self.submenu,self.choice=self.asking,1
  elseif self.nowhere then finish(self)
  else
    self.hangup=0
    Sound.effect(self,2170)
  end
end

local function activate(self,back)
  local menu,i=self.submenu,self.choice
  self.submenu=nil
  Sound.effect(self,back and Sound.cancel or 2369)
  if menu==self.asking then
    -- B is the last choice, which is always the one that declines.
    follow(self,back and menus[menu].count or i)
    turnPage(self)
  elseif not back and menu=="contact" then
    if i==1 then call(self)
    elseif i==2 then self.submenu,self.choice="sort",1 end
  elseif not back and menu=="sort" then
    if i<=3 then
      table.sort(self.contacts,function(a,b) return self.book[a][i]<self.book[b][i] end)
      self.cursor,self.first=1,1
      self.player.phoneOrder=self.contacts
    elseif i==4 then self.moving=self.cursor end
  end
end

local function listening(self) return self.radio~=nil and self.radio.active end

-- The backgrounds, which need the game that runs them. A new one has
-- the pictures of the old one made again.
local function settings(self)
  if not self.settings and self.game and self.game.cart then
    self.settings=Settings.new(self.game,function()
      self.strip=nil
      if self.radio then self.radio.dial=nil end
    end)
  end
  return self.settings
end

-- What the strip has buttons for, from left to right, with their middles. The
-- last one closes the Pokégear.
local middles={settings=32,radio=80,map=128,phone=176,close=230}
local function buttons(self)
  local list={}
  if settings(self) then list[1]="settings" end
  if self.radio then list[#list+1]="radio" end
  if self.player.mapCard then list[#list+1]="map" end
  list[#list+1],list[#list+2]="phone","close"
  return list
end
local function current(self)
  return self.setting and "settings" or listening(self) and "radio" or self.map and "map" or "phone"
end

local function place(self,card)
  if self.radio then self.radio:leave() end
  self.map=card=="map" and GearMap.new(self,Gear.location(self.player)) or nil
  self.setting=card=="settings" or nil
  if self.settings then self.settings.inside=false end
  if card=="radio" then self.radio:enter() end
  self.picked=card
end

-- A chosen card is the active one at once. The old one goes dark in nine
-- frames, the new one is loaded, and comes up the same way. Text and map on the
-- upper screen slide (Pokegear_RunFadeLayers123, Radio_RunScriptWindowSlide).
local gone,loaded,shown=10,18,28
local slides={radio={112,80,10},map={64,128,32}}
local function show(self,card)
  Sound.effect(self,2370)
  self.change={card=card,at=0}
end
local function switch(self,dt)
  local change=self.change
  local before=change.at
  change.at=before+dt*30
  if before<gone and change.at>=gone then
    place(self,change.card)
    self.tuning=not self.setting or nil
    if self.setting then self.settings:enter() end
  end
  if change.at>=shown then
    self.change=nil
    if listening(self) then self.radio:start() end
  end
end
-- How dark the card is, and how far its panel has sunk.
local function veil(self)
  local at=self.change and self.change.at
  if not at then return 0,0 end
  local slide=slides[current(self)]
  local step=math.floor(at<gone and at or at-loaded)
  local dark=math.max(0,math.min(16,2*step-2))/16
  local sunk=slide and math.max(0,math.min(slide[2],slide[3]*step)) or 0
  if at<gone then return dark,sunk end
  return 1-dark,slide and slide[2]-sunk or step<0 and 192 or 0
end

-- SavePokegear_GetLastUsedApp. It opens with the cursor on the strip. A card
-- the player has not got gives way to the settings.
local cards={[0]="settings","radio","map","phone"}
local function start(self)
  if self.started then return end
  self.started=true
  local wanted=cards[self.player.gearCard] or "phone"
  local list=buttons(self)
  local card=list[1]
  for _,name in ipairs(list) do if name==wanted then card=name end end
  if card~="phone" then
    place(self,card)
    if card=="radio" then self.radio:start() end
  end
  self.picked=card
end

-- Straight to a card, or to a call.
function Gear:open(card,contact)
  self.started=true
  if contact then
    for i,id in ipairs(self.contacts) do if id==contact then self.cursor=i end end
    self.first=math.max(1,self.cursor-5)
    self.picked,self.tuning="phone",true
    return call(self)
  end
  if card=="settings" then settings(self) end
  if card~="phone" then place(self,card) end
  if card=="radio" then self.radio:start() end
  self.picked=card
end

local function close(self)
  Sound.effect(self,Sound.cancel)
  local now=current(self)
  for id,card in pairs(cards) do if card==now then self.player.gearCard=id end end
  if self.radio then self.radio:leave() end
  return self.onClose()
end

-- PokegearApp_HandleKeyInput_SwitchApps
local function pick(self,key,cancel,confirm)
  if cancel then return close(self) end
  if confirm then
    if self.picked=="close" then return close(self) end
    if self.picked~=current(self) then return show(self,self.picked) end
    Sound.effect(self,2370)
    if self.setting then self.settings:enter() else self.tuning=true end
  elseif key=="left" or key=="right" then
    local list,at=buttons(self),1
    for i,name in ipairs(list) do if name==self.picked then at=i end end
    self.picked=list[(at-1+(key=="right" and 1 or -1))%#list+1]
    Sound.effect(self,2367)
  end
end
-- Back from the card to the strip, where its own button is.
local function leave(self)
  self.tuning,self.picked=nil,current(self)
  Sound.effect(self,Sound.cancel)
end

-- A page of the telephone book is as many rows as can be seen.
local function page(self,dir)
  local first=math.max(1,math.min(#self.contacts-5,self.first+6*dir))
  if first==self.first then return end
  self.cursor,self.first=self.cursor+first-self.first,first
  Sound.effect(self,2367)
end

function Gear:keypressed(key)
  start(self)
  if self.change then return end
  if self.setting and self.settings.inside then self.picked="settings" end
  if self.setting and (self.settings.inside or self.settings:busy()) then return self.settings:action(key) end
  if self.map and self.map.marks then return self.map.marks:action(key) end
  local cancel=key=="x" or key=="escape" or key=="backspace"
  local confirm=key=="z" or key=="return" or key=="space"
  local dir=key=="up" and -1 or key=="down" and 1
  if self.submenu then
    if dir then
      self.choice=(self.choice-1+dir)%menus[self.submenu].count+1
      Sound.effect(self,2369)
    elseif cancel or confirm then activate(self,cancel) end
  elseif self.lines then
    if cancel then
      if self.dial and self.audio and self.audio.stopEffect then self.audio:stopEffect(2168) end
      if not self.hangup then Sound.effect(self,2170) end
      finish(self)
    elseif confirm then advance(self) end
  elseif self.moving and (cancel or confirm) then
    if cancel then self.cursor=self.moving
    else
      table.insert(self.contacts,self.cursor,table.remove(self.contacts,self.moving))
      self.player.phoneOrder=self.contacts
    end
    self.first=math.min(self.cursor,math.max(self.first,self.cursor-5))
    self.moving=nil
    Sound.effect(self,cancel and Sound.cancel or 2369)
  elseif self.setting or not self.tuning and not self.moving then pick(self,key,cancel,confirm)
  elseif cancel then leave(self)
  -- The dial and the map read held directions themselves.
  elseif self.map then self.map:keypressed(key)
  elseif listening(self) then
    if confirm then self.radio:confirm() end
  elseif (key=="left" or key=="right") and not self.moving then page(self,key=="left" and -1 or 1)
  elseif confirm and self.contacts[self.cursor] then
    self.submenu,self.choice="contact",1
    Sound.effect(self,2369)
  elseif dir and self.contacts[self.cursor+dir] then
    self.cursor=self.cursor+dir
    self.first=math.min(self.cursor,math.max(self.first,self.cursor-5))
    Sound.effect(self,2367)
  end
end

function Gear:mousepressed(x,y,button)
  if button~=1 then return end
  x,y=x/2,y/2
  start(self)
  if self.change then return end
  if self.setting and (self.settings:busy() or y<160) then return self.settings:pointer(x,y) end
  if self.map and self.map.marks then return self.map.marks:pointer(x,y) end
  local m=menus[self.submenu]
  if m then
    local i=math.floor((y-m.y-4)/24)+1
    if x>=m.x and x<248 and i>=1 and i<=m.count then
      self.choice=i
      return self:keypressed("z")
    end
    return self:keypressed("x")
  elseif self.lines then return self:keypressed("z") end
  -- On one display the show covers the strip. A tap brings the strip back.
  if self.tuning and listening(self) and y>=144 and not (self.game and self.game.dualScreen) then return self:keypressed("x") end
  if y>=160 then
    if x>=204 and not self.moving then return close(self) end
    if self.moving or x<8 or x>=200 then return end
    local card=x>=152 and "phone" or x>=104 and "map" or x>=56 and "radio" or "settings"
    if card==current(self) then return end
    for _,name in ipairs(buttons(self)) do if name==card then return show(self,card) end end
  elseif listening(self) then
    self.tuning=true
    self.radio:pointer(x,y)
  elseif self.map then
    if self.map:mousepressed(x,y) then self.tuning=true end
  else
    if x>=230 then
      self.tuning=true
      return page(self,y<80 and -1 or 1)
    end
    if y>=8 and y<152 then
      local index=self.first+math.floor((y-8)/24)
      if self.contacts[index] then self.tuning,self.cursor=true,index; self:keypressed("z") end
    end
  end
end

function Gear:update(dt)
  self.time=self.time+dt
  -- src/application/pokegear/phone/phone_contact_list_ui.c:181
  if not (self.submenu or self.lines or self.moving) then self.beat=(self.beat or 0)+dt end
  start(self)
  if self.change then switch(self,dt) end
  if listening(self) then self.radio:update(dt) end
  if self.setting then self.settings:update(dt) end
  if self.map and not self.change then self.map:update(dt) end
  if self.hangup then
    self.hangup=self.hangup+dt*30
    if self.hangup>=33 then finish(self) end
  elseif self.nowhere and self.nowhere<66 then
    local before=self.nowhere
    self.nowhere=before+dt*30
    if before<33 and self.nowhere>=33 then Sound.effect(self,2170) end
  elseif self.dial then
    local audio=self.audio
    if audio and audio.effectPlaying and audio:effectPlaying(2168) then return end
    if self.dial==1 then self.dial=2; Sound.effect(self,2168)
    else self.dial=nil end
  elseif self.lines then
    self.printed=self.printed+dt*require("src.core.game4.TextSpeed")(self.player.settings)
  end
end

local sbox="a/1/6/5"
local function load(self)
  local cart=self.cart
  local skin=Settings.skin(self.player)
  self.strip=Art.screen(cart,gear,48+skin,54+skin,30+skin)
  self.phone=Art.screen(cart,phone,28+skin,34+skin,10+skin,{height=296})
  self.colors=Widgets.colors(cart,phone,10+skin)
  self.call=Art.screen(cart,phone,16+skin,22+skin,4+skin)
  self.clock=Art.screen(cart,gear,36+skin,42+skin,24+skin)
  self.clockParts,self.parts={},{}
  for i=0,23 do self.clockParts[i]=Art.cell(cart,gear,6+skin,12,i,skin) end
  for i=0,10 do self.parts[i]=Art.cell(cart,phone,1,2,i,0) end
  local quad=love.graphics.newQuad
  self.phoneClip=quad(0,0,256,160,256,296)
  self.tooltip=quad(0,192,256,32,256,296)
  self.bar=quad(0,0,256,32,256,96)
  self.blank=quad(0,64,48,32,256,96) -- src/application/pokegear/main/pokegear_app_ui.c:122
  self.phoneButton=quad(152,32,48,32,256,96)
  self.radioButton=quad(56,32,48,32,256,96)
  self.settingsButton=quad(8,32,48,32,256,96)
  self.mapButton=quad(104,32,48,32,256,96)
end

-- TouchscreenListMenu_DrawButtons. The borders between two buttons have
-- distinct graphics for a selected row immediately above or below them.
local function drawMenu(self,m)
  local g=love.graphics
  if not self.tiles then
    self.tileColors=Widgets.colors(self.cart,sbox,0)
    self.tiles=Art.tiles(self.cart,sbox,1,0,3,9)
    self.quads={}
    for i=0,26 do self.quads[i]=g.newQuad(i%3*8,math.floor(i/3)*8,8,8,24,72) end
  end
  local w,c=248-m.x,self.tileColors
  local function border(y,t)
    g.setColor(1,1,1,1)
    for x=0,w-8,8 do
      local offset=x==0 and 0 or x==w-8 and 2 or 1
      g.draw(self.tiles,self.quads[t+offset],m.x+x,y)
    end
  end
  -- In single-screen mode keep the caller's prompt visible at the bottom.
  local y=m.y
  for i=1,m.count do
    local active=self.choice==i
    if i==1 then border(y,active and 12 or 0)
    else border(y,active and 24 or i-1==self.choice and 18 or 6) end
    for j=1,2 do
      g.setColor(1,1,1,1)
      g.draw(self.tiles,self.quads[active and 15 or 3],m.x,y+8*j)
      g.draw(self.tiles,self.quads[active and 17 or 5],240,y+8*j)
    end
    g.setColor(c[3])
    g.rectangle("fill",m.x+8,y+8,w-16,16)
    self.bold:draw(self.text:message(271,m.base+i-1),m.x+w/2,y+8,{color=c[1],shadow=c[2],align="center"})
    y=y+24
  end
  border(y,self.choice==m.count and 21 or 9)
end

local function drawClock(self)
  local g,parts=love.graphics,self.clockParts
  local date=os.date("*t")
  g.setColor(1,1,1,1)
  g.draw(self.clock)
  local digits=("%02d%02d"):format(date.hour,date.min)
  for i,x in ipairs({70,86,110,126}) do parts[(tonumber(digits:sub(i,i))+9)%10](x,46) end
  parts[10](98,46)
  parts[10+date.wday](173,48)
  -- Whether somebody can be called from here.
  local row=Maps.all[self.player.map]
  parts[row and not row.callOut and 19 or 18](197,48)
  if self.setting then return end
  local _,sunk=veil(self)
  local card=not self.lines and (listening(self) and self.radio or self.map)
  if card and sunk==0 then return card:drawPanel() end
  if card then
    local top,depth=unpack(slides[current(self)])
    if sunk>=depth then return end
    g.push("all")
    local ax,ay=g.transformPoint(0,top)
    local bx,by=g.transformPoint(256,192)
    g.intersectScissor(ax,ay,bx-ax,by-ay)
    g.translate(0,sunk)
    card:drawPanel()
    return g.pop()
  end
  if sunk>0 then return end
  g.draw(self.call)
  if not self.lines then return end
  self.font:draw(self:entry(self.caller).name,32,128,white)
  local speech
  if self.dial then speech=self.text:message(271,29+self.dial)
  elseif self.nowhere and self.nowhere<66 then speech=self.text:message(271,30+math.floor(self.nowhere/11))
  elseif self.hangup then speech=self.text:message(271,33+math.floor(self.hangup/11))
  else
    speech=self.lines[self.page]
    local n=math.min(math.floor(self.printed),#speech)
    while n>0 and (speech:byte(n+1) or 0)>=128 and speech:byte(n+1)<192 do n=n-1 end
    speech=speech:sub(1,n)
  end
  self.font:draw(speech,16,152,white)
end

local function drawContacts(self)
  local g,c=love.graphics,self.colors
  g.draw(self.phone,self.phoneClip,0,0)
  for i=0,5 do
    local k,y=self.first+i,8+24*i
    local entry=self.book[self.contacts[k]]
    local offset=(k%2==1 and 44 or 41)
    g.setColor(c[offset])
    g.rectangle("fill",16,y,82,20)
    g.setColor(c[offset+1])
    g.rectangle("fill",98,y,126,20)
    g.setColor(c[offset+2])
    g.rectangle("fill",16,y+20,208,i<5 and 4 or 2) -- src/application/pokegear/phone/phone_contact_list_ui.c:480
    g.rectangle("fill",16,y,2,7)
    for j=9,17,4 do g.rectangle("fill",17,y+j,2,2) end
    if entry then
      local active=self.moving==k or (self.submenu or self.lines) and self.cursor==k
      local ink=active and 35 or 33
      self.bold:draw(entry.name,24,y+2,{color=c[ink],shadow=c[ink+1]})
      if entry.role then self.font:draw(entry.role,102,y+2,{color=c[ink+4],shadow=c[ink+5]}) end
      if self.moving then
        g.setColor(1,1,1,1)
        self.parts[k==self.cursor and 8 or 9](16,y+10)
      end
    end
  end
  g.setColor(1,1,1,1)
  local phase=math.floor(self.time*4)%2
  if self.tuning and not self.moving and not self.rung and #self.contacts>0 then
    -- Its corners beat outwards.
    local y,out=(self.cursor-self.first)*24+8,2*(math.floor((self.beat or 0)*4)%2)
    self.parts[4](16-out,y-out)
    self.parts[5](16-out,y+22+out)
    self.parts[6](224+out,y-out)
    self.parts[7](224+out,y+22+out)
  end
  if self.first>1 then self.parts[phase](124,8) end
  if self.first+5<#self.contacts then self.parts[2+phase](124,156) end
end

function Gear:draw()
  start(self)
  if not self.strip then load(self) end
  local g,f=love.graphics,self.font
  local dual=self.game and self.game.dualScreen
  local m=menus[self.submenu]
  if dual then
    self.game:screen(1)
    drawClock(self)
    if self.setting then Ui.curtain(self.settings,1) end
    self.game:screen(2)
  elseif self.lines then
    drawClock(self)
    if m then drawMenu(self,m) end
    return
  end
  g.setColor(1,1,1,1)
  local function name(label)
    g.setColor(0.08,0.17,0.39,0.85)
    g.rectangle("fill",4,4,f:width(label)+20,22,4,4)
    g.setColor(1,1,1)
    f:draw(label,14,7,white)
  end
  if self.setting then self.settings:drawLower()
  elseif self.map then
    self.map:draw()
    local label=not dual and self.map:name()
    if label then name(label) end
  elseif listening(self) then
    self.radio:draw(not dual)
    if self.tuning and not dual then return end
    g.setColor(1,1,1,1)
  else drawContacts(self) end
  local dark=veil(self)
  if dark>0 then
    g.setColor(0,0,0,dark)
    g.rectangle("fill",0,0,256,192)
    g.setColor(1,1,1,1)
  end
  g.draw(self.strip,self.bar,0,160)
  -- The blank card tiles are transparent. Erase the stale icons before
  -- drawing them, as the DS replaces those tilemap entries in place.
  local function blank(x)
    g.setColor(0,0,0)
    g.rectangle("fill",x,162,48,28)
    g.setColor(1,1,1)
    g.draw(self.strip,self.blank,x,160)
  end
  if not self.radio then blank(56) end
  if not self.player.mapCard then blank(104) end
  -- A chosen card's button is lit before the card is there.
  local lit=self.change and self.change.card or current(self)
  g.draw(self.strip,self[lit.."Button"],middles[lit]-24,160)
  if not (self.tuning or self.change or self.lines or self.setting and self.settings.inside) then
    local x,beat=middles[self.picked],2*(math.floor(self.time*4)%2)
    self.clockParts[20](x-16+beat,166+beat)
    self.clockParts[21](x-16+beat,186-beat)
    self.clockParts[22](x+16-beat,166+beat)
    self.clockParts[23](x+16-beat,186-beat)
  end
  if self.setting and not self.change then
    self.settings:drawOver()
    Ui.curtain(self.settings,2)
  end
  if m or self.moving then
    local hint=self.moving and 21 or self.submenu=="sort" and 22+self.choice or self.lines and 22 or 20
    g.setColor(0,0,0)
    g.rectangle("fill",0,160,256,32)
    g.setColor(1,1,1)
    g.draw(self.phone,self.tooltip,0,160)
    f:draw(self.text:message(271,hint),128,168,centered)
    if m then drawMenu(self,m) end
  elseif self.lines then
    g.setColor(0,0,0,0.5)
    g.rectangle("fill",0,0,256,192)
    g.setColor(1,1,1)
    self.parts[10](128,160)
  end
  if self.map and self.map.marks then self.map.marks:drawOver() end
end

return Gear
