-- The pictures of the Vs. Recorder (a/1/9/1), in its seven colours. All of
-- them can be blended towards a colour, as the DS does with its palettes, and
-- laid over what is behind them like a sheet of glass.
local UiArt = require("src.core.game4.UiArt")
local Font = require("src.core.game4.Font")
local Graphics = require("src.import.gen5.Graphics")
local Page = require("src.core.game4.frontier.Page")
local Art = {}
Art.__index = Art
local path,people="a/1/9/1","a/1/7/9"
local floor=math.floor

-- By scheme: where its colours are, and what the screens fade to.
local files={
  frame={[0]=102,103,104,105,106,129,134},
  prints={[0]=107,108,109,110,111,130,135},
  back={[0]=112,113,114,115,116,131,136},
  objects={[0]=117,118,119,120,121,132,137},
  cursor={[0]=97,98,99,100,101,128,133},
}
local pale={[0]=0x73FA,0x771F,0x6F7B,0x6FFF,0x4EBF,0x575E,0x5B9F}
local dark={[0]=0x1642,0x357F,0x3DEF,0x31F,188,0x131,0x23F}
local function rgb(c) return {c%32/31,floor(c/32)%32/31,floor(c/1024)%32/31} end

-- Characters, cells and animations.
local cast={
  rows={63,24,25,"objects"},rows2={17,18,19,"objects"},rows3={14,15,16,"objects"},rows4={11,12,13,"objects"},
  rows5={8,9,10,"objects"},rows6={8,9,10,"objects"},decor={65,46,47,"objects"},exit={49,26,27,"objects"},box={122,123,124,"objects"},leave={50,28,29,"objects"},
  slot={30,32,31,"objects"},arrow={127,126,125,"objects"},pad={40,41,42,44},keys={87,85,86,88},
  prints={64,38,39,"prints"},digits={66,71,72,"frame"},cursor={95,93,94,"cursor"},
}

local shader=[[
extern vec4 toward;
extern vec2 glass;
vec4 effect(vec4 color, Image image, vec2 at, vec2 spot) {
  vec4 c = Texel(image, at) * color;
  if (c.a < 0.5) return vec4(0.0);
  return vec4(mix(c.rgb, toward.rgb, toward.a) * glass.x, glass.y);
}]]

local function word(n) return string.char(n%256,floor(n/256)%256) end
-- A palette file out of colours from 0 on. What is left out is black.
local function palette(colors,count)
  local out={}
  for i=1,count do out[i]=word(colors[i-1] or 0) end
  local size=word(count*2).."\0\0"
  return "RLCN\255\254\0\1"..word(40+count*2).."\0\0\16\0\1\0TTLP"..word(24+count*2).."\0\0"
    ..("\0"):rep(8)..size.."\16\0\0\0"..table.concat(out)
end
local function colors(cart,id) return Graphics.nclr(UiArt.member(cart,path,id)).raw_colors end

function Art.paleOf(scheme) return rgb(pale[scheme]) end

function Art.new(cart,scheme)
  local self=setmetatable({cart=cart,font=Font.new(cart),sets={}},Art)
  self:dye(scheme)
  return self
end

function Art:dye(scheme)
  self.scheme,self.screens,self.sheets,self.dyed=scheme,{},{},nil
  self.pale,self.dark=Art.paleOf(scheme),rgb(dark[scheme])
end
Art.white={1,1,1}

-- The backgrounds share nine rows of colours. The frame's are the row that
-- the text is in.
local function shared(self)
  if self.dyed then return self.dyed end
  local all={}
  for i,c in ipairs(colors(self.cart,files.back[self.scheme])) do if i<=144 then all[i-1]=c end end
  local frame=colors(self.cart,files.frame[self.scheme])
  for i=1,16 do all[223+i]=frame[i] end
  local rows=colors(self.cart,files.objects[self.scheme])
  self.ink,self.label={},{}
  for i=0,15 do self.ink[i],self.label[i]=rgb(frame[i+1]),rgb(rows[17+i]) end
  self.dyed=palette(all,256)
  return self.dyed
