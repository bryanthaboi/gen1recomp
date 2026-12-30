local DSContent = require("src.mods.DSContent")
local DSMaps = {}

local expect, refuse, whole = DSContent.expect, DSContent.refuse, DSContent.whole

local function get32(data, at) return data:u16(at) + data:u16(at + 2) * 65536 end
local function put32(data, at, value)
  data:put16(at, value % 65536)
  data:put16(at + 2, math.floor(value / 65536))
end

local kinds = {}
function kinds.number(at, high)
  return { read = function(_, row) return row:u16(at) end,
    write = function(_, row, value, name) row:put16(at, whole(value, 0, high or 65535, name)) end }
end
function kinds.wide(at)
  return { read = function(_, row) return get32(row, at) end,
    write = function(_, row, value, name) put32(row, at, whole(value, 0, 65535, name)) end }
end
function kinds.place(at)
  return { read = function(_, row) return math.floor(row:u16(at) / 16) end,
    write = function(_, row, value, name) row:put16(at, whole(value, 0, 4095, name) * 16 + 8) end }
end
function kinds.choice(at, names, byte)
  local numbers = {}
  for number, name in pairs(names) do numbers[name] = number end
  return { read = function(_, row) return names[byte and row:u8(at) or row:u16(at)] end,
    write = function(_, row, value, name)
      expect(numbers[value], name .. " can't be " .. tostring(value))
      if byte then row:put8(at, numbers[value]) else row:put16(at, numbers[value]) end
    end }
end
function kinds.map(at)
  return { read = function(ctx, row) return ctx:codec().mapName(ctx, row:u16(at)) end,
    write = function(ctx, row, value)
      local number = type(value) == "string" and ctx:codec().maps.number(ctx, value)
      if not number then refuse("unknown map " .. tostring(value)) end
      row:put16(at, number)
    end }
end
DSMaps.kinds = kinds

local function slice(data, at, size)
  local out = DSContent.bytes("")
  for i = 1, size do out[i] = data[at + i] end
  return out
end

local function decode(ctx, spec, row, index)
  local out = { id = spec.byId and row:u16(0) or index - 1 }
  for name, field in pairs(spec.fields) do out[name] = field.read(ctx, row) end
  if spec.turned then out.facing = spec.turned(row) or out.facing end
  if spec.rail and row:u16(spec.rail) == 1 then out.x, out.y, out.rail = nil, nil, true end
  return out
end

