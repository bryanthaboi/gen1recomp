-- The original MAT reader (pokeheartgold/src/msgdata.c), character encoding
-- and static branch selections for the opening maps. No text is bundled.
local Binary = require("src.import.gen5.Binary")
local bit = require("bit")
local Font = require("src.core.game4.Font")
local DSHooks = require("src.mods.DSHooks")
local Species = require("src.core.game4.Species")
local ItemList = require("src.core.game4.ItemList")
local MoveList = require("src.core.game4.MoveList")
local Dialogue = {}
Dialogue.__index = Dialogue

local punctuation = {
  [0x188]="é", [0x1ab]="!", [0x1ac]="?", [0x1ad]=",", [0x1ae]=".",
  [0x1af]="…", [0x1b1]="/", [0x1b2]="‘", [0x1b3]="’", [0x1b4]="“",
  [0x1b5]="”", [0x1b9]="(", [0x1ba]=")", [0x1bd]="+", [0x1be]="-",
  [0x1c2]="&", [0x1c4]=":", [0x1c5]=";", [0x1de]=" ", [0x1e2]="\226\128\137",
  [0xe000]=" ", [0x25bc]=" ", [0x25bd]=" ",
}
local function glyph(c)
  if c >= 0x121 and c <= 0x12a then return string.char(48 + c - 0x121) end
  if c >= 0x12b and c <= 0x144 then return string.char(65 + c - 0x12b) end
  if c >= 0x145 and c <= 0x15e then return string.char(97 + c - 0x145) end
  return punctuation[c] or Font.character(c)
end

-- Each entry carries a 32-bit byte offset and a length in 16-bit characters.
-- Use the bank's own header and the standard per-entry message format.
-- As a layout, true keeps the breaks. A table also keeps the pixel a line
-- goes on at, as "\1" and a byte, unless it is plain, and gets the alignment
-- and the focus marks. With inks it keeps the colors, as "\4" and a digit,
-- and with raw inks also the two that Dialogue.settle works out.
local breaks = {[0xe000]="\n", [0x25bc]="\r", [0x25bd]="\f"}
local function tidy(list, from, to)
  return (table.concat(list, "", from, to):gsub("%s+", " "):gsub("^ ", ""):gsub(" $", ""))
end

