-- How the screens for renting and trading look (battle_factory_app_gfx.c).
-- FactoryRental.lua says what there is to see.
local Art = require("src.core.game4.UiArt")
local Page = require("src.core.game4.frontier.Page")
local Portrait = require("src.core.game4.battle.Portrait")
local Widgets = require("src.core.game4.battle.Widgets")
local Look = {}
Look.__index = Look
local floor = math.floor
local rooms, props, fonts, touch = "a/1/8/3", "a/1/8/4", "a/0/1/6", "a/1/5/2"

-- The frames around pictures and what opens before one appears.
function Look.frames(cart) return Page.sprites(cart,props,40,41,42,62) end

function Look.new(cart)
  local ui=Widgets.new(cart)
  local self=setmetatable({cart=cart,ui=ui,images={},ink=Widgets.colors(cart,fonts,7),page=Widgets.colors(cart,fonts,8),
    keys=Widgets.colors(cart,rooms,194)},Look)
  self.wall=Art.screen(cart,rooms,129,130,193,{opaque=true})
  self.belt=Art.screen(cart,rooms,4,8,149)
  self.plate=Art.screen(cart,rooms,4,144,149,{width=144,height=32})
  self.balls=Page.sprites(cart,props,0,2,1,52)
  self.frames=Look.frames(cart)
  self.order=Page.sprites(cart,props,43,44,45,63)
  -- A slot in white, for what blinks.
  local palette=Art.member(cart,props,62)
  self.white=Page.sprites(cart,props,40,41,42,palette:sub(1,40)..("\255\127"):rep((#palette-40)/2))
  return self
end

local function kept(self,key,make)
  self.images[key]=self.images[key] or make()
  return self.images[key]
end

-- The shades behind the belt take turns, by palette.
local function floorOf(self,palette)
  return kept(self,"floor"..palette,function()
    return Art.screen(self.cart,rooms,4,7,149,{opaque=true,bank=5-palette})
  end)
end

local function inks(colors,ink,shadow) return {color=colors[ink],shadow=colors[shadow]} end
local function name(self,mon,x,y)
  self.ui.normal:draw(self.ui.text:message(237,mon.species),x+4,y,inks(self.ink,15,2))
  local gender=Widgets.gender(mon)
  if gender then
    self.ui.normal:draw(self.ui.text:message(194,26+gender),x+68,y,gender==1 and inks(self.ink,3,4) or inks(self.ink,7,8))
  end
end

local function picture(self,g,slot,pic)
  local pose=1
  if pic.fade and pic.fade>0 then pose={frame=1,fade=floor(pic.fade),color=0x7FFF} end
  local image=Portrait.get(self.cart,Portrait.of(pic.mon),false,pose,pic.mon.gender==1,false)
  g.draw(image,48+80*slot+(pic.flip and 40 or -40),104,0,pic.flip and -1 or 1,1)
end

-- ------- the upper screen: who has been picked

function Look:upper(g,s)
  g.setColor(1,1,1)
  g.draw(self.wall,0,0)
  local center=s.center
  if center then self.frames.draw(center.seq,s.time-center.since,128,124) end
  if s.names then
    self.ui.normal:draw(s.p.name,8,64,s.p.sprite==97 and inks(self.ink,3,4) or inks(self.ink,7,8))
    for slot=0,2 do if s.names[slot] then name(self,s.names[slot],8+80*slot,88) end end
  end
  for slot,bank in pairs(s.slots) do
    self.frames.draw(3,0,48+80*slot,144,bank)
    if bank==3 then
      local k=floor(s.time/3)%18
      g.setColor(1,1,1,(k<9 and k or 17-k)/8)
      self.white.draw(3,0,48+80*slot,144,bank)
      g.setColor(1,1,1)
    end
  end
  for slot=0,2 do
    local pic=s.pics[slot]
    if pic and not pic.hidden then picture(self,g,slot,pic) end
  end
  if s.ready then
    for slot=0,2 do self.order.draw(slot,0,16+80*slot,176) end
    if s.mark then self.frames.draw(0,0,48+80*s.mark,144) end
  end
end

-- ------- the lower screen: Poké Balls on a belt, buttons and a message

local function button(self,g,at,id,lit)
  local x,y,w=8*at[1],8*at[2],8*at[3]
  local first=lit and 16 or 0
  g.setColor(self.keys[first+2])
  g.rectangle("fill",x,y,w,16)
  g.setColor(1,1,1)
  local text=self.ui.text:message(194,id)
  self.ui.bold:draw(text,x+floor(w/2)-floor(self.ui.bold:width(text)/2),y,
    {color=self.keys[first+15],shadow=self.keys[first+14]})
end

local function row(self,which,bank)
  return kept(self,"row"..which..bank,function()
    return Art.screen(self.cart,rooms,134,135+which,194,{height=which==0 and 56 or 32,bank=-bank})
  end)
end

local function buttons(self,g,s)
  local top=s.row==0 and 88 or 112
  g.draw(row(self,s.row,0),0,top)
  for i,one in ipairs(s.labels) do
    local lit=s.lit==i
    if lit then
      local x,y,w=8*one[1],8*one[2],8*one[3]
      local image=row(self,s.row,1)
      self.quad=self.quad or g.newQuad(0,0,1,1,1,1)
      self.quad:setViewport(x,y-top,w,16,image:getDimensions())
      g.draw(image,self.quad,x,y)
    end
    button(self,g,one,one[4],lit)
  end
end

local function answers(self,g,ask)
  for i=0,1 do
    local lit=ask.lit and (i==1)==ask.no
    g.draw(kept(self,"answer"..i..tostring(lit),function()
      return Art.screen(self.cart,touch,1,2+2*i+(lit and 1 or 0),0,{bank=-i})
    end),200,80+32*i)
  end
end

function Look:lower(g,s)
  g.setColor(1,1,1)
  g.draw(floorOf(self,s.shade),0,0)
  local x=-(s.belt%256)
  g.draw(self.belt,x,0)
  g.draw(self.belt,x+256,0)
  if s.icon then g.draw(self.plate,56,0) end
  if s.ask then answers(self,g,s.ask) end
  if s.row then buttons(self,g,s) end
  if s.icon then name(self,s.icon,96,8) end
  if s.message then
    self.ui:partyMessage(nil,s.p.settings and s.p.settings[6] or 0,27,4)
    local font=self.small or require("src.core.game4.Font").new(self.cart,1)
    self.small=font
    font:draw(s.message,17,153,inks(self.page,1,2))
  end
  if s.icon then self.ui:icon(s.icon,64,-4,0) end
  for i,ball in ipairs(s.balls) do
    if not ball.hidden then
      if s.ask then g.setColor(1,1,1,6/16) end
      -- These run at half the speed of other sprites.
      self.balls.draw(ball.seq,(s.time-ball.since)/2,ball.x,ball.y,ball.picked and 0 or 1)
      g.setColor(1,1,1)
      local at=not s.trade and s.ready and s:chosen(i-1)
      if at then self.order.draw(at,0,ball.x-4,ball.y+4) end
    end
  end
  if s.ready then
    if s.button and not s.button.hidden then self.balls.draw(s.button.seq,0,s.button.x,s.button.y,0) end
    if s.cursor and not s.cursor.hidden then self.balls.draw(2,0,s.cursor.x,s.cursor.y,s.cursor.bank) end
  end
end

return Look
