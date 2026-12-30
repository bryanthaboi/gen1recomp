-- Black's NFTR variant stores bearings and advance before each packed glyph.
-- See Aletheia arm9/gf_font.c, GF_FONT_GetGlyphIndex and GF_FONT_DecodeGlyph.
local Binary = require("src.import.gen5.Binary")
local Text = require("src.core.game5.Text")
local DSFont = require("src.mods.DSFont")
local Font = {}
Font.__index = Font
local floor = math.floor
local chars = "[%z\1-\127\194-\244][\128-\191]*"

local function lookup(r, code)
  local p = r.u32(40)
  while p ~= 0 do
    local first, last, method = r.u16(p), r.u16(p+2), r.u16(p+4)
    if code >= first and code <= last then
      if method == 0 then return r.u16(p+12) + code - first end
      if method == 1 then return r.u16(p+12+2*(code-first)) end
      local lo, hi = 0, r.u16(p+12)-1
      while lo <= hi do
        local mid = floor((lo+hi)/2)
        local at = p+14+mid*4
        if r.u16(at) == code then return r.u16(at+2) end
        if r.u16(at) < code then lo = mid+1 else hi = mid-1 end
      end
      break
    end
    local nextMap = r.u32(p+8)
    assert(nextMap == 0 or nextMap > p, "Invalid Black character map")
    p = nextMap
  end
end

local function read(self, code)
  local id = lookup(self.r, code)
  if not id or id == 65535 then return end
  local pos = self.data + self.size*id
  return {code=code, offset=pos+3, left=self.r.u8(pos), width=self.r.u8(pos+2)}
end

local function find(self, ch)
  local glyph = self.glyphs[ch]
  if glyph then return glyph end
  if self.more[ch] == nil then
    local a, b, c, d = ch:byte(1, 4)
    local code = not b and a or not c and a%32*64+b%64 or not d and a%16*4096+b%64*64+c%64
    self.more[ch] = code and read(self, code) or false
  end
  return self.more[ch] or nil
end

function Font.new(cart, member)
  local r = Binary.reader(cart:member("a/0/2/3", member or 0))
  local data = r.u32(32)
  assert(r.sub(0,4) == "RTFN" and r.u8(data+6) == 2, "Invalid Black font")
  local self = setmetatable({r=r, data=data+8, w=r.u8(data), h=r.u8(data+1),
    size=r.u16(data+2), glyphs={}, list={}, more={}}, Font)
  local function add(ch, code)
    local glyph = read(self, code)
    if not glyph then return end
    self.glyphs[ch] = glyph
    self.list[#self.list+1] = glyph
  end
  for c=32,126 do add(string.char(c),c) end
  -- The Others keyboard and trainer classes use custom symbol slots.
  for c=0x246c,0x2487 do add(Text.character(c),c) end
  add(Text.character(0xff65),0xff65)
  for ch, code in pairs({["é"]=233, ["É"]=201, ["’"]=8217, ["‘"]=8216,
    ["“"]=8220, ["”"]=8221, ["…"]=8230, ["♂"]=9794, ["♀"]=9792,
    ["×"]=215, ["♪"]=9834, ["◇"]=0x25c7, ["◆"]=0x25c6}) do add(ch,code) end
  return self
end

function Font:width(text)
  local w, own = 0, DSFont.active()
  for ch in text:gmatch(chars) do
    local glyph = find(self, ch)
    w = w + (own and DSFont.advance(ch, glyph and glyph.code) or (glyph or self.glyphs["?"]).width)
  end
  return w
end

function Font:wrap(text, limit)
  local lines = {}
  for para in (text.."\n"):gmatch("(.-)\n") do
    local line = ""
    for word in para:gmatch("%S+") do
      local candidate = line == "" and word or line.." "..word
      if line ~= "" and self:width(candidate) > limit then
        lines[#lines+1], line = line, word
      else line = candidate end
    end
    if line ~= "" then lines[#lines+1] = line end
  end
  return lines
end

local function paint(self, pixels, glyph, ox, oy, height)
  local w = self.w
  for bit=0,w*self.h-1 do
    local packed = self.r.u8(glyph.offset + floor(bit/4))
    local ink = floor(packed / 4^(3-bit%4))%4
    if ink == 1 or ink == 2 then
      pixels:setPixel(ox + bit%w, oy + floor(bit/w) + (ink-1)*height, 1,1,1,1)
    end
  end
end

local function single(self, glyph)
  local w, h = self.w, self.h
  local pixels = love.image.newImageData(w,h*2)
  paint(self, pixels, glyph, 0, 0, h)
  glyph.image = love.graphics.newImage(pixels)
  glyph.image:setFilter("nearest","nearest")
  for layer=1,2 do glyph[layer] = love.graphics.newQuad(0,(layer-1)*h,w,h,w,h*2) end
  pixels:release()
end

local function build(self)
  local w, h = self.w, self.h
  local width, height = 16*w, math.ceil(#self.list/16)*h
  local pixels = love.image.newImageData(width,height*2)
  for i, glyph in ipairs(self.list) do
    local ox, oy = (i-1)%16*w, floor((i-1)/16)*h
    paint(self, pixels, glyph, ox, oy, height)
    for layer=1,2 do
      glyph[layer] = love.graphics.newQuad(ox,oy+(layer-1)*height,w,h,width,height*2)
    end
  end
  self.atlas = love.graphics.newImage(pixels)
  self.atlas:setFilter("nearest","nearest")
  pixels:release()
end

local ink, shadow = {0.17,0.2,0.24}, {0.77,0.8,0.81}
function Font:draw(text, x, y, opts)
  if not self.atlas then build(self) end
  opts = opts or {}
  local g = love.graphics
  local cr,cg,cb,ca = g.getColor()
  local own = DSFont.active()
  for line in (text.."\n"):gmatch("(.-)\n") do
    local left = x
    if opts.align == "center" then left = x-self:width(line)/2
    elseif opts.align == "right" then left = x-self:width(line) end
    for layer=2,1,-1 do
      if layer == 1 or opts.shadow ~= false then
        g.setColor(layer == 1 and (opts.color or ink) or (opts.shadow or shadow))
        local at = floor(left)
        for ch in line:gmatch(chars) do
          local known = find(self, ch)
          local glyph = known or self.glyphs["?"]
          local code = known and glyph.code
          if not glyph[layer] then single(self, glyph) end
          local advance = own and DSFont.advance(ch, code)
          if advance then DSFont.draw(ch, code, layer, at, floor(y))
          else g.draw(glyph.image or self.atlas, glyph[layer], at+glyph.left, floor(y)) end
          at = at + (advance or glyph.width)
        end
      end
    end
    y = y + (opts.spacing or self.h)
  end
  g.setColor(cr,cg,cb,ca)
end

return Font
