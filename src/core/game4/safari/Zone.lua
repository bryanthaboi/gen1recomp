-- The Safari Zone (safari_zone.c and safari_zone_encounters.c): its six places,
-- what stands on them and what lives there. p.safari is plain data:
--   sets     the player's own six places and a friend's, west to east and north
--            to south: {area=0 to 11, objects={{id,x,y,z}, ...}}
--   active   which of the two is walked in
--   levels   days by area, "0" to "11", since it was first laid out
--   balls    Safari Balls that are left. There is no limit of steps
--   passed   days that went by while the player was inside
--   unlock   how many groups of objects can be used, and
--   told     when Baoba last had news (see Calls.lua)
local Binary = require("src.import.gen5.Binary")
local Actors = require("src.core.game4.Actors")
local Maps = require("src.core.game4.Maps")
local Zone = {map=357, gate=173, ball=5, most=30, areas=12, kinds=24}
local floor, min = math.floor, math.min

local inside = "2407" -- FLAG_SYS_SAFARI
local firstLand = 652 -- the land model of the first area
local solid = 0x8023  -- what the ground below an object becomes
local newPokemon = "6" -- CALL_TRIGGER_BAOBA_NEW_POKEMON

function Zone.active(p) return p.flags ~= nil and p.flags[inside] == true end
function Zone.unlocked(p) return p.safari and p.safari.unlock or 0 end

-- ------- the tables of the cartridge

local tables = setmetatable({}, {__mode="k"})
local function data(cart)
  local t = tables[cart]
  if t then return t end
  local function read(name) return Binary.reader(cart:table("safari."..name)) end
  t = {sets=read("areaSets"), boosts=read("objectBoosts"), offsets=read("placement"),
    cameras=read("objectCameras"), objects={}, groups={}}
  local r = read("objects")
  for id = 0, Zone.kinds - 1 do
    local bits = r.u8(3*id+1)
    t.objects[id] = {id=id, model=r.u8(3*id), width=floor(bits/2)%8, height=floor(bits/16)%8,
      animated=bits%2 == 1, gendered=bits >= 128, type=r.u8(3*id+2)}
  end
  for i = 0, 3 do
    local group = read("objectGroup"..i)
    t.groups[i] = {}
    for j = 0, 5 do t.groups[i][j+1] = group.u8(j) end
  end
  tables[cart] = t
  return t
end
Zone.data = data

function Zone.object(cart, id) return data(cart).objects[id] end
-- The statue and the flag show who the player is.
function Zone.model(cart, id, female)
  local object = data(cart).objects[id]
  return object.model + (object.gendered and female and 1 or 0)
end
function Zone.female(p) return p.sprite == Actors.female end

-- ------- the places

local function laidOut(set) return type(set) == "table" and #set == 6 end

-- Everything there is to know about it, with one of ten sets of places when
-- the player comes for the first time.
function Zone.state(cart, p, random)
  p.safari = type(p.safari) == "table" and p.safari or {}
  local state = p.safari
  state.levels = state.levels or {}
  if not state.sets or not laidOut(state.sets[1]) then
    local first, set = 6*((random or math.random)(10)-1), {}
    for i = 1, 6 do set[i] = {area=data(cart).sets.u8(first+i-1), objects={}} end
    state.sets, state.levels = {set}, {}
  end
  for _, set in ipairs(state.sets) do
    for _, place in ipairs(set) do place.objects = place.objects or {} end
  end
  return state
end

-- The places that are walked in now, and whether they are the player's own.
function Zone.places(p)
  local state = p.safari
  if not state or not state.sets then return end
  local friend = state.active == 2 and laidOut(state.sets[2])
  return state.sets[friend and 2 or 1], not friend
end

-- 0 to 5 for a tile, as FieldSystem_GetSafariAreaIndex. Elsewhere it is 0.
local function trunc(n) return n < 0 and math.ceil(n) or floor(n) end
function Zone.index(x, z)
  local index = trunc((x-32)/32) + trunc((z-32)/32)*3
  return (index < 0 or index > 5) and 0 or index
end

