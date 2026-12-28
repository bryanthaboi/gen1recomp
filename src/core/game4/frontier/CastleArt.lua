-- How the Battle Castle's two screens look (battle_castle_display.c and the
-- drawing halves of battle_castle_party_app.c and
-- battle_castle_opponent_app.c). CastleScreen.lua, CastleParty.lua and
-- CastleFoes.lua say what there is to see. The four levels of the original's
-- backgrounds are drawn from the back to the front.
local Art = require("src.core.game4.UiArt")
local Font = require("src.core.game4.Font")
local Inventory = require("src.core.game4.Inventory")
local Page = require("src.core.game4.frontier.Page")
local Portrait = require("src.core.game4.battle.Portrait")
local Widgets = require("src.core.game4.battle.Widgets")
local Look = {}
Look.__index = Look
local floor, max, min = math.floor, math.max, math.min
local rooms, props, fonts, touch, lists, marks = "a/1/8/3", "a/1/8/4", "a/0/1/6", "a/1/5/2", "a/1/6/5", "a/0/2/1"
local EXIT = 3

-- Cursors, bars and what runs once. They are at half the speed of others.
function Look.frames(cart) return Page.sprites(cart,props,15,17,16,55) end

function Look.new(cart)
  local ui=Widgets.new(cart)
  local self=setmetatable({cart=cart,ui=ui,images={},ink=Widgets.colors(cart,fonts,7),page=Widgets.colors(cart,fonts,8),
    sky=Widgets.colors(cart,rooms,190),message=Font.new(cart,1),castle=Look.frames(cart),
    held=Page.sprites(cart,marks,20,19,18,21),quads={}},Look)
  -- The printer for small numbers takes the letters' colors.
  self.small=Art.tiles(cart,fonts,5,7,23,1,{clear=15})
  self.menu,self.menuInk=Art.tiles(cart,lists,1,0,3,9),Widgets.colors(cart,lists,0)
  for i=0,26 do self.quads[i]=love.graphics.newQuad(i%3*8,floor(i/3)*8,8,8,24,72) end
  return self
end

local function kept(self,key,make)
  self.images[key]=self.images[key] or make()
  return self.images[key]
end
local function screen(self,g,tiles,map,palette,opts)
  g.setColor(1,1,1)
  g.draw(kept(self,tiles.."/"..map.."/"..(opts and opts.bank or ""),function()
    return Art.screen(self.cart,rooms,tiles,map,palette,opts)
  end),0,0)
end

local function inks(colors,ink,shadow,first) return {color=colors[(first or 0)+ink],shadow=colors[(first or 0)+shadow]} end
local function number(self,n,x,y)
  local text=tostring(n)
  for i=1,#text do love.graphics.draw(self.small,self.ui.digits[text:byte(i)-48],x+8*(i-1),y) end
end

-- align is nil, "right" or "center".
local function put(self,text,x,y,ink,align)
  local font=self.ui.normal
  if align=="right" then x=x-font:width(text) elseif align=="center" then x=x-floor(font:width(text)/2) end
  font:draw(text,x,y,ink)
end
local function word(self,s,id,...) return self.ui.text:message(s.bank,id,{...},true) end
local function hero(s) return s.p.sprite==97 and {3,4} or {7,8} end
-- MON_DATA_GENDER has a value for all of them. 2 is none.
local function sex(mon) return mon.gender==1 and 1 or mon.gender==2 and 2 or 0 end

-- ------- the touch screen

local function health(mon)
  if mon.hp<=0 then return 0 end
  local length=max(1,min(48,floor(mon.hp*48/mon.maxHp)))
  return mon.hp>=mon.maxHp and 4 or length>24 and 3 or length>9 and 2 or 1
end
local pace={[0]=4,20,12,6,4} -- of an icon, by health

