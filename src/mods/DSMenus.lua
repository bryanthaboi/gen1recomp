local DSHost = require("src.mods.DSHost")
local DSRecords = require("src.mods.DSRecords")
local Logger = require("src.core.Logger")
local Runtime = require("src.mods.Runtime")
local DSMenus = {}

local function same(value) return value end
local function live(game) return game and game.mods and DSHost.game() == game end

local function sequence(rows)
  if type(rows) ~= "table" then return false end
  local count = 0
  for key in pairs(rows) do
    if type(key) ~= "number" or key < 1 or key % 1 ~= 0 then return false end
    count = count + 1
  end
  return count == #rows
end

function DSMenus.moveNumber(game, id)
  local ok, number = pcall(DSRecords.number, id, "move", game.mods.generation, game.data)
  return ok and number or nil
end

function DSMenus.wantsParty(game) return live(game) and Runtime.wantsHook("ui.party.submenu") end

function DSMenus.party(game, rows, mon, runs)
  if not DSMenus.wantsParty(game) then return end
  local items, native = {}, {}
  for i, row in ipairs(rows) do
    local move = row.move and DSRecords.id(row.move, "move", game.mods.generation, game.data)
    items[i] = { label = row.label, action = move or row.action, move = move }
    native[items[i].action] = row
  end
  local hooked = Runtime.call("ui.party.submenu", function(_, list) return list end, game, items, mon,
    { overworld = game.world or game.field })
  local out = {}
  local valid = sequence(hooked)
  for i, item in ipairs(valid and hooked or {}) do
    local row = type(item) == "table" and { label = item.label } or nil
    if not row or item.label ~= nil and type(item.label) ~= "string" then valid = false break end
    if item.action == nil and type(item.onSelect) == "function" then
      row.onSelect = item.onSelect
    elseif item.move ~= nil then
      row.move = DSMenus.moveNumber(game, item.move)
      if not (row.move and runs(row.move)) then valid = false break end
      row.native = native[item.move]
      row.label = row.label or tostring(item.move):gsub("_", " ")
    else
      row.native = item.action ~= nil and native[item.action] or nil
      if not row.native then valid = false break end
      row.move = row.native.move
    end
    row.label = row.label or row.native and row.native.label
    if not row.label then valid = false break end
    out[i] = row
  end
  if not valid then
    Logger.error("ui.party.submenu returned an invalid %s; keeping the vanilla list", type(hooked))
    return
  end
  return out
end

function DSMenus.partyGrid(menu, game)
  if not (live(game) and Runtime.wantsHook("ui.party.grid_navigation")) then return true end
  return Runtime.call("ui.party.grid_navigation", function() return true end, menu) == true
end

function DSMenus.list(game, title, count, opts)
  opts = opts or { wrap = true, pageJump = true }
  if not (live(game) and Runtime.wantsHook("ui.list_menu")) then return opts end
  local hooked = Runtime.call("ui.list_menu", same, { wrap = opts.wrap, pageJump = opts.pageJump },
    { game = game, title = title, kind = "services", itemCount = count })
  if type(hooked) ~= "table" then return opts end
  for key in pairs(opts) do
    if hooked[key] ~= nil then opts[key] = hooked[key] and true or false end
  end
  return opts
end

function DSMenus.useItem(game, battle, id, target, run)
  if not (live(game) and Runtime.wantsHook("item.use")) or battle and (battle.tutorialMode
      or battle.kind == "tutorial" or battle.tape and battle.tape.playing) then return run(id), false end
  local ran, result
  Runtime.call("item.use", function(_, _, item)
    ran = true
    result = run(type(item) == "number" and item or id)
    return result
  end, game, battle, id, target)
  return result, not ran
end

function DSMenus.names(base, context, knows)
  local game = DSHost.game()
  if not (game and Runtime.wantsHook("ui.naming.grid")) then return base end
  local candidate = {}
  for r, row in ipairs(base) do
    candidate[r] = {}
    for c, ch in ipairs(row) do candidate[r][c] = ch end
  end
  context.game = game
  local hooked = Runtime.call("ui.naming.grid", same, candidate, context)
  local out, valid = {}, sequence(hooked) and #hooked == #base
  for r, row in ipairs(valid and hooked or {}) do
    if not sequence(row) or #row > #base[r] then valid = false break end
    out[r] = {}
    for c = 1, #base[r] do
      local ch = row[c] or " "
      if ch == "" then ch = " " end
      if ch ~= " " and not (type(ch) == "string" and knows(ch)) then valid = false break end
      out[r][c] = ch
    end
  end
  if valid then return out end
  Logger.error("ui.naming.grid returned an invalid or oversized grid; keeping the vanilla grid")
  return base
end

return DSMenus
