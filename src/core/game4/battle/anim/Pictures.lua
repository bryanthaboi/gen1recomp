-- Images for Draw.lua: move backgrounds, props and the scenery as a layer.
-- They are kept with the battle's own pictures and go when it ends.
local ffi=require("ffi")
local Art=require("src.core.game4.UiArt")
local Binary=require("src.import.gen5.Binary")
local Cells=require("src.import.gen5.Cells")
local Graphics=require("src.import.gen5.Graphics")
local Pictures={}
local floor,min,max=math.floor,math.min,math.max

-- Sixteen colours as bytes, or 256, clear at 0. Some of these files give a
-- wrong length, so it is not looked at.
local function colors(cart,path,id,first,count)
  local r=Binary.reader(Art.member(cart,path,id))
  local out=ffi.new("uint8_t[1024]")
  for i=0,(count or 16)-1 do
    local v=r.u16(40+2*((first or 0)+i))
    for shift=0,2 do
      local c=floor(v/32^shift)%32
      out[4*i+shift]=c*8+floor(c/4)
    end
    out[4*i+3]=i==0 and 0 or 255
  end
  return out
end
local function blank(w,h)
  local data=love.image.newImageData(w,h)
  return data,ffi.cast("uint8_t*",data:getFFIPointer())
end
local function finish(data,wrap)
  local image=love.graphics.newImage(data)
  image:setFilter("nearest","nearest")
  if wrap then image:setWrap("repeat","repeat") end
  data:release()
  return image
end
local function tile(out,w,x,y,sheet,index,palette,flipX,flipY)
  for v=0,7 do
    for u=0,7 do
      local i=sheet:getPixel(index,flipX and 7-u or u,flipY and 7-v or v)
      if i~=0 then
        local to,from=4*((y+v)*w+x+u),4*i
        out[to],out[to+1],out[to+2],out[to+3]=palette[from],palette[from+1],palette[from+2],255
      end
    end
  end
end

-- A background of a move, 512x256 and going round. Its own colours are in
-- bank 9. Bank 0, past the edge of the picture, has those of the scenery.
-- cycle: colours that take the place of its own for a while.
function Pictures.background(cart,held,image,cycle,scenery)
  local key=image.char.."/"..image.palette.."/"..image.screen..(cycle and "/"..cycle.member.."/"..cycle.offset or "")
  if held[key] then return held[key] end
  local path="a/0/0/7"
  local sections,r=Binary.sections(Art.member(cart,path,image.screen),"RCSN")
  local start=sections.NRCS.dataOffset
  local cols,rows=r.u16(start)/8,r.u16(start+2)/8
  local sheet=Graphics.ncgr(Art.member(cart,path,image.char))
  local own=cycle and colors(cart,"a/0/0/9",cycle.member,cycle.offset) or colors(cart,path,image.palette)
  local base=colors(cart,path,scenery,0,sheet.bpp==8 and 256 or 16)
  local data,out=blank(cols*8,rows*8)
  for at=0,cols*rows-1 do
    local entry=r.u16(start+12+2*at)
    local col,row=floor(at/1024)*32+at%32,floor(at%1024/32)
    tile(out,cols*8,col*8,row*8,sheet,entry%1024,entry>=0x9000 and own or base,entry%2048>=1024,entry%4096>=2048)
  end
  held[key]={image=finish(data,true),w=cols*8,h=rows*8}
  return held[key]
end

-- A picture of a prop, with the place of its middle inside the image. Tile
-- numbers count in pairs, and all props use the first row of their colours.
function Pictures.cell(cart,held,sprite)
  local key="cell "..sprite.char.."/"..sprite.pal.."/"..sprite.cell.."/"..sprite.index
  if held[key]~=nil then return held[key] end
  held.banks=held.banks or {}
  held.banks[sprite.cell]=held.banks[sprite.cell] or Cells.parse(Art.member(cart,"a/0/2/4",sprite.cell))
  local cell=held.banks[sprite.cell].cells[sprite.index+1]
  local x0,y0,x1,y1=1e9,1e9,-1e9,-1e9
  for _,o in ipairs(cell and cell.oams or {}) do
    if not o.disabled then
      x0,y0,x1,y1=min(x0,o.x),min(y0,o.y),max(x1,o.x+o.width),max(y1,o.y+o.height)
    end
  end
  if x1<x0 then held[key]=false return false end
  local sheet=Graphics.ncgr(Art.member(cart,"a/0/2/2",sprite.char))
  local palette=colors(cart,"a/0/2/3",sprite.pal)
  local data,out=blank(x1-x0,y1-y0)
  for i=#cell.oams,1,-1 do
    local o=cell.oams[i]
    if not o.disabled then
      local cols,rows=o.width/8,o.height/8
      for row=0,rows-1 do
        for col=0,cols-1 do
          tile(out,x1-x0,o.x-x0+(o.flip_h and cols-1-col or col)*8,o.y-y0+(o.flip_v and rows-1-row or row)*8,
            sheet,o.tile_index*2+row*cols+col,palette,o.flip_h,o.flip_v)
        end
      end
    end
  end
  held[key]={image=finish(data),x=-x0,y=-y0}
  return held[key]
end

-- The scenery with the ground under both sides, as one layer that goes round.
function Pictures.scenery(g,cart,held,field)
  if held.scenery then return held.scenery end
  local row=field.row
  local screen=Pictures.background(cart,held,{char=row.screen,palette=row.palette,screen=2},nil,row.palette)
  local canvas=g.newCanvas(512,256,{dpiscale=1})
  canvas:setFilter("nearest","nearest")
  canvas:setWrap("repeat","repeat")
  g.push("all")
  g.reset()
  g.setCanvas(canvas)
  g.clear(0,0,0,0)
  g.draw(screen.image)
  for i=1,2 do g.draw(field.far[i],64+i*64,56) end
  for i=1,3 do g.draw(field.near[i],(i-1)*64,120) end
  g.pop()
  held.scenery={image=canvas,w=512,h=256}
  return held.scenery
end
return Pictures
