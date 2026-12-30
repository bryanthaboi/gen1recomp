-- The touch screen's action keys extend off the bottom of the LCD.
-- Give the single-screen keys their own complete frames at 1:1 scale.
local UiArt = require("src.core.game4.UiArt")
local Graphics = require("src.import.gen5.Graphics")
local Narc = require("src.import.gen5.Narc")
local Panel = {}
Panel.__index=Panel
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
  local result={rim=colors[9]}
  for i=1,13 do
    local c=colors[i+1]
    result[i]=c.r*65536+c.g*256+c.b
  end
  return result
end

-- Use the worker's existing extraction. Only the single-screen renderer
-- needs these maps. Keep the decoded art and release the archive bytes.
function Panel.get(game)
  if game.battlePanel then return game.battlePanel end
  local file=assert(io.open(game.native.paths.data.."/data/"..battle,"rb"))
  local bytes=file:read("*a")
  file:close()
  local member=Narc.open(bytes).member
  local cart={member=function(_,_,i) return member(i) end}
  local self=setmetatable({panels={},palettes={},quad=love.graphics.newQuad(0,0,1,1,1,1)},Panel)
  -- Keep the original FIGHT! outline with white ink on the red key.
  self.main=UiArt.screen(cart,battle,91,104,92,{blocks=true,height=96})
  self.fightInk=UiArt.screen(cart,battle,91,104,92,{blocks=true,height=96,mask=97})
  self.actions=UiArt.screen(cart,battle,91,93,92,{blocks=true,width=512})
  self.corner=UiArt.tiles(cart,battle,119,116,2,2,{palette=4})
  for id=193,210 do self.palettes[id]=palette(cart,id) end
  game.battlePanel=self
  return self
end

function Panel:drawPart(image,x,y,w,h,dx,dy)
  self.quad:setViewport(x,y,w,h,image:getDimensions())
  love.graphics.setColor(1,1,1,1)
  love.graphics.draw(image,self.quad,dx,dy)
end

function Panel:cursor(x,y,w,h)
  local g=love.graphics
  g.draw(self.corner,x,y)
  g.draw(self.corner,x+w,y,0,-1,1)
  g.draw(self.corner,x,y+h,0,1,-1)
  g.draw(self.corner,x+w,y+h,0,-1,-1)
end

-- Native label rectangles, with their accent colour and horizontal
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

-- The full game composites the move type onto the touch LCD. Find the
-- matching cartridge palette, allowing for the LCD's RGB555 conversion.
function Panel:move(x,y,r,g,b)
  local best,distance
  for id=193,210 do
    local c=self.palettes[id].rim
    local d=(r-c.r)^2+(g-c.g)^2+(b-c.b)^2
    if not distance or d<distance then best,distance=id,d end
  end
  if not self.panels[best] then
    local colors=self.palettes[best]
    self.panels[best]=texture(128,32,function(u,v) return key(u,v,128,colors) end)
  end
  love.graphics.setColor(1,1,1,1)
  love.graphics.draw(self.panels[best],x,y)
end

-- Tapping the field already goes back. Put the arrow in a half-key
-- against the right edge, clear of the opponent and both gauges.
function Panel:back()
  if not self.backTab then
    local colors=self.palettes[194]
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

function Panel:draw(cursor,regions,lcd,launcher)
  local keys=regions==Panel.row and "commandRow" or "commandKeys"
  if not self[keys] then self[keys]=background(self.palettes[194],regions) end
  love.graphics.setColor(1,1,1,1)
  local first=regions[1]
  love.graphics.draw(self[keys],0,first[2])
  local left=first[1]+first[3]/2-32
  self:drawPart(self.main,96,80,64,16,left,first[2]+8)
  self:drawPart(self.fightInk,96,80,64,16,left,first[2]+8)
  for i=2,4 do
    local r,label=regions[i],labels[i]
    local x=r[1]+math.floor((r[3]-label[3])/2)
    if i==2 and launcher then
      -- The Wonder Launcher replaces Bag, with points below the label.
      local center=r[1]+math.floor(r[3]/2)
      self:drawPart(lcd,7,162,58,12,center-29,r[2]+4)
      self:drawPart(lcd,20,177,32,12,center-16,r[2]+16)
    else
      -- The live LCD includes dimmed commands in facilities and link battles.
      self:drawPart(lcd,label[1],label[2],label[3],label[4],x,r[2]+21-label[4])
    end
  end
  if cursor==1 and regions==Panel.regions then self:cursor(76,128,104,32)
  elseif cursor then self:cursor(unpack(regions[cursor])) end
end

return Panel
