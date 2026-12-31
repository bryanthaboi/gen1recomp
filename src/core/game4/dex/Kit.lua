-- Backgrounds, sprites and text of the Pokédex, and of the summary, which has
-- an archive of its own. A background is a tile map drawn with one of the
-- palettes, in the Pokédex 2 for the touch screen and 18 for the upper one. The game often changes a map before showing it, so the entries are
-- read here instead of by UiArt.
local Binary = require("src.import.gen5.Binary")
local Graphics = require("src.import.gen5.Graphics")
local Animation = require("src.import.gen5.Animation")
local Art = require("src.core.game4.UiArt")
local Forms = require("src.core.game4.Forms")
local Portrait = require("src.core.game4.battle.Portrait")
local DSArt = require("src.mods.DSArt")
local Kit = {}
Kit.__index = Kit
local icons, fonts = "a/0/2/0", "a/0/1/6"
local floor = math.floor

-- A set of sprites is tiles, cells, animations and palette, by number. It can
-- name another archive (from) and another one for its palette (colors).
local sets={
  main={12,13,14,15}, mark={29,30,31,32}, frame={26,27,28,32}, body={72,73,74,75}, badge={23,24,25,32},
  marker={119,120,121,122}, player={115,116,117,118}, boy={105,106,107,108}, girl={109,106,107,110},
  bigBoy={111,112,113,108}, language={53,54,55,56}, bigGirl={114,112,113,110},
}
function Kit.new(cart, ui, path, own)
  return setmetatable({cart=cart,ui=ui,text=ui.text,path=path or "a/0/6/8",sets=own or sets,maps={},tiles={},colors={},images={},banks={},cells={}},Kit)
end

-- Entries from 0 in reading order. Maps wider than 32 tiles are stored as
-- blocks of 32x32.
function Kit:map(id)
  local map=self.maps[id]
  if map then return map end
  local sections,r=Binary.sections(Art.member(self.cart,self.path,id),"RCSN")
  local start=sections.NRCS.dataOffset
  map={w=r.u16(start)/8,h=r.u16(start+2)/8}
  for row=0,map.h-1 do
    for col=0,map.w-1 do
      local from=row*map.w+col
      if map.w>32 and map.h%32==0 then from=(floor(row/32)*(map.w/32)+floor(col/32))*1024+row%32*32+col%32 end
      map[row*map.w+col]=r.u16(start+12+from*2)
    end
  end
  self.maps[id]=map
  return map
end

local function sheetOf(cart,from,id) return Graphics.ncgr(Art.member(cart,from,id)) end
local function sheet(self,id)
  self.tiles[id]=self.tiles[id] or sheetOf(self.cart,self.path,id)
  return self.tiles[id]
end

function Kit:palette(id,from)
  local key=(from or self.path)..id
  if not self.colors[key] then
    local list={}
    for i,c in ipairs(Graphics.nclr(Art.member(self.cart,from or self.path,id)).colors) do
      list[i-1]={c.r/255,c.g/255,c.b/255}
    end
    self.colors[key]=list
  end
  return self.colors[key]
end

-- opts: x, y, w and h choose a part of the map in tiles. bank draws all of it
-- with one palette. at changes an entry, and key names that change.
function Kit:layer(tiles,map,pal,opts)
  opts=opts or {}
  local key=table.concat({tiles,map,pal,opts.x or 0,opts.y or 0,opts.w or 0,opts.h or 0,opts.bank or "",opts.key or ""},"/")
  if self.images[key] then return self.images[key] end
  local source,chars,colors=self:map(map),sheet(self,tiles),self:palette(pal)
  local x0,y0=opts.x or 0,opts.y or 0
  local w,h=opts.w or math.min(32,source.w),opts.h or math.min(24,source.h)
  local data=love.image.newImageData(w*8,h*8)
  for row=0,h-1 do
    for col=0,w-1 do
      local entry=source[(row+y0)*source.w+col+x0] or 0
      if opts.at then entry=opts.at(col+x0,row+y0,entry,source) or entry end
      local tile,bank=entry%1024,opts.bank or floor(entry/4096)
      local flipX,flipY=floor(entry/1024)%2==1,floor(entry/2048)%2==1
      for y=0,7 do
        for x=0,7 do
          local ink=chars:getPixel(tile,flipX and 7-x or x,flipY and 7-y or y)
          local color=ink>0 and colors[bank*16+ink]
          if color then data:setPixel(col*8+x,row*8+y,color[1],color[2],color[3],1) end
        end
      end
    end
  end
  local image=love.graphics.newImage(data)
  image:setFilter("nearest","nearest")
  data:release()
  self.images[key]=image
  return image
end

-- Behind everything is color 0 of the palette.
function Kit:back(pal,w,h)
  local g=love.graphics
  g.setColor(self:palette(pal)[0])
  g.rectangle("fill",0,0,w or 256,h or 192)
  g.setColor(1,1,1)
end

-- Text at x, y with the inks of MAKE_TEXT_COLOR, in the window's palette.
-- font 4 is the narrow one.
function Kit:print(text,x,y,pal,bank,ink,shadow,align,font)
  local colors=self:palette(pal)
  local key=pal*4096+bank*256+ink*16+shadow
  self.inks=self.inks or {}
  local opts=self.inks[key]
  if not opts then
    opts={color=colors[bank*16+ink],shadow=colors[bank*16+shadow],inks={}}
    for i=1,15 do opts.inks[i]=colors[bank*16+i] end
    self.inks[key]=opts
  end
  local face=font==4 and self.ui.bold or self.ui.normal
  -- src/application/pokedex/pokedex_text_util.c:19
  if align=="center" then x,align=x-floor(face:width(text)/2),nil end
  opts.align=align
  face:draw(text,x,y,opts)
