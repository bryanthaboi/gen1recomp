-- The loose pictures of the Dress-Up Shop: accessories, the small pictures of
-- the backdrops, and Pokémon as they look there. They are bitmaps and not
-- tiles, and what is transparent on them decides about a touch.
local Art=require("src.core.game4.UiArt")
local Binary=require("src.import.gen5.Binary")
local Graphics=require("src.import.gen5.Graphics")
local Portrait=require("src.core.game4.battle.Portrait")
local Pictures={}
local bxor=require("bit").bxor
local floor=math.floor
local path="a/0/2/6"
local cache=setmetatable({},{__mode="k"})
Pictures.path=path

local function kept(cart,key,make)
  cache[cart]=cache[cart] or {}
  local all=cache[cart]
  if not all[key] then all[key]=make() end
  return all[key]
end

local Picture={}
Picture.__index=Picture
-- DressUpGfx_CharPixelEquals with 0: outside of it nothing is hit.
function Picture:solid(x,y)
  return x>=0 and y>=0 and x<self.w and y<self.h and self.pixels[y*self.w+x+1]~=0
end
function Picture:image()
  if not self.drawn then
    local colors=Graphics.nclr(Art.member(self.cart,self.colors[1],self.colors[2])).colors
    local rgba={[0]="\0\0\0\0"}
    for i=1,15 do
      local c=colors[self.colors[3]*16+i+1]
      rgba[i]=string.char(c.r,c.g,c.b,255)
    end
    local out={}
    for i,v in ipairs(self.pixels) do out[i]=rgba[v] end
    local data=love.image.newImageData(self.w,self.h,"rgba8",table.concat(out))
    self.drawn=love.graphics.newImage(data)
    self.drawn:setFilter("nearest","nearest")
    data:release()
  end
  return self.drawn
end

-- order says in which order the words are mixed up, if they are: 1 from the
-- first to the last (HeartGold), -1 the other way round (Diamond and Pearl).
-- The left w pixels are the picture.
local function bitmap(cart,from,id,colors,order,w)
  local sections,r=Binary.sections(Art.member(cart,from,id),"RGCN")
  local header=sections.RAHC.dataOffset
  local rows,columns=r.u16(header)*8,r.u16(header+2)*8
  local at,count=header+24,rows*columns/4
  r.bounds(at,count*2)
  local words={}
  for i=0,count-1 do words[i]=r.u16(at+2*i) end
  if order then
    local first,last=0,count-1
    if order<0 then first,last=last,first end
    local mask=words[first]
    for i=first,last,order do
      words[i]=bxor(words[i],mask)
      mask=(mask*0x4e6d+0x6073)%65536
    end
  end
  w=w or columns
  local pixels={}
  for y=0,rows-1 do
    for x=0,w-1 do
      pixels[y*w+x+1]=floor(words[(y*columns+x-x%4)/4]/16^(x%4))%16
    end
  end
  return setmetatable({cart=cart,w=w,h=rows,pixels=pixels,colors=colors},Picture)
end

-- Member 235 says which of the three palettes each accessory has.
function Pictures.accessory(cart,id)
  return kept(cart,"accessory"..id,function()
    return bitmap(cart,path,id+1,{path,0,cart:member(path,0xEB):byte(id+1)})
  end)
end

function Pictures.backdrop(cart,id)
  return kept(cart,"backdrop"..id,function() return bitmap(cart,path,206+id,{path,0x87+4*id,0}) end)
end

-- DP_GetMonSpriteCharAndPlttNarcIdsEx: the shop has the pictures of Diamond
-- and Pearl, and where those lack a form, the ones of battles. Of each form:
-- the first picture and palette, and how far the next form's are.
local forms={[412]={0x49,2,0x92,2},[413]={0x4F,2,0x98,2},[422]={0x56,1,0x9E,2},[423]={0x5A,1,0xA2,2},
  [351]={0x44,1,0x8A,1,4},[386]={1,2,0x86,0},[201]={9,2,0x88,0},[421]={0x5E,1,0xA6,1,2},[493]={0x61,2,0xAA,2}}
local newer={[492]={0x87,2,0xEA,0},[479]={0x8B,2,0xEC,2},[487]={0x97,2,0xF8,2},[172]={0x9D,0,0xFE,0}}
function Pictures.files(species,gender,form,shiny)
  form,shiny=form or 0,shiny and 1 or 0
  local other,from=forms[species],"pbr/otherpoke.narc"
  if form~=0 and newer[species] then other,from=newer[species],"a/1/1/4" end
  if other then
    return from,other[1]+form*other[2],other[3]+form*other[4]+shiny*(other[5] or 1)
  end
  return "pbr/pokegra.narc",species*6+2+(gender==1 and 0 or 1),species*6+4+shiny
end
-- src/pokemon.c:2461
function Pictures.mon(cart,species,gender,form,shiny,pid)
  local from,id,colors=Pictures.files(species,gender,form,shiny)
  local spinda=species==327 and (pid or 0)
  return kept(cart,from..id.."/"..colors..(spinda and "/"..spinda or ""),function()
    local picture=bitmap(cart,from,id,{from,colors,0},from=="a/1/1/4" and 1 or -1,80)
    if spinda then
      local marks=Portrait.spots(cart,spinda)
      for i,v in ipairs(picture.pixels) do
        picture.pixels[i]=Portrait.spotted(marks,floor((i-1)/80)*160+(i-1)%80,v)
      end
    end
    -- DressUpMon_CalcPicMargins: what is empty around it, at most 40. The
    -- right and the lower one are one more than that.
    local edge={left=40,right=40,top=40,bottom=40}
    for y=0,79 do
      for x=0,79 do
        if picture:solid(x,y) then
          edge.left,edge.right=math.min(edge.left,x),math.min(edge.right,80-x)
          edge.top,edge.bottom=math.min(edge.top,y),math.min(edge.bottom,80-y)
        end
      end
    end
    picture.edge=edge
    return picture
  end)
end

-- The screens there have one palette, whatever their maps say.
function Pictures.screen(cart,tiles,map,colors,opts)
  opts=opts or {}
  return kept(cart,"screen"..tiles.."/"..map.."/"..colors,function()
    local data=Art.member(cart,path,map)
    local sections,r=Binary.sections(data,"RCSN")
    local at=sections.NRCS.dataOffset+12
    local out={data:sub(1,at)}
    for i=at,#data-2,2 do
      local v=r.u16(i)%4096
      out[#out+1]=string.char(v%256,floor(v/256))
    end
    return Art.screen(cart,path,tiles,table.concat(out),colors,
      {width=256,height=256,opaque=opts.opaque,bank=opts.bank and -opts.bank})
  end)
end

return Pictures
