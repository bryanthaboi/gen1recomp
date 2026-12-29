-- The native game owns the cartridge settings. Its option-menu artwork
-- also frames RECOMP, Poké Transfer and the other host overlays.
local Art = require("src.core.game4.UiArt")
local Graphics = require("src.import.gen5.Graphics")
local Buttons = require("src.core.game5.menu.Buttons")
local path = "a/0/2/7"
local Options = {}
Options.__index = Options

function Options.new(cart,font)
  return setmetatable({cart=cart, font=font, buttons=Buttons.new(cart,font)},Options)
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
  for _,bank in ipairs({0,1,3,7,8}) do
    self.ink[bank] = {color=color(pal,bank,15),shadow=color(pal,bank,14)}
    if bank<8 then
      self.bars[bank] = Art.tiles(cart,path,0,1,32,3,{first=32,palette=bank})
    end
  end
  self.blink = Art.tiles(cart,path,0,1,32,3,{first=32,mask=1})
end

function Options:drawHeader(title)
  if not self.header then load(self) end
  local g=love.graphics
  g.setColor(0,0,0,1)
  g.rectangle("fill",0,0,256,192)
  g.setColor(1,1,1,1)
  g.draw(self.header)
  g.draw(self.title)
  self.font:draw(title,64-math.floor(self.font:width(title)/2),4,self.ink[8])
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

return Options
