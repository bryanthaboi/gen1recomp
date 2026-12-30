-- English Black, ov068/option_menu.c. The graphics of the options screen,
-- which src/core/game5/Recomp.lua fills with rows. Other screens borrow the
-- frame, bars and buttons.
local Art = require("src.core.game4.UiArt")
local Graphics = require("src.import.gen5.Graphics")
local Animation = require("src.import.gen5.Animation")
local Buttons = require("src.core.game5.menu.Buttons")
local path = "a/0/2/7"
local Options = {}
Options.__index = Options

local floor = math.floor

function Options.new(cart,font,small)
  return setmetatable({cart=cart, font=font, small=small, buttons=Buttons.new(cart,font)},Options)
end

local function color(pal,bank,index)
  local c = pal[bank*16+index+1]
  return {c.r/255,c.g/255,c.b/255}
end

local function load(self)
  local cart = self.cart
  local pal = Graphics.nclr(Art.member(cart,path,1)).colors
  self.header = Art.screen(cart,path,13,14,1)
  self.title = Art.tiles(cart,path,15,1,16,3,{palette=8})
  self.blurb = Art.tiles(cart,path,0,1,32,3,{first=192,palette=5})
  self.bars,self.ink = {},{}
  for _,bank in ipairs({0,1,3,7,8,12}) do
    self.ink[bank] = {color=color(pal,bank,15),shadow=color(pal,bank,14)}
    if bank<8 then
      self.bars[bank] = Art.tiles(cart,path,0,1,32,3,{first=32,palette=bank})
    end
  end
  self.blink = Art.tiles(cart,path,0,1,32,3,{first=32,mask=1})
  self.close = Art.cell(cart,"a/0/8/3",20,21,0,19)
end

-- Other screens never need the choice labels or selection markers.
local function loadRows(self)
  local cart = self.cart
  self.sequence = assert(Animation.nanr(Art.member(cart,path,3)))
  self.markers = {}
  -- The main OBJ engine uses 128K mapping (four tiles per address).
  for i=0,7 do self.markers[i] = Art.cell(cart,path,5,4,i,6,nil,4) end
  self.grid = Art.screen(cart,path,7,9,8,{opaque=true})
  self.frame = {}
  for i=0,8 do self.frame[i] = Art.tiles(cart,path,16,8,1,1,{first=i,palette=4}) end
  local pal = Graphics.nclr(Art.member(cart,path,8)).colors
  self.panel = {color=color(pal,4,15),shadow=color(pal,4,14)}
end

local firstRow = {{120,119},{165,164},{211,210}}
local otherRows = {{120,120},{192,192}}
function Options:drawHeader(title)
  if not self.header then load(self) end
  local g=love.graphics
  g.setColor(0,0,0,1)
  g.rectangle("fill",0,0,256,192)
  g.setColor(1,1,1,1)
  g.draw(self.header)
  g.draw(self.title)
  self.font:draw(title,math.max(4,64-floor(self.font:width(title)/2)),4,self.ink[8])
end

function Options:drawBar(y,active,bank,tick)
  local g=love.graphics
  g.draw(self.bars[active and 7 or bank],0,y)
  if active then
    -- BLINK_PALANM_BlendStep interpolates between RGB555 3945 and 5e00.
    local w = (1+math.cos(tick*math.pi/32))/2
    g.setColor((5-5*w)/31,(10+6*w)/31,(14+9*w)/31,1)
    g.draw(self.blink,0,y)
    g.setColor(1,1,1,1)
  end
end

-- The first row's help appears at the chosen text speed.
local letters={function(t) return floor(t/4) end,function(t) return floor(t/2) end,function(t) return 2*t end}
local glyph="[%z\1-\127\194-\244][\128-\191]*"
local function box(self,top,text,limit)
  for row=0,5 do
    for col=0,31 do
      love.graphics.draw(self.frame[(row==0 and 0 or row==5 and 6 or 3)+(col==0 and 0 or col==31 and 2 or 1)],col*8,top+row*8)
    end
  end
  if limit then
    local shown={}
    for ch in text:gmatch(glyph) do
      if #shown>=limit then break end
      shown[#shown+1]=ch
    end
    text=table.concat(shown)
  end
  self.font:draw(text,8,top+8,self.panel)
end

-- help is the text of the row under the cursor. speed is only given for the
-- text speed, which its own help shows.
function Options:drawTop(time,help,speed)
  if not self.grid then loadRows(self) end
  love.graphics.setColor(1,1,1,1)
  love.graphics.draw(self.grid)
  if not speed then self.typed=nil
  elseif self.typed~=speed then self.typed,self.typedAt=speed,time end
  if help then box(self,144,help,speed and letters[speed](floor(60*(time-self.typedAt)))) end
end

function Options:drawChoices(row,y,active,tick)
  if not self.markers then loadRows(self) end
  for j,pos in ipairs(#row.choices==3 and firstRow or otherRows) do
    local selected = j==row.get()
    local bank = active and (selected and 7 or 12) or (selected and 0 or 3)
    local sequence = active and (selected and 3 or 2) or (selected and 0 or 1)
    self.markers[Animation.frame(self.sequence,sequence,tick).index](pos[1],y)
    self.font:draw(row.choices[j],pos[2],y+4,self.ink[bank])
  end
end

return Options
