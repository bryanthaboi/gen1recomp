-- mod.battle on HeartGold and SoulSilver. snapshot
-- copies the battle that is going on. submit picks one of its commands with
-- the keys a player would press, so the battle itself decides what follows.
-- A switch or an item goes past the Party and Bag screens.
local TypeList = require("src.core.game4.TypeList")
local UnifiedBattle = require("src.mods.UnifiedBattle")
local Inventory = require("src.core.game4.Inventory")
local Capture = require("src.core.game4.battle.Capture")
local Carry = require("src.core.game4.battle.Carry")
local DSMechanics = require("src.mods.DSMechanics")
local Medicine = require("src.core.game4.battle.Medicine")
local Roster = require("src.core.game4.battle.Roster")
local Rules = require("src.core.game4.battle.Rules")
local Runtime = require("src.mods.Runtime")
local State = require("src.core.game4.State")
local Targets = require("src.core.game4.battle.Targets")
local Ids = require("src.mods.gen4.Ids")
local Records = require("src.mods.gen4.Records")
local BattleAPI = {}

local function current(source)
  local game = source
  if type(source) == "function" then game = source() end
  local battle = game and game.battle
  -- An evolution stands in for the battle, but takes no commands.
  if battle and not battle.evolution and State.open(game) then return game, battle end
end

-- Something is in front of the battle, or a key press would not reach it.
local function covered(game, battle)
  return game.title or game.pc or game.namingScreen or game.list
    or game.motion and game.motion.update
    or battle.transition or battle.anim or battle.printer and not battle.printer.done
    or battle.emptyPP or battle.blockedNotice or battle.tutorialMode
end

local MENUS = { field = "menu", command = "menu", moves = "moves", target = "target" }
-- Where each choice is on the battle's own menu.
local COMMANDS = { fight = 1, item = 2, run = 3, party = 4 }
local PARTY = { party = true, shift = true, summary = true, moves = true, detail = true }

-- The player answers what is "locked" here: the Bag, a new move, yes or no.
local function prompt(game, battle)
  if covered(game, battle) or battle.phase == "done" then return "locked" end
  if battle.phase ~= "choose" then return "advance" end
  local panel = battle.panel
  if panel then return PARTY[panel.page] and not panel.medicine and "party" or "locked" end
  return MENUS[battle.menu] or "locked"
end

-- Battlers 0 and 2 are the player's, 1 and 3 the opponent's. In a double
-- battle each side has two slots, and the second may be empty.
local function battlers(battle)
  if not battle.double then
    return { [0] = { mon = battle.ally, index = battle.active },
      { mon = battle.foe, index = battle.trainer and battle.enemyIndex or nil } }
  end
  local out = {}
  for slot = 1, 2 do
    out[slot * 2 - 2] = { mon = battle.allies[slot], index = battle.activeSlots[slot] }
    out[slot * 2 - 1] = { mon = battle.foes[slot], index = battle.enemySlots[slot] }
  end
  return out
end

-- Ether, Max Ether and Leppa Berry are for one move.
local ONE_MOVE = { [38] = true, [39] = true, [154] = true }

-- What the Bag offers in a battle, Balls first.
local function usable(battle)
  local out = {}
  if battle.safari or battle.contest or battle.tutorialMode then return out end
  for key, count in pairs(battle.player.inventory or {}) do
    local id = tonumber(key)
    if id and count > 0 then
      local listed = {}
      for list = 1, 4 do listed[list] = Medicine.listed(battle.cart, id, list) end
      local ball = listed[2] == true
      -- A Poke Doll or a Fluffy Tail is no use against a trainer.
      if ball or listed[1] or listed[3] or listed[4] and not (battle.trainer and (id == 63 or id == 64)) then
        local own = DSMechanics.itemEffect(id)
        out[#out + 1] = { number = id, count = count, ball = ball,
          needsTarget = not ball and (listed[1] or listed[3]) == true,
          needsMove = not own and ONE_MOVE[id] == true }
      end
    end
  end
  table.sort(out, function(a, b)
    if a.ball ~= b.ball then return a.ball end
    return a.number < b.number
  end)
  return out
