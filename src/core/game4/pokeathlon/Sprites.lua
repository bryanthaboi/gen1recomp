-- Animated pictures of the Pokéathlon's screens: palette, tiles, cells and
-- animations of one archive, drawn by the number of a sequence.
--   local digits=Sprites.new(cart,"a/1/5/3",{pal=0,char=22,cell=21,anim=20})
--   digits:draw(4,self.tick,176,184)
-- Time counts in frames of 1/30 second from the start of the sequence; the
-- cartridge moves an animation on by two of its own ticks in each.
local Graphics=require("src.import.gen5.Graphics")
local Animation=require("src.import.gen5.Animation")
local Cells=require("src.import.gen5.Cells")
local Binary=require("src.import.gen5.Binary")
local Art=require("src.core.game4.UiArt")
local floor=math.floor
local Sprites={}
Sprites.__index=Sprites

-- files: pal, char, cell and anim by member. bank is added to every palette
-- the cells name, for a file with several copies of one palette.
function Sprites.new(cart,path,files)
  local tiles=Art.member(cart,path,files.char)
  local r=Binary.reader(tiles)
  -- How far apart tile numbers are, in tiles: 1 to 8, from the file itself.
  local step=2^(floor(r.u32(0x20)/0x100000)%8)
  local self=setmetatable({tiles=Graphics.ncgr(tiles),step=step,images={},
    colors=Graphics.nclr(Art.member(cart,path,files.pal)).colors,
    cells=Cells.parse(Art.member(cart,path,files.cell)).cells},Sprites)
  self.moves=files.anim and assert(Animation.nanr(Art.member(cart,path,files.anim)))
  return self
end

-- One picture of a cell and where its corner goes. palette replaces the one
-- the cell names, as a palette override does.
function Sprites:image(index,palette)
  local key=index*32+(palette or 16)
  local found=self.images[key]
  if found~=nil then return found end
  local cell=self.cells[index+1]
  local x1,y1,x2,y2=1e9,1e9,-1e9,-1e9
  for _,o in ipairs(cell and cell.oams or {}) do
    if not o.disabled then
      x1,y1=math.min(x1,o.draw_x),math.min(y1,o.draw_y)
      x2,y2=math.max(x2,o.draw_x+o.width),math.max(y2,o.draw_y+o.height)
    end
  end
  if x2<=x1 then self.images[key]=false;return false end
  local w,h=x2-x1,y2-y1
  local pixels={}
  for i=1,w*h do pixels[i]="\0\0\0\0" end
  for n=#cell.oams,1,-1 do
    local o=cell.oams[n]
    if not o.disabled then
      local bank=self.tiles.bpp==4 and (palette or o.palette)*16 or 0
      for y=0,o.height-1 do
        for x=0,o.width-1 do
          local u,v=o.flip_h and o.width-1-x or x,o.flip_v and o.height-1-y or y
          local tile=o.tile_index*self.step+floor(v/8)*o.width/8+floor(u/8)
          local c=self.tiles:getPixel(tile,u%8,v%8)
          if c~=0 then
            local rgb=self.colors[bank+c+1]
            if rgb then pixels[(o.draw_y-y1+y)*w+o.draw_x-x1+x+1]=string.char(rgb.r,rgb.g,rgb.b,255) end
          end
        end
      end
    end
  end
  local data=love.image.newImageData(w,h,"rgba8",table.concat(pixels))
  local image=love.graphics.newImage(data)
  image:setFilter("nearest","nearest");data:release()
  found={image=image,x=x1,y=y1,width=w,height=h}
  self.images[key]=found
  return found
end

-- How many frames a sequence takes once through, and whether it has ended.
function Sprites:length(seq) return Animation.duration(self.moves,seq)/2 end
function Sprites:over(seq,frame)
  local kind=self.moves.animations[seq+1].playback_type
  return kind~=2 and kind~=4 and frame>=self:length(seq)
end

-- Where a sequence has moved its picture by then, for a picture drawn apart.
function Sprites:pose(seq,frame) return Animation.frame(self.moves,seq,floor(frame*2)) end

-- opts: palette, speed (2 is usual), scale or sx and sy, alpha, turn in
-- radians, ox and oy for a point to scale around other than the origin.
function Sprites:draw(seq,frame,x,y,opts)
  local pose=Animation.frame(self.moves,seq,floor(frame*(opts and opts.speed or 2)))
  if not pose then return end
  local shown=self:image(pose.cell_id,opts and opts.palette)
  if not shown then return end
  local g=love.graphics
  local sx,sy=(pose.scale_x or 4096)/4096,(pose.scale_y or 4096)/4096
  local turn=(pose.rotation or 0)*math.pi/32768
  if opts then
    sx,sy=sx*(opts.sx or opts.scale or 1),sy*(opts.sy or opts.scale or 1)
    turn=turn+(opts.turn or 0)
    if opts.alpha then local r,gr,b=g.getColor();g.setColor(r,gr,b,opts.alpha) end
  end
  g.draw(shown.image,x+pose.translate_x,y+pose.translate_y,turn,sx,sy,-shown.x,-shown.y)
  if opts and opts.alpha then g.setColor(1,1,1) end
end

-- A number, right to left: digits are the sequences first..first+9 and stand
-- gap pixels apart, the last one at x. Zeros in front show with zeros=true.
function Sprites:number(value,x,y,count,gap,opts)
  local first=opts and opts.first or 0
  for i=1,count do
    if value>0 or i==1 or opts and opts.zeros then self:draw(first+value%10,0,x-(i-1)*gap,y,opts) end
    value=floor(value/10)
  end
end

return Sprites