-- The cartridge's own map has nothing in those six places, and trees without a
-- map of their own around them, which look like the rest.
local function rooms(world)
  local entrance = world:renderCell(Zone.map, 2*32, 3*32)
  if not entrance then return end
  local matrix = world.matrices[Maps.all[Zone.map].matrix]
  for i = 0, matrix.width*matrix.height-1 do
    local cx, cz = i%matrix.width, floor(i/matrix.width)
    local own = cx >= 1 and cx <= 3 and (cz == 1 or cz == 2)
    local model = matrix.reader.u16(matrix.models+2*i)
    if not matrix.cells[i] and (own or model ~= 0xFFFF) then
      matrix.cells[i] = {cx=cx, cz=cz, map=own and Zone.map or 0, area=entrance.area, altitude=entrance.altitude, model=model}
    end
  end
  return matrix
end

-- Puts the six areas and what stands on them into the map. The land's own
-- models are left out there.
function Zone.arrange(world, p)
  local set = Zone.places(p)
  if not set or not laidOut(set) then return end
  local cart, female = world.cart, Zone.female(p)
  local matrix = rooms(world)
  if not matrix then return end
  for i, place in ipairs(set) do
    local cell = matrix.cells[1+(i-1)%3 + (1+floor((i-1)/3))*matrix.width]
    cell.model = firstLand + place.area
    cell.covered, cell.placed = {}, {}
    for n, o in ipairs(place.objects) do
      local object = data(cart).objects[o.id]
      cell.placed[n] = {id=Zone.model(cart, o.id, female), x=16*o.x+8*object.width-256, y=o.y,
        z=16*o.z+8*(2-object.height)-256}
      for z = o.z-object.height+1, o.z do
        for x = o.x, o.x+object.width-1 do cell.covered[z*32+x] = solid end
      end
    end
  end
end

-- ------- objects