end

local function bankOf(self,set)
  self.banks[set]=self.banks[set] or assert(Animation.nanr(Art.member(self.cart,set.from or self.path,set[3])))
  return self.banks[set]
end

-- Frames until an animation has run once.
function Kit:length(name,anim)
  local total=0
  for _,frame in ipairs(bankOf(self,self.sets[name]).animations[anim+1].frames) do total=total+frame.duration end
  return total
end

-- opts.tiles is another member with tiles for the same cells.
function Kit:sprite(name,anim,x,y,opts)
  local set=self.sets[name]
  opts=opts or {}
  local bank=bankOf(self,set)
  local frame=Animation.frame(bank,anim,opts.tick or 0)
  if not frame then return end
  local cell,pal=frame.index,opts.pal or set.own and "own" or 0
  local key=name..cell.."/"..pal.."/"..(opts.tiles or "")
  if not self.cells[key] then
    local from=set.from or self.path
    self.cells[key]=Art.cell(self.cart,from,opts.tiles or set[1],set[2],cell,
      Art.member(self.cart,set.colors or from,set[4]),pal~="own" and pal or nil,set.stride or 2)
  end
  x,y=x+frame.translate_x,y+frame.translate_y
  local g=love.graphics
  if opts.scale or opts.angle then
    g.push()
    g.translate(x,y)
    if opts.angle then g.rotate(opts.angle) end
    if opts.scale then g.scale(opts.scale,opts.scale) end
    self.cells[key](0,opts.lift or 0)
    g.pop()
  else self.cells[key](x,y) end
end

function Kit:typeIcon(kind,x,y)
  local files={[0]=36,42,50,46,44,41,47,43,45,36,37,39,38,40,51,49,52,48}
  local palettes={[0]=0,2,0,3,1,1,3,2,0,0,2,2,1,1,1,0,2,3}
  if not files[kind] then DSArt.typeIcon(kind,x-24,y-8,48,16) return end
  local key="type"..kind
  if not self.cells[key] then self.cells[key]=Art.cell(self.cart,self.path,files[kind],33,0,35,palettes[kind],2) end
  self.cells[key](x,y)
end

-- Three digits in the small print of the counters, with their zeros.
function Kit:digits(n,x,y)
  if not self.small then
    local tiles,colors=sheetOf(self.cart,fonts,5),self:palette(2)
    local data=love.image.newImageData(80,8)
    for i=0,9 do
      for row=0,7 do
        for col=0,7 do
          local ink=tiles:getPixel(i,col,row)
          local c=ink==1 and colors[9*16+15] or ink==2 and colors[9*16+8]
          if c then data:setPixel(i*8+col,row,c[1],c[2],c[3],1) end
        end
      end
    end
    self.small={image=love.graphics.newImage(data)}
    self.small.image:setFilter("nearest","nearest")
    data:release()
    for i=0,9 do self.small[i]=love.graphics.newQuad(i*8,0,8,8,80,8) end
  end
  for i,power in ipairs({100,10,1}) do
    love.graphics.draw(self.small.image,self.small[floor(n/power)%10],x+i*8-8,y)
  end
end

-- Draws only inside a rectangle of the screen.
function Kit:clip(x,y,w,h,draw)
  local g=love.graphics
  local ax,ay=g.transformPoint(x,y)
  local bx,by=g.transformPoint(x+w,y+h)
  local sx,sy,sw,sh=g.getScissor()
  g.setScissor(ax,ay,bx-ax,by-ay)
  draw()
  if sx then g.setScissor(sx,sy,sw,sh) else g.setScissor() end
end

-- The small picture of a Pokémon, standing still.
function Kit:icon(species,form,x,y)
  local member,palette=Forms.icon(species,form,true)
  if not palette then return self.ui:icon({species=species,form=form},x,y,0) end
  local key="icon"..member
  if not self.images[key] then
    self.images[key]=Art.tiles(self.cart,icons,member,0,4,4,{palette=palette,
      ramp=require("src.mods.DSSprites").monRamp(species)})
  end
  love.graphics.draw(self.images[key],x,y)
end

-- The lower half of the picture is stored first.
function Kit:footprint(species,x,y)
  local key="foot"..species
  if not self.images[key] then
    local foot="a/0/6/9"
    self.images[key]=Art.tiles(self.cart,foot,species+3,0,4,2)
    self.halves=self.halves or {love.graphics.newQuad(0,8,16,8,32,16),love.graphics.newQuad(0,0,16,8,32,16)}
  end
  for i=1,2 do love.graphics.draw(self.images[key],self.halves[i],x-8,y-16+8*i) end
end

-- pose is one of Portrait's, for a picture that moves. pid is for Spinda.
function Kit:picture(species,form,back,female,shiny,pose,pid,kind,mon)
  return Portrait.get(self.cart,Forms.look(species,form,pid),back,pose or 1,female,shiny,kind or "dex",mon)
end

function Kit:lift(species,form,female)
  return Portrait.lift(self.cart,Forms.look(species,form),true,female)
end

return Kit
