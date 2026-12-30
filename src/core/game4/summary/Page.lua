-- The pictures of the summary (pokemon_summary_text.c and the sprites of
-- pokemon_summary.c). Its art is in a/1/6/2, all of it with palette 0.
local DSArt = require("src.mods.DSArt")
local Widgets = require("src.core.game4.battle.Widgets")
local Portrait = require("src.core.game4.battle.Portrait")
local Forms = require("src.core.game4.Forms")
local Markings = require("src.core.game4.Markings")
local Inventory = require("src.core.game4.Inventory")
local Identity = require("src.core.game4.Identity")
local Actors = require("src.core.game4.Actors")
local Ribbons = require("src.core.game4.summary.Ribbons")
local Memo = require("src.core.game4.summary.Memo")
local Pokerus = require("src.core.game4.field.Pokerus")
local Aprijuice = require("src.core.game4.Aprijuice")
local Stats = require("src.core.game4.pokeathlon.Stats")
local Page = {}
local floor = math.floor

-- Tiles, cells, animations and palette. The small pictures come from a/0/3/9.
local own="a/1/6/2"
local function small(tiles,cells,anims,palette)
  return {tiles,cells,anims,palette or 61,from="a/0/3/9",stride=1,colors=not palette and own or nil}
end
Page.sets={
  cursor={64,63,62,61,stride=1}, ribbon=small(72,71,70,Ribbons.colors), picked={8,6,7,3,stride=1},
  leaf={66,67,68,65,stride=1}, ball={25,48,47,49,from="a/0/3/9",colors=own,stride=1}, status=small(64,63,62,65), mark=small(52,51,50),
  shiny=small(58,51,50), bow=small(124,123,122), virus=small(135,134,133),
}

-- Pairs of ink and shadow in palette 13.
local plain,label,male,female={1,2},{14,15},{3,4},{5,6}
local lower,raised={14,8},{14,7}

local function write(kit,text,x,y,ink,align,font)
  if text then kit:print(text,x,y,0,13,ink[1],ink[2],align,font) end
end

-- "first / second" around the middle of the stroke.
local function pair(self,kit,first,second,x,y)
  local stroke=self:message(117)
  local wide=kit.ui.normal:width(stroke)
  local left=x-floor(wide/2)
  write(kit,stroke,left,y,plain)
  write(kit,tostring(first),left,y,plain,"right")
  write(kit,tostring(second),left+wide,y,plain)
end

-- Pixels of a bar. A little of something is never nothing.
local function pixels(now,most,length)
  if now<=0 or most<=0 then return 0 end
  return math.max(1,math.min(length,floor(now*length/most)))
end
local function bar(base,length,from,row)
  return function(col,line)
    if line~=row or col<from[1] or col>from[2] then return end
    return base+math.max(0,math.min(8,length-(col-from[1])*8))
  end
end

function Page.hpBar(mon)
  local length=pixels(mon.hp,mon.maxHp,48)
  -- CalculateHpBarColor: green above half, red up to a fifth.
  local base=mon.hp*2>mon.maxHp and 0xf097 or mon.hp*5>mon.maxHp and 0xf0b7 or 0xf0d7
  return length,base
end

local balls={[0]=2,0,2,2,0,1,1,1,1,2,2,2,2,3,3,2,0,4,5,6,7,8,9,10,11,0,0,0}
local function ball(kit,record)
  local id=record.ball or 4
  -- The Balls made from Apricorns come after the sixteen others.
  if id>=492 then id=id-475 end
  if not balls[id] then id=4 end
  kit.sets.ball[4]=49+balls[id]
  kit:sprite("ball",0,168,39,{tiles=kit.cart:member(own,24+math.max(1,id))})
end

local function picture(self,kit)
  local g,mon,record=love.graphics,self.mon,self.record
  local species,form=Forms.shown(record)
  local pose=Portrait.pose(self.cart,mon.egg and 0 or species,false,(self.tick-(self.shownAt or self.tick))/30)
  local image=kit:picture(species,form,false,mon.gender==1,self.shiny and not mon.egg,pose,mon.pid,"summary",mon)
  g.draw(image,floor(208+pose.x+.5),floor(104+pose.y+.5),pose.rotation,pose.sx,pose.sy,40,40)
end

