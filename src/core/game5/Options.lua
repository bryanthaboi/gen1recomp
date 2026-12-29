-- English Black, ov068/option_menu.c. Keep the five setting rows and
-- original touch rectangles. With one screen the help moves to the empty
-- sixth row. The additional button in the header returns to the launcher.
local Art = require("src.core.game4.UiArt")
local Graphics = require("src.import.gen5.Graphics")
local Animation = require("src.import.gen5.Animation")
local Text = require("src.core.game5.Text")
local Buttons = require("src.core.game5.menu.Buttons")
local path = "a/0/2/7"
local Ready = require("src.core.game5.menu.Ready")
local Options = {}
Options.__index = Options

-- Label, help message, first choice message, inactive row palette.
local rows = {
  {1,25,10,3},
  {2,26,13,1},
  {3,27,15,0},
  {4,28,17,1},
  {7,31,23,3},
}
local states = {"speed","noScene","setStyle","mono","noIrSave"}
local floor = math.floor

local function sound(self,id)
  if self.audio then self.audio:effect(id) end
end

function Options.new(cart,font,small)
  return setmetatable({cart=cart, font=font, small=small, buttons=Buttons.new(cart,font)},Options)
end

function Options:begin(p)
  self.profile,self.row,self.ask,self.leave = p,1,false,"close"
  self.values,self.original = {},{}
  for i,key in ipairs(states) do
    local v = i==1 and (p[key] or 2) or p[key] and 2 or 1
    self.values[i],self.original[i] = v,v
  end
end

local function apply(self)
  self.profile.speed = self.values[1]
  for i=2,#states do self.profile[states[i]] = self.values[i]==2 end
  sound(self,0x558)
  return self.leave
end

local function quit(self)
  sound(self,0x551)
  for i,v in ipairs(self.values) do
    if self.original[i]~=v then
      self.ask,self.row = true,6
      return
    end
  end
  return self.leave
end

-- The red button closes the menu as well, and its question has no answer
-- selected yet.
local function dismiss(self)
  self.leave="field"
  local done=quit(self)
  if not done then self.row=0 end
  return done
end

function Options:press(key)
  local i = self.row
  if self.ask then
    if key=="b" or key=="a" and i==7 then sound(self,0x551) return self.leave end
    if key=="a" and i==6 then return apply(self) end
    if key=="left" or key=="right" or key=="up" or key=="down" then
      self.row = i==6 and 7 or 6
      sound(self,0x548)
    end
    return
  end
  if key=="y" then
    Ready.toggle(self.profile,Ready.options)
    return sound(self,0x54C)
  end
  if key=="b" or key=="a" and i==7 then return quit(self) end
  if key=="start" then
    self.row=6
    return sound(self,0x548)
  end
  if key=="a" then
    if i==8 then sound(self,0x54C) return "launcher" end
    return apply(self)
  elseif key=="up" then self.row = i==8 and 5 or (i-2)%7+1
  elseif key=="down" then self.row = i==8 and 1 or i%7+1
  elseif key=="left" or key=="right" then
    local delta = key=="left" and -1 or 1
    if i<=5 then
      self.values[i] = math.max(1,math.min(i==1 and 3 or 2,self.values[i]+delta))
    elseif i==6 then self.row = delta==-1 and 8 or 7
    elseif i==7 and delta==-1 or i==8 and delta==1 then self.row = 6 end
  else return end
  sound(self,0x548)
end

function Options:tap(x,y)
  if x<0 or x>=256 or y<0 or y>=192 then return end
  if self.ask then
    if x<152 or y<48 or y>=96 then return end
    self.row = y<72 and 6 or 7
    return self:press("a")
  end
  if y<24 then
    if x<168 then return end
    self.row = 8
    return self:press("a")
  elseif y>=168 then
    if x>=48 and x<64 then return self:press("y") end
    if x>=84 and x<100 then return dismiss(self) end
    if x<112 then return end
    self.row = x<184 and 6 or 7
    return self:press("a")
  end
  if y>=144 then return end
  self.row = floor(y/24)
  if x>=112 then
    self.values[self.row] = floor((x-112)/(self.row==1 and 48 or 72))+1
  end
  sound(self,0x548)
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
end