Zone.full = 30
function Zone.add(place, id, x, y, z)
  if #place.objects >= Zone.full then return false end
  place.objects[#place.objects+1] = {id=id, x=x, y=y, z=z}
  return true
end

-- The groups come in an order that depends on the trainer's ID.
local function firstGroup(p)
  local digit = (p.trainerId or 0) % 10
  return digit < 6 and floor(digit/3) or floor((digit-6)/2)+2
end
function Zone.available(cart, p)
  local list = {}
  for i = 0, Zone.unlocked(p)-1 do
    for _, id in ipairs(data(cart).groups[(firstGroup(p)+i)%4]) do list[#list+1] = id end
  end
  table.sort(list)
  return list
end
-- What goes on the water is the last of the four groups.
function Zone.waterUnlocked(p) return Zone.unlocked(p) >= 4-firstGroup(p) end

-- ------- what lives there

-- GetObjectLevelBoost: an object counts more the longer its area has been out.
local function boost(cart, days, kind)
  if kind == 0 then return 0 end
  for i = 0, 4 do if days < data(cart).boosts.u8(5*(kind-1)+i) then return i+1 end end
  return days < 25 and 6 or 7
end

-- How much there is of each of the four types of objects.
function Zone.strength(cart, state, place, own)
  local levels = {0, 0, 0, 0}
  local days = floor((own ~= false and state.levels[tostring(place.area)] or 0)/10)
  for _, o in ipairs(place.objects) do
    local kind = data(cart).objects[o.id].type
    if kind > 0 then levels[kind] = min(255, levels[kind]+boost(cart, days, kind)) end
  end
  return levels
end

-- How many objects of each type, for the editor.
function Zone.count(cart, place)
  local count = {[0]=0, 0, 0, 0, 0}
  for _, o in ipairs(place.objects) do
    local kind = data(cart).objects[o.id].type
    count[kind] = count[kind]+1
  end
  return count
end

-- The ten slots of a place, {species,level}. how: 0 grass, 1 water, 2 to 4 the
-- rods. period: 0 morning, 1 day, 2 night. What the objects bring replaces the
-- first ones.
local slots, magikarp = 10, 129
function Zone.encounters(cart, state, place, how, period, own)
  local list = {}
  local r = Binary.reader(cart:member("a/2/3/0", place.area))
  if how > 0 and r.u8(1) == 0 then
    for i = 1, slots do list[i] = {species=magikarp, level=5} end
    return list
  end
  local at = 8
  for i = 0, how-1 do at = at + 3*slots*4 + r.u8(i)*(3*4+4) end
  for i = 1, slots do
    local p = at + 4*(period*slots+i-1)
    list[i] = {species=r.u16(p), level=r.u16(p+2)}
  end
  local count = r.u8(how)
  local extra = at + 3*slots*4
  local needs, levels, found = extra + 3*count*4, Zone.strength(cart, state, place, own), 0
  for i = 0, count-1 do
    local first, least, second, also = r.u8(needs+4*i), r.u8(needs+4*i+1), r.u8(needs+4*i+2), r.u8(needs+4*i+3)
    if (levels[first] or 0) >= least and (second == 0 or levels[second] >= also) then
      local p = extra + 4*(period*count+i)
      found = found+1
      list[found] = {species=r.u16(p), level=r.u16(p+2)}
      if found == slots then break end
    end
  end
  return list
end

-- FieldSystem_GenerateSafariEncounter. tools are what Wild.lua knows of abilities.
function Zone.wild(cart, p, x, z, random, hour, how, context, tools)
  local set, own = Zone.places(p)
  if not set then return end
  local period = (hour < 4 or hour >= 20) and 2 or hour < 10 and 0 or 1
  local list = Zone.encounters(cart, Zone.state(cart, p), set[Zone.index(x, z)+1], how, period, own)
  local lead = context.lead or {ability=0}
  local slot = tools.attracted(cart, function(i) return list[i+1].species end, lead.ability, random, slots)
    or random(slots)-1
  if how == 0 and tools.raises[lead.ability] and random(2) == 2 then
    for i = 0, slots-1 do
      if list[i+1].species == list[slot+1].species and list[i+1].level > list[slot+1].level then slot = i end
    end
  end
  local mon = list[slot+1]
  if tools.scared(lead, mon.level, random) or context.repel and context.repel > mon.level then return end
  return mon.species, mon.level
end

-- ------- days

local function same(a, b)
  for i = 1, slots do
    if a[i].species ~= b[i].species or a[i].level ~= b[i].level then return false end
  end
  return true
end

-- The areas get older, and Baoba calls about those where something else
-- appears now. Only mornings are compared.
local function age(cart, p, days)
  local state = Zone.state(cart, p)
  local set, before = state.sets[1], {}
  for i, place in ipairs(set) do
    before[i] = {}
    for how = 0, 4 do before[i][how] = Zone.encounters(cart, state, place, how, 0) end
  end
  local done, known, changed = {}, {}, {}
  for _, place in ipairs(set) do
    local key = tostring(place.area)
    if not done[key] then done[key], state.levels[key] = true, min(255, (state.levels[key] or 0)+days) end
  end
  for i, place in ipairs(set) do
    for how = 0, 4 do
      if not known[place.area] and not same(before[i][how], Zone.encounters(cart, state, place, how, 0)) then
        known[place.area] = true
        changed[#changed+1] = place.area
      end
    end
  end
  p.calls = p.calls or {}
  p.calls[newPokemon] = changed[1] and 1 or nil
  if changed[1] or type(p.phone) == "table" then
    p.phone = type(p.phone) == "table" and p.phone or {}
    p.phone.areas = changed
  end
end

-- Without objects no day counts. Those that pass inside wait for the way out.
function Zone.days(cart, p, days)
  if Zone.unlocked(p) == 0 or days <= 0 then return end
  if Zone.active(p) then p.safari.passed = ((p.safari.passed or 0)+days)%256
  else age(cart, p, days) end
end

-- ------- the visit

-- SafariZoneAction 0: a visit to the player's own areas (0) or a friend's (1).
function Zone.enter(cart, p, set)
  local state = Zone.state(cart, p)
  p.flags[inside] = true
  state.active, state.balls = set+1, Zone.most
end

function Zone.leave(cart, p)
  p.flags[inside] = nil
  local state = Zone.state(cart, p)
  state.active, state.balls = 1, 0
  local days = state.passed or 0
  state.passed = nil
  Zone.days(cart, p, days)
end

function Zone.balls(p) return p.safari and p.safari.balls or 0 end

return Zone