local function read(r, index, name, layout)
  if r.size < 4 or index >= r.u16(0) then return nil end
  local entry = 4 + index * 8
  if entry + 8 > r.size then return nil end
  local tag = r.u16(2) * 765 * (index + 1) % 65536
  local mask = tag * 65537
  local offset = bit.bxor(r.u32(entry), mask)
  local length = bit.bxor(r.u32(entry + 4), mask)
  if offset < 4 + r.u16(0) * 8 or length <= 0 or offset + length * 2 > r.size then
    return nil
  end
  local function code(i)
    if i >= length then return nil end
    return bit.bxor(r.u16(offset + 2 * i), ((index + 1) * 596947 + i * 18749) % 65536)
  end
  local out, i, column = {}, 0, nil
  -- Trainer names pack nine-bit characters into fifteen-bit words.
  if code(0) == 0xf100 then
    local bits, n = 0, 0
    for pos=1,length-1 do
      bits, n = bits + (code(pos)%32768)*2^n, n+15
      while n >= 9 do
        local id = bits%512
        if id == 511 then return table.concat(out) end
        if id > 1 then out[#out+1] = glyph(id) or "?" end
        bits, n = math.floor(bits/512), n-9
      end
    end
    return nil
  end
  while i < length do
    local c = code(i)
    if c == 0xffff then
      if layout then return table.concat(out) end
      local text = tidy(out)
      if text == "" then return nil end
      if column then
        column.head, column.text = tidy(out, 1, column.after), tidy(out, column.after+1)
      end
      return text, column
    elseif c == 0xfffe then
      local op, count = code(i+1), code(i+2)
      if not op or not count or i + count + 3 >= length then return nil end
      local group = math.floor(op/256)
      if group == 1 or group == 3 or group == 4 or group == 0x34 then
        local slot = count >= 1 and code(i+3) or 0
        local value
        if type(name) == "table" then value = name[slot+1]
        elseif slot == 0 then value = name end
        if value == nil then return nil end
        local inks = type(layout) == "table" and layout.inks
        value = tostring(value)
        out[#out + 1] = inks == "raw" and value or value:gsub(inks and "\4%D" or "\4.", "")
      elseif op == 0x203 and count >= 1 and not layout then
        -- The rest of a menu's line, a price for one, starts at this pixel.
        column = {after = #out, x = code(i+3)}
      elseif op == 0x203 and count >= 1 and type(layout) == "table" and not layout.plain then
        out[#out + 1] = "\1" .. string.char(code(i+3) % 256)
      elseif op == 0x205 and type(layout) == "table" then layout.align = "center"
      elseif op == 0x200 and type(layout) == "table" then layout.focus = true -- src/render_text.c:159
      elseif op == 0xff00 and count >= 1 and type(layout) == "table" and layout.inks and code(i+3) < 10 then
        out[#out + 1] = "\4" .. code(i+3)
      elseif op == 0xff00 and count >= 1 and type(layout) == "table" and layout.inks == "raw" then
        local ink = code(i+3)
        out[#out + 1] = "\4" .. (ink == 255 and "s" or string.char(97 + math.min(ink - 100, 7)))
      elseif group ~= 2 and group ~= 255 then
        return nil
      end
      i = i + count + 3
    else
      local ch = layout and breaks[c] or glyph(c)
      if not ch then return nil end
      out[#out + 1] = ch
      i = i + 1
    end
  end
end

-- src/render_text.c:134
function Dialogue.settle(text)
  local ink, shown, saved = 0, 0, nil
  text = text:gsub("(\4?)([^\4]*)", function(mark, part)
    if mark == "" then return part end
    local code = part:sub(1, 1)
    part = part:sub(2)
    if code == "s" then
      local last = saved
      saved = ink
      ink = last or ink
    elseif code:match("%d") then ink = tonumber(code)
    else saved = code < "h" and code:byte() - 97 or nil end
    if part == "" or ink == shown then return part end
    shown = ink
    return "\4" .. ink .. part
  end)
  return text
end

-- Map header message banks and zone_event banks, followed by the static
-- message selected by each local object ID and background script ID.
-- Leave quest decisions, shops, gifts, healing and network services to Game4.
local maps = {
  [33] = { bank=373, zone=30, npc={[0]=9, [1]=11, [3]=10}, bg={[5]=16, [6]=15} },
  [60] = { bank=542, zone=57, npc={[1]=9, [2]=12},
    bg={[8]=35, [14]=36, [15]=34, [17]=35} },
  [61] = { bank=543, zone=58, bg={[6]=93, [7]=94, [8]=95, [9]=96, [10]=97} },
  [62] = { bank=544, npc={[0]=0, [1]=2} },
  [63] = { bank=545, zone=60, bg={[3]=35, [4]=36, [5]=37, [6]=38} },
  [64] = { bank=546, zone=61, bg={[1]=0, [2]=2} },
  [65] = { bank=547, npc={[0]=0} },
  [66] = { bank=548, npc={[0]=2} },
  [67] = { bank=550, zone=64, npc={[1]=19, [2]=17}, bg={[6]=24, [7]=23} },
  [68] = { bank=551, npc={[1]=2, [2]=0} },
  [69] = { bank=552, npc={[4]=0, [5]=1, [6]=2} },
  [70] = { bank=553, npc={[0]=0, [1]=1} },
  [71] = { bank=554, npc={[0]=0} },
  [72] = { bank=555, npc={[0]=0, [1]=1} },
  [134] = { bank=374, npc={[0]=0, [1]=1} },
  [384] = { bank=549, zone=341, bg={[4]=17, [5]=18} },
}

function Dialogue.new(cart)
  return setmetatable({cart = cart, banks = {}, zones = {}}, Dialogue)
end

local function message(self, bank, index, name, layout)
  local words = self.cart.words and self.cart.words[bank]
  if words and words[index] then
    local text = DSHooks.tokens(words[index]):gsub("{(%d+)}", function(slot)
      local value = type(name) == "table" and name[slot+1] or slot == "0" and type(name) ~= "table" and name
      return value and tostring(value) or nil
    end)
    return layout and text or tidy({text})
  end
  if not self.banks[bank] then
    self.banks[bank] = Binary.reader(self.cart:member("a/0/2/7", bank))
  end
  return read(self.banks[bank], ItemList.line(bank, MoveList.line(bank, Species.line(bank, index))), name, layout)
end

local function playerName(player)
  return player and player.name or "Trainer"
end

Dialogue.message = message

function Dialogue:npc(mapId, eventId, player)
  local m = maps[mapId]
  local n = m and m.npc and m.npc[eventId]
  if mapId == 33 and eventId == 2 then
    local hour = os.date("*t").hour
    n = (hour < 4 or hour >= 20) and 14 or (hour < 10 and 12 or 13)
  elseif n and player and player.sprite == 97 and eventId == 0
      and (mapId == 62 or mapId == 66) then
    n = n + 1
  end
  if n then return message(self, m.bank, n, playerName(player)) end
end

local directions = {up=0, down=1, left=2, right=3}

-- x,z are the inspected tile, before any look-across-counter adjustment.
function Dialogue:sign(mapId, x, z, dir, player)
  local m = maps[mapId]
  if not m or not m.bg then return nil end
  if not self.zones[mapId] then
    self.zones[mapId] = Binary.reader(self.cart:member("a/0/3/2", m.zone))
  end
  local r = self.zones[mapId]
  local count = r.u32(0)
  r.bounds(4, count * 20)
  for i = 0, count - 1 do
    local pos = 4 + i * 20
    local script, kind, facing = r.u16(pos), r.u16(pos + 2), r.u16(pos + 16)
    if kind <= 1 and m.bg[script] and x == r.u32(pos + 4) and z == r.u32(pos + 8)
        and (facing == 4 or facing == directions[dir]) then
      local name = playerName(player)
      if mapId == 60 and script == 17 then name = player and player.friendName or "Neighbor" end
      local text = message(self, m.bank, m.bg[script], name)
      if text and mapId == 64 and script == 1 then
        local mail = message(self, m.bank, 1)
        if mail then return text .. " " .. mail end
      end
      return text
    end
  end
end

return Dialogue