local function list(ctx, layout, data, name)
  local spec, out = layout.lists[name], {}
  for index, row in ipairs(layout.split(data)[name]) do
    if not (spec.skip and spec.skip(row)) then out[#out + 1] = decode(ctx, spec, row, index) end
  end
  return out
end

local function rows(ctx, spec, name, native, value)
  expect(type(value) == "table", name .. " must be a list")
  local source, kept, out, used, count = {}, {}, {}, {}, 0
  for key in pairs(value) do
    whole(key, 1, #value, name .. " position")
    count = count + 1
  end
  expect(count == #value, name .. " must be a list")
  for index, row in ipairs(native) do
    if spec.skip and spec.skip(row) then kept[#kept + 1] = { index, row }
    else source[spec.byId and row:u16(0) or index - 1] = row end
  end
  for index, wanted in ipairs(value) do
    local at = name .. "[" .. index .. "]"
    expect(type(wanted) == "table", at .. " must be a record")
    local id = wanted.id
    if spec.byId then
      whole(id, 0, spec.byId, at .. ".id")
      expect(not used[id], at .. ".id is used twice")
      used[id] = true
    else
      expect(id == nil or id == index - 1, at .. ".id must be its place in the list, " .. index - 1)
      id = index - 1
    end
    local row, old = source[id], {}
    if row then
      row = slice(row, 0, spec.size)
      old = decode(ctx, spec, row, index)
    else
      row = DSContent.bytes(("\0"):rep(spec.size))
      if spec.byId then row:put16(0, id) end
      if spec.fresh then spec.fresh(row) end
      for _, key in ipairs(spec.needs) do expect(wanted[key] ~= nil, at .. "." .. key .. " is required") end
    end
    for key, change in pairs(wanted) do
      if key ~= "id" and change ~= old[key] then
        if not spec.fields[key] then refuse(at .. "." .. tostring(key)) end
        if old.rail then refuse(at .. "." .. key .. " on a curved path") end
        spec.fields[key].write(ctx, row, change, at .. "." .. key)
      end
    end
    if spec.turn and wanted.facing ~= old.facing then spec.turn(row, wanted.facing) end
    for key in pairs(old) do
      if key ~= "id" and wanted[key] == nil then refuse("removing " .. at .. "." .. key) end
    end
    out[index] = row
  end
  for _, row in ipairs(kept) do table.insert(out, math.min(row[1], #out + 1), row[2]) end
  expect(#out <= (spec.most or 255), "too many " .. name)
  return out
end

-- layout: path, bank(ctx, map), split(data), join(parts), lists, weather(ctx, map)
function DSMaps.codec(layout, songs)
  local codec = { lists = { objects = true, signs = true, warps = true }, required = {},
    order = { "objects", "signs", "warps", "weather" }, number = songs.number, ids = songs.ids, write = {} }
  function codec.read(ctx, map)
    local data = ctx:edit(layout.path, layout.bank(ctx, map))
    local out = { id = ctx:codec().mapName(ctx, map), weather = layout.weather(ctx, map) }
    for name in pairs(layout.lists) do out[name] = list(ctx, layout, data, name) end
    return out
  end
  for name, spec in pairs(layout.lists) do
    codec.write[name] = function(ctx, map, value)
      local bank = layout.bank(ctx, map)
      local parts = layout.split(ctx:edit(layout.path, bank))
      parts[name] = rows(ctx, spec, name, parts[name], value)
      ctx:put(layout.path, bank, layout.join(parts))
    end
  end
  function codec.write.weather(ctx, map, value) ctx:set("mapWeather", map, whole(value, 0, 63, "weather")) end
  return codec
end

local function append(out, row) for i = 1, #row do out[#out + 1] = row[i] end end

local facings = { [0] = "up", "down", "left", "right" }
local four = { "signs", "objects", "warps", "triggers" }
local gen4 = { signs = 20, objects = 32, warps = 12, triggers = 16 }
function DSMaps.gen4(bank, weather)
  return { path = "a/0/3/2", bank = bank, weather = weather,
    split = function(data)
      local parts, at = {}, 0
      for _, name in ipairs(four) do
        parts[name] = {}
        local count = get32(data, at)
        at = at + 4
        for i = 1, count do
          parts[name][i] = slice(data, at, gen4[name])
          at = at + gen4[name]
        end
      end
      parts.rest = slice(data, at, #data - at)
      return parts
    end,
    join = function(parts)
      local out = DSContent.bytes("")
      for _, name in ipairs(four) do
        put32(out, #out, #parts[name])
        for _, row in ipairs(parts[name]) do append(out, row) end
      end
      append(out, parts.rest)
      return out
    end,
    lists = {
      signs = { size = gen4.signs, needs = { "x", "y", "script" }, fresh = function(row) row:put16(16, 4) end,
        fields = { script = kinds.number(0), kind = kinds.number(2), x = kinds.wide(4), y = kinds.wide(8),
          facing = kinds.choice(16, { [0] = "up", "down", "left", "right", "any" }) } },
      objects = { size = gen4.objects, byId = 200, needs = { "x", "y", "sprite" },
        skip = function(row) return row:u16(10) == 65535 end,
        turned = function(row) return facings[row:u16(4) - 14] end,
        turn = function(row, facing)
          for number, name in pairs(facings) do
            if name == facing and facings[row:u16(4) - 14] then row:put16(4, 14 + number) end
          end
        end,
        fields = { sprite = kinds.number(2), movement = kinds.number(4), trainerType = kinds.number(6),
          flag = kinds.number(8), script = kinds.number(10, 65534), facing = kinds.choice(12, facings),
          sight = kinds.number(14), x = kinds.number(24), y = kinds.number(26) } },
      warps = { size = gen4.warps, needs = { "x", "y", "destMap", "destWarp" },
        fields = { x = kinds.number(0), y = kinds.number(2), destMap = kinds.map(4), destWarp = kinds.number(6) } },
    } }
end

local gen5 = { signs = 20, objects = 36, warps = 20, triggers = 22 }
function DSMaps.gen5(bank, weather)
  local names = { "signs", "objects", "warps", "triggers" }
  return { path = "a/1/2/5", bank = bank, weather = weather,
    split = function(data)
      local parts, at = {}, 8
      for i, name in ipairs(names) do
        parts[name] = {}
        for n = 1, data:u8(3 + i) do
          parts[name][n] = slice(data, at, gen5[name])
          at = at + gen5[name]
        end
      end
      parts.rest = slice(data, at, #data - at)
      return parts
    end,
    join = function(parts)
      local out = DSContent.bytes(("\0"):rep(8))
      for i, name in ipairs(names) do
        out:put8(3 + i, #parts[name])
        for _, row in ipairs(parts[name]) do append(out, row) end
      end
      put32(out, 0, #out - 4)
      append(out, parts.rest)
      return out
    end,
    lists = {
      signs = { size = gen5.signs, rail = 6, needs = { "x", "y", "script" },
        fresh = function(row) row:put16(2, 1) end,
        fields = { script = kinds.number(0), kind = kinds.number(2), x = kinds.wide(8), y = kinds.wide(12) } },
      objects = { size = gen5.objects, byId = 200, rail = 24, needs = { "x", "y", "sprite" },
        fields = { sprite = kinds.number(2), movement = kinds.number(4), trainerType = kinds.number(6),
          flag = kinds.number(8), script = kinds.number(10), facing = kinds.choice(12, facings),
          sight = kinds.number(14), x = kinds.number(28), y = kinds.number(30) } },
      warps = { size = gen5.warps, rail = 6, needs = { "x", "y", "destMap", "destWarp" },
        fresh = function(row) row:put16(14, 1) row:put16(16, 1) end,
        fields = { destMap = kinds.map(0), destWarp = kinds.number(2),
          facing = kinds.choice(4, { "up", "down", "left", "right" }, true),
          x = kinds.place(8), y = kinds.place(12), width = kinds.number(14, 255), height = kinds.number(16, 255) } },
    } }
end

return DSMaps
