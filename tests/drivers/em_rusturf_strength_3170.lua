local U = require("tests.drivers.util")
local S = require("tests.drivers.em_story_util")
local F = require("tests.drivers.em_fc_util").new("em_rusturf_strength_3170")

return function(game)
  if not F.boot(game) then return F.finish() end
  local Encounters = require("src.core.game3.encounters")
  local Objects = require("src.core.game3.objects")
  local Player = require("src.core.game3.player")
  local Battle = require("src.core.game3.battle")
  local Bag = require("src.core.game3.bag")
  local Choice = require("src.ui.game3.choice")
  local Message = require("src.ui.game3.message")
  local PartyMenu = require("src.ui.game3.party_menu")
  local StartMenu = require("src.ui.game3.start_menu")
  local FieldMoves = require("src.core.game3.field_moves")
  local session = S.session()
  local tunnel = "EM_RUSTURF_TUNNEL"
  local house = "EM_VERDANTURF_TOWN_WANDAS_HOUSE"
  local state = "VAR_RUSTURF_TUNNEL_STATE"
  local receipt, opened = "FLAG_RECEIVED_HM_STRENGTH", "FLAG_RUSTURF_TUNNEL_OPENED"
  local rock1, rock2 = "FLAG_HIDE_RUSTURF_TUNNEL_ROCK_1", "FLAG_HIDE_RUSTURF_TUNNEL_ROCK_2"
  local hm = S.item("ITEM_HM04")

  local function active(id)
    local obj = Objects.find(id)
    return obj and obj.visible and not obj.hidden
  end

  local function usePartyMove()
    U.tap(game, "start")
    U.wait(8)
    for _ = 1, 12 do
      local entry = StartMenu.ENTRIES[StartMenu.cursor]
      if entry and entry.id == "pokemon" then break end
      U.tap(game, "down")
    end
    U.tap(game, "a")
    U.wait(30)
    if not F.check(PartyMenu.isOpen(), "party menu opens from Start") then return false end
    U.tap(game, "right")
    if not F.check(PartyMenu.cursor == 2, "party menu selects the Rock Smash user in slot 2") then return false end
    U.tap(game, "a")
    U.wait(12)
    local move = S.move("MOVE_ROCK_SMASH")
    for _ = 1, #PartyMenu.ACTIONS do
      if FieldMoves.normalizeMoveId(PartyMenu.ACTIONS[PartyMenu.actionCursor]) == move then break end
      U.tap(game, "down")
    end
    if not F.check(FieldMoves.normalizeMoveId(PartyMenu.ACTIONS[PartyMenu.actionCursor]) == move,
        "party menu selects Rock Smash") then return false end
    U.tap(game, "a")
    return true
  end

  local encounterRolls = 0
  local rollRocks = Encounters.rollRocks
  Encounters.rollRocks = function(...)
    encounterRolls = encounterRolls + 1
    return rollRocks(...)
  end

  local function run(case)
    local label = case.name .. " "
    encounterRolls = 0
    S.setVar(state, 3)
    S.setVar("VAR_REPEL_STEP_COUNT", 250)
    for _, flag in ipairs({ receipt, opened, rock1, rock2, "FLAG_HIDE_RUSTURF_TUNNEL_WANDA",
        "FLAG_HIDE_RUSTURF_TUNNEL_WANDAS_BOYFRIEND" }) do S.setFlag(flag, false) end
    for _, flag in ipairs({ "FLAG_HIDE_RUSTURF_TUNNEL_BRINEY", "FLAG_HIDE_RUSTURF_TUNNEL_AQUA_GRUNT",
        "FLAG_HIDE_RUSTURF_TUNNEL_PEEKO", "FLAG_HIDE_VERDANTURF_TOWN_WANDAS_HOUSE_WANDA",
        "FLAG_HIDE_VERDANTURF_TOWN_WANDAS_HOUSE_WANDAS_BOYFRIEND" }) do S.setFlag(flag) end
    Bag.remove(session.bag, hm, 1)
    if not F.check(F.goTo(game, tunnel, case.startX, case.y, case.dir, { keepScripts = true }),
        label .. "loads Rusturf Tunnel") then return end
    if not F.check(active(1) and active(10) and active(2) and active(8) and Bag.get(session.bag, hm) == 0,
        label .. "closed tunnel starts with both rocks, both NPCs and zero HM04") then return end
    S.step(game, case.dir)
    S.settle(game, { limit = 300 })
    if not F.check(Player.cellX == case.x and Player.cellY == case.y and Player.facing == case.dir
        and S.var("VAR_TEMP_1") == case.approach, label .. "steps on the scripted approach tile facing the rock") then return end

    if case.party then
      if not usePartyMove() then return end
    else
      U.tap(game, "a")
    end

    local seenState, sawBattle, awardShot, reunionShot
    for _ = 1, 3600 do
      if not seenState and S.flag(case.rock) then seenState = S.var(state) end
      if Battle.isActive() then sawBattle = true; break end
      if S.var(state) == 6 and not S.busy() then break end
      if seenState == 3 and not S.busy() and not PartyMenu.isOpen() then break end
      if Choice.isOpen() then
        U.tap(game, "a")
      elseif Message.isOpen() then
        if Message.isTyping() then Message.skipReveal() end
        local page = Message.currentPage():upper()
        if not awardShot and Bag.get(session.bag, hm) == 1 and page:find("HM04", 1, true) then
          awardShot = F.shot(game, "3170_" .. case.name .. "_hm04.png", true)
        end
        if not reunionShot and page:find("NOW I CAN SEE YOU ANYTIME", 1, true) then
          reunionShot = F.shot(game, "3170_" .. case.name .. "_reunion.png", true)
        end
        if Message.isWaiting() then U.tap(game, "a") else U.wait(1) end
      else
        U.wait(1)
      end
    end
    F.check(S.flag(case.rock) and not S.flag(case.otherRock) and not active(case.rockId),
      label .. "hides only the smashed rock")
    F.check(seenState == case.armedState, label .. "arms state " .. case.armedState .. " at rock removal (got " .. tostring(seenState) .. ")")
    F.check(not sawBattle and encounterRolls == 0, label .. "skips the rock encounter")
    if not F.check(Bag.get(session.bag, hm) == 1 and S.flag(receipt), label .. "awards exactly one HM04") then return end
    F.check(awardShot == true and reunionShot == true, label .. "captures the HM04 award and reunion")
    F.check(S.var(state) == 6 and S.flag(opened) and not S.busy(), label .. "opens the tunnel and releases field control")
    F.check(not active(1) and not active(10), label .. "removes the couple from the tunnel")
    F.check(F.goTo(game, house, 7, 6, "up", { keepScripts = true }) and active(2) and active(5),
      label .. "shows both NPCs in Wandas house")
    F.check(F.goTo(game, tunnel, case.startX, case.y, case.dir, { keepScripts = true }) and not S.busy()
        and S.var(state) == 6 and Bag.get(session.bag, hm) == 1 and not active(1) and not active(10),
      label .. "reentry leaves state 6 and exactly one HM04")
  end

  session.party = {}
  S.giveMon("SPECIES_TORCHIC", 20)
  S.giveMon("SPECIES_ZIGZAGOON", 20, { "MOVE_ROCK_SMASH" })
  S.setFlag("FLAG_SYS_POKEMON_GET")
  S.setFlag("FLAG_BADGE03_GET")
  run({ name = "party", party = true, rock = rock1, otherRock = rock2, rockId = 2,
    startX = 26, x = 25, y = 5, dir = "left", approach = 3, armedState = 4 })
  run({ name = "interact", rock = rock2, otherRock = rock1, rockId = 8,
    startX = 22, x = 23, y = 4, dir = "right", approach = 1, armedState = 5 })
  Encounters.rollRocks = rollRocks
  F.finish()
end
