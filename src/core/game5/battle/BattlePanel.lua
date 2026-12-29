-- The touch screen's action keys extend off the bottom of the LCD.
-- Give the single-screen keys their own complete frames at 1:1 scale.
local UiArt = require("src.core.game4.UiArt")
local Graphics = require("src.import.gen5.Graphics")
local Panel = {}
local battle="a/0/1/1"

-- In battle command order. Run sits between Bag and Pokémon on screen.
Panel.regions={{0,128,256,32},{0,160,85,32},{171,160,85,32},{85,160,86,32}}
-- With more than two battlers the question identifies whose turn it is.
-- Leave it and all six gauges visible by fitting the keys on one row.
Panel.row={{0,160,70,32},{70,160,68,32},{182,160,74,32},{138,160,44,32}}

local function texture(width,height,pixel)
  local data=love.image.newImageData(width,height)
  data:mapPixel(function(x,y)
    local c=pixel(x,y)
    if not c then return 0,0,0,0 end
    return math.floor(c/65536)/255,math.floor(c/256)%256/255,c%256/255,1
  end)
  local image=love.graphics.newImage(data)
  data:release()
  image:setFilter("nearest","nearest")
  return image
end

local function bevel(side,y)
  local v=math.min(y,31-y)
  return math.min(v,side-7+math.floor(v/2))
end

local function fight(x,y,width)
  x=math.min(x,width-1-x)
  -- Mirrored ends of the red key, with the Ball rings recessed into it.
  local edge=bevel(x,y)
  if edge<1 then return 0x10111a end
  if edge==1 then return y<16 and 0xffc4b8 or 0x75102b end
  if edge==2 then return y<16 and 0xff6b67 or 0xa00731 end
  local d=(x-34)^2+(y-15)^2
  local ring=width==256 and (d<25 or d>=49 and d<100 or d>=361 and d<529
    or d>=100 and d<361 and math.abs(y-15)<=2)
  if y<6 then return ring and 0xdc2547 or 0xff4754 end
  if y<15 then return ring and 0xc6143c or 0xf32b43 end
  if y<25 then return ring and 0xab062f or 0xd71032 end
  return ring and 0x990127 or 0xc20831
end

-- Match the type colours on the full-height move panels. Indices 1..7
-- shade the face, 8..13 the bevel. Palette 193 is the empty slot.
local function palette(cart,id)
  local colors=Graphics.nclr(UiArt.member(cart,battle,id)).colors
  local result={}
  for i=1,13 do
    local c=colors[i+1]
    result[i]=c.r*65536+c.g*256+c.b
  end
  return result
end

-- Cartridge label rectangles, with their accent colour and horizontal
-- offset in the five-pixel dot pattern to avoid a seam around the text.
local labels={
  [2]={28,162,24,12,accent=0xffb529,phase=2},
  [3]={194,160,54,14,accent=0x73ec48,phase=3},
  [4]={115,172,26,12,accent=0x31c6ff,phase=0},
}
local function key(x,y,width,colors,label)
  local side=math.min(x,width-1-x)
  local edge=bevel(side,y)
  if edge<1 then return 0x10111a end
  if edge==1 then return y<16 and colors[8] or colors[11] end
  if edge==2 then return y<16 and colors[9] or colors[12] end
  if edge==3 then return colors[7] end
  if label and y>=25 and side>=math.floor(width/2)-14+(y-25) then return label.accent end
  local dx,dy=(x+(label and label.phase or 0))%5,(y+1)%5
  local core=(dx==2 or dx==3) and (dy==2 or dy==3)
  local shade=(dx==0 or dy==0) and 3 or core and 1 or 2
  return colors[shade+(y<21 and 0 or y<25 and 1 or 3)]
end

-- The move row supplies its type directly. Cache one frame per palette.
function Panel.move(ctrl,x,y,id,width)
  width=width or 128
  ctrl.moveKeys=ctrl.moveKeys or {}
  local name=id*256+width
  if not ctrl.moveKeys[name] then
    local colors=palette(ctrl.cart,id)
    ctrl.moveKeys[name]=texture(width,32,function(u,v) return key(u,v,width,colors) end)
  end
  love.graphics.setColor(1,1,1,1)
  love.graphics.draw(ctrl.moveKeys[name],x,y)
end

-- Tapping the field already goes back. Put the arrow in a half-key
-- against the right edge, clear of the opponent and both gauges.
function Panel.back(self)
  if not self.backTab then
    local colors=palette(self.cart,194)
    self.backTab=texture(42,32,function(x,y)
      if bevel(x,y)>=0 then return key(x,y,84,colors) end
    end)
  end
  love.graphics.setColor(1,1,1,1)
  love.graphics.draw(self.backTab,214,4)
  self:drawPart(self.actions,457,152,27,24,224,8)
end

local function background(colors,regions)
  local top=regions[1][2]
  return texture(256,192-top,function(x,y)
    for i,r in ipairs(regions) do
      local u,v=x-r[1],y+top-r[2]
      if u>=0 and u<r[3] and v>=0 and v<r[4] then
        if i==1 then return fight(u,v,r[3]) end
        return key(u,v,r[3],colors,labels[i])
      end
    end
  end)
end

function Panel.commands(ctrl,regions,cursor,facility)
  local cache=regions==Panel.row and "commandRow" or "commandKeys"
  if not ctrl[cache] then ctrl[cache]=background(palette(ctrl.cart,194),regions) end
  ctrl.fightInk=ctrl.fightInk or UiArt.screen(ctrl.cart,battle,91,104,92,{blocks=true,height=96,mask=97})
  love.graphics.setColor(1,1,1,1)
  local first=regions[1]
  love.graphics.draw(ctrl[cache],0,first[2])
  local left=first[1]+first[3]/2-32
  ctrl:drawPart(ctrl.main,96,80,64,16,left,first[2]+8)
  ctrl:drawPart(ctrl.fightInk,96,80,64,16,left,first[2]+8)
  for i=2,4 do
    local r,label=regions[i],labels[i]
    local x=r[1]+math.floor((r[3]-label[3])/2)
    ctrl:drawPart(ctrl.actions,label[1],label[2],label[3],label[4],x,r[2]+21-label[4])
    if i==2 and facility then
      love.graphics.setColor(0,0,0,0.5)
      love.graphics.rectangle("fill",unpack(r))
      love.graphics.setColor(1,1,1,1)
    end
  end
  if cursor==1 and regions==Panel.regions then ctrl:cursor(76,128,104,32)
  elseif regions[cursor] then ctrl:cursor(unpack(regions[cursor])) end
end

return Panel
