-- The touch screen of the Boxes: four backgrounds with small pictures between
-- them. From behind: the wallpaper, who is in the Box, the board around it,
-- the panels, the party and the lists, the menus and messages, and whatever
-- is in the hand (pc_box_ui.c, pc_box_sprites.c, pc_box_text.c).
local Art = require("src.core.game4.UiArt")
local Graphics = require("src.import.gen5.Graphics")
local Inventory = require("src.core.game4.Inventory")
local Storage = require("src.core.game4.boxes.Storage")
local Kit = require("src.core.game4.dex.Kit")
local Thumbs = require("src.core.game4.boxes.Thumbs")
local Widgets = require("src.core.game4.battle.Widgets")
local Draw = {}
local floor = math.floor
local path = "a/0/1/9"
local party = Storage.party
-- Palettes: 4 for the board and panels, 65 for the buttons, 69 for the hand
-- and the outlines.
local panel, frames = 4, 65
Draw.sets={ui={66,67,68,69}}

function Draw:kit()
  if not self.art then
    self.ui=self.ui or Widgets.new(self.cart)
    self.art=Kit.new(self.cart,self.ui,path,Draw.sets)
  end
  return self.art
end

-- Everything that shows a Box in a list is out of date.
function Draw:stale() self.thumbs=nil end

local function label(self,id,vars) return self.game.dialogue:message(24,id,vars) or "" end
-- Its lines as they are.
local function lines(self,id) return self.game.dialogue:message(24,id,nil,true) or "" end

-- A plate made of single tiles.
local function plate(self,key,w,h,member,colors,bank,tileAt,fill)
  local kit=self:kit()
  key=key.."/"..w.."/"..bank
  self.plates=self.plates or {}
  if self.plates[key] then return self.plates[key] end
  local sheet,inks=Graphics.ncgr(Art.member(self.cart,path,member)),kit:palette(colors)
  local data=love.image.newImageData(w*8,h*8)
  for y=0,h*8-1 do
    for x=0,w*8-1 do
      local tile=tileAt(floor(x/8),floor(y/8))
      local index=tile and sheet:getPixel(tile,x%8,y%8) or fill
      local c=index>0 and inks[bank*16+index]
      if c then data:setPixel(x,y,c[1],c[2],c[3],1) end
    end
  end
  local image=love.graphics.newImage(data)
  image:setFilter("nearest","nearest")
  data:release()
  self.plates[key]=image
  return image
end

-- The frame of the buttons, in any size.
function Draw:border(x,y,w,h,lit)
  love.graphics.draw(plate(self,"frame"..h,w,h,64,frames,lit and 1 or 0,function(col,line)
    local side=col==0 and 0 or col==w-1 and 2 or 1
    if line==0 then return side elseif line==h-1 then return 9+side end
    return side~=1 and 3+side or nil
  end,4),x,y)
end

-- DrawButtonWindow: a word in the middle of it.
local function button(self,id,x,y,w,lit)
  if x>=256 or y>=192 or y<=-24 then return end
  self:border(x,y,w,3,lit)
  self:kit():print(label(self,id),x+w*4,y+4,frames,lit and 1 or 0,14,15,"center",4)
end

-- DrawTabWindow and DrawSummaryButton. The first three tiles of a row are the
-- grip on the left.
local tabs={
  tab={{0x57,0x5b,0x59},{0x58,0x5c,0x5a},{0x6b,0x69,0x6a}},
  summary={{0x3d,0x5d,0x7d},{0x61,0x65,0x64},{0x68,0x67,0x66}},
}
local function tab(self,kind,id,x,y,w,lit)
  if x>=256 or y>=192 then return end
  local tiles=tabs[kind]
  local bank=lit and 3 or 2
  local function tile(col,line)
    if col==w-1 then return tiles[3][line+1] end
    -- The rows of MOVE fill in from the second tile on.
    if kind=="tab" and col>0 then return tiles[2][line+1] end
    return col<3 and tiles[1][line+1]+col or tiles[2][line+1]
  end
  love.graphics.draw(plate(self,kind,w,3,14,panel,bank,tile,0),x,y)
  self:kit():print(label(self,id),x+w*4,y+4,panel,bank,9,10,"center",4)
end

-- ------- the Box

local function wallpaper(self,box,x)
  local kit,id=self:kit(),self.store:wallpaper(box)
  love.graphics.draw(kit:layer(16+id,15,40+id),x,8)
  kit:print(self.store:name(box,self.game.dialogue),x+84,20,40+id,0,2,1,"center")
end

-- A small picture. Faint ones let ten sixteenths of the background through.
local function icon(self,record,x,y,faint)
  if faint then love.graphics.setColor(1,1,1,6/16) end
  self.ui:icon(record,x-16,y-16,0)
  love.graphics.setColor(1,1,1)