end

-- The questions that lead to the party: the free switch before a trainer's
-- next Pokemon, and whether to go on after one has fainted.
local ASKS = { [1215] = true, [1217] = true }
local function asks(battle)
  return battle.phase == "choose" and battle.menu == "options" and battle.options
    and ASKS[battle.options.first] == true
end

-- Why the party member can't come in, nil if it can.
local function kept(battle, slot)
  local record, panel = battle.player.party[slot], battle.panel
  if not record then return "no Pokemon in that slot" end
  if battle.safari then return "can't switch in this battle" end
  if record.egg then return "it is an Egg" end
  if record.hp <= 0 then return "it has fainted" end
  if battle.double and battle.pendingSwitchSlot == slot then return "it was already chosen" end
  if battle:isActiveSlot(slot) then return "it is already in battle" end
  if not (panel and panel.forced) and not battle.between and not battle.pivotSlot and not asks(battle)
      and Rules.trappedBy(battle.ally, battle.double and battle.foes or battle.foe, false) then
    return "the Pokemon in battle can't leave"
  end
end

-- Everything a decision could rest on. A different one is a new revision.
local function signature(game, battle)
  local parts = { prompt(game, battle), battle.phase, battle.menu, battle.cursor,
    battle.turns, battle.message or "", battle.commandSlot or 1, tostring(asks(battle)),
    battle.panel and battle.panel.page or "", battle.pendingSwitchSlot or 0 }
  local function add(value) parts[#parts + 1] = tostring(value) end
  local rows = battlers(battle)
  for id = 0, 3 do
    local mon = rows[id] and rows[id].mon
    if mon then
      for _, key in ipairs({ "species", "hp", "status", "level" }) do add(mon[key]) end
      for _, move in ipairs(mon.moves) do add(move.id) add(mon.pp[move.key]) end
      add(rows[id].index)
    end
    add("/")
  end
  for _, record in ipairs(battle.player.party) do add(record.species) add(record.hp) add(record.status)
    for _, move in ipairs(record.moves or {}) do add(record.pp and record.pp[tostring(move)]) end
  end
  for _, item in ipairs(usable(battle)) do add(item.number) add(item.count) end
  return table.concat(parts, "|")
end

local function moves(cart, battle)
  local out, mon = {}, battle.ally
  for slot, move in ipairs(battle.phase == "choose" and battle.moves or mon.moves) do
    -- Struggle has no PP of its own here. The original gives it 1.
    out[slot] = { slot = slot, id = move.key and Ids.of(cart):name("move", move.id) or "STRUGGLE",
      name = move.name, pp = move.key and mon.pp[move.key] or 1, maxPp = move.maxPP or 1,
      type = TypeList.names[move.type], power = move.power, accuracy = move.accuracy,
      disabled = Rules.moveBlocked(mon, move) ~= nil }
  end
  return out
end

-- The menu, or a Party or Bag screen that can be left.
local function open(game, battle)
  local panel = battle.panel
  if covered(game, battle) or battle.phase ~= "choose" or panel and (panel.notice or panel.rise) then return false end
  if panel then return PARTY[panel.page] or panel.page == "bag" or panel.page == "pocket" or panel.page == "item" end
  return MENUS[battle.menu] == "menu" and not (battle.menu == "field" and battle.ally.volatile.rolling)
end

local function snapshot(game, battle, revision)
  local cart, player, trainer = game.cart, battle.player, battle.trainer
  local out = { revision = revision, prompt = prompt(game, battle), turn = battle.turns,
    kind = battle.tutorialMode and "oldman" or trainer and "trainer" or "wild",
    catchable = not trainer and not battle.tutorialMode,
    double = battle.double == true, active = battle.double and battle.commandSlot == 2 and 2 or 0,
    battlers = {}, targets = {}, party = {}, items = {}, moves = moves(cart, battle) }
  local rows = battlers(battle)
  local function view(id)
    local mon, index = rows[id] and rows[id].mon, rows[id] and rows[id].index
    if not mon then return nil end
    local own = id % 2 == 0
    local row = Records.view(cart, mon, own and player.party[index] or nil, player)
    row.id, row.side, row.partyIndex = id, own and "player" or "enemy", index
    row.active = mon.hp > 0
    row.absent = not row.active
    row.stages = {}
    for stat, stage in pairs(mon.stages) do row.stages[stat] = stage end
    return row
  end
  for id = 0, 3 do out.battlers[#out.battlers + 1] = view(id) end
  out.player, out.enemy = view(out.active), view(1)
  local fighting = {}
  for id = 0, 2, 2 do if rows[id] and rows[id].index then fighting[rows[id].index] = true end end
  for slot, record in ipairs(player.party) do
    local row = Records.mon(cart, record, player)
    row.slot, row.active = slot, fighting[slot] == true
    row.switchReason = kept(battle, slot)
    row.canSwitch = row.switchReason == nil
    out.canSwitch = out.canSwitch or row.canSwitch
    out.party[slot] = row
  end
  if out.prompt == "target" then
    for _, place in ipairs(Targets.choices(battle)) do out.targets[#out.targets + 1] = place - 1 end
  end
  out.canSwitch = out.canSwitch == true and (asks(battle) and not covered(game, battle) or open(game, battle)) or false
  for i, item in ipairs(usable(battle)) do
    out.items[i] = { id = Ids.of(cart):name("item", item.number), name = Inventory.name(cart, item.number),
      count = item.count, ball = item.ball, needsTarget = item.needsTarget, needsMove = item.needsMove,
      catchable = item.ball and out.catchable,
      catchChance = item.ball and out.catchable and not Runtime.wantsHook("catch.rate") and Capture.chance(battle, item.number) or nil }
  end
  out.canUseItem = #out.items > 0 and open(game, battle)
    and not (battle.panel and (battle.panel.forced or battle.between)) or false
  if battle.message and battle.message ~= "" then
    out.message = {}
    for line in battle.message:gmatch("[^\r\n\f]+") do out.message[#out.message + 1] = line end
  end
  return out
end

-- Each one checks what a mod asks for and returns the keys that do it, or nil
-- and the reason. The battle has changed nothing until they are pressed.
local intents = {}

function intents.menu(battle, intent)
  if MENUS[battle.menu] ~= "menu" then return nil, "battle menu is not active" end
  local choice, first = intent.choice, battle.double and battle.allies[1]
  -- Rollout goes on without asking. In a double battle the second Pokémon has
  -- Back where Run would be, as long as the first can still fight.
  if choice ~= "fight" and battle.menu == "field" and battle.ally.volatile.rolling
    or choice == "run" and battle.commandSlot == 2 and first and first.hp > 0 then
    return nil, "menu choice " .. choice .. " is not available now"
  end
  return function(press)
    -- The first key opens the menu, or goes on with Rollout.
    if battle.menu == "field" then press("z") end
    if battle.phase == "choose" and battle.menu == "command" then
      battle.cursor = COMMANDS[choice]
      press("z")
    end
  end
end

function intents.move(battle, intent)
  if battle.menu ~= "moves" then return nil, "move menu is not active" end
  local mon, move = battle.ally, battle.moves[intent.slot]
  if not move then return nil, "invalid move slot" end
  if move.key and mon.pp[move.key] <= 0 then return nil, "move has no PP" end
  if Rules.moveBlocked(mon, move) then return nil, "move is disabled" end
  return function(press)
    battle.cursor = intent.slot
    press("z")
  end
end

function intents.target(battle, intent)
  if battle.menu ~= "target" then return nil, "target cursor is not active" end
  for _, place in ipairs(Targets.choices(battle)) do
    if place - 1 == intent.target then
      return function(press)
        Targets.point(battle, place)
        press("z")
      end
    end
  end
  return nil, Targets.at(battle, intent.target + 1) and "that move cannot target that battler" or "no battler in that slot"
end

function intents.back(battle)
  if battle.menu ~= "moves" and battle.menu ~= "target" then return nil, "move menu is not active" end
  return function(press) press("x") end
end

function intents.switch(battle, intent, game)
  local asked = asks(battle) and not covered(game, battle)
  if not asked and not open(game, battle) then return nil, "battle menu is covered" end
  local why = kept(battle, intent.slot)
  if why then return nil, why end
  return function(press)
    if asked then
      battle.cursor = 1
      press("z")
    elseif battle.menu == "field" then press("z") end
    local forced = battle.panel and battle.panel.forced or false
    if battle:switch(intent.slot, forced) == false then return nil, "that Pokemon can't come in" end
    return true
  end
end

function intents.item(battle, intent, game)
  local panel = battle.panel
  if not open(game, battle) then return nil, "battle menu is covered" end
  if panel and (panel.forced or battle.between) then return nil, "a Pokemon has to be chosen first" end
  local number = Ids.of(battle.cart):id("item", intent.item)
  if not number then return nil, "unknown item" end
  local item
  for _, row in ipairs(usable(battle)) do if row.number == number then item = row end end
  if not item then return nil, "that item can't be used now" end
  local record, move = nil, nil
  if item.ball then
    if battle.trainer then return nil, "a trainer's Pokemon can't be caught" end
    if Carry.away(battle.foe) then return nil, "the wild Pokemon is out of sight" end
    if battle.foe.volatile.substitute then return nil, "the wild Pokemon is behind a substitute" end
    if not Roster.hasSpace(battle.player) then return nil, "there is no room for another Pokemon" end
  elseif item.needsTarget then
    record = intent.slot and battle.player.party[intent.slot]
    if not record then return nil, "that item needs a party slot" end
    if record.egg then return nil, "it is an Egg" end
    if item.needsMove then
      move = intent.move and Roster.mon(battle.cart, record).moves[intent.move]
      if not move then return nil, "that item needs a move slot" end
    end
  end
  return function(press)
    if battle.menu == "field" then press("z") end
    battle.panel = nil
    if battle:barred(number, record and intent.slot or nil) then return nil, "Embargo keeps it from being used" end
    if battle:useItem(number, record and intent.slot or nil, move and move.id) == false then
      return nil, "it won't have any effect"
    end
    return true
  end
end

-- source is the game or a function that returns it.
function BattleAPI.new(source)
  local facade = {}
  local revision, known, lastIntent = 0, nil, nil
  -- Only to notice another battle, so it must not keep this one alive.
  local seen = setmetatable({}, { __mode = "v" })

  local function revise(game, battle)
    local now = signature(game, battle)
    if seen.battle ~= battle or known ~= now then
      seen.battle, known, revision = battle, now, revision + 1
    end
    return revision
  end

  function facade:snapshot()
    local game, battle = current(source)
    if not battle then return nil, "no battle" end
    return snapshot(game, battle, revise(game, battle))
  end

  function facade:submit(wanted)
    local intent, problem = UnifiedBattle.intent(wanted, 3, true)
    if not intent then return nil, problem end
    if lastIntent and intent.id <= lastIntent then return nil, "replayed intent" end
    local game, battle = current(source)
    if not battle then return nil, "no battle" end
    if intent.revision ~= revise(game, battle) then return nil, "stale battle context" end
    if battle.tutorialMode then return nil, "battle kind is not controllable" end
    if not intents[intent.kind] then
      return nil, intent.kind .. " is not available on " .. (game.label or "HeartGold") .. " yet"
    end
    if intent.kind ~= "switch" and intent.kind ~= "item"
        and (covered(game, battle) or battle.phase ~= "choose" or battle.panel or battle.menu == "options") then
      return nil, "battle menu is covered"
    end
    local play, reason = intents[intent.kind](battle, intent, game)
    if not play then return nil, reason end
    local _, why = play(function(key) game:action(key) end)
    if why then return nil, why end
    lastIntent = intent.id
    return true
  end

  return facade
end

return BattleAPI
