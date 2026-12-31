-- Tilemap assembly for the sub-screen menus. The game stores multiple
-- button states on one NSCR and copies rectangles to a 32-tile-wide bank.
local Art = require("src.core.game4.UiArt")
local DSSprites = require("src.mods.DSSprites")
local Graphics = require("src.import.gen5.Graphics")
local Binary = require("src.import.gen5.Binary")
local Font = require("src.core.game4.Font")
local Forms = require("src.core.game4.Forms")
local Dialogue = require("src.core.game4.Dialogue")
local DSArt = require("src.mods.DSArt")
local DSStatus = require("src.mods.DSStatus")
local Widgets = {}
Widgets.__index = Widgets

local obj, icons, fonts = "a/0/0/8", "a/0/2/0", "a/0/1/6"
local floor = math.floor
local typeTiles = {[0]=234,225,227,235,229,237,231,228,238,236,226,241,233,222,223,230,221,224}
local typePal = {[0]=0,0,1,1,0,0,2,1,0,2,0,1,2,0,1,1,2,0}
local Species = require("src.core.game4.Species")
-- sMonIconPalettes from src/pokemon_icon_idx.c for species 1..494 (494 = Egg).
local iconPalettes =
  "11100002211012200021002220222222220021002210000022211121200000222020111221110000"..
  "00122222222222221220001112212211001000022012102200222000000220100000220111111222"..
  "22220010220001220020012211112211100222000010222002001200200220000200000002122111"..
  "11020101011101000000222202021111110220011120112211110222120022222200100002012002"..
  "01010211111100021000001020002001000010002022000010220000220022010011110022000022"..
  "00000100011110000001000222220102022001000000022211020010001100102102110220102200"..
  "00220000000101"
local function iconPalette(species)
  local b = iconPalettes:byte(Species.base(species))
  return b and b - 48 or 0
end
local statusTiles={paralyze=3,freeze=6,sleep=9,poison=12,toxic=12,burn=15,fainted=18}

local function word(n)
  return string.char(n % 256, floor(n / 256))
end

-- Some OBJ palettes have a PMCP index section. The length field in the
-- TTLP header refers to their expanded size, not the packed RGB data.
local function packed(cart, id)
  local data = Art.member(cart, obj, id)
  return data:sub(1,32) .. word(Binary.reader(data).u32(20) - 24) .. "\0\0" .. data:sub(37)
end

function Widgets.colors(cart, path, id)
  local colors = {}
  for i, c in ipairs(Graphics.nclr(Art.member(cart, path, id)).colors) do
    colors[i-1] = {c.r/255, c.g/255, c.b/255}
  end
  return colors
end

function Widgets.map(cart, path, id, first)
  local data = Art.member(cart, path, id)
  local r = Binary.reader(data)
  local entries = {}
  for i = 1, 768 do entries[i] = word(r.u16(34 + ((first or 0) + i) * 2)) end
  local map = {}
  function map:copy(sheet, u, v, w, h, x, y, bank, offset)
    local src = Binary.reader(Art.member(cart, path, sheet))
    for j = 0, h-1 do
      for i = 0, w-1 do
        local entry = src.u16(36 + ((v+j)*32 + u+i)*2)
        if bank then entry = entry % 4096 + bank * 4096 end
        entries[(y+j)*32+x+i+1] = word(entry + (offset or 0))
      end
    end
  end
  function map:fill(entry, x, y, w, h)
    for j = y, y+h-1 do
      for i = x, x+w-1 do entries[j*32+i+1] = word(entry) end
    end
  end
  function map:render(tiles, palette, opaque)
    -- 512px maps are in DS screen-block order, with the first 32 columns
    -- contiguous. Present one visible bank to the linear screen reader.
    local screen = data:sub(1,24) .. word(256) .. word(192) .. data:sub(29,36)
      .. table.concat(entries) .. data:sub(1573)
    return Art.screen(cart, path, tiles, screen, palette, {opaque=opaque})
  end
  return map
end

function Widgets.new(cart)
  local pal = Art.member(cart, obj, 71)
  -- Message printer digits use inks 1 and 2. Remap ink 1 to the same
  -- charcoal that the battle engine uses for names and level numbers.
  local numberPal = pal:sub(1,42) .. pal:sub(69,70) .. pal:sub(45)
  local ui = setmetatable({
    cart=cart, text=Dialogue.new(cart), normal=Font.new(cart), bold=Font.new(cart,4),
    hp=Widgets.colors(cart,obj,71), buttons=Widgets.colors(cart,obj,72),
    bracket=Art.tiles(cart,obj,250,packed(cart,80),2,2),
    numbers=Art.tiles(cart,fonts,5,numberPal,23,1),
    digits={}, types={}, icons={}, statuses={},
  }, Widgets)
  for i=0,22 do ui.digits[i] = love.graphics.newQuad(i*8,0,8,8,184,8) end
  return ui
