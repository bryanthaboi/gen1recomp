-- One background layer that a screen changes as it goes: buttons that light
-- up, rows that empty. x, y, w and h are tiles, and entries are as on the DS.
local Art = require("src.core.game4.UiArt")
local Binary = require("src.import.gen5.Binary")
local TileMap = {}
TileMap.__index = TileMap
local floor = math.floor

local function read(cart,path,id)
  local data=Art.member(cart,path,id)
  local sections,r=Binary.sections(data,"RCSN")
  local at=sections.NRCS.dataOffset
  local map={w=r.u16(at)/8,h=r.u16(at+2)/8,head=data:sub(1,at+12)}
  for i=0,map.w*map.h-1 do map[i]=r.u16(at+12+i*2) end
  return map
end

-- tiles and colors are the members of path to draw it with.
function TileMap.new(cart,path,id,tiles,colors)
  local self=read(cart,path,id)
  self.cart,self.path,self.tiles,self.colors,self.sheets=cart,path,tiles,colors,{}
  return setmetatable(self,TileMap)
end

local function changed(self,x,y,value)
  local at=y*self.w+x
  if self[at]~=value then self[at],self.image=value,nil end
end

-- Part of another screen, u and v tiles in from its corner. bank gives it
-- another of the 16 palettes.
function TileMap:copy(id,u,v,w,h,x,y,bank)
  self.sheets[id]=self.sheets[id] or read(self.cart,self.path,id)
  local from=self.sheets[id]
  for j=0,h-1 do for i=0,w-1 do
    local entry=from[(v+j)*from.w+u+i]
    changed(self,x+i,y+j,bank and entry%4096+bank*4096 or entry)
  end end
end

function TileMap:fill(value,x,y,w,h)
  for j=0,h-1 do for i=0,w-1 do changed(self,x+i,y+j,value) end end
end

function TileMap:bank(bank,x,y,w,h)
  for j=0,h-1 do for i=0,w-1 do
    changed(self,x+i,y+j,self[(y+j)*self.w+x+i]%4096+bank*4096)
  end end
end

function TileMap:draw()
  if not self.image then
    local out={}
    for i=0,self.w*self.h-1 do out[i+1]=string.char(self[i]%256,floor(self[i]/256)) end
    self.image=Art.screen(self.cart,self.path,self.tiles,self.head..table.concat(out),self.colors)
  end
  love.graphics.draw(self.image)
end

return TileMap
