-- The Wi-Fi Club's connection screen (wifi_club_app.c), on a system that has
-- never been online: it asks whether to save the user information, looks for an
-- access point, finds none, and asks whether to try again. The game puts it on
-- the touch screen. Nothing is really looked for, unless a desk names what the
-- server has to offer: then it connects when the server does.
local Art=require("src.core.game4.UiArt")
local Binary=require("src.import.gen5.Binary")
local Input=require("src.core.Input")
local TextSpeed = require("src.core.game4.TextSpeed")
local Sound=require("src.core.game4.field.Sound")
local Link=require("src.core.game4.global.Link")
local WifiClub={connected=2}
WifiClub.__index=WifiClub
local path,music="a/0/8/8",1149
local frame=1/60
local fading=6*frame
-- How long a DS looks for an access point is up to its Wi-Fi library, which
-- the decompilation doesn't time. This is a stand-in.
local searching=6
local noAccessPoint="50099"
local white={color={1,1,1},shadow={0.6,0.6,0.6}}
local names={title=21,connect=17,again=88,save=18,connecting=23,failed=5}

function WifiClub.open(game,done,needs)
  local self=setmetatable({game=game,done=done,needs=needs,time=0,shade=1,shading=-1},WifiClub)
  game.audio:play(music,true)
  if needs then self:say(800,names.connect) else self:notice(names.save) end
  self:ask(needs and 10 or 16,function(yes) if yes then self:connect() else self:leave(1) end end)
  game.fieldPanel=true
  game.menu=self
  return self
end

local function text(self,bank,id,values)
  return (self.game.dialogue:message(bank,id,values,true):gsub("[\r\n\f]+$",""))
end

function WifiClub:notice(id,values)
  self.window,self.message,self.searching=text(self,800,id,values),nil,nil
end

-- shown counts letters; a message about the connection comes at full speed.
function WifiClub:say(bank,id,fast)
  self.message,self.window,self.shown,self.fast=text(self,bank,id),nil,0,fast
end

function WifiClub:ask(row,answer) self.question={row=row,no=false,answer=answer} end

function WifiClub:connect()
  self:say(800,names.connecting,true)
  self.searching=0
  if not self.needs then return end
  local terminal=Link.terminal(self.game)
  self.link=Link.job(function()
    local features=terminal:features()
    return features and features[self.needs]
  end)
end

-- The search is over: the notice can be put away after 30 updates.
function WifiClub:fail()
  self:notice(names.failed,{noAccessPoint})
  self.pause=30*frame
end

function WifiClub:again()
  self:say(778,names.again)
  self.asking=true
end

function WifiClub:leave(result) self.result,self.shading=result,1 end

local function choose(self,no)
  local q=self.question
  q.no,q.chosen=no,0
  self.game:effect(Sound.prompt)
end

function WifiClub:keypressed(key)
  if self.shading or self.result then return end
  local q=self.question
  if q then
    if q.chosen then return end
    if key=="z" then choose(self,q.no) elseif key=="x" then choose(self,true)
    elseif key=="up" or key=="down" then
      q.no=not q.no
      self.game:effect(Sound.select)
    end
  elseif self.window and not self.pause and (key=="z" or key=="x") then self:again() end
end

function WifiClub:mousepressed(x,y)
  if self.shading or self.result then return end
  local q=self.question
  if not q then
    if self.window and not self.pause then self:again() end
    return
  end
  if q.chosen then return end
  local row=math.floor((y/2-8*q.row)/32)
  if x/2>=200 and x/2<248 and (row==0 or row==1) then choose(self,row==1) end
end

function WifiClub:update(dt)
  self.time=self.time+dt
  if self.shading then
    self.shade=math.max(0,math.min(1,self.shade+self.shading*dt/fading))
    if self.shade==0 then self.shading=nil end
    if self.shade==1 and self.result then
      local done=self.done
      if not done then return end
      self.done,self.game.menu=nil,nil
      -- The field starts its own music again.
      self.game.audio:play(self.game.player.map)
      done(self.result)
    end
    return
  end
  if self.pause then self.pause=self.pause>dt and self.pause-dt or nil end
  local q=self.question
  if q and q.chosen then
    q.chosen=q.chosen+dt
    -- The button blinks twice before the answer counts.
    if q.chosen<9*frame then return end
    self.question=nil
    return q.answer(q.no==false)
  end
  if self.message and self.shown<#self.message then
    local speed=TextSpeed(self.game.player.settings)
    self.shown=self.shown+dt*((self.fast or Input:isDown("b")) and 180 or speed)
  elseif self.asking then
    self.asking=nil
    self:ask(10,function(yes) if yes then self:connect() else self:leave(8) end end)
  end
  if self.searching then
    self.searching=self.searching+dt
    if not self.link then
      if self.searching>=searching then self:fail() end
    elseif self.shown>=#self.message then
      local over,found=self.link()
      if not over then return end
      self.link=nil
      if found then self:leave(WifiClub.connected) else self:fail() end
    end
  end