-- Lv and the number after it.
local function level(self,kit)
  if not DSArt.level(self.mon,"summary") then return end
  if not self.lv then
    local Art=require("src.core.game4.UiArt")
    local colors=kit:palette(0)
    local tiles=require("src.import.gen5.Graphics").ncgr(Art.member(self.cart,"a/0/1/6",5))
    local data=love.image.newImageData(16,8)
    for y=0,7 do
      for x=0,15 do
        local ink=tiles:getPixel(11+floor(x/8),x%8,y)
        local c=ink==1 and colors[13*16+1] or ink==2 and colors[13*16+2]
        if c then data:setPixel(x,y,c[1],c[2],c[3],1) end
      end
    end
    self.lv=love.graphics.newImage(data)
    self.lv:setFilter("nearest","nearest")
    data:release()
  end
  love.graphics.draw(self.lv,160,53)
  write(kit,tostring(self.mon.level),176,48,plain)
end

-- What every page has on the upper screen: the picture and what is held.
local function always(self,kit)
  local mon,record=self.mon,self.record
  local ui=kit.ui
  picture(self,kit)
  for i=0,5 do kit:sprite("mark",Markings.on(record,i) and 1 or 0,200+8*i,150,{tiles=kit.cart:member("a/0/3/9",({52,56,55,57,53,54})[i+1])}) end
  ball(kit,record)
  local state=mon.hp==0 and 6 or ({paralyze=1,freeze=2,sleep=3,poison=4,toxic=4,burn=5})[mon.status]
  if state and not mon.egg then kit:sprite("status",state,232,58)
  elseif Pokerus.contagious(record) then kit:sprite("virus",0,228,54,{pal=1}) end
  if Pokerus.over(record) then kit:sprite("shiny",1,252,132,{pal=2}) end
  if self.shiny and not mon.egg then kit:sprite("shiny",0,252,72,{pal=2}) end
  write(kit,ui:species(mon),176,32,label)
  local gender=Widgets.gender(mon)
  if gender then write(kit,self:message(1+gender),248,32,gender==1 and female or male,"right") end
  if not mon.egg then level(self,kit) end
  write(kit,self:message(4),160,160,label)
  write(kit,record.item and Inventory.name(self.cart,record.item) or self:message(6),160,176,plain)
end

local stats={{"attack",0,111},{"defense",1,112},{"specialAttack",3,113},{"specialDefense",4,114},{"speed",2,115}}

local uppers={}
uppers[0]=function(self,kit)
  write(kit,self:message(23),160,8,label)
  for _,line in ipairs(Memo.lines(self.words,self.player,self.record)) do write(kit,line[2],6,8+line[1]*16,plain) end
  local leaves=self.record.shinyLeaves or 0
  if leaves>0 then
    write(kit,self:message(192),8,176,plain)
    if floor(leaves/32)%2==1 then kit:sprite("leaf",7,111,182,{pal=1,tick=self.tick})
    else
      for i=4,0,-1 do
        if floor(leaves/2^i)%2==1 then kit:sprite("leaf",6,91+10*i,182,{pal=1,tick=self.tick}) end
      end
    end
  end
end
uppers[1]=function(self,kit)
  local mon=self.mon
  local nature=Identity.nature(self.record)
  local up,down=floor(nature/5),nature%5
  write(kit,self:message(109),160,8,label)
  write(kit,self:message(110),40,24,label)
  pair(self,kit,mon.hp,mon.maxHp,116,24)
  for i,stat in ipairs(stats) do
    local y=32+16*i
    local ink=up~=down and (stat[2]==up and raised or stat[2]==down and lower) or label
    write(kit,self:message(stat[3]),24,y,ink)
    write(kit,tostring(mon[stat[1]]),128,y,plain,"right")
  end
  write(kit,self:message(116),3,136,label)
  write(kit,self.words:message(720,mon.ability),72,136,plain)
  write(kit,self.words:message(722,mon.ability,nil,true),3,152,plain)
end
-- How it does in the Pokéathlon today, and what an Aprijuice changed, for
-- whoever has been to the Dome (FLAG_0x982). In a Box no juice counts.
local performance,athletic={5,1,3,2,4},"2434"
uppers[2]=function(self,kit)
  if self.player.flags and self.player.flags[athletic]==true then
    local juice=not self.boxed and Aprijuice.left(self.record) or nil
    local today=Stats.today(self.cart,self.record,juice)
    write(kit,self:message(157),160,8,label)
    for i,stat in ipairs(performance) do
      local y=32*i
      write(kit,self:message(186+i),12,y-8,plain)
      for n,pose in ipairs(Stats.row(today,stat)) do
        if pose then kit:sprite("leaf",pose,48+16*n,y+16) end
      end
      local change=juice and juice[stat] or 0
      if change~=0 then kit:sprite("leaf",change>0 and 4 or 5,80,y) end
    end
  end
  if self.listing then kit:sprite("bow",0,164,148,{pal=2,tick=self.tick}) end