local function row(self,g,s)
  for i,mon in ipairs(s.mons) do
    if not s.foes or s.challenge.known[i].checked then
      local state=health(mon)
      self.castle.draw(state>=3 and 15 or state==2 and 14 or 13,0,64*i,78)
    end
  end
  local plain=inks(self.ink,1,2)
  put(self,s.p.name,52,9,inks(self.ink,unpack(hero(s))))
  put(self,word(self,s,2,s.challenge:points()),120,9,plain)
  local exit=word(self,s,s.foes and 5 or 6)
  put(self,exit,224,157,plain,"center")
  for i,mon in ipairs(s.mons) do
    local x=64*i-64
    g.draw(self.small,self.ui.digits[11],40+x,33)
    g.draw(self.small,self.ui.digits[12],48+x,33)
    number(self,mon.level,56+x,33)
    local gender=sex(mon)
    if gender<2 then
      put(self,word(self,s,(s.foes and 64 or 86)+gender),80+x,33,gender==1 and inks(self.ink,3,4) or inks(self.ink,7,8))
    end
    if not s.foes or s.challenge.known[i].checked then
      number(self,mon.hp,60+x-8*#tostring(mon.hp),73)
      g.draw(self.small,self.ui.digits[10],60+x,73)
      number(self,mon.maxHp,68+x,73)
    end
  end
  for i,mon in ipairs(s.mons) do
    if s.list then g.setColor(1,1,1,6/16) end
    if s.foes and not s.challenge.known[i].checked then
      self.castle.draw(7,s.time/2,64*i-4,62)
    else
      local step=floor(s.time/pace[health(mon)])%2
      local jump=s.at==i-1 and (step==0 and -3 or 1) or 0
      self.ui:icon(mon,64*i-16,42+jump,step/4)
      if not s.foes and s.challenge.party[i].item then self.held.draw(0,0,64*i+8,62) end
    end
    g.setColor(1,1,1)
    if s.foes then
      local known=s.challenge.known[i]
      if known.stats then self.castle.draw(12,s.time/2,64*i+32,60) end
      if known.moves then self.castle.draw(12,s.time/2,64*i+32,72) end
    end
  end
  if s.at==EXIT then self.castle.draw(0,(s.time-s.since)/2,224,160)
  elseif not s.shop then self.castle.draw(1,(s.time-s.since)/2,64*s.at+72,88) end
end

-- Berries or items, six on a page, or the one that was chosen.
local buttons={[0]={0,4,16,5},{16,4,16,5},{0,9,16,5},{16,9,16,5},{0,14,16,5},{16,14,16,5},{25,20,7,4},
  back={0,20,4,4},next={6,20,4,4}}
local function shop(self,g,s)
  local list,plain=s.shop,inks(self.ink,1,2)
  local map=list.chosen and 39 or 38
  screen(self,g,34,map,156)
  if list.pressed then
    local x,y,w,h=unpack(buttons[list.pressed.button])
    local bank=list.pressed.bank
    local lit=kept(self,"pressed"..bank,function()
      return Page.view(self.cart,rooms,34,map,156,0,0,{{0,0,32,24,bank}})
    end)
    self.part=self.part or g.newQuad(0,0,8,8,256,192)
    self.part:setViewport(8*x,8*y,8*w,8*h,256,192)
    g.draw(lit,self.part,8*x,8*y)
  end
  if not list.chosen then
    local at=list.at
    if at==6 then self.castle.draw(19,(s.time-s.since)/2,228,176)
    else self.castle.draw(3,(s.time-s.since)/2,64+128*(at%2),52+40*floor(at/2)) end
  end
  local text=self.ui.text
  put(self,word(self,s,list.berries and 106 or 107),16,8,plain)
  put(self,s.p.name,128,8,inks(self.ink,unpack(hero(s))))
  put(self,word(self,s,2,("%4d"):format(s.challenge:points())),240,8,plain,"right")
  put(self,word(self,s,103,list.page+1,floor((list.count-1)/6)+1),128,168,plain,"center")
  put(self,word(self,s,105),228,168,plain,"center")
  if list.chosen then
    local item,cost=s:offer(list.chosen)
    put(self,text:message(222,item),80,64,plain)
    put(self,word(self,s,104,cost),176,64,plain)
    local icon=Inventory.icon(self.cart,item)
    if icon then g.draw(icon,52,60) end
    return
  end
  for place=0,5 do
    local item,cost=s:offer(place)
    if item then
      local x,y=24+128*(place%2),32+40*floor(place/2)
      put(self,text:message(222,item),x+4,y+4,plain)
      put(self,word(self,s,104,cost),x+100,y+20,plain,"right")
      local icon=Inventory.icon(self.cart,item)
      if icon then g.draw(icon,x-20,y+8) end
    end
  end
end

-- TouchscreenListMenu_DrawButtons
local function menu(self,g,list)
  local x,w,top,count=136,104,8*list.y,#list.items
  local function line(y,tile)
    for i=0,w+8,8 do
      g.draw(self.menu,self.quads[tile+(i==0 and 0 or i==w+8 and 2 or 1)],x+i,y)
    end
  end
  for i=0,count do
    local above,below=list.at==i,list.at==i+1
    line(top+24*i,i==0 and (below and 12 or 0) or i==count and (above and 21 or 9)
      or above and 18 or below and 24 or 6)
  end
  for i,item in ipairs(list.items) do
    local y,active=top+24*i-16,list.at==i
    for j=0,8,8 do
      g.draw(self.menu,self.quads[active and 15 or 3],x,y+j)
      g.draw(self.menu,self.quads[active and 17 or 5],x+w+8,y+j)
    end
    local ink=active and list.lit and 3 or 0
    g.setColor(self.menuInk[ink+3])
    g.rectangle("fill",x+8,y,w,16)
    g.setColor(1,1,1)
    self.ui.bold:draw(item,x+8+floor((w-self.ui.bold:width(item))/2),y,
      {color=self.menuInk[ink+1],shadow=self.menuInk[ink+2]})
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
  screen(self,g,s.foes and 48 or 34,s.foes and 44 or 35,s.foes and 157 or 156,{opaque=true})
  row(self,g,s)
  if s.shop then shop(self,g,s) end
  local text=s.message or s.prompt and word(self,s,s.foes and 4 or 5)
  if text then
    self.ui:partyMessage(nil,s.p.settings and s.p.settings[6] or 0,s.message and 27 or 20,4)
    self.message:draw(text,17,153,inks(self.page,1,2))
  end
  if s.list then menu(self,g,s.list) end
  if s.ask then answers(self,g,s.ask) end
  for _,spark in ipairs(s.sparks) do self.castle.draw(spark.seq,(s.time-spark.since)/2,spark.x,spark.y) end
end

-- ------- the upper screen: the one the cursor is on

local function moves(self,s,mon,plain,known)
  local base=s.foes and 84 or 96
  local slash=word(self,s,s.foes and 68 or 90)
  local half=floor(self.ui.normal:width(slash)/2)
  local middle=s.foes and 224 or 228
  if known and s:rank()==1 then return put(self,word(self,s,76),104,112,plain) end
  for i=0,3 do
    local y,move=112+16*i,mon.moves[i+1]
    if known and not known.moves then
      local what=word(self,s,73)
      put(self,word(self,s,75),104,y,plain)
      put(self,slash,middle,y,plain,"center")
      put(self,what,middle-half,y,plain,"right")
      put(self,what,middle+half,y,plain)
    else
      local names={}
      names[i+1]=self.ui.text:message(750,move and move.id or 0)
      put(self,self.ui.text:message(s.bank,base+i,names) or "",104,y,plain)
      if move then
        local id=s.foes and 89 or 101
        put(self,slash,middle,y,plain,"center")
        put(self,word(self,s,id,mon.pp[move.key]),middle-half,y,plain,"right")
        put(self,word(self,s,id,move.maxPP),middle+half,y,plain)
      else put(self,word(self,s,s.foes and 90 or 102),middle,y,plain,"center") end
    end
  end
end

-- Message numbers of the labels, and of the values that follow them.
local labels={[31]={nature=72,ability=74,item=70,level=88,hp=89,stats=76},
  [33]={nature=50,ability=52,item=48,level=66,hp=67,stats=54}}
local stats={{"attack",104},{"defense",120},{"specialAttack",136},{"specialDefense",152},{"speed",168}}

local function picture(self,g,s,mon,known,y)
  if known and not known.checked then
    -- It comes in the pieces of a portrait's cell.
    kept(self,"nobody",function()
      return Art.cell(self.cart,props,39,Art.member(self.cart,"a/0/0/8",77),0,61,0,2)
    end)(48,y+40)
  else
    g.draw(Portrait.get(self.cart,Portrait.of(mon),false,1,mon.gender==1,mon.shiny or false),8,y)
  end
end

local function gender(self,s,mon,known,y)
  local plain=mon.gender==1 and inks(self.sky,3,4,240) or inks(self.sky,5,6,240)
  local which=known and (mon.gender<2 and mon.gender or nil) or not known and Widgets.gender(mon)
  if known and (mon.species==29 or mon.species==32) then which=nil end
  if which then put(self,word(self,s,(known and 64 or 86)+which),168,y,plain) end
end

local function called(self,s,mon,known)
  if known and not known.checked then return word(self,s,75) end
  return known and self.ui.text:message(237,mon.species) or self.ui:species(mon)
end

local function summary(self,g,s,mon,known)
  local plain,id=inks(self.sky,1,2,240),labels[s.bank]
  local text=self.ui.text
  put(self,called(self,s,mon,known),104,8,plain)
  gender(self,s,mon,known,8)
  put(self,word(self,s,id.level),184,8,plain)
  put(self,tostring(mon.level),208,8,plain)
  put(self,word(self,s,id.ability),104,32,plain)
  put(self,word(self,s,id.nature),104,56,plain)
  put(self,word(self,s,id.item),104,80,plain)
  put(self,word(self,s,id.hp),8,88,plain)
  put(self,known and not known.checked and word(self,s,77) or mon.hp.."/"..mon.maxHp,88,88,plain,"right")
  local shown=not known or known.stats
  put(self,shown and text:message(720,mon.ability) or word(self,s,75),160,32,plain)
  put(self,shown and text:message(34,mon.pid%25) or word(self,s,75),160,56,plain)
  put(self,shown and text:message(222,mon.item or 0) or word(self,s,75),152,80,plain)
  -- The order of the messages is Attack, Defense, Sp. Atk, Sp. Def, Speed.
  for i,stat in ipairs(stats) do
    put(self,word(self,s,id.stats+2*i-2),8,stat[2],plain)
    put(self,shown and tostring(mon[stat[1]]) or word(self,s,74),88,stat[2],plain,"right")
  end
  moves(self,s,mon,plain,known)
end

-- What the item under the cursor does, and who would get it.
local function considered(self,g,s,mon)
  local plain,list,text=inks(self.sky,1,2,240),s.shop,self.ui.text
  screen(self,g,40,41,190)
  put(self,called(self,s,mon),104,40,plain)
  gender(self,s,mon,nil,40)
  put(self,word(self,s,88),184,40,plain)
  put(self,tostring(mon.level),208,40,plain)
  put(self,word(self,s,89),104,64,plain)
  put(self,mon.hp.."/"..mon.maxHp,160,64,plain,"center")
  put(self,word(self,s,70),104,88,plain)
  put(self,text:message(222,mon.item or 0),152,88,plain)
  local item=s:offer(list.chosen or list.at)
  if item then
    self.ui.normal:draw(text:message(221,item,nil,true),32,136,plain)
    local icon=Inventory.icon(self.cart,item)
    if icon then g.draw(icon,0,144) end
  end
end

function Look:upper(g,s)
  screen(self,g,40,147,190,{opaque=true})
  local mon=s.mons[s.at+1]
  if not mon then return end
  local known=s.foes and s.challenge.known[s.at+1]
  if s.shop then
    summary(self,g,s,mon)
    considered(self,g,s,mon)
    picture(self,g,s,mon,nil,32)
  else
    summary(self,g,s,mon,known)
    picture(self,g,s,mon,known,0)
  end
end

return Look