end

-- ------- drawing

local function background(self,tiles,map)
  local cart=self.game.cart
  local out={base=Art.screen(cart,path,tiles,map,3,{opaque=true})}
  -- Row 0 of the colours runs through the four rows of file 5 and back. The
  -- other rows stand still: here they point past the end of that file.
  local data=Art.member(cart,path,map)
  local sections,r=Binary.sections(data,"RCSN")
  local start=sections.NRCS.dataOffset+12
  local cells={data:sub(1,start)}
  for at=start,start+32*24*2-2,2 do
    local cell=r.u16(at)
    cells[#cells+1]=string.char(cell%256,math.floor(cell/256)%16+(cell>=4096 and 0xF0 or 0))
  end
  cells=table.concat(cells)
  for i=0,3 do out[i]=Art.screen(cart,path,tiles,cells,5,{bank=-i}) end
  return out
end

local function drawBackground(self,screen)
  local g=love.graphics
  -- 21 steps of two pictures each, there and back again.
  local at=math.floor(self.time*30)%40
  if at>20 then at=40-at end
  local from,part=math.floor(at/7),at%7
  g.setColor(1,1,1)
  g.draw(screen.base)
  g.draw(screen[from])
  if part>0 then
    g.setColor(1,1,1,math.min(16,part*3)/16)
    g.draw(screen[from+1])
  end
  g.setColor(1,1,1)
end

WifiClub.background,WifiClub.drawBackground=background,drawBackground

function WifiClub.icon(self,hud,time)
  self.icons=self.icons or {}
  local i=math.floor(time*60/16)%8
  self.icons[i]=self.icons[i] or Art.tiles(hud.cart,"a/0/3/8",23,26+hud.frameId,2,2,{first=4*i})
  love.graphics.setColor(1,1,1)
  love.graphics.draw(self.icons[i],240,168)
end

local function veil(self)
  if self.shade>0 then
    love.graphics.setColor(0,0,0,math.floor(self.shade*6+0.5)/6)
    love.graphics.rectangle("fill",0,0,256,192)
  end
end

function WifiClub:draw()
  local g,game=love.graphics,self.game
  local hud,cart=game.hud,game.cart
  self.lower=self.lower or background(self,2,6)
  drawBackground(self,self.lower)
  hud.font:draw(text(self,778,names.title),128,8,{color=white.color,shadow=white.shadow,align="center"})
  if self.window then
    hud:window(32,32,184,128)
    local y=32
    for line in (self.window.."\n"):gmatch("(.-)\n") do
      hud.font:draw(line,32,y)
      y=y+16
    end
  elseif self.message then
    hud.frameId=game.player.settings and game.player.settings[6] or 0
    local count=math.min(#self.message,math.floor(self.shown))
    while count>0 and (self.message:byte(count+1) or 0)>=128 and self.message:byte(count+1)<192 do count=count-1 end
    hud:message(self.message:sub(1,count))
    if self.searching then WifiClub.icon(self,hud,self.searching) end
  end
  local q=self.question
  if q then
    local lit=not q.chosen or math.floor(q.chosen/frame/2)%2==0
    self.buttons=self.buttons or {}
    g.setColor(1,1,1)
    for i=0,1 do
      local id=2+i*2+(lit and (i==1)==q.no and 1 or 0)
      self.buttons[id]=self.buttons[id] or Art.screen(cart,"a/1/5/2",1,id,0,{bank=-i})
      g.draw(self.buttons[id],200,8*q.row+32*i)
    end
  end
  veil(self)
  if game.dualScreen then
    game:screen(1)
    self.upper=self.upper or background(self,11,12)
    drawBackground(self,self.upper)
    veil(self)
  end
end

return WifiClub