end

function Page.upper(self,kit)
  local g,mon=love.graphics,self.mon
  kit:back(0)
  if self.page==1 then
    local length,base=Page.hpBar(mon)
    g.draw(kit:layer(2,19,0,{key="hp"..base.."/"..length,at=bar(base,length,{10,15},5)}))
  else g.draw(kit:layer(2,self.page==0 and 13 or self.player.flags and self.player.flags[athletic]==true and 10 or 11,0)) end
  always(self,kit)
  uppers[self.page](self,kit)
end

local function types(kit,mon,places)
  local function icon(kind,at) kit.ui:typeIcon(kind,at[1]-16,at[2]-8) end
  if mon.secondary==mon.primary then return icon(mon.primary,places[3] or places[1]) end
  icon(mon.primary,places[1])
  icon(mon.secondary,places[2])
end

local lowers={}
lowers[0]=function(self,kit)
  local mon,record,player=self.mon,self.record,self.player
  if mon.egg then return end
  local target=mon.growth.u32(4*math.min(100,mon.level+1))
  write(kit,self:message(7),160,8,label)
  for i,id in ipairs({8,10,12,13,15,17}) do write(kit,self:message(id),8,16*i-8,label) end
  write(kit,self:message(19),8,120,label)
  local number=player.nationalDex==true and require("src.core.game4.Species").national(self.cart,mon.species) or self:johto(mon.species)
  write(kit,number>0 and ("%03d"):format(number) or self:message(22),108,8,self.shiny and female or plain,"center")
  write(kit,self.words:message(237,mon.species),108,24,plain,"center")
  local other=record.otGender or player.sprite==Actors.female and 1 or 0
  write(kit,record.ot or player.name,108,56,other==1 and female or male,"center")
  write(kit,("%05d"):format((record.otId or player.trainerId or 0)%65536),108,72,plain,"center")
  write(kit,tostring(mon.experience),136,104,plain,"right")
  write(kit,tostring(mon.level<100 and target-mon.experience or 0),136,136,plain,"right")
  types(kit,mon,{{91,48},{125,48},{108,48}})
end
lowers[1]=function(self,kit)
  local mon=self.mon
  if not self.info then write(kit,self:message(128),160,8,label) end
  for i=1,4 do
    local move=mon.moves[i]
    local y=32*i-24
    if move then
      write(kit,self.words:message(750,move.id),41,y+2,plain)
      write(kit,self:message(135),56,y+16,plain)
      pair(self,kit,mon.pp[move.key] or move.maxPP,move.maxPP,100,y+16)
    else
      write(kit,self.words:message(750,0),41,y+2,plain)
      write(kit,self:message(153),100-floor(kit.ui.normal:width(self:message(153))/2),y+16,plain)
    end
  end
  if self.info=="shown" then
    local move=mon.moves[self.move]
    types(kit,mon,{{200,24},{234,24}})
    kit.ui:categoryIcon(move.category,216,32)
    write(kit,self:message(149),144,32,label)
    write(kit,self:message(147),144,48,label)
    write(kit,self:message(148),144,64,label)
    write(kit,move.power>1 and tostring(move.power) or self:message(154),240,48,plain,"right")
    write(kit,move.accuracy>0 and tostring(move.accuracy) or self:message(154),240,64,plain,"right")
    write(kit,self.words:message(749,move.id,nil,true),136,80,plain)
    -- The small picture turns to the text, unless it never may.
    local turned=Forms.personal(self.cart,self.record):byte(26)<128
    local g=love.graphics
    g.push()
    g.translate(160,16)
    g.scale(turned and -1 or 1,1)
    kit:icon(mon.species,self.record.form or 0,-16,-16)
    g.pop()
    kit:sprite("cursor",0,68,32*self.move-8,{pal=2})
  end
  for i=1,4 do
    local move=mon.moves[i]
    if move then kit.ui:typeIcon(move.type,8,32*i-24) end
  end
  if self.info=="shown" and self.swap then kit:sprite("cursor",1,68,32*self.swap-8,{pal=2}) end
  if self.switch then
    -- src/pokemon_summary_text.c:97
    local text=self:message(194)
    write(kit,text,8+floor((80-kit.ui.bold:width(text))/2),136,label,nil,4)
  end