end

-- Eight copies in one color lie behind whoever is chosen.
local around={{1,0},{-1,0},{0,1},{0,-1},{1,1},{1,-1},{-1,1},{-1,-1}}
local function glow(self,draw)
  local g=love.graphics
  self.flat=self.flat or g.newShader("vec4 effect(vec4 c,Image t,vec2 at,vec2 s){return vec4(c.rgb,c.a*Texel(t,at).a);}")
  g.setShader(self.flat)
  g.setColor(self:kit():palette(69)[33])
  for _,d in ipairs(around) do draw(d[1],d[2]) end
  g.setShader()
  g.setColor(1,1,1)
end

-- Where everybody is, apart from those in the air.
local function flying(self)
  local list={}
  if self.lifted then list[self.lifted.record]=self.lifted end
  for _,one in pairs(self.flight and self.flight.list or {}) do list[one.record]=one end
  return list
end
-- Whoever moves is chosen, even before the change is made.
local function chosen(self,place,record)
  if not self.outlined then return false end
  local first=self.lifted or self.flight and self.flight.list[1]
  if first then return first.record==record end
  return place~=nil and self.selected==place
end

local function someone(self,place,record,x,y,faint)
  if chosen(self,place,record) then glow(self,function(dx,dy) self.ui:icon(record,x-16+dx,y-16+dy,0) end) end
  local scale=self.shrink and self.shrink.record==record and self.shrink.scale
  if scale then
    local g=love.graphics
    g.push()
    -- It shrinks around a spot 8 pixels lower.
    g.translate(x,y+8)
    g.scale(scale,scale)
    icon(self,record,0,-8)
    g.pop()
  else icon(self,record,x,y,faint) end
end

-- One of a group in its place, or in the air beneath the panels. Those above
-- them are drawn later.
local function placed(self,air,place,record,x,y,group)
  local one=air[record]
  if one then
    if one.gone or not (self.flight and self.flight.low) then return end
    x,y=one.x,one.y
  end
  someone(self,place,record,x,y,self:faint(record,group))
end

local function boxed(self,air)
  local store,scroll=self.store,self.scroll
  local shift=scroll and -scroll.way*8*scroll.k or 0
  local function all(box,by)
    for slot=0,29 do
      local record=store:inBox(box,slot)
      local x,y=self:home(slot)
      if record and x+by>-8 and x+by<=176 then placed(self,air,not scroll and slot or nil,record,x+by,y,"box") end
    end
  end
  if scroll then
    wallpaper(self,scroll.from,shift)
    wallpaper(self,scroll.to,shift+scroll.way*184)
    all(scroll.from,shift)
    all(scroll.to,shift+scroll.way*184)
    return
  end
  wallpaper(self,store.active,0)
  if self.white then
    love.graphics.setColor(1,1,1,self.white/16)
    love.graphics.rectangle("fill",0,8,168,160)
    love.graphics.setColor(1,1,1)
  end
  all(store.active,0)
end

local function arrows(self,list,x1,x2,y)
  local kit=self:kit()
  for i,name in ipairs({"previous","next"}) do
    local flash=list and list[1]==name
    kit:sprite("ui",flash and i*2 or i*2-1,i==1 and x1 or x2,y,{tick=flash and self.tick-list[2] or 0})
  end
end

-- ------- panels

local function members(self,air)
  local at=self.panels.side
  if at.y>=24 or at.x>=32 then return end
  for i,record in ipairs(self.store.p.party) do
    local x,y=self:home(party+i-1)
    placed(self,air,party+i-1,record,x,y,"party")
  end
end

local function side(self)
  local at=self.panels.side
  if at.y>=24 or at.x>=32 then return end
  local kit,x,y=self:kit(),at.x*8,at.y*8
  local map=self.mode>=2 and 8 or 9
  local lit=self.lit=="side"
  love.graphics.draw(kit:layer(14,map,panel,{key=lit and "lit",at=lit and function(col,line,entry)
    if line>=14 and col>=1 and col<=9 then return entry%4096+3*4096 end
  end}),x,y)
  if map==8 then
    kit:print(label(self,self.sideLabel or 74),x+44,y+120,panel,lit and 3 or 1,9,10,"center",4)
  end
end

