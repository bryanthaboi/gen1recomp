local DSContent = require("src.mods.DSContent")
local Dialogue = require("src.core.game4.Dialogue")
local Inventory = require("src.core.game4.Inventory")
local Machines = require("src.core.game4.Machines")
local DexData = require("src.core.game4.dex.Data")
local Content = {}
local refuse, whole = DSContent.refuse, DSContent.whole

local personal, moves, items = "a/0/0/2", "a/0/1/1", "a/0/1/7"

local function words(ctx, bank, index)
  ctx.text = ctx.text or Dialogue.new(ctx.game.cart)
  return ctx.text:message(bank, index)
end

local function machines()
  local out = {}
  for i, move in ipairs(Machines) do out[i - 1] = move end
  return out
end

local at = { count = 493, hatch = 17, gender = 16, growth = 19, friendship = 18, groups = 20,
  machines = 28, machineCount = #Machines }
local species = DSContent.species(personal, machines, at)
Content.pokemon = species

function species.read(ctx, number)
  local out, data = DSContent.readSpecies(ctx, number, personal, machines, at)
  out.name, out.baseExp = words(ctx, 237, number), data:u8(9)
  out.native.abilities = { data:u8(22), data:u8(23) }
  local learn, rows = ctx:edit("a/0/3/3", number), {}
  for offset = 0, #learn - 2, 2 do
    local entry = learn:u16(offset)
    if entry == 65535 then break end
    rows[#rows + 1] = { level = math.floor(entry / 512), move = ctx:id("move", entry % 512) }
  end
  out.level1Moves, out.learnset = DSContent.level1(rows)
  out.evolutions = DSContent.evolutions(ctx, ctx:edit("a/0/3/4", number))
  for i, move in ipairs(ctx.game.cart:eggMoves(number)) do out.eggMoves[i] = ctx:id("move", move) end
  ctx.dex = ctx.dex or DexData.new(ctx.game.cart, {})
  local dex = ctx.dex
  local height, weight = dex:measure("height", number), dex:measure("weight", number)
  out.dexEntry = { kind = words(ctx, 816, number), text = words(ctx, 803, number),
    height = height, weight = weight, heightM = height / 10, weightKg = weight / 10 }
  return out
end

species.write.name = DSContent.text(237)
species.write.baseExp = DSContent.byte(personal, 9, 0, 255, "baseExp")
function species.write.learnset(ctx, number, _, new)
  local rows = DSContent.learned(ctx, new)
  local data = DSContent.bytes("")
  for i, row in ipairs(rows) do data:put16(i * 2 - 2, row[1] * 512 + row[2]) end
  data:put16(#rows * 2, 65535)
  if #data % 4 ~= 0 then data:put16(#data, 0) end
  ctx:put("a/0/3/3", number, data)
end
species.write.level1Moves = species.write.learnset
function species.write.evolutions(ctx, number, rows) DSContent.putEvolutions(ctx, "a/0/3/4", number, rows) end
function species.write.eggMoves(ctx, number, list)
  local old, out, skipping, found = ctx:edit("a/2/2/9", 0), DSContent.bytes(""), false, false
  local function add(value) out:put16(#out, value) end
  local function own()
    add(20000 + number)
    for _, move in ipairs(list) do add(ctx:number("move", move)) end
  end
  for offset = 0, #old - 2, 2 do
    local value = old:u16(offset)
    if value > 20000 then
      skipping = value == 20000 + number
      if skipping then found = true own()
      elseif value == 65535 and not found and #list > 0 then found = true own() end
    end
    if not skipping then add(value) end
  end
  if not found and #list == 0 then return end
  if not found then own() end
  ctx:put("a/2/2/9", 0, out)
end
function species.write.dexEntry(ctx, number, value, _, old)
  for key, part in pairs(value) do
    if part ~= old.dexEntry[key] then
      if key == "kind" then ctx:word(816, number, part)
      elseif key == "text" then ctx:word(803, number, part)
      else refuse("pokemon.dexEntry." .. tostring(key)) end
    end
  end
end

local categories = { [0] = "physical", "special", "status" }
local numbers = { physical = 0, special = 1, status = 2 }
local function donors(ctx)
  local root = ctx.shared or ctx
  if not root.donors then
    root.donors = {}
    for id = 1, 467 do
      local effect = root:vanilla(moves, id):u16(0)
      root.donors[effect] = root.donors[effect] or id
    end
  end
  return root.donors
end

Content.moves = { count = 467, lists = {},
  order = { "name", "description", "type", "power", "accuracy", "pp", "category", "effect", "secondaryChance", "priority" },
  required = { "name", "type", "power", "accuracy", "pp" },
  read = function(ctx, number)
    local data = ctx:edit(moves, number)
    local priority = data:u8(10)
    return { id = ctx:id("move", number), index = number, name = words(ctx, 750, number),
      description = words(ctx, 749, number), type = ctx.rules.types[data:u8(4)] or "MYSTERY", power = data:u8(3),
      accuracy = data:u8(5), pp = data:u8(6), effect = DSContent.effect(ctx, data:u16(0), data:u8(7)),
      secondaryChance = data:u8(7), category = categories[data:u8(2)],
      priority = priority >= 128 and priority - 256 or priority,
      native = { target = data:u16(8), flags = data:u8(11) } }
  end,
  write = { name = DSContent.text(750), description = DSContent.text(749),
    power = DSContent.byte(moves, 3, 0, 255, "power"), accuracy = DSContent.byte(moves, 5, 0, 100, "accuracy"),
    pp = DSContent.byte(moves, 6, 1, 64, "pp"), priority = DSContent.byte(moves, 10, -7, 7, "priority"),
    secondaryChance = DSContent.byte(moves, 7, 0, 100, "secondaryChance"),
    type = function(ctx, number, value)
      local data = ctx:edit(moves, number)
      data:put8(4, DSContent.typeNumber(ctx, value))
      ctx:put(moves, number, data)
    end,
    category = function(ctx, number, value)
      if not numbers[value] then refuse("move category " .. tostring(value)) end
      local data = ctx:edit(moves, number)
      data:put8(2, numbers[value])
      ctx:put(moves, number, data)
    end,
    effect = function(ctx, number, value, new, old)
      local effect, chance = DSContent.effectNumber(ctx, value, donors(ctx))
      local data = ctx:edit(moves, number)
      data:put16(0, effect)
      if new.secondaryChance == old.secondaryChance then
        data:put8(7, chance or ctx:vanilla(moves, donors(ctx)[effect]):u8(7))
      end
      ctx:put(moves, number, data)
    end } }

local function member(id) return id - (id > 428 and 23 or id > 134 and 22 or 0) end
Content.items = { count = 536, lists = {}, order = { "name", "description", "price", "tossable" },
  required = { "name", "price" },
  read = function(ctx, number)
    if not Inventory.pocket(number) then return nil end
    local data = ctx:edit(items, member(number))
    local move, bag = Inventory.move(number), Inventory.pocket(number)
    return { id = ctx:id("item", number), index = number, name = words(ctx, 222, number),
      description = words(ctx, 221, number), price = data:u16(0), tossable = math.floor(data:u8(8) / 32) % 2 == 0,
      machine = move and { kind = number >= 420 and "HM" or "TM", move = ctx:id("move", move),
        number = number >= 420 and number - 419 or number - 327 } or nil,
      native = { pocket = bag, holdEffect = data:u8(2), holdEffectParam = data:u8(3) } }
  end,
  write = { name = DSContent.text(222), description = DSContent.text(221),
    price = function(ctx, number, value)
      local data = ctx:edit(items, member(number))
      data:put16(0, whole(value, 0, 65535, "price"))
      ctx:put(items, member(number), data)
    end,
    tossable = function(ctx, number, value)
      DSContent.expect(type(value) == "boolean", "tossable must be true or false")
      local data = ctx:edit(items, member(number))
      local stays = math.floor(data:u8(8) / 32) % 2 == 1
      if stays == value then data:put8(8, data:u8(8) + (value and -32 or 32)) end
      ctx:put(items, member(number), data)
    end } }

function Content.refresh(game) game.cart.eggs = nil end

return Content