end

function Widgets:number(number, x, y, right)
  local text = tostring(number)
  if right then x = x - #text * 8 end
  for i = 1, #text do
    love.graphics.draw(self.numbers, self.digits[text:byte(i)-48], x+(i-1)*8, y)
  end
end

-- Names and icons come from the party, which knows nothing of Transform.
local function own(mon)
  local orig=mon.volatile and mon.volatile.original
  return orig and orig.species and setmetatable({nickname=mon.nickname,gender=mon.gender},{__index=function(_,key)
    if orig[key]~=nil then return orig[key] end
    return mon[key]
  end}) or mon
end

-- Unnicknamed Nidoran already have the symbol in their species name.
function Widgets.gender(mon)
  mon=own(mon)
  if mon.egg or mon.gender==2 or mon.gender=="none" or
    ((mon.species==29 or mon.species==32) and not mon.nickname) then return nil end
  return (mon.female or mon.gender==1 or mon.gender=="female") and 1 or 0
end

-- BattleHpBar_DrawGenderIcon uses the message printer shapes one row
-- higher with a complete shadow. The adjacent Lv stays on its baseline.
local function levelGlyph(self,gender)
  local tiles=Graphics.ncgr(Art.member(self.cart,fonts,5))
  local data=love.image.newImageData(16,9)
  local tile=gender==1 and 17 or gender==0 and 19 or 21
  for y=0,7 do
    for x=0,15 do
      local ink=tiles:getPixel(tile+floor(x/8),x%8,y)
      if x<6 then
        if ink==10 or ink==12 then
          data:setPixel(x+1,y,self.hp[2])
          data:setPixel(x,y+1,self.hp[2])
          -- The left tip of the male arrow has no diagonal shadow.
          if gender~=0 or x~=0 or y~=2 then data:setPixel(x+1,y+1,self.hp[2]) end
          data:setPixel(x,y,self.hp[gender==1 and 10 or 11])
        end
      elseif ink~=15 then
        data:setPixel(x,y+1,self.hp[ink])
      elseif gender~=1 and x==10 and (y==4 or y==5) then
        -- White highlight between the L and v strokes.
        data:setPixel(x,y+1,self.hp[4])
      end
    end
  end
  local image=love.graphics.newImage(data)
  image:setFilter("nearest","nearest")
  data:release()
  return image
end

function Widgets:level(mon, x, y, where)
  if not DSArt.level(mon,where) then return end
  local gender=Widgets.gender(mon) or 2
  self.levels=self.levels or {}
  self.levels[gender]=self.levels[gender] or levelGlyph(self,gender)
  love.graphics.draw(self.levels[gender],x,y-1)
  self:number(mon.level, x+16, y)
end

-- BufferIntegerAsString(..., 2, PRINTING_MODE_RIGHT_ALIGN, 0) uses
-- CHAR_JP_0 through CHAR_JP_9. These digits are one pixel wider and
-- taller than the western ones in this very same font.
function Widgets:pp(pp,maximum,x,y,ink)
  local g=love.graphics
  if not self.ppAtlas then
    local data=love.image.newImageData(70,32)
    self.ppDigits={}
    for digit=0,9 do
      self.ppDigits[digit]={}
      for pass=1,2 do
        self.ppDigits[digit][pass]=g.newQuad(digit*7,(pass-1)*16,7,16,70,32)
      end
      for row=0,15 do
        local bits=self.normal:row(162+digit,row,0)
        for col=0,6 do
          local pass=floor(bits/4^(7-col))%4
          if pass==1 or pass==2 then data:setPixel(digit*7+col,(pass-1)*16+row,1,1,1,1) end
        end
      end
    end
    self.ppAtlas=g.newImage(data)
    self.ppAtlas:setFilter("nearest","nearest")
    data:release()
  end
  local function value(n,left,pass)
    if n>=10 then g.draw(self.ppAtlas,self.ppDigits[floor(n/10)][pass],left,y) end
    g.draw(self.ppAtlas,self.ppDigits[n%10][pass],left+7,y)
  end
  self.normal:draw(self.text:message(197,938),x,y,ink)
  self.normal:draw(self.text:message(197,937,{"",""}),x+31,y,ink)
  for pass=2,1,-1 do
    g.setColor(pass==1 and ink.color or ink.shadow)
    value(pp,x+17,pass)
    value(maximum,x+37,pass)
  end
  g.setColor(1,1,1)
