local DSContent = require("src.mods.DSContent")
local Records = require("src.world.game5.Records")
local Content = {}
local refuse, whole = DSContent.refuse, DSContent.whole

local personal, moves, items = "a/0/1/6", "a/0/2/1", "a/0/2/4"

local function words(ctx, bank, index)
  local text = ctx.game.text
  return (text:get(bank, index):gsub("{.-}", ""))
end

local function taught(ctx)
  local data, out = ctx:edit("menu_tables", 1), {}
  for index = 0, 100 do out[index] = data:u16(index * 2) end
  return out
end
local function machines(ctx)
  local list, out = taught(ctx), {}
  for index = 0, 100 do out[index < 92 and index or index < 98 and index + 3 or index - 6] = list[index] end
  return out
end

local at = { count = 649, hatch = 19, gender = 18, growth = 21, friendship = 20, groups = 22,
  machines = 40, machineCount = 101 }
local species = DSContent.species(personal, machines, at)
Content.pokemon = species

function species.read(ctx, number)
  local out, data = DSContent.readSpecies(ctx, number, personal, machines, at)
  out.name, out.baseExp = select(2, Records.lookup(ctx.game, "species", number)), data:u16(34)
  out.native.abilities = { data:u8(24), data:u8(25), data:u8(26) }
  local learn, rows = ctx:edit("a/0/1/8", number), {}
  for offset = 0, #learn - 4, 4 do
    if learn:u16(offset) == 65535 then break end
    rows[#rows + 1] = { move = ctx:id("move", learn:u16(offset)), level = learn:u16(offset + 2) }
  end
  out.level1Moves, out.learnset = DSContent.level1(rows)
  out.evolutions = DSContent.evolutions(ctx, ctx:edit("a/0/1/9", number))
  local eggs = ctx:edit("a/1/2/3", number)
  for i = 1, #eggs > 1 and eggs:u16(0) or 0 do out.eggMoves[i] = ctx:id("move", eggs:u16(i * 2)) end
  local height, weight = data:u16(36), data:u16(38)
  out.dexEntry = { kind = words(ctx, 260, number), height = height, weight = weight,
    heightM = height / 10, weightKg = weight / 10 }
  return out
end

species.write.name = DSContent.text(70)
function species.write.baseExp(ctx, number, value)
  local data = ctx:edit(personal, number)
  data:put16(34, whole(value, 0, 65535, "baseExp"))
  ctx:put(personal, number, data)
end
function species.write.learnset(ctx, number, _, new)
  local rows, data = DSContent.learned(ctx, new), DSContent.bytes("")
  for i, row in ipairs(rows) do
    data:put16(i * 4 - 4, row[2])
    data:put16(i * 4 - 2, row[1])
  end
  data:put16(#rows * 4, 65535)
  data:put16(#rows * 4 + 2, 65535)
  ctx:put("a/0/1/8", number, data)
end
species.write.level1Moves = species.write.learnset
function species.write.evolutions(ctx, number, rows) DSContent.putEvolutions(ctx, "a/0/1/9", number, rows) end
function species.write.eggMoves(ctx, number, list)
  local data = DSContent.bytes("")
  data:put16(0, #list)
  for i, move in ipairs(list) do data:put16(i * 2, ctx:number("move", move)) end
  ctx:put("a/1/2/3", number, data)
end
function species.write.dexEntry(ctx, number, value, _, old)
  local data = ctx:edit(personal, number)
  for key, part in pairs(value) do
    if part ~= old.dexEntry[key] then
      if key == "height" then data:put16(36, whole(part, 1, 65535, "height"))
      elseif key == "weight" then data:put16(38, whole(part, 1, 65535, "weight"))
      else refuse("pokemon.dexEntry." .. tostring(key)) end
    end
  end
  ctx:put(personal, number, data)
end

local categories = { [0] = "status", "physical", "special" }
local numbers = { status = 0, physical = 1, special = 2 }

local function chanceAt(data)
  if data:u16(8) ~= 0 then return 10 end
  if data:u8(15) ~= 0 then return 15 end
  for i = 0, 2 do if data:u8(21 + i) ~= 0 then return 27 + i end end
end

local function donors(ctx)
  local root = ctx.shared or ctx
  if not root.donors then
    root.donors = {}
    for id = 1, 559 do
      local data = root:vanilla(moves, id)
      local effect, status = data:u16(16), data:u8(2) == 0
      root.donors[effect] = root.donors[effect] or {}
      root.donors[effect][status] = root.donors[effect][status] or id
    end
  end
  return root.donors
end

Content.moves = { count = 559, lists = {},
  order = { "name", "description", "type", "power", "accuracy", "pp", "category", "effect", "secondaryChance", "priority" },
  required = { "name", "type", "power", "accuracy", "pp" },
  read = function(ctx, number)
    local data = ctx:edit(moves, number)
    local where, priority = chanceAt(data), data:u8(6)
    local chance = where and data:u8(where) or 0
    return { id = ctx:id("move", number), index = number, name = words(ctx, 203, number),
      description = words(ctx, 202, number), type = Records.types[data:u8(0)], power = data:u8(3),
      accuracy = data:u8(4) <= 100 and data:u8(4) or 0, pp = data:u8(5),
      effect = DSContent.effect(ctx, data:u16(16), chance), secondaryChance = chance,
      category = categories[data:u8(2)], priority = priority >= 128 and priority - 256 or priority,
      native = { target = data:u8(20) } }
  end,
  write = { name = DSContent.text(203), description = DSContent.text(202),
    power = DSContent.byte(moves, 3, 0, 255, "power"), pp = DSContent.byte(moves, 5, 1, 64, "pp"),
    priority = DSContent.byte(moves, 6, -7, 7, "priority"),
    accuracy = function(ctx, number, value)
      local data = ctx:edit(moves, number)
      value = whole(value, 0, 100, "accuracy")
      data:put8(4, value == 0 and 101 or value)
      ctx:put(moves, number, data)
    end,
    type = function(ctx, number, value)
      local data = ctx:edit(moves, number)
      data:put8(0, DSContent.typeNumber(ctx, value))
      ctx:put(moves, number, data)
    end,
    category = function(ctx, number, value, new, old)
      if not numbers[value] then refuse("move category " .. tostring(value)) end
      if (value == "status") ~= (old.category == "status") and new.effect == old.effect then
        refuse("a move needs another effect to become or stop being a status move")
      end
      local data = ctx:edit(moves, number)
      data:put8(2, numbers[value])
      ctx:put(moves, number, data)
    end,
    effect = function(ctx, number, value, new, old)
      local effect, chance = DSContent.effectNumber(ctx, value, donors(ctx))
      local donor = donors(ctx)[effect][new.category == "status"]
      if not donor then refuse("no " .. (new.category == "status" and "status" or "damaging") .. " move here has the effect " .. value) end
      local data, source = ctx:edit(moves, number), ctx:vanilla(moves, donor)
      data:put8(1, source:u8(1))
      for offset = 7, 19 do data:put8(offset, source:u8(offset)) end
      for offset = 21, 29 do data:put8(offset, source:u8(offset)) end
      local where = chanceAt(data)
      if where and chance and new.secondaryChance == old.secondaryChance then data:put8(where, chance) end
      ctx:put(moves, number, data)
    end,
    secondaryChance = function(ctx, number, value)
      local data = ctx:edit(moves, number)
      local where = chanceAt(data)
      if not where then refuse("this move has no extra effect") end
      data:put8(where, whole(value, 0, 100, "secondaryChance"))
      if where >= 27 then
        for i = where - 26, 2 do if data:u8(21 + i) ~= 0 then data:put8(27 + i, value) end end
      end
      ctx:put(moves, number, data)
    end } }

Content.items = { count = 626, lists = {}, order = { "name", "description", "price" }, required = { "name", "price" },
  read = function(ctx, number)
    local id = ctx:id("item", number)
    if not id then return nil end
    local data = ctx:edit(items, number)
    local pocket = math.floor(data:u16(8) / 128) % 8
    local out = { id = id, index = number, name = words(ctx, 54, number), description = words(ctx, 53, number),
      price = data:u16(0) * 10, native = { pocket = pocket, holdEffect = data:u8(2), holdEffectParam = data:u8(3) } }
    if pocket == 2 then
      local index = number >= 618 and number - 520 or number - 328
      local hidden = index >= 92 and index < 98
      out.machine = { kind = hidden and "HM" or "TM", move = ctx:id("move", taught(ctx)[index]),
        number = hidden and index - 91 or index < 92 and index + 1 or index - 5 }
    end
    return out
  end,
  write = { name = DSContent.text(54), description = DSContent.text(53),
    price = function(ctx, number, value)
      whole(value, 0, 655350, "price")
      if value % 10 ~= 0 then refuse("Black counts prices in tens") end
      local data = ctx:edit(items, number)
      data:put16(0, value / 10)
      ctx:put(items, number, data)
    end } }

function Content.refresh(game)
  game.cart.items = nil
  local data = game.battle.data
  for _, name in ipairs({ "species", "moves", "items" }) do
    for id in pairs(data[name]) do data[name][id] = nil end
  end
end

return Content