end

-- One of the backgrounds, by the numbers of its characters and its screen.
function Art:screen(tiles,map)
  local key=tiles.."/"..map
  self.screens[key]=self.screens[key] or UiArt.screen(self.cart,path,tiles,map,shared(self))
  return self.screens[key]
end

-- A Box: its frame, its wallpaper and where the one who is chosen stands.
-- src/application/vs_recorder/vs_recorder_box_data.c:979
function Art:paper(id)
  local at=138+3*(id<16 and id or id+16)
  local key="paper"..id
  self.screens[key]=self.screens[key] or UiArt.screen(self.cart,path,at,at+2,at+1)
  return self.screens[key]
end

-- draw(anim,frames,x,y,bank)
function Art:sprite(name)
  local set=self.sheets[name]
  if not set then
    local c=cast[name]
    set=Page.sprites(self.cart,path,c[1],c[2],c[3],files[c[4]] and files[c[4]][self.scheme] or c[4])
    self.sheets[name]=set
  end
  return set
end

-- A print in silver: its row of colours in grey.
function Art:silver()
  if not self.sheets.silver then
    local all={}
    for i,c in ipairs(colors(self.cart,files.prints[self.scheme])) do
      local grey=floor((c%32*76+floor(c/32)%32*151+floor(c/1024)%32*29)/256)
      all[i-1]=grey*1057
    end
    self.sheets.silver=Page.sprites(self.cart,path,64,38,39,palette(all,96))
  end
  return self.sheets.silver
end

-- Someone small: "castle" for its two, or characters and palette in a/1/7/9.
function Art:person(chars,colours)
  local key=chars
  if not self.sets[key] then
    self.sets[key]=chars=="castle" and Page.sprites(self.cart,path,91,89,90,92)
      or Page.sprites(self.cart,people,chars,9,10,colours)
  end
  return self.sets[key]
end

-- Runs draw with everything blended by tint={color,0 to 16} and, for glass,
-- mixed as {of it,of what is behind it}, both out of 16.
function Art:with(tint,glass,draw,...)
  local g=love.graphics
  local c=tint and tint[1] or Art.white
  self.shader=self.shader or g.newShader(shader)
  self.shader:send("toward",{c[1],c[2],c[3],(tint and tint[2] or 0)/16})
  self.shader:send("glass",glass and {glass[1]/16,1-math.min(16,glass[2])/16} or {1,1})
  g.setShader(self.shader)
  g.setBlendMode("alpha","premultiplied")
  g.setColor(1,1,1)
  draw(...)
  g.setShader()
  g.setBlendMode("alpha")
  g.setColor(1,1,1)
end

-- Text in colours a and b of the frame's row, or of the buttons' for label.
function Art:write(text,x,y,a,b,label)
  shared(self)
  local inks=label and self.label or self.ink
  self.font:draw(text,x,y,{color=inks[a],shadow=inks[b]})
end
-- A button of the port's own, for where one screen has to hold two. draw gets
-- the inks to put a sign on it.
function Art:pill(x,y,width,text,sign,height)
  height=height or 30
  shared(self)
  local g,ink=love.graphics,self.label
  for i,one in ipairs({14,12,1}) do
    g.setColor(ink[one])
    g.rectangle("fill",x+i,y+i-1,width-2*i,height-2*i)
    g.rectangle("fill",x+i-1,y+i,width-2*i+2,height-2-2*i)
  end
  if sign then sign(g,ink) end
  g.setColor(1,1,1)
  if not text then return end
  local row=0
  for line in (text.."\n"):gmatch("(.-)\n") do
    self:write(line,x+floor((width-self.font:width(line))/2),y+6+16*row,14,13,true)
    row=row+1
  end
end
-- In the middle of a window that starts at x and is so many pixels wide.
function Art:middle(text,x,y,width,a,b)
  self:write(text,x+floor((width-self.font:width(text))/2),y,a or 15,b or 13)
end

return Art
