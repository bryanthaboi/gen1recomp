-- Animated pictures of the full-screen scenes: characters, cells, sequences
-- and a palette from one archive (SpriteSystem_NewSprite). Each cell becomes a
-- single image the first time it is shown.
local Art = require("src.core.game4.UiArt")
local Animation = require("src.import.gen5.Animation")
local Binary = require("src.import.gen5.Binary")
local Cells = require("src.import.gen5.Cells")
local Graphics = require("src.import.gen5.Graphics")
local Sprites = {}
Sprites.__index = Sprites
local floor = math.floor

-- palette replaces the bank a cell asks for.
function Sprites.new(cart,path,char,cell,anim,pal,palette)
  local cells = Art.member(cart,path,cell)
  return setmetatable({
    cells=Cells.parse(cells).cells,
    -- Tile numbers count in units of 32 bytes shifted by the mapping mode.
    stride=2^Binary.reader(cells).u32(32),
    bank=assert(Animation.nanr(Art.member(cart,path,anim))),
    tiles=char and Graphics.ncgr(Art.member(cart,path,char)),
    colors=pal and Graphics.nclr(Art.member(cart,path,pal)).colors,
    palette=palette,images={},
  },Sprites)
end

function Sprites:image(index)
  local made = self.images[index]
  if made ~= nil then return made end
  local cell = assert(self.cells[index+1],"Missing cell")
  local left,top,right,bottom = 512,512,-512,-512
  for _,o in ipairs(cell.oams) do
    if not o.disabled then
      left,top = math.min(left,o.x),math.min(top,o.y)
      right,bottom = math.max(right,o.x+o.width),math.max(bottom,o.y+o.height)
    end
  end
  if right <= left then self.images[index] = false; return false end
  local w,h = right-left,bottom-top
  local pixels = {}
  for i=1,w*h do pixels[i] = "\0\0\0\0" end
  -- The first object of a cell is in front.
  for i=#cell.oams,1,-1 do
    local o = cell.oams[i]
    if not o.disabled then
      local bank = (self.palette or o.palette)*16
      local first,columns = o.tile_index*self.stride,o.width/8
      for y=0,o.height-1 do
        local v = o.flip_v and o.height-1-y or y
        local at = (o.y-top+y)*w+o.x-left+1
        for x=0,o.width-1 do
          local u = o.flip_h and o.width-1-x or x
          local c = self.tiles:getPixel(first+floor(v/8)*columns+floor(u/8),u%8,v%8)
          if c ~= 0 then
            local rgb = self.colors[bank+c+1]
            pixels[at+x] = string.char(rgb.r,rgb.g,rgb.b,255)
          end
        end
      end
    end
  end
  local data = love.image.newImageData(w,h,"rgba8",table.concat(pixels))
  local image = love.graphics.newImage(data)
  image:setFilter("nearest","nearest")
  data:release()
  self.images[index] = {image=image,x=left,y=top}
  return self.images[index]
end

-- Makes the images of a sequence ahead of time.
function Sprites:prepare(seq)
  for _,frame in ipairs(self.bank.animations[seq+1].frames) do self:image(frame.cell_id) end
end

function Sprites:frame(seq,tick) return Animation.frame(self.bank,seq,tick) end

-- Whether a sequence that plays once has come to its end.
function Sprites:over(seq,tick)
  local a = self.bank.animations[seq+1]
  return a.playback_type%2 == 1 and tick >= a.duration
end

function Sprites:draw(seq,tick,x,y)
  local frame = self:frame(seq,tick)
  local made = self:image(frame.cell_id)
  if not made then return end
  local g = love.graphics
  g.push()
  g.translate(x+frame.translate_x,y+frame.translate_y)
  if frame.rotation ~= 0 then g.rotate(frame.rotation/32768*math.pi) end
  if frame.scale_x ~= 4096 or frame.scale_y ~= 4096 then g.scale(frame.scale_x/4096,frame.scale_y/4096) end
  g.draw(made.image,made.x,made.y)
  g.pop()
end

return Sprites