end

function Widgets:species(mon)
  mon=own(mon)
  if mon.egg then return self.text:message(237,494) end
  return mon.nickname or self.text:message(237,mon.species) or mon.name:upper()
end

function Widgets:status(mon,x,y)
  if type(mon.status)=="table" then
    return self.normal:draw(DSStatus.label(mon.status),x,y-4,{color=self.hp[14],shadow=self.hp[2]})
  end
  local first=statusTiles[mon.hp==0 and "fainted" or mon.status]
  if not first then return end
  if not self.statuses[first] then
    self.statuses[first]=Art.tiles(self.cart,"a/0/3/9",64,65,3,1,{first=first})
  end
  love.graphics.draw(self.statuses[first],x,y)
end

function Widgets:move(move)
  return move.id and self.text:message(750,move.id) or move.name
end

function Widgets:typeIcon(kind, x, y)
  if not typeTiles[kind] then
    if DSArt.typeIcon(kind,x,y,32,16) then return end
    kind=9 -- ???
  end
  if not self.types[kind] then
    self.types[kind] = Art.tiles(self.cart,obj,typeTiles[kind],packed(self.cart,74),4,2,
      {palette=typePal[kind]})
  end
  love.graphics.draw(self.types[kind],x,y)
end

local categoryTiles = {[0]=244,246,245}
function Widgets:categoryIcon(category,x,y)
  local key=20+category
  if not self.types[key] then
    self.types[key]=Art.tiles(self.cart,obj,categoryTiles[category],packed(self.cart,74),4,2,
      {palette=category==1 and 1 or 0})
  end
  love.graphics.draw(self.types[key],x,y)
end

function Widgets:icon(mon, x, y, time)
  local body=own(mon)
  local member,palette=Forms.icon(body.species,body.form,nil,mon.egg)
  local index = member*2 + floor(time*4)%2
  if DSArt.icon(body.species%Species.FORM,mon,index%2,x,y) then return end
  if not self.icons[index] then
    self.icons[index] = Art.tiles(self.cart,icons,member,0,4,4,
      {palette=palette or iconPalette(mon.species), first=index%2*16,
        ramp=not mon.egg and DSSprites.monRamp(body.species%Species.FORM) or nil})
  end
  love.graphics.draw(self.icons[index],x,y)
end

-- HpBar_GetColorIdx tests the number of lit pixels in the six tiles.
-- Even during a drain the last pixel is reserved only for a surviving mon.
local function hpPixels(mon,fill)
  if mon.maxHp <= 0 then return 0 end
  local pixels = floor((fill or mon.hp)*48/mon.maxHp)
  local length = math.min(48,math.max(mon.hp > 0 and 1 or 0,pixels))
  return length, length > 24 and 1 or length > 9 and 2 or 3
end

-- The battle box already contains the empty track, including its shadow.
local battleInks = {5, 7, 9}
local function gauge(self,x,y,length,index,height)
  local g = love.graphics
  g.setColor(self.hp[index])
  g.rectangle("fill",x,y,length,1)
  g.setColor(self.hp[index+1])
  g.rectangle("fill",x,y+1,length,height-1)
  g.setColor(1,1,1)
end

function Widgets:hpBar(x,y,mon,fill)
  local length,band = hpPixels(mon,fill)
  if length > 0 then gauge(self,x,y,length,battleInks[band],3) end
end

-- A piece of the HP boxes that is only kept beside the program
-- (gBattleHpBar_RawGraphicComponents, one tile each).
function Widgets:hpPiece(id,x,y)
  self.pieces=self.pieces or {}
  if not self.pieces[id] then
    local bytes=self.cart:tableAt(12,0x35E20+id*32,32)
    local data=love.image.newImageData(8,8)
    for i=0,31 do
      local pair=bytes:byte(i+1)
      for half,ink in ipairs({pair%16,floor(pair/16)}) do
        if ink>0 then data:setPixel(i%4*2+half-1,floor(i/4),self.hp[ink]) end
      end
    end
    self.pieces[id]=love.graphics.newImage(data)
    self.pieces[id]:setFilter("nearest","nearest")
    data:release()
  end
  love.graphics.draw(self.pieces[id],x,y)