-- The host overlays share the frame and bars but never need the
-- cartridge settings, choice labels or animated selection markers.
local function loadRows(self)
  local cart = self.cart
  local text = Text.new(cart)
  self.strings = {}
  for i=0,35 do self.strings[i] = text:get(29,i) end
  self.sequence = assert(Animation.nanr(Art.member(cart,path,3)))
  self.markers = {}
  -- The main OBJ engine uses 128K mapping (four tiles per address).
  for i=0,7 do self.markers[i] = Art.cell(cart,path,5,4,i,6,nil,4) end
  self.grid = Art.screen(cart,path,7,9,8,{opaque=true})
  self.frame = {}
  for i=0,8 do self.frame[i] = Art.tiles(cart,path,16,8,1,1,{first=i,palette=4}) end
  local pal = Graphics.nclr(Art.member(cart,path,8)).colors
  self.panel = {color=color(pal,4,15),shadow=color(pal,4,14)}
  self.close = Art.cell(cart,"a/0/8/3",20,21,0,19)
end

local firstRow = {{120,119},{165,164},{211,210}}
local otherRows = {{120,120},{192,192}}
local hint = {align="center",color={1,1,1},shadow={0.12,0.12,0.18}}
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

function Options:drawTop(time)
  if not self.strings then loadRows(self) end
  love.graphics.setColor(1,1,1,1)
  love.graphics.draw(self.grid)
  local row=rows[self.row]
  if self.ask or not row then self.typed=nil return end
  local key=self.row..":"..self.values[1]
  if self.row~=1 then self.typed=nil
  elseif self.typed~=key then self.typed,self.typedAt=key,time end
  box(self,144,self.strings[row[2]],self.row==1 and letters[self.values[1]](floor(60*(time-self.typedAt))) or nil)
end

function Options:draw(_,time,dual)
  if not self.strings then loadRows(self) end
  self:drawHeader(self.strings[0])
  local g,s = love.graphics,self.strings
  local tick = floor(60*time)
  for i,info in ipairs(rows) do
    local y = i*24
    local active = self.row==i
    self:drawBar(y,active,info[4],tick)
    self.font:draw(s[info[1]],8,y+4,self.ink[active and 7 or 0])
    for j,pos in ipairs(i==1 and firstRow or otherRows) do
      local selected = self.values[i]==j
      local bank = active and (selected and 7 or 12) or (selected and 0 or 3)
      local sequence = active and (selected and 3 or 2) or (selected and 0 or 1)
      local frame = Animation.frame(self.sequence,sequence,tick)
      self.markers[frame.index](pos[1],y)
      self.font:draw(s[info[3]+j-1],pos[2],y+4,self.ink[bank])
    end
  end
  g.draw(self.blurb,0,144)
  local help = not dual and rows[self.row] and s[rows[self.row][2]]
  if help then self.small:draw(help,128,help:find("\n") and 146 or 151,hint) end
  self.buttons:draw("Launcher",168,0,88,self.row==8)
  Ready.box({cart=self.cart,player=self.profile},Ready.options,48,168)
  g.setColor(1,1,1,1)
  self.close(80,168)
  self.buttons:draw(s[8],112,168,72,not self.ask and self.row==6)
  self.buttons:draw(s[9],184,168,72,not self.ask and self.row==7,true)
  if self.ask then
    g.setColor(1,1,1,0.5)
    g.rectangle("fill",0,0,256,192)
    g.setColor(1,1,1,1)
    box(self,0,s[33])
    self.buttons:draw(s[34],152,48,104,self.row==6)
    self.buttons:draw(s[35],152,72,104,self.row==7)
  end
end

return Options