-- What a list of Boxes shows: the arrows, the mark of the open Box, the hand's
-- frame and the name of the Box it is on. at is where the pictures are.
local function list(self,at)
  local g,kit,store=love.graphics,self:kit(),self.store
  local page,column=floor(store.trayBox/6)*6,store.trayBox%6
  for i=0,5 do
    g.draw(Thumbs.box(self,page+i),self:thumbX(i)-16,at-16)
  end
  local x=self:thumbX(column)
  self.trayX=self.trayX or self.cart:tableAt(14,0x12768,6)
  kit:sprite("ui",6,x,at-7)
  local middle=self.trayX:byte(column+1)
  kit:sprite("ui",5,middle,at-19)
  kit:print(store:name(store.trayBox,self.game.dialogue),middle-24,at-27,69,1,1,2,"center")
  kit:print(label(self,24,{store:count(store.trayBox),30}),middle+52,at-27,69,1,1,2,"center")
  if floor(store.active/6)*6==page then kit:sprite("ui",0,self:thumbX(store.active%6),at) end
  arrows(self,self.arrow,12,244,at)
end
local function papers(self,at)
  local g,kit,store=love.graphics,self:kit(),self.store
  local page=floor(self.paper/4)*4
  local function place(i) return 59+46*(i%4) end
  for i=0,3 do g.draw(Thumbs.paper(self,page+i),place(i)-12,at-12) end
  local x=place(self.paper)
  kit:sprite("ui",6,x,at-7)
  kit:sprite("ui",7,x,at-19)
  kit:print(label(self,store:unlocked(self.paper) and 35+self.paper or 59),x,at-27,69,1,1,2,"center")
  local own=store:wallpaper(store.trayBox)
  if floor(own/4)*4==page then kit:sprite("ui",0,place(own),at) end
  arrows(self,self.arrow,12,244,at)
end

local function boards(self)
  local g,kit,panels=love.graphics,self:kit(),self.panels
  if panels.tray.y>-6 and self.mode~=0 then g.draw(kit:layer(14,11,panel,{w=32,h=6}),0,panels.tray.y*8) end
  if panels.papers.y>-7 then g.draw(kit:layer(14,13,panel,{w=32,h=7}),0,panels.papers.y*8) end
  side(self)
  button(self,60,panels.party.x*8,panels.party.y*8,11,self.lit=="party")
  tab(self,"tab",self.mode==3 and 64 or 61,panels.tab.x*8,panels.tab.y*8,11,self.lit=="tab")
  button(self,self.backLabel or 62,panels.back.x*8,panels.back.y*8,8,self.lit=="back")
  button(self,71,panels.exit.x*8,panels.exit.y*8,8,self.lit=="exit")
  button(self,63,panels.change.x*8,panels.change.y*8,17,self.lit=="change")
  tab(self,"summary",65,panels.summary.x*8,panels.summary.y*8,17,self.lit=="summary")
end

local rows={
  [0]={{70},{65},{67},{68}},{{69},{65},{67},{68}},{{61,"tab"},{65},{66},{67},{68}},
}
local function menu(self)
  local x=self.panels.menu.x*8
  if x>=256 then return end
  if self.mode==3 then return button(self,self.bagLabel or 81,x,136,11,self.lit=="row5") end
  local entries=rows[self.mode]
  for i,entry in ipairs(entries) do
    local place=5-#entries+i
    local lit=self.lit=="row"..place
    if entry[2] then tab(self,"tab",entry[1],x,place*24+16,11,lit)
    else button(self,entry[1],x,place*24+16,11,lit) end
  end
end

-- The block of lines is in the middle, each line begins at its left.
local function title(self)
  local at=self.panels.title
  local small=self.panels.options
  local function plateAt(x,y)
    if x>=256 then return end
    local kit,lit=self:kit(),self.lit=="title"
    self:border(x,y,11,6,lit)
    local text=lines(self,self.titled or 77)
    local wide=0
    for part in (text.."\n"):gmatch("(.-)\n") do wide=math.max(wide,self.ui.bold:width(part)) end
    kit:print(text,x+44-floor(wide/2),y+8,frames,lit and 1 or 0,14,15,nil,4)
  end
  if small.x<32 then
    plateAt(small.x*8,64)
    button(self,26,small.x*8,112,11,self.lit=="row4")
    button(self,27,small.x*8,136,11,self.lit=="row5")
  end
  plateAt(at.x*8,at.y*8)
end

local function marks(self)
  local at,menu=self.panels.marks,self.marking
  if at.y>=24 or not menu then return end
  local kit,lit=self:kit(),self.lit
  love.graphics.draw(kit:layer(14,10,panel,{key="marks"..menu.value..(lit or ""),at=function(col,line,entry)
    for i=0,5 do
      if line==floor(i/2)*3+2 and col==i%2*4+3 then return floor(entry/4096)*4096+(menu:has(i) and 43 or 11)+i end
    end
    local first=lit=="confirm" and 10 or lit=="cancel" and 14
    if first and line>=first and line<first+4 and col>=1 and col<=9 then return entry%4096+3*4096 end
  end}),at.x*8,at.y*8)
  for i=0,1 do
    local shown=lit==(i==0 and "confirm" or "cancel")
    kit:print(label(self,72+i),at.x*8+44,at.y*8+88+32*i,panel,shown and 3 or 1,9,10,"center",4)
  end
