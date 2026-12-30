-- The little Pokémon of the Hall of Fame: the pictures of a following partner
-- on a flat sprite. Eight of them lie one after the other in its texture.
local Actors = require("src.core.game4.Actors")
local Identity = require("src.core.game4.Identity")
local Nitro = require("src.core.game4.Nitro")
local Shiny = require("src.core.game4.battle.Shiny")
local Sprites = require("src.core.game4.hall.Sprites")
local Walker = {}
Walker.__index = Walker

-- 0 male, 1 female and 2 neither, also for a record of the Hall of Fame.
function Walker.gender(cart,record)
  local g = record.gender
  if g == 0 or g == 1 or g == 2 then return g end
  return record.pid and Identity.gender(cart,record.species,record.pid) or 0
end

local function texture(cart,record)
  local sprite = Actors.follower(record.species,record.form,Walker.gender(cart,record))
  return Nitro.textures(cart:member("a/0/8/1",297+sprite-Actors.follower(1)))
end

-- p is the player, for the colours. set names the members of the archive path
-- for the two sizes: {cell,anim} or {cell,anim,first texture}.
function Walker.new(cart,p,record,path,small,large)
  local set = texture(cart,record)
  local first = set.textureByIndex[0]
  for _,t in pairs(set.textureByIndex) do if t.offset < first.offset then first = t end end
  local size = first.width
  local kind = size == 64 and large or small
  return setmetatable({set=set,first=first,size=size,large=size == 64,
    palette=set.paletteByIndex[Shiny.of(p,record) and 1 or 0] or set.paletteByIndex[0],
    sprites=Sprites.new(cart,path,nil,kind[1],kind[2]),from=kind[3] or 0,images={}},Walker)
end

-- ink colours the whole shape: {r,g,b}, for shadows.
local function image(self,index,ink)
  local key = ink and index.."/"..table.concat(ink,",") or index
  if not self.images[key] then
    local size,t = self.size,self.first
    local pixels = Nitro.pixels(self.set,{format=3,width=size,height=size,clear=true,
      offset=t.offset+index*size*size/2},self.palette)
    if ink then
      local dot = string.char(ink[1],ink[2],ink[3],255)
      pixels = pixels:gsub("....",function(c) return c:byte(4) > 0 and dot or nil end)
    end
    local data = love.image.newImageData(size,size,"rgba8",pixels)
    self.images[key] = love.graphics.newImage(data)
    self.images[key]:setFilter("nearest","nearest")
    data:release()
  end
  return self.images[key]
end

function Walker:draw(seq,tick,x,y,ink)
  local sprites = self.sprites
  local frame = sprites:frame(seq,tick)
  local o = sprites.cells[frame.cell_id+1].oams[1]
  local index = o.tile_index*sprites.stride*64/(self.size*self.size)
  love.graphics.draw(image(self,self.from+index,ink),x+frame.translate_x+o.x,y+frame.translate_y+o.y)
end

return Walker
