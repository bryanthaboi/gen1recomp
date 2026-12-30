-- The small pictures of the Boxes and of the wallpapers in the lists. Both
-- are drawn anew by the original: one color stands for the wallpaper, and a
-- Box shows two by two pixels in the color of everybody in it
-- (pc_box_sprites.c, DrawBoxThumbnailMons).
local Graphics = require("src.import.gen5.Graphics")
local Art = require("src.core.game4.UiArt")
local Forms = require("src.core.game4.Forms")
local Thumbs = {}
local path = "a/0/1/9"
local manaphy = 490

-- Locked ones are gray.
local function shade(store,id) return store:unlocked(id) and id+16 or 0x28 end

local function build(self,member,tiles,match,color,dots)
  local kit=self:kit()
  local sheet=Graphics.ncgr(Art.member(self.cart,path,member))
  local first,second=kit:palette(71),kit:palette(75)
  local data=love.image.newImageData(tiles*8,tiles*8)
  local function put(x,y,index)
    local c=index>15 and second[index-16] or first[index]
    if index>0 and c then data:setPixel(x,y,c[1],c[2],c[3],1) end
  end
  for row=0,tiles-1 do
    for col=0,tiles-1 do
      for y=0,7 do
        for x=0,7 do
          local index=sheet:getPixel(row*tiles+col,x,y)
          put(col*8+x,row*8+y,index==match and color or index)
        end
      end
    end
  end
  if dots then dots(put) end
  local image=love.graphics.newImage(data)
  image:setFilter("nearest","nearest")
  data:release()
  return image
end

-- The color of the Pokédex's search.
local function tint(cart,record)
  if record.egg then return record.species==manaphy and 1 or 8 end
  return Forms.personal(cart,record):byte(26)%128
end

function Thumbs.box(self,box)
  self.thumbs=self.thumbs or {}
  if self.thumbs[box] then return self.thumbs[box] end
  local store=self.store
  self.dots=self.dots or self.cart:tableAt(14,0x12780,12)
  self.thumbs[box]=build(self,70,4,8,shade(store,store:wallpaper(box)),function(put)
    for slot=0,29 do
      local record=store:inBox(box,slot)
      if record then
        local color=self.dots:byte(tint(self.cart,record)+1)+0x20
        local x,y=10+slot%6*2,11+math.floor(slot/6)*2
        for i=0,3 do put(x+i%2,y+math.floor(i/2),color) end
      end
    end
  end)
  return self.thumbs[box]
end
function Thumbs.paper(self,id)
  self.swatches=self.swatches or {}
  self.swatches[id]=self.swatches[id] or build(self,74,3,30,shade(self.store,id))
  return self.swatches[id]
end

return Thumbs