end

-- Messages go in the frame that the player chose. x is always 16. The wide
-- ones cover the one beside a button.
local layers={"side","hint","low","top"}
local windows={low={27,168},top={27,8},side={19,168},hint={27,168}}
-- What a drag is about only shows where it leads: with the party's panel out
-- of the way, or with it there for WITHDRAW.
local function hinting(self)
  local y=self.panels.side.y
  if self.mode==1 then return y==6 end
  return y>=24 or self.hinted
end
local function messages(self)
  local g=love.graphics
  self.inks=self.inks or Widgets.colors(self.cart,"a/0/1/6",8)
  local own=self.player.settings and self.player.settings[6] or 0
  for _,name in ipairs(layers) do
    local text=self.words[name]
    if text and (name~="hint" or hinting(self)) then
      local window=windows[name]
      g.push()
      g.translate(0,window[2]-168)
      self.ui:partyMessage(text,own,window[1],2,{color=self.inks[1],shadow=self.inks[2]})
      g.pop()
    end
  end
  g.setColor(1,1,1)
end

-- The list of Boxes of DEPOSIT unfolds from the middle of the screen: rows of
-- the map from the row on, by frame.
local unfold={
  [0]={{9,3}},{{8,0},{9,3},{10,6}},{{7,0},{8,1},{9,3},{10,5},{11,6}},{{6,0,7}},
  {{5,0},{6,1},{7,1,5},{12,5},{13,6}},{{4,0},{5,1},{6,1},{7,1,5},{12,5},{13,5},{14,6}},
}
local function folder(self)
  local fold=self.fold
  if not fold then return end
  local g,kit=love.graphics,self:kit()
  local function strip(at,first,count)
    g.draw(kit:layer(14,12,panel,{x=0,y=first,w=32,h=count or 1}),0,at*8)
  end
  if fold.closing then
    local gone=fold.closing
    for line=6+gone,12-gone do strip(line,line-6) end
  elseif fold.k>=10 then strip(6,0,7)
  else for _,part in ipairs(unfold[math.min(5,fold.k)]) do strip(unpack(part)) end end
end

local function thing(self)
  local item=self.item
  if not item then return end
  local scale=item.grow>0 and math.min(1,(item.t+1)/5) or item.grow<0 and (4-item.t)/5 or 1
  if scale<=0 then return end
  local g,image=love.graphics,Inventory.icon(self.cart,item.id)
  if not image then return end
  g.push()
  g.translate(item.x,item.y)
  g.scale(scale,scale)
  if item.outlined then glow(self,function(dx,dy) g.draw(image,dx-12,dy-12) end) end
  g.draw(image,-12,-12)
  g.pop()
end

local function hand(self)
  if not self.hand.shown then return end
  local anim,tick=self:handAnim()
  self:kit():sprite("ui",anim,self.hand.x,self.hand.y,{tick=tick})
end

local function prompt(self)
  local ask=self.prompt
  if not ask then return end
  self.answers=self.answers or {}
  for i=0,1 do
    local lit=ask.lit and (i==1)==ask.no
    local id=2+2*i+(lit and 1 or 0)
    self.answers[id]=self.answers[id] or Art.screen(self.cart,"a/1/5/2",1,id,0,{bank=-i})
    love.graphics.draw(self.answers[id],200,96+32*i)
  end
end

function Draw:lower()
  local g,kit=love.graphics,self:kit()
  local air=flying(self)
  g.setColor(1,1,1)
  g.draw(kit:layer(1,0,panel,{w=32,h=24}))
  kit:clip(0,0,176,192,function()
    boxed(self,air)
    if self.arrows then arrows(self,self.turn,12,156,28) end
  end)
  g.draw(kit:layer(3,2,panel))
  if not self:dual() then self:preview() end
  boards(self)
  -- The lists of the tray and the party lie on the panels.
  if self.panels.tray.y>-6 and self.mode~=0 then list(self,self.panels.tray.y*8+27) end
  if self.panels.papers.y>-7 then papers(self,self.panels.papers.y*8+35) end
  members(self,air)
  menu(self)
  title(self)
  marks(self)
  folder(self)
  messages(self)
  if self.fold and self.fold.shown then list(self,84) end
  -- Whoever is in the air is above all that.
  if not (self.flight and self.flight.low) then
    for record,one in pairs(air) do
      if not one.gone then someone(self,nil,record,one.x,one.y) end
    end
  end
  thing(self)
  prompt(self)
  hand(self)
end

return Draw
