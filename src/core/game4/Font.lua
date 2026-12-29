-- US font_data.c. Each 2bpp tile stores the left pixel in the high pair
-- of a little-endian halfword. Keep the two inks separate for recoloring.
local Binary = require("src.import.gen5.Binary")
local DSFont = require("src.mods.DSFont")
local Font = {}
Font.__index = Font
local floor = math.floor
local chars = {}
local pattern = "[%z\1-\127\194-\244][\128-\191]*"
local function register(id, text)
  for ch in text:gmatch(pattern) do chars[ch], id = id, id + 1 end
end
-- Japanese Pokédex pages use the kana and full-width glyphs of the US font.
register(0x001, "　ぁあぃいぅうぇえぉおかがきぎくぐけげこごさざしじすずせぜそぞただちぢっつづてでとど")
register(0x02b, "なにぬねのはばぱひびぴふぶぷへべぺほぼぽまみむめもゃやゅゆょよらりるれろわをん")
register(0x052, "ァアィイゥウェエォオカガキギクグケゲコゴサザシジスズセゼソゾタダチヂッツヅテデトド")
register(0x07b, "ナニヌネノハバパヒビピフブプヘベペホボポマミムメモャヤュユョヨラリルレロワヲン")
register(0x0a2, "０１２３４５６７８９ＡＢＣＤＥＦＧＨＩＪＫＬＭＮＯＰＱＲＳＴＵＶＷＸＹＺ")
register(0x0e3, "、。")
register(0x0f1, "ー")
register(0x121, "0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz")
-- Letters of the other languages, for the entries of foreign Pokémon.
register(0x15f, "ÀÁÂÃÄÅÆÇÈÉÊËÌÍÎÏÐÑÒÓÔÕÖ×ØÙÚÛÜÝÞßàáâãäåæçèéêëìíîïðñòóôõö÷øùúûüýþÿŒœŞşªº¹²³")
register(0x1a8, "$¡¿!?,.…·/‘’“”„《》()♂♀+-*#=&~:;♠♣♥♦★◉●■▲◆@♪%☀☁☂☃☺♚♛☹↗↘☽ ")
-- The two circled signs of the trades.
register(0xee, "㊚㊛")
register(0x113, "♈♉♊♋♌♍♎♏←↑↓→‣")
chars["é"], chars["'"], chars['"'] = 0x188, chars["’"], chars["”"]
chars["_"], chars["°"], chars["–"] = 0x1e9, 0x1e8, chars["-"]
chars["․"], chars["‥"] = 0x1eb, 0x1ec
chars["\226\128\137"] = 0x1e2 -- charmap.txt:488
chars["₧"], chars["₦"] = 0x1e0, 0x1e1 -- PK and MN, each one glyph

local function glyph(ch) return chars[ch] or chars["?"] end
local byId = {}
for ch,id in pairs(chars) do byId[id] = ch end
byId[0x1b3], byId[0x1b5], byId[0x1be] = "’","”","-"
function Font.character(id) return byId[id] end
function Font.knows(ch) return chars[ch] ~= nil end
function Font.id(ch) return chars[ch] end
local defaultInk = {90 / 255, 90 / 255, 82 / 255}
local defaultShadow = {173 / 255, 189 / 255, 189 / 255}

function Font.new(cart, member)
  local r = Binary.reader(cart:member("a/0/1/6", member or 0))
  local data, widths, n = r.u32(0), r.u32(4), r.u32(8)
  local cols, rows = r.u8(14), r.u8(15)
  assert(n >= 0x1de and n <= 1024 and cols >= 1 and cols <= 2 and rows >= 1 and rows <= 2,
    "Invalid "..(cart.label or "Johto").." font")
  r.bounds(data, n * cols * rows * 16)
  r.bounds(widths, n)
  return setmetatable({r=r, data=data, widths=widths, cols=cols, rows=rows}, Font)
end

function Font.plain(text) return (text:gsub("\4%d", "")) end