end

function Widgets:expBar(x,y,width,xp,total)
  if xp <= 0 or total <= 0 then return end
  gauge(self,x,y,math.max(1,math.min(width,floor(xp*width/total))),11,2)
end

-- Both party windows have a brighter two-row core and two darker edges.
-- Their palettes store the three color pairs at different offsets.
function Widgets.partyBar(x,y,mon,colors,inks)
  local length,band = hpPixels(mon)
  if length == 0 then return end
  local g, index = love.graphics, inks[band]
  g.setColor(colors[index+1])
  g.rectangle("fill",x,y,length,4)
  g.setColor(colors[index])
  g.rectangle("fill",x,y+1,length,2)
  g.setColor(1,1,1)
end

-- The two party menus use the same user-selected 6x3 frame tileset,
-- with a wider text window on the battle screen.
local function promptFrame(cart,id,dim)
  local pal=Art.member(cart,"a/0/3/8",26+id)
  if dim then
    -- Blend the frame's first palette with black before expanding RGB555.
    local raw=Graphics.nclr(pal).raw_colors
    local function channel(v) return floor(v%32*9/16) end
    local colors={}
    for i=1,16 do
      local v=raw[i]
      colors[i]=word(channel(v)+32*channel(floor(v/32))+1024*channel(floor(v/1024)))
    end
    pal=pal:sub(1,40)..table.concat(colors)..pal:sub(73)
  end
  return Art.tiles(cart,"a/0/3/8",2+id,pal,6,3)
end

function Widgets:partyMessage(text,id,width,height,ink,dim)
  local g=love.graphics
  if not self.promptFrame then
    self.promptFrame=promptFrame(self.cart,id,dim)
    self.promptTiles={}
    for i=0,17 do self.promptTiles[i]=g.newQuad(i%6*8,floor(i/6)*8,8,8,48,24) end
  end
  local y=184-height*8
  if dim then g.setColor(17/31,17/31,17/31) end
  g.rectangle("fill",16,y,width*8,height*8)
  g.setColor(1,1,1)
  for row=0,height+1 do
    local first=row==0 and 0 or row==height+1 and 12 or 6
    for col=0,width+4 do
      local tile=col<2 and col or col>=width+2 and col-width+1 or 2
      if first~=6 or tile~=2 then
        g.draw(self.promptFrame,self.promptTiles[first+tile],col*8,y-8+row*8)
      end
    end
  end
  if text then
    self.prompt=self.prompt or Font.new(self.cart,1)
    if not ink then
      -- src/font.c:178
      self.promptInk=self.promptInk or Widgets.colors(self.cart,fonts,8)
      ink={color=self.promptInk[1],shadow=self.promptInk[2]}
    end
    self.prompt:draw(table.concat(self.prompt:wrap(text,width*8),"\n"),16,y,ink)
  end
end

function Widgets:cursor(rect, time, battle)
  local x,y,w,h = unpack(rect)
  -- NCER 251 has its origin at (-8,-8). NANR 252 animates all
  -- four corners outwards by 0,1,2,1 pixels for six updates each.
  local d = battle and 2-math.abs(floor(time*5)%4-2) or floor(time*3)%2
  local x2,y2 = x+w,y+h
  if battle then
    if x2==256 then x2=255 end
    x,y,x2,y2=x-d,y-d,x2+d,y2+d
  else
    x,y=math.max(0,x-d),math.max(0,y-d)
    x2,y2=math.min(256,x2+d),math.min(192,y2+d)
  end
  local draw = love.graphics.draw
  draw(self.bracket,x,y)
  draw(self.bracket,x2,y,0,-1,1)
  draw(self.bracket,x,y2,0,1,-1)
  draw(self.bracket,x2,y2,0,-1,-1)
end

-- The same corners one by one, for a frame that isn't a rectangle: where each
-- is and which way it opens.
function Widgets:corners(list,time)
  local d=2-math.abs(floor(time*5)%4-2)
  for _,c in ipairs(list) do love.graphics.draw(self.bracket,c[1]-c[3]*d,c[2]-c[4]*d,0,c[3],c[4]) end
end

function Widgets.hit(regions, x, y)
  for i, r in ipairs(regions) do
    if x>=r[1] and x<r[1]+r[3] and y>=r[2] and y<r[2]+r[4] then return i end
  end
end

return Widgets