end
lowers[2]=function(self,kit)
  write(kit,self:message(179),160,8,label)
  if not self.listing then
    write(kit,self:message(182),8,136,plain)
    write(kit,tostring(#self.ribbons),104,136,plain)
  end
  if self.listing~="shown" then return end
  kit:sprite("picked",0,self.ribbon%3*32+32,floor(self.ribbon/3)*40+24,{tick=self.tick})
  if self.row>0 then kit:sprite("picked",self.pressed==-1 and 2 or 4,128,32,{tick=self.pressed and self.tick-self.pressedAt or 0}) end
  if (self.row+1)*9<#self.ribbons then
    kit:sprite("picked",self.pressed==1 and 3 or 5,128,96,{tick=self.pressed and self.tick-self.pressedAt or 0})
  end
  local number=self.ribbons[self.row*9+self.ribbon+1]
  if number then
    write(kit,self.words:message(Ribbons.bank,number),8,128,label)
    write(kit,self.words:message(Ribbons.bank,Ribbons.description(number,self.player.eventRibbons),nil,true),8,144,plain)
  end
end

local slots={{183,55},{223,63},{183,87},{223,95},{183,119},{223,127}}
Page.icons={{184,50},{224,58},{184,82},{224,90},{184,114},{224,122}}

-- Parts of a map laid over another: {map, column, row, width, height}.
local function laid(kit,parts,lit,length)
  local exp=length and bar(0xe037,length,{9,15},19)
  return function(col,row,entry)
    for _,part in ipairs(parts) do
      local x,y=col-part[2],row-part[3]
      if x>=0 and y>=0 and x<part[4] and y<part[5] then
        if part[1] then
          local map=kit:map(part[1])
          entry=map[y*map.w+x]
        else entry=floor(entry/1024)*1024+1 end
      end
    end
    entry=exp and exp(col,row) or entry
    if lit and col>=lit[1] and col<lit[1]+lit[3] and row>=lit[2] and row<lit[2]+lit[4] then entry=entry%4096+4096 end
    return entry
  end
end

function Page.lower(self,kit)
  local g,mon=love.graphics,self.mon
  local parts={}
  if self.boxed then
    parts[1]={73,20,4,11,14}
    parts[2]={self:next(-1) and 74 or false,24,5,6,3}
    parts[3]={self:next(1) and 75 or false,24,13,6,3}
  end
  if self.switch~=nil then parts[#parts+1]={self.switch and 71 or 72,1,16,10,4} end
  local length
  if self.page==0 and not mon.egg then
    local base=mon.growth.u32(4*mon.level)
    length=mon.level<100 and pixels(mon.experience-base,mon.growth.u32(4*mon.level+4)-base,56) or 0
  end
  local lit=self.lit and not self.lit.list and self.lit or nil
  local key={"low",tostring(length),lit and table.concat(lit,",") or ""}
  for _,part in ipairs(parts) do key[#key+1]=tostring(part[1]).."@"..part[2]..","..part[3] end
  local screen=self.page==0 and (mon.egg and 14 or 12) or self.page==1 and 17 or 9
  if self.fixed then screen=77+self.page end
  kit:back(0)
  g.draw(kit:layer(1,screen,0,{key=table.concat(key,":"),at=laid(kit,parts,lit,length)}))

  if self.page==2 then
    for i=0,8 do
      local number=self.ribbons[self.row*9+i+1]
      if number then
        local tiles,pal=Ribbons.picture(number)
        kit:sprite("ribbon",0,32+i%3*32,24+floor(i/3)*40,{pal=pal,tiles=kit.cart:member(Ribbons.path,tiles)})
      end
    end
  end
  -- The Pokémon of the party lie under the panel that slides in. So does the
  -- cursor once it is that of the ribbons.
  local function cursor()
    if not self.boxed then kit:sprite("cursor",2,slots[self.slot][1],slots[self.slot][2],{pal=self.listing and 0 or 2}) end
  end
  local function icon(record,x,y)
    local species,form=Forms.shown(record)
    kit:icon(species,form,x,y)
  end
  if self.boxed then icon(self.record,199,64)
  else
    for i,record in ipairs(self.records) do
      icon(record,Page.icons[i][1]-16,Page.icons[i][2]-16)
    end
  end
  if self.listing then cursor() end
  if self.panel then
    local list=self.lit and self.lit.list and self.lit
    local over=kit:layer(20,21,0,{w=64,h=48,key=list and "lit" or nil,at=list and laid(kit,{},list) or nil})
    g.draw(over,-self.panel[1],-self.panel[2])
  end
  if not self.info and not self.listing then cursor() end
  lowers[self.page](self,kit)
  if not self.listing then write(kit,self:message(146),200,168,label,nil,4) end
end

return Page