function Font.cut(text, count)
  local at = 1
  while at <= #text do
    if text:byte(at) == 4 then at = at + 2
    else
      local last = at
      while (text:byte(last + 1) or 0) >= 128 and text:byte(last + 1) < 192 do last = last + 1 end
      count = count - (last - at + 1)
      if count < 0 then break end
      at = last + 1
    end
  end
  return text:sub(1, at - 1)
end

function Font:width(text)
  local w = 0
  text = Font.plain(text)
  local own = DSFont.active()
  for ch in text:gmatch(pattern) do
    w = w + (own and DSFont.advance(ch, chars[ch]) or self.r.u8(self.widths + glyph(ch) - 1))
  end
  return w
end

function Font:wrap(text, maxWidth)
  local lines = {}
  for paragraph in (text .. "\n"):gmatch("(.-)\n") do
    local line = ""
    for word in paragraph:gmatch("%S+") do
      local nextLine = line == "" and word or line .. " " .. word
      if line ~= "" and self:width(nextLine) > maxWidth then
        lines[#lines+1], line = line, word
      else line = nextLine end
    end
    lines[#lines+1] = line
  end
  return lines
end

function Font:row(id, y, tile)
  local t = (id - 1) * self.cols * self.rows + floor(y / 8) * self.cols + tile
  return self.r.u16(self.data + t * 16 + y % 8 * 2)
end

local function buildAtlas(self)
  local w, h = self.cols * 8, self.rows * 8
  local unique, ids = {}, {}
  for _, id in pairs(chars) do
    if not unique[id] then ids[#ids+1] = id; unique[id] = true end
  end
  local columns = 16
  local width, height = columns * w, math.ceil(#ids / columns) * h
  local data = love.image.newImageData(width, height * 2)
  self.quads = {}
  for i, id in ipairs(ids) do
    local ox, oy = (i-1) % columns * w, floor((i-1) / columns) * h
    local function quad(y) return love.graphics.newQuad(ox, y, w, h, width, height*2) end
    self.quads[id] = {quad(oy), quad(oy + height)}
    for y = 0, h - 1 do
      for tile = 0, self.cols - 1 do
        local row = self:row(id, y, tile)
        for x = 0, 7 do
          local ink = floor(row / 4^(7-x)) % 4
          if ink == 1 or ink == 2 then
            data:setPixel(ox + tile*8 + x, oy + y + (ink-1)*height, 1,1,1,1)
          end
        end
      end
    end
  end
  self.atlas = love.graphics.newImage(data)
  self.atlas:setFilter("nearest", "nearest")
  data:release()
end

function Font:draw(text, x, y, opts)
  if not self.atlas then buildAtlas(self) end
  local g = love.graphics
  opts = opts or {}
  local cr, cg, cb, ca = g.getColor()
  local carried, own = " ", DSFont.active()
  for line in (text .. "\n"):gmatch("(.-)\n") do
    local left = x
    if opts.align == "center" then left = math.floor(x - self:width(line) / 2)
    elseif opts.align == "right" then left = x - self:width(line) end
    for ink = 2, 1, -1 do
      if ink == 1 or opts.shadow ~= false then
        local at = floor(left)
        g.setColor(ink == 1 and (opts.color or defaultInk) or (opts.shadow or defaultShadow))
        for code, part in ("\4" .. carried .. line):gmatch("\4(.)([^\4]*)") do
          if opts.inks and code ~= " " then g.setColor(opts.inks[code * 2 + ink]) end
          for ch in part:gmatch(pattern) do
            local id = glyph(ch)
            local advance = own and DSFont.advance(ch, chars[ch])
            if advance then DSFont.draw(ch, chars[ch], ink, at, floor(y))
            else g.draw(self.atlas, self.quads[id][ink], at, floor(y)) end
            at = at + (advance or self.r.u8(self.widths + id - 1))
          end
        end
      end
    end
    carried = line:match(".*\4(.)") or carried
    y = y + (opts.spacing or 16)
  end
  g.setColor(cr, cg, cb, ca)
end
return Font
