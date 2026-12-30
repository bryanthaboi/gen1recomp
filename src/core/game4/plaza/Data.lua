-- src/wifi_plaza/wifi_plaza_map.c, src/wifi_plaza/wifi_plaza_models.c:534
local Art = require("src.core.game4.UiArt")
local Binary = require("src.import.gen5.Binary")
local Data = {W=35, H=42}
local floor = math.floor

-- src/wifi_plaza/wifi_plaza_event.c:561, where each list starts and how long it is.
local lists = {[0]={0x18,6}, {0x10,2}, {0x8,2}, {0,1}, {0x4,1}, {0xC,2}, {0x14,3}}

local function u16s(cart, name)
  local r, out = Binary.reader(cart:table(name)), {}
  for i = 0, r.size/2-1 do out[i] = r.u16(2*i) end
  return out
end
local function u32s(cart, name)
  local r, out = Binary.reader(cart:table(name)), {}
  for i = 0, r.size/4-1 do out[i] = r.u32(4*i) end
  return out
end
local function u8s(cart, name)
  local r, out = Binary.reader(cart:table(name)), {}
  for i = 0, r.size-1 do out[i] = r.u8(i) end
  return out
end
local function signed(v) return v >= 32768 and v-65536 or v end
local function rgb(v) return {v%32, floor(v/32)%32, floor(v/1024)%32} end

local Map = {}
Map.__index = Map
Data.Map = Map

local function at(self, x, y)
  if x < 0 or y < 0 or x >= Data.W or y >= Data.H then return 1 end
  return self[y*Data.W+x]
end
function Map:blocked(x, y) return at(self, x, y)%2 == 1 end
function Map:attr(x, y) return floor(at(self, x, y)/2)%32768 end
function Map:tag(x, y) return floor(at(self, x, y)/65536) end
-- n counts from 0, row by row.
function Map:find(tag, n)
  n = n or 0
  for y = 0, Data.H-1 do
    for x = 0, Data.W-1 do
      if self:tag(x, y) == tag then
        if n == 0 then return x, y end
        n = n-1
      end
    end
  end
end

function Data.map(cart)
  local r, map = Binary.reader(Art.member(cart, "a/2/0/0", 0)), setmetatable({}, Map)
  assert(r.size >= Data.W*Data.H*4, "The map of the Plaza is too short")
  for i = 0, Data.W*Data.H-1 do map[i] = r.u32(4*i) end
  return map
end

local KINDS = 18
-- Files of the models: an animation that names another model than its own.
function Data.layout(cart, season, kind)
  local r = Binary.reader(Art.member(cart, "a/2/0/0", 1+kind+season*5))
  local n = -1
  local function u32() n = n+1; return r.u32(4*n) end
  local out = {props={}, floats={{}, {}}, bases={}}
  for i = 0, KINDS-1 do out.props[i] = {model=u32()} end
  for i = 0, KINDS-1 do
    for j = 1, 3 do
      local id = u32()
      if id ~= out.props[i].model then out.props[i][j] = id end
    end
  end
  for i = 1, 2 do out.floats[i].model = u32() end
  for i = 1, 2 do out.floats[i].skins = {u32(), u32(), u32()} end
  for i = 1, 2 do for j = 1, 4 do out.floats[i][j] = u32() end end
  u32() u32()
  for i = 1, 2 do out.floats[i].nodes = {u32(), u32(), u32()} end
  for i = 1, 2 do out.bases[i] = {model=u32(), clips={}} end
  u32()
  for i = 1, 5 do
    local id = u32()
    if id ~= out.bases[1].model then
      if i == 5 then out.parade = id else table.insert(out.bases[i == 4 and 2 or 1].clips, id) end
    end
  end
  return out
end

function Data.load(cart)
  local props, shifts, sets = u16s(cart, "plaza.props"), u32s(cart, "plaza.shifts"), u16s(cart, "plaza.lights")
  local out = {map=Data.map(cart), props={}, lights={}, neon={}, floats={}, fronts={}, marks={}, sounds={}, phases={},
    finale={}, looks={}, persons={}, types={}, shown=u8s(cart, "plaza.shown"), start=u32s(cart, "plaza.floats"),
    toys=u32s(cart, "plaza.toys"), groups={}, alternate={}}
  for i = 0, 34 do out.props[i+1] = {tag=props[2*i], kind=props[2*i+1]} end
  out.shift = {[0x5C]=shifts[0]-4294967296, [0x5D]=shifts[1]}
  for i = 0, 5 do
    local set = {}
    for j = 1, 5 do set[j] = rgb(sets[5*i+j-1]) end
    out.lights[i] = set
  end
  for i, v in pairs(u16s(cart, "plaza.neon")) do out.neon[i] = rgb(v) end
  local floats, fronts = u16s(cart, "plaza.movers"), u16s(cart, "plaza.fronts")
  for i = 0, 8 do out.floats[i] = {model=floats[2*i]+1, skin=floats[2*i+1]+1, start=out.start[i]} end
  for i = 0, 2 do out.fronts[i] = {signed(fronts[2*i]), signed(fronts[2*i+1])} end
  local marks, sounds = u8s(cart, "plaza.marks"), u16s(cart, "plaza.sounds")
  for i = 0, 2 do out.marks[i+1] = 16*(out.map:find(marks[i])) end
  for i = 0, 4 do
    out.sounds[i] = {cry=sounds[6*i], cryLarge=sounds[6*i+1], [0]=sounds[6*i+2], sounds[6*i+4], [4]=sounds[6*i+3], [5]=sounds[6*i+5]}
  end
  local phases, finale, groups, alternate = u16s(cart, "plaza.phases"), u32s(cart, "plaza.finale"), u32s(cart, "plaza.groups"),
    u8s(cart, "plaza.alternate")
  for i = 0, 4 do out.phases[i+1] = {phases[2*i], phases[2*i+1]} end
  for i = 0, 2 do out.finale[i] = {finale[2*i], finale[2*i+1]/4096} end
  for i = 0, 3 do out.groups[i] = {groups[2*i], groups[2*i+1]} end
  for i = 0, 6 do out.alternate[i] = {alternate[2*i], alternate[2*i+1]} end
  local members = u8s(cart, "plaza.sets")
  out.sets = {}
  for i = 0, 6 do
    out.sets[i] = {}
    for j = 1, lists[i][2] do out.sets[i][j] = members[lists[i][1]+j-1] end
  end
  local cards, persons, types = u16s(cart, "plaza.cards"), Binary.reader(cart:table("plaza.persons")), u8s(cart, "plaza.types")
  for i = 0, 17 do out.looks[i] = {sprite=cards[4*i], class=cards[4*i+1], x=cards[4*i+2], y=cards[4*i+3]} end
  for i = 0, 3 do
    out.persons[i+1] = {tag=persons.u8(8*i), dir=persons.u8(8*i+1), sprite=persons.u16(8*i+2), guide=persons.u16(8*i+4) == 254}
  end
  for i = 0, 16 do out.types[i+1] = types[i+1] end
  return out
end

-- The look others see: a class of trainers, or one for each gender.
-- src/wifi_plaza/wifi_plaza_player.c
function Data.look(data, class, female)
  for i = 2, 17 do if data.looks[i].class == class then return i end end
  for i = 2, 17 do if data.looks[i].sprite == (female and 6 or 3) then return i end end
end

return Data
