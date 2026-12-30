-- The upper screen of the Boxes: who the hand is on (pc_box_text.c,
-- pc_box_sprites.c), with the moves on a panel that comes from the right, or
-- the held item on one from below. With one screen a small version of it is in
-- the free corner of the touch screen.
local Forms = require("src.core.game4.Forms")
local Graphics = require("src.import.gen5.Graphics")
local Identity = require("src.core.game4.Identity")
local Inventory = require("src.core.game4.Inventory")
local Markings = require("src.core.game4.Markings")
local Roster = require("src.core.game4.battle.Roster")
local Shiny = require("src.core.game4.battle.Shiny")
local Widgets = require("src.core.game4.battle.Widgets")
local Art = require("src.core.game4.UiArt")
local Info = {}
local floor = math.floor
local fonts, pal = "a/0/1/6", 7

local function inks(self)
  if not self.upperInks then
    local c=self:kit():palette(7,fonts)
    self.upperInks={plain={color=c[1],shadow=c[2]},male={color=c[7],shadow=c[8]},female={color=c[3],shadow=c[4]}}
  end
  return self.upperInks
end
local function write(self,text,x,y,ink) if text then self.ui.normal:draw(text,x,y,inks(self)[ink or "plain"]) end end

-- "Lv" and "No." are glyphs of the small digits, two tiles each.
local function glyph(self,first,x,y)
  self.glyphs=self.glyphs or {}
  if not self.glyphs[first] then
    local tiles,colors=Graphics.ncgr(Art.member(self.cart,fonts,5)),self:kit():palette(7,fonts)
    local data=love.image.newImageData(16,8)
    for at=0,127 do
      local ink=tiles:getPixel(first+floor(at/8)%2,at%8,floor(at/16))
      if ink>0 then data:setPixel(at%16,floor(at/16),colors[ink][1],colors[ink][2],colors[ink][3],1) end
    end
    self.glyphs[first]=love.graphics.newImage(data)
    self.glyphs[first]:setFilter("nearest","nearest")
    data:release()
  end
  love.graphics.draw(self.glyphs[first],x,y)
end

local Species = require("src.core.game4.Species")
function Info:number(species)
  if self.player.nationalDex then return Species.national(self.cart,species) end
  if Species.added(species) then return 0 end
  local low,high=self.cart:member("a/1/3/8",0):byte(species*2+1,species*2+2)
  return low+high*256
end

-- What is worked out from a record, once each time it is shown.
local function known(self)
  local record=self.info
  if self.seen~=record or self.seenAt~=self.shownAt then
    local mon=Roster.mon(self.cart,record)
    self.seen,self.seenAt=record,self.shownAt
    self.facts={mon=mon,shiny=not record.egg and Shiny.of(self.player,record),gender=not record.egg and Widgets.gender(mon)}
  end
  return self.facts
end

local function picture(self,x,y)
  local record,facts=self.info,known(self)
  local species,form=Forms.shown(record)
  local image=self:kit():picture(record.egg and 0 or species,form,false,facts.mon.gender==1,facts.shiny)
  love.graphics.draw(image,x-40,y-40)
end

local function moves(self,kit)
  local at,mon=self.panels.moves,known(self).mon
  if at.x>=32 or mon.egg then return end
  -- The names stand on two rows of tiles each, a light one and a dark one.
  love.graphics.draw(kit:layer(6,86,pal,{key="moves",at=function(col,line)
    if col>=1 and line>=1 and line<=8 then return 0x1000+(line%2==1 and 11 or 1) end
  end}),at.x*8,at.y*8)
  for i=1,4 do
    local move=mon.moves[i]
    kit:print(move and self.ui:move(move) or self.ui.text:message(750,0) or "",at.x*8+8,at.y*8+16*i-8,pal,1,1,2)
  end
end

local function item(self,kit)
  local at,id=self.panels.item,self.described
  if at.y>=24 or not id then return end
  local x,y=0,at.y*8
  love.graphics.draw(kit:layer(6,85,pal,{w=32,h=9}),x,y)
  local c=kit:palette(pal)
  love.graphics.setColor(c[16+13])
  love.graphics.rectangle("fill",8,y+8,96,16)
  love.graphics.rectangle("fill",32,y+24,216,48)
  love.graphics.setColor(1,1,1)
  kit:print(Inventory.name(self.cart,id) or "",8,y+8,pal,1,1,2)
  kit:print(self.game.dialogue:message(221,id,nil,true) or "",32,y+24,pal,1,1,2)
  local image=Inventory.icon(self.cart,id)
  if image then love.graphics.draw(image,6,y+28) end
end

local function label(self,id,vars) return self.game.dialogue:message(24,id,vars) end

function Info:upper()
  local g,kit,record=love.graphics,self:kit(),self.info
  g.setColor(1,1,1)
  kit:back(pal)
  g.draw(kit:layer(6,5,pal,{key=record and (record.markings or 0) or "none",at=function(col,line,entry)
    if line==18 and col>=15 and col<=20 then
      local on=record and Markings.on(record,col-15)
      return floor(entry/4096)*4096+(on and 58 or 26)+col-15
    end
  end}))
  write(self,self.game.dialogue:message(25,50+self.mode),8,8)
  for i=0,2 do write(self,label(self,87+i),8,88+32*i) end
  if record then
    local facts=known(self)
    local mon=facts.mon
    write(self,self.ui:species(mon),8,56)
    if record.egg then
      for i=0,1 do write(self,label(self,93),8,104+32*i) end
    else
      write(self,self.ui.text:message(237,mon.species),64,40)
      local number=Info.number(self,mon.species)
      if number>0 then
        glyph(self,13,8,45)
        write(self,("%03d"):format(number),24,40)
      end
      glyph(self,11,32,77)
      write(self,tostring(mon.level),48,72)
      if facts.gender then write(self,label(self,82+facts.gender),128,40,facts.gender==1 and "female" or "male") end
      write(self,self.ui.text:message(34,Identity.nature(record)),8,104)
      write(self,self.ui.text:message(720,mon.ability),8,136)
      local first,second=mon.primary,mon.secondary
      self.ui:typeIcon(first,144,40)
      if second and second~=0 and second~=first then self.ui:typeIcon(second,178,40) end
    end
    write(self,record.item and Inventory.name(self.cart,record.item) or label(self,92),8,168)
    picture(self,140,100)
    if self.mode~=3 then moves(self,kit) end
  end
  if self.mode==3 then item(self,kit) end
end

-- With one screen: the picture, name, level and item, where the board is free.
function Info:preview()
  local record=self.info
  self:border(176,8,10,18)
  if not record then return end
  local facts=known(self)
  local x=181
  picture(self,216,54)
  write(self,self.ui:species(facts.mon),x,92)
  if not record.egg then
    glyph(self,11,x,111)
    write(self,tostring(facts.mon.level),x+16,106)
    if facts.gender then write(self,label(self,82+facts.gender),x+58,106,facts.gender==1 and "female" or "male") end
  end
  write(self,record.item and Inventory.name(self.cart,record.item) or label(self,92),x,120)
end

return Info
