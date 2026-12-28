-- FRLG battle UI (pret battle_bg windows + battle_interface). Chrome from ROM extract.

local Message = nil
pcall(function()
  Message = require("src.ui.game3.message")
end)
local Choice = nil
pcall(function()
  Choice = require("src.ui.game3.choice")
end)

local Commands = require("src.core.game3.battle.commands")
local State = require("src.core.game3.battle.state")
local Moves = require("src.core.game3.battle.moves")
local Display = require("src.core.game3.display")
local FrlgFont = require("src.ui.game3.frlg_font")
local BattleChrome = require("src.ui.game3.battle_chrome")
local BattleBg = require("src.core.game3.battle.bg")
local Healthbox = require("src.core.game3.battle.healthbox")
local Pokemon = require("src.core.game3.pokemon")
local Window = require("src.ui.game3.window")
local Types = require("src.core.game3.battle.types")
local BallOpen = require("src.core.game3.battle.ball_open")
local Oak = require("src.core.game3.battle.oak_advice")
local Strings = require("src.core.Strings")
local RomText = require("src.core.game3.rom_text")
local BattleText = require("src.core.game3.battle.battle_text")
local SummaryChrome = require("src.ui.game3.summary_chrome")
local Anim = require("src.core.game3.battle.anim")
local PicCoords = require("src.core.game3.battle.pic_coords")
local TrainerPic = require("src.core.game3.trainer_pic")
local Audio = require("src.core.game3.audio")
local SE = require("src.core.game3.se_ids")
local LevelUpStreaks = require("src.core.game3.battle.level_up_streaks")
local ModRuntime = require("src.mods.Runtime")
local bit = require("bit")

local Ui = {}
local chromeInstallWarned = false

-- pokefirered/src/text.c:537 TextPrinterWaitAutoMode
local POKEDUDE_AUTO_SCROLL = 120

-- pokefirered/src/battle_message.c:2773
local function auto_scroll()
  local st = Ui._st
  return st ~= nil and (st.link or st.pokedude) and true or false
end

-- The stat window may only be on screen while the battle is in a phase that can
-- still dismiss it; init.lua owns the list (#2324).  Resolved lazily because
-- init.lua requires this module.
local function stat_window_phase()
  local Battle = package.loaded["src.core.game3.battle.init"]
  if not (Battle and Battle.statWindowPhase) then return true end
  return Battle.statWindowPhase()
end

Ui._queue = {}
Ui._showing = false
Ui._headless = false
Ui._log = {}
Ui._mode = "none" -- "none"|"menu"|"moves"|"bag"
Ui._menuIndex = 1
Ui._moveIndex = 1
Ui._moveIndexBattler = nil
Ui._st = nil
Ui._pendingCommand = nil
Ui._pendingYesNo = nil
Ui._session = nil
Ui._active = 0
Ui._actionCursor = {}
Ui._actionCursorBattler = {}
Ui._moveCursor = {}
Ui._moveCursorMon = {}
Ui._target = nil
Ui._bounce = { hb = {}, mon = {} }
Ui._preview = nil
Ui._partnerAction = nil

local function default_visible()
  return true
end

function Ui.statusHUDVisible()
  if not ModRuntime.wantsHook("battle.status_hud_visible") then return true end
  return ModRuntime.call("battle.status_hud_visible", default_visible, Ui._st) ~= false
end

function Ui.bottomUIVisible(state, queryState)
  if not ModRuntime.wantsHook("battle.bottom_ui_visible") then return true end
  local st = Ui._st
  state = state or st
  if st and state ~= st
      and ModRuntime.call("battle.bottom_ui_visible", default_visible, st) == false then
    return false
  end
  if queryState ~= false or state == st then
    return ModRuntime.call("battle.bottom_ui_visible", default_visible, state) ~= false
  end
  return true
end

function Ui.moveGridNavigation()
  if not ModRuntime.wantsHook("battle.move_grid_navigation") then return true end
  return ModRuntime.call("battle.move_grid_navigation", default_visible, Ui._st) == true
end

-- pokefirered/src/battle_script_commands.c:5149
local BATTLE_YESNO = { left = 24, top = 9, style = "battle" }

-- pokeemerald/src/battle_anim_mons.c:38
local ENEMY_MON = { x = 176, y = 40 }
local PLAYER_MON = { x = 72, y = 80 }

--- pret GetBattlerSpriteFinal_Y (a3=TRUE / BATTLER_COORD_Y_PIC_OFFSET).
local SPECIES_CASTFORM = 385
-- pokefirered/src/battle_anim_mons.c:48
local CASTFORM_FRONT_Y = { [0] = 17, 9, 9, 8 }
-- pokefirered/src/battle_anim_mons.c:56
local CASTFORM_ELEV = { [0] = 13, 14, 13, 13 }
-- pokefirered/src/battle_anim_mons.c:65
local CASTFORM_BACK_Y = { [0] = 0, 0, 0, 0 }

local function live_battler(side)
  local Battle = package.loaded["src.core.game3.battle"]
  local st = Battle and Battle._st
  local Anim = package.loaded["src.core.game3.battle.anim"]
  local b
  if type(side) == "number" then
    b = st and ((side == 0 and st.player) or (side == 1 and st.enemy) or (st.battlers and st.battlers[side]))
  else
    b = st and st[side]
  end
  if Anim and Anim.shownBattler then b = Anim.shownBattler(side, b) end
  return b, st
end

-- pokefirered/src/battle_gfx_sfx_util.c:1000
local function castform_form(side, battler)
  local Anim = package.loaded["src.core.game3.battle.anim"]
  local pres = Anim and Anim._present and Anim._present[side]
  if not (pres and battler and pres.castformForm ~= nil) then return 0 end
  if pres.castformMon ~= nil and pres.castformMon ~= battler.mon then return 0 end
  local f = (tonumber(pres.castformForm) or 0) % 128
  if f < 0 or f > 3 then return 0 end
  return f
end
Ui.castformForm = castform_form

-- pokefirered/src/pokemon.c:6247
local function shows_ghost(side, st)
  if side ~= "enemy" or not (st and st.ghostBattle) then return false end
  local Anim = package.loaded["src.core.game3.battle.anim"]
  local pres = Anim and Anim._present and Anim._present.enemy
  return not (pres and pres.ghostUnveiled)
end
Ui.showsGhost = shows_ghost

local function is_double(st)
  st = st or Ui._st
  return type(st) == "table" and st.double == true
end

local function battler_sprite_center(side, species, base, form, ghost)
  local ui = require("src.core.game3.profile").forSession().ui
  local rs = ui and ui.battleSpriteLayout == "rs"
  if type(side) == "number" then
    local id = side
    side = (id % 2 == 0) and "player" or "enemy"
    local _, st = live_battler(id)
    base = base or (PicCoords and PicCoords.battlerCoords and PicCoords.battlerCoords(is_double(st), id))
    if not rs and is_double(st) and side == "player" and PicCoords and species then
      local sp = tonumber(species) or 0
      local yo = (PicCoords.back and PicCoords.back[sp]) or 0
      if sp == SPECIES_CASTFORM then yo = CASTFORM_BACK_Y[form or 0] or 0 end
      -- pokefirered/src/battle_anim_mons.c:252
      local y = math.min(base.y + yo + 8, 160 - 64 + 8)
      return base.x, y - 4
    end
  end
  local cx, cy = base.x, (side == "player" and not rs) and (base.y - 4) or base.y
  if not PicCoords or not species then return cx, cy end
  local sp = tonumber(species) or 0
  if ghost == nil or (form == nil and sp == SPECIES_CASTFORM) then
    local b, st = live_battler(side)
    if ghost == nil then ghost = shows_ghost(side, st) end
    if form == nil and sp == SPECIES_CASTFORM then form = castform_form(side, b) end
  end
  if side == "player" then
    local yo = (PicCoords.back and PicCoords.back[sp]) or 0
    if sp == SPECIES_CASTFORM then yo = CASTFORM_BACK_Y[form or 0] or 0 end
    -- pokeruby/src/rom_8077ABC.c:305
    cy = base.y + yo + (rs and 0 or 4)
  elseif ghost then
    -- pokefirered/src/battle_anim_mons.c:297
    cy = base.y
  else
    local yo = (PicCoords.front and PicCoords.front[sp]) or 0
    local elev = (PicCoords.elev and PicCoords.elev[sp]) or 0
    if sp == SPECIES_CASTFORM then
      yo = CASTFORM_FRONT_Y[form or 0] or yo
      elev = CASTFORM_ELEV[form or 0] or elev
    end
    cy = base.y + yo - elev
  end
  return cx, cy
end
Ui.battlerSpriteCenter = battler_sprite_center

-- pokefirered/src/battle_main.c:1951
function Ui.faintRows(id)
  local Anim = require("src.core.game3.battle.anim")
  local b = Anim.shownBattler(id, (live_battler(id)))
  local pres = Anim.present(id)
  local sp = b and (b.species or (b.mon and (b.mon.species or b.mon.speciesId)))
  if b and b.expTransform and not (pres and pres.pendingTransform) then
    sp = pres and pres.transformSpecies or b.expTransform.species
  end
  sp = tonumber(sp) or 0
  local yo = PicCoords.front[sp] or 0
  if sp == SPECIES_CASTFORM then yo = CASTFORM_FRONT_Y[castform_form(id, b)] end
  return 8 - math.floor(yo / 8)
end

-- pokefirered/src/battle_gfx_sfx_util.c:328, :715
local function pic_args(battler, sp)
  local mon = battler and battler.mon
  local personality = mon and mon.personality
  local tf = battler and battler.expTransform
  if tf and tonumber(tf.species) == tonumber(sp) and tf.personality ~= nil then
    personality = tf.personality
  end
  return Pokemon.picSpecies(sp, personality), Pokemon.isShiny(mon), personality, mon
end
Ui.picArgs = pic_args

function Ui.sidePicArgs(side, sp)
  return pic_args((live_battler(side)), sp)
end

-- pokefirered/src/pokemon.c:6101
function Ui.ignoreDeoxysForm(side, id, transformed)
  if transformed then return true end
  if type(side) == "number" then
    id = id or side
    side = (side % 2 == 0) and "player" or "enemy"
  end
  if side ~= "player" then return true end
  local st = Ui._st or select(2, live_battler(side))
  if st and st.multi then return (tonumber(id) or 0) ~= (tonumber(st.linkOwn) or 0) end
  return false
end

function Ui.sidePic(back, ignoreDeoxys, picSp, form, shiny, personality, mon)
  local entry
  if back and Pokemon.backPic then
    if ignoreDeoxys then
      entry = Pokemon.backPicDontHandleDeoxys(picSp, form, shiny, nil, mon)
    else
      entry = Pokemon.backPic(picSp, form, shiny, nil, mon)
    end
  end
  if not entry and Pokemon.frontPic then
    if ignoreDeoxys then
      entry = Pokemon.frontPicDontHandleDeoxys(picSp, form, shiny, personality, nil, mon)
    else
      entry = Pokemon.frontPic(picSp, form, shiny, personality, nil, mon)
    end
  end
  return entry
end

local function is_transformed(battler, sp)
  local tf = battler and battler.expTransform
  return tf ~= nil and tonumber(tf.species) == tonumber(sp)
end

function Ui.sideIgnoresDeoxysForm(side, sp)
  return Ui.ignoreDeoxysForm(side, nil, is_transformed((live_battler(side)), sp))
end

function Ui.battlerPic(side, battler, species)
  local b, st = live_battler(side)
  local id = type(side) == "number" and side or nil
  if type(side) == "number" then side = (side % 2 == 0) and "player" or "enemy" end
  battler = battler or b
  if shows_ghost(side, st) and Pokemon.ghostPic then
    local g = Pokemon.ghostPic()
    if g then return g, 0, true end
  end
  local sp = tonumber(species) or (battler and tonumber(battler.species))
  if not sp then return nil, 0, false end
  local form = (sp == SPECIES_CASTFORM) and castform_form(side, battler) or 0
  local picSp, shiny, personality, mon = pic_args(battler, sp)
  local ignore = Ui.ignoreDeoxysForm(side, id, is_transformed(battler, sp))
  return Ui.sidePic(side == "player", ignore, picSp, form, shiny, personality, mon), form, false
end

function Ui.reset(opts)
  LevelUpStreaks.reset()
  opts = opts or {}
  Ui._caughtDexScene = nil
  Ui._timed = nil
  Ui._gated = nil
  Ui._linger = false
  Ui._queue = {}
  Ui._showing = false
  Ui._headless = opts.headless and true or false
  Ui._log = {}
  Ui._mode = "none"
  Ui._menuIndex = 1
  Ui._moveIndex = 1
  Ui._moveIndexBattler = nil
  Ui._menuLabels = {}
  Ui._promptFor = nil
  Ui._promptText = nil
  Ui._st = nil
  Ui._pendingCommand = nil
  Ui._pendingYesNo = nil
  Ui._active = 0
  Ui._actionCursor = {}
  Ui._actionCursorBattler = {}
  Ui._moveCursor = {}
  Ui._moveCursorMon = {}
  Ui._swap = nil
  Ui._target = nil
  Ui._bounce = { hb = {}, mon = {} }
  Ui._preview = nil
  Ui._partnerAction = nil
  Ui._oak = nil
  Ui._oakTexts = nil
  Ui._oakLit = nil
  Ui._oakShown = nil
  Ui._oldManTimer = nil
  Ui._oldManSubstate = nil
  if Message and Message.isHeld and Message.isHeld() then Message.close() end
  if not Ui._headless then
    local okC, errC = pcall(BattleChrome.ensureInstalled)
    if not okC and not chromeInstallWarned then
      chromeInstallWarned = true
      print("[game3/battle.ui] BattleChrome.install failed: " .. tostring(errC))
    end
  end
end

function Ui.bindState(st, session)
  Ui._st = st
  if session ~= nil then Ui._session = session end
end

function Ui.bindSession(session)
  Ui._session = session
end

-- pokefirered/src/battle_controller_oak_old_man.c:647
function Ui.markVoiceover(text, opts)
  if type(text) ~= "string" or text == "" then return end
  Ui._oakTexts = Ui._oakTexts or {}
  Ui._oakTexts[text] = true
  if opts and opts.litHealthbox then
    -- pokefirered/src/battle_controller_pokedude.c:2586 PokedudeAction_PrintMessageWithHealthboxPals
    Ui._oakLit = Ui._oakLit or {}
    Ui._oakLit[text] = true
  end
end

function Ui.litHealthboxShown()
  return Ui._oakShown ~= nil and Ui._oakLit ~= nil and Ui._oakLit[Ui._oakShown] == true
end

function Ui.isVoiceoverText(text)
  return type(text) == "string" and Ui._oakTexts ~= nil and Ui._oakTexts[text] == true
end

function Ui.push(text, cb)
  if not text or text == "" then
    if cb then cb() end
    return
  end
  -- pokefirered/src/battle_message.c:2773
  if Ui._st and (Ui._st.pokedude or Ui._st.link) and type(text) == "string" and not Ui.isVoiceoverText(text) then
    return Ui.pushTimed(text, POKEDUDE_AUTO_SCROLL, cb)
  end
  Ui._log[#Ui._log + 1] = text
  if Ui.isVoiceoverText(text) then
    Ui._queue[#Ui._queue + 1] = { text = text, cb = cb, oak = true }
  elseif cb or type(text) == "table" then
    Ui._queue[#Ui._queue + 1] = { text = text, cb = cb }
  else
    Ui._queue[#Ui._queue + 1] = text
  end
end

-- pokefirered/src/battle_script_commands.c:2041
function Ui.pushTimed(text, waitFrames, cb)
  if not text or text == "" then
    if cb then cb() end
    return
  end
  -- pokefirered/src/battle_controller_oak_old_man.c:780
  if Ui.isVoiceoverText(text) then return Ui.push(text, cb) end
  Ui._log[#Ui._log + 1] = text
  Ui._queue[#Ui._queue + 1] = { text = text, cb = cb, timed = true, wait = waitFrames or 64 }
end

-- pokefirered/src/battle_message.c:475
function Ui.pushGated(text, gate, pauseFrames, cb)
  if not text or text == "" then
    if cb then cb() end
    return
  end
  Ui._log[#Ui._log + 1] = text
  Ui._queue[#Ui._queue + 1] = { text = text, cb = cb, gated = gate or function() return false end,
    pause = pauseFrames }
end

local function message_blocking()
  if not (Message and Message.isOpen and Message.isOpen()) then return false end
  if Message.isHeld and Message.isHeld() then return false end
  return not Ui._linger
end

-- pokefirered/src/battle_controller_oak_old_man.c:759
local OAK_DIM_TARGET = 8
local OAK_DIM_DELAY = 4

local function oak_state()
  local f = Ui._oak
  if not f then
    f = { y = 0, target = 0, counter = 0, pending = nil }
    Ui._oak = f
  end
  return f
end

function Ui.voiceoverDim()
  local f = Ui._oak
  if not f or f.y <= 0 then return 0 end
  return f.y / 16
end

function Ui.busy()
  if Ui._headless then return false end
  if Choice and Choice.active then return true end
  if Ui._timed then return true end
  if message_blocking() then return true end
  if Ui._showing then return true end
  if #Ui._queue > 0 then return true end
  if Ui._oak and (Ui._oak.pending or Ui._oak.y > 0) then return true end
  return false
end

--- True while battle text is queued or on screen (intro / turn messages).
function Ui.dialogPending()
  if Ui._headless then return false end
  if Ui._timed then return true end
  if message_blocking() then return true end
  if Ui._showing then return true end
  if Ui._oak and (Ui._oak.pending or Ui._oak.y > 0) then return true end
  return #Ui._queue > 0
end

--- YES/NO during award/learn (Choice.yesNo). cb(true|false)
function Ui.askYesNo(a, b)
  local cb = (type(a) == "function") and a or b
  local prompt = (type(a) == "string") and a or nil
  if Ui._headless then
    if cb then cb(false) end
    return
  end
  if not Choice then
    if cb then cb(false) end
    return
  end
  if prompt and prompt ~= "" and Message and Message.show then
    Ui._log[#Ui._log + 1] = prompt
    Message.show(prompt, { frame = "battle", battle = true, stay = true })
    -- pokefirered/data/battle_scripts_1.s:3127
    Ui._pendingYesNo = cb or false
    return
  end
  Choice.yesNo(cb, BATTLE_YESNO)
end

local function open_pending_yesno()
  if Ui._pendingYesNo == nil then return false end
  if not (Message and Message.isOpen and Message.isOpen()) then
    Ui._pendingYesNo = nil
    return false
  end
  if not (Message.isWaiting and Message.isWaiting()) then return true end
  if (Message._page or 1) < #(Message._pages or {}) then return true end
  local cb = Ui._pendingYesNo
  Ui._pendingYesNo = nil
  -- pokefirered/data/battle_scripts_1.s:3129
  Choice.yesNo(function(yes)
    if Message.isOpen() and Message.close then Message.close() end
    if cb then cb(yes) end
  end, BATTLE_YESNO)
  return true
end

function Ui.yesNoPending()
  return Ui._pendingYesNo ~= nil
end

--- Multi-choice forget list. cb(0-based index) or cb(-1)/cb(127) on cancel.
function Ui.askForget(labels, cb, ctx)
  if Ui._headless then
    if cb then cb(-1) end
    return
  end
  if ctx and ctx.mon then
    local ok, SummaryMenu = pcall(require, "src.ui.game3.summary_menu")
    if ok and SummaryMenu and SummaryMenu.openMenu then
      -- pokefirered/src/battle_script_commands.c:5194
      SummaryMenu.openMenu({ ctx.mon }, 1, {
        mode = "select_move",
        moveToLearn = ctx.moveId,
        onSelectMove = function(slotIdx)
          if cb then cb(slotIdx) end
        end,
      })
      return
    end
  end
  if not Choice then
    if cb then cb(-1) end
    return
  end
  Choice.multi(labels, 0, cb, { left = 14, top = 2 })
end

function Ui.choiceActive()
  return Choice and Choice.active
end

function Ui.waitingForCommand()
  return Ui._mode == "menu" or Ui._mode == "moves" or Ui._mode == "bag" or Ui._mode == "target"
end

local function restore_action_menu()
  Ui._mode = "menu"
  Ui._linger = false
  Ui._timed = nil
  Ui._gated = nil
  Ui._showing = false
  if Message and Message.open then Message.reset() end
end

-- pokefirered/src/battle_main.c:3182 BattleScript_ActionSelectionItemsCantBeUsed
function Ui.refuseItems()
  Ui._selCmd = nil
  Ui._selReturn = "menu"
  Ui._mode = "selmsg"
  Ui.push(BattleText.get("STRINGID_ITEMSCANTBEUSEDNOW"))
end

-- pokeemerald/data/battle_scripts_1.s:4547 BattleScript_AskIfWantsToForfeitMatch
local function confirm_link_forfeit(act)
  if Ui._headless or not Choice then
    Ui._pendingCommand = act
    Ui._mode = "none"
    return
  end
  Ui._selCmd = nil
  Ui._selReturn = "menu"
  Ui._mode = "selmsg"
  local text
  if act.forfeit or BattleChrome.layout() == "emerald" then
    -- pokeemerald/data/battle_scripts_1.s:4548
    text = BattleText.get("STRINGID_QUESTIONFORFEITMATCH")
  else
    text = Strings("Would you like to forfeit the match\nand quit now?")
  end
  Ui.askYesNo(text, function(yes)
    if yes then Ui._selCmd = act end
  end)
end

local function is_frontier_forfeit(st)
  local Kinds = require("src.core.game3.battle.kinds")
  return st and not st.wild and (Kinds.has(st, "frontier") or Kinds.has(st, "trainerHill"))
end

local function open_battle_bag()
  if Ui._st and Ui._st.link then return Ui.refuseItems() end
  local BagMenu = require("src.ui.game3.bag_menu")
  local Runtime = package.loaded["src.core.game3.runtime"]
  local session = Ui._session
    or (Runtime and Runtime.getSession and Runtime.getSession())
  local Pyramid = package.loaded["src.core.game3.rse.frontier.pyramid"]
  if not Pyramid then
    local okP, loaded = pcall(require, "src.core.game3.rse.frontier.pyramid")
    if okP then Pyramid = loaded end
  end
  if session and Pyramid and Pyramid.inPyramid and Pyramid.inPyramid(session) then
    -- pokeemerald/src/battle_pyramid_bag.c:379
    Ui._mode = "bag"
    require("src.ui.game3.rse.pyramid_bag").show({
      session = session,
      location = "battle",
      onUse = function(itemId, partySlot, moveSlot, usedInMenu)
        if usedInMenu and Ui._st then
          -- pokefirered/src/reshow_battle_screen.c:299
          require("src.core.game3.battle.anim").syncDisplayFromState(Ui._st)
        end
        Ui._pendingCommand = {
          kind = "bag", user = "player", itemId = itemId,
          partySlot = partySlot, moveSlot = moveSlot, usedInMenu = usedInMenu or nil,
        }
        if is_double() then Ui._pendingCommand.battler = Ui._active or 0 end
        Ui._mode = "none"
      end,
      onClose = function()
        if Ui._mode == "bag" then restore_action_menu() end
      end,
    })
    return
  end
  local bag = session and session.bag
  if not bag then
    Ui.push(Strings("The BAG is empty."))
    restore_action_menu()
    return
  end
  Ui._mode = "bag"
  BagMenu.show(bag, {
    session = session,
    battle = true,
    onBattleUse = function(itemId, partySlot, moveSlot, usedInMenu)
      if itemId == nil then
        restore_action_menu()
        return
      end
      if usedInMenu and Ui._st then
        -- pokefirered/src/reshow_battle_screen.c:299
        require("src.core.game3.battle.anim").syncDisplayFromState(Ui._st)
      end
      Ui._pendingCommand = {
        kind = "bag",
        user = "player",
        itemId = itemId,
        partySlot = partySlot,
        moveSlot = moveSlot,
        usedInMenu = usedInMenu or nil,
      }
      if is_double() then Ui._pendingCommand.battler = Ui._active or 0 end
      Ui._mode = "none"
    end,
    onClose = function()
      if Ui._mode == "bag" then
        restore_action_menu()
      end
    end,
  })
end
Ui.openBattleBag = open_battle_bag

-- pokefirered/include/constants/items.h:7
local ITEM_POKE_BALL, ITEM_POTION = 4, 13

-- pokefirered/src/battle_controller_oak_old_man.c:1872
local function open_old_man_bag()
  local Runtime = package.loaded["src.core.game3.runtime"]
  local session = Ui._session
    or (Runtime and Runtime.getSession and Runtime.getSession())
  local bag = session and session.bag
  if not bag then error("old man tutorial battle has no session bag") end
  local TeachyTv = require("src.core.game3.teachy_tv")
  local function done(itemId)
    -- pokefirered/src/item_menu.c:2133
    TeachyTv.restorePlayerBag(session)
    Ui._pendingCommand = { kind = "bag", itemId = itemId or ITEM_POKE_BALL, user = "player" }
    Ui._mode = "none"
  end
  local function show()
    -- pokefirered/src/item_menu.c:2098
    TeachyTv.backUpPlayerBag(session, {
      ITEMS = { { id = ITEM_POTION, qty = 1 } },
      POKE_BALLS = { { id = ITEM_POKE_BALL, qty = 1 } },
    })
    Ui._mode = "bag"
    require("src.ui.game3.bag_menu").showPokedude(bag, {
      session = session,
      plan = "oldman",
      onItem = done,
      onCancel = function() done(nil) end,
    })
  end
  Ui._oldManSubstate = 2
  -- pokefirered/src/battle_controller_oak_old_man.c:1876
  local Fade = require("src.ui.game3.fade")
  Fade.begin(Fade.MODE.TO_BLACK, 1, function()
    Fade.clear()
    show()
  end)
  Fade.lockInput = true
end
Ui.openOldManBag = open_old_man_bag

function Ui.isShowing()
  return Ui._showing or Ui.busy() or (Message and Message.isOpen and Message.isOpen())
end

local function active_battler(st)
  st = st or Ui._st
  if not st then return nil end
  local id = Ui._active or 0
  if id == 0 then return st.player end
  return st.battlers and st.battlers[id]
end
Ui.activeBattlerObject = active_battler

function Ui.activeBattler()
  return Ui._active or 0
end

-- pokefirered/src/party_menu.c:5981
function Ui.multiPartyOrder(st)
  local own = tonumber(st.linkOwn) or 0
  local owners = st.partyOwner and st.partyOwner.player or {}
  local lead = {}
  for _, id in ipairs({ own, (own + 2) % 4 }) do
    local b = State.battler(st, id)
    lead[id] = b and tonumber(b.partyIndex) or nil
  end
  local order, used = {}, {}
  local function add(i)
    if i and st.playerParty[i] and not used[i] then
      used[i] = true
      order[#order + 1] = i
    end
  end
  add(lead[own])
  add(lead[(own + 2) % 4])
  for _, id in ipairs({ own, (own + 2) % 4 }) do
    for i = 1, #st.playerParty do
      if owners[i] == id then add(i) end
    end
  end
  for i = 1, #st.playerParty do add(i) end
  return order
end

function Ui.battlePartyOrder(st)
  if st and st.multi and st.playerParty then return Ui.multiPartyOrder(st) end
  return require("src.ui.game3.party_menu").battleOrder(st)
end

function Ui.allySlots(st, order)
  if not (st and st.multi and st.partyOwner) then return nil end
  local own = tonumber(st.linkOwn) or 0
  local out = {}
  for view, i in ipairs(order or {}) do
    if st.partyOwner.player[i] ~= own then out[view] = true end
  end
  return out
end

function Ui.openPartyMenu(st, battlerId, opts)
  opts = opts or {}
  st = st or Ui._st
  local PartyMenu = require("src.ui.game3.party_menu")
  local Runtime = package.loaded["src.core.game3.runtime"]
  local session = Ui._session
    or (Runtime and Runtime.getSession and Runtime.getSession())
  local party = (st and st.playerParty) or (session and session.party) or {}
  local overlay = session and session.move_overlay
  local id = tonumber(battlerId) or 0
  local forced = opts.forced and true or false
  if st and st.playerParty then
    for _, bid in ipairs({ 0, 2 }) do
      local b = (bid == 0 and st.player) or (st.double and st.battlers and st.battlers[bid])
      if b then State.syncBattlerToParty(b, st.playerParty) end
    end
  end
  local order = st and st.playerParty and Ui.battlePartyOrder(st) or nil
  local own = st and st.multi and State.battler(st, tonumber(st.linkOwn) or 0) or (st and st.player)
  PartyMenu.show(party, overlay, {
    mode = forced and "battle_faint" or "battle_switch",
    layout = (st and st.double) and "double" or nil,
    -- pokefirered/src/party_menu.c:1048
    multi = Ui.allySlots(st, order),
    battleOrder = order,
    session = session,
    activeSlot = (own and own.partyIndex) or 1,
    battle = true,
    validate = function(pi)
      if opts.validate then return opts.validate(pi) end
      if st and st.double then return Commands.switchError(st, pi, forced, id) end
      return Commands.switchError(st, pi, forced)
    end,
    onSelect = function(pi)
      if opts.onSelect then opts.onSelect(pi) end
    end,
    onClose = opts.onClose,
  })
end

local function open_battle_party_double()
  local id = Ui._active or 0
  Ui._mode = "party"
  Ui.openPartyMenu(Ui._st, id, {
    onSelect = function(slot)
      if slot == nil then
        restore_action_menu()
        return
      end
      Ui._pendingCommand = {
        kind = "switch",
        user = "player",
        battler = id,
        slot = slot,
      }
      Ui._mode = "none"
    end,
    onClose = function()
      if Ui._mode == "party" then
        restore_action_menu()
      end
    end,
  })
end

local function open_battle_party()
  if is_double() then return open_battle_party_double() end
  local PartyMenu = require("src.ui.game3.party_menu")
  local Runtime = package.loaded["src.core.game3.runtime"]
  local session = Ui._session
    or (Runtime and Runtime.getSession and Runtime.getSession())
  local State = require("src.core.game3.battle.state")
  if Ui._st and Ui._st.player and Ui._st.playerParty then
    State.syncBattlerToParty(Ui._st.player, Ui._st.playerParty)
  end
  local party = (Ui._st and Ui._st.playerParty) or (session and session.party)
  local overlay = (session and session.move_overlay)
  local activeSlot = (Ui._st and Ui._st.player and Ui._st.player.partyIndex) or 1
  Ui._mode = "party"
  PartyMenu.show(party, overlay, {
    mode = "battle_switch",
    session = session,
    activeSlot = activeSlot,
    battle = true,
    validate = function(slot) return Commands.switchError(Ui._st, slot) end,
    onSelect = function(slot)
      if slot == nil or slot == activeSlot then
        restore_action_menu()
        return
      end
      Ui._pendingCommand = {
        kind = "switch",
        user = "player",
        slot = slot,
      }
      Ui._mode = "none"
    end,
    onClose = function()
      if Ui._mode == "party" then
        restore_action_menu()
      end
    end,
  })
end

function Ui.openMenu(battlerId, opts)
  if Ui._st and Ui._st.spectate then
    Ui._mode = "none"
    Ui._pendingCommand = nil
    return
  end
  Ui._linger = false
  Ui._timed = nil
  Ui._gated = nil
  Ui._mode = "menu"
  Ui._target = nil
  Ui._active = tonumber(battlerId) or 0
  Ui._partnerAction = opts and opts.partnerAction or nil
  local battler = Ui._st and State.battler(Ui._st, Ui._active)
  -- pokefirered/src/battle_controller_player.c:2099
  if Ui._actionCursorBattler[Ui._active] ~= battler then
    Ui._actionCursorBattler[Ui._active] = battler
    Ui._actionCursor[Ui._active] = 1
  end
  -- pokefirered/src/battle_controller_player.c:2421
  Ui._menuIndex = Ui._actionCursor[Ui._active] or 1
  Ui._pendingCommand = nil
  Ui._wally = nil
  local Wally = require("src.core.game3.battle.tutorial_wally")
  if Wally.active(Ui._st) then
    -- pokeemerald/src/battle_controller_wally.c:1203
    if Ui._headless then
      Ui._pendingCommand = Wally.take(Ui._st)
      Ui._mode = "none"
    else
      Ui._wally = { timer = 0, sub = 0 }
    end
  end
  if Ui._st and Ui._st.oldManTutorial then
    Ui._oldManTimer = 0
    Ui._oldManSubstate = 0
    if Ui._headless then
      Ui._pendingCommand = { kind = "bag", itemId = 4, user = "player" }
      Ui._mode = "none"
    end
  end
  if Message and Message.open then
    Message.reset()
  end
  Ui._showing = false
  local pb = not is_double() and Ui._st and Ui._st.player
  if pb and (pb.expLockedMove or pb.expMustRecharge) then
    -- pokefirered/src/battle_main.c:3125
    local slot = pb.expLockedSlot or 1
    local mon = pb.mon or {}
    Ui._pendingCommand = { kind = "move", user = "player", slot = slot,
      move = pb.expLockedMove or pb.lastMoveId or pb.lastMove or (mon.moves and mon.moves[slot]) }
    Ui._mode = "none"
  end
end

function Ui.clearLinger()
  if Ui._linger and Message and Message.close then Message.close() end
  Ui._linger = false
end

function Ui.selectionPump()
  if Ui._mode ~= "selmsg" then return false end
  if Choice and Choice.active then return false end
  if not Ui.pump() then return true end
  if Ui._selCmd then
    Ui._pendingCommand = Ui._selCmd
    Ui._selCmd = nil
    Ui._mode = "none"
  else
    -- pokefirered/src/battle_main.c:3370
    local ret = Ui._selReturn or "moves"
    restore_action_menu()
    Ui._mode = ret
  end
  Ui._selReturn = nil
  return true
end

function Ui.takeCommand()
  local c = Ui._pendingCommand
  Ui._pendingCommand = nil
  if c then
    -- pokefirered/src/battle_controller_player.c:2809
    Ui._bounce = { hb = {}, mon = {} }
    Ui._target = nil
    Ui._preview = nil
  end
  return c
end

local function pop_queue()
  local item = table.remove(Ui._queue, 1)
  if type(item) == "table" then return item.text, item.cb, item end
  return item, nil, nil
end

local function show_next()
  if Ui._showing then return end
  if #Ui._queue == 0 then return end
  local text, cb, item = pop_queue()
  if Ui._headless then
    if cb then cb() end
    return
  end
  Ui._linger = false
  if item and item.oak and Message and Message.show then
    -- pokefirered/src/battle_controller_oak_old_man.c:744
    Ui._showing = true
    oak_state().pending = { text = text, cb = cb }
    return
  end
  if item and item.gated and Message and Message.show then
    Ui._showing = true
    local g = { gate = item.gated, pause = item.pause, frames = 0, cb = cb }
    Ui._gated = g
    Message.show(text, {
      frame = "battle",
      battle = true,
      stay = true,
      done = function()
        if Ui._gated == g then Ui._gated = nil end
        Ui._showing = false
        if cb then cb() end
      end,
    })
    return
  end
  if item and item.timed and Message and Message.show then
    Ui._showing = true
    Ui._timed = { frames = 0, wait = item.wait or 64, cb = cb }
    Message.show(text, { frame = "battle", battle = true, stay = true, autoScroll = auto_scroll() })
    return
  end
  if Message and Message.show then
    Ui._showing = true
    Message.show(text, {
      frame = "battle",
      battle = true,
      done = function()
        Ui._showing = false
        if cb then cb() end
      end,
    })
  elseif cb then
    cb()
  end
end

local function oak_wants_dim()
  local f = oak_state()
  if f.pending then return true end
  if Message and Message.isOpen and Message.isOpen()
      and Message.frameKind and Message.frameKind() == "voiceover"
      and not (Message.isHeld and Message.isHeld()) then
    return true
  end
  local nxt = Ui._queue[1]
  return type(nxt) == "table" and nxt.oak == true
end

-- pokefirered/src/battle_controller_oak_old_man.c:793
local function drop_held_voiceover()
  if Message and Message.isHeld and Message.isHeld() and Message.frameKind() == "voiceover" then
    Message.close()
  end
end

-- pokefirered/src/battle_controller_oak_old_man.c:744
local function tick_oak()
  local f = oak_state()
  f.target = oak_wants_dim() and OAK_DIM_TARGET or 0
  if f.y ~= f.target then
    f.counter = f.counter + 1
    if f.counter > OAK_DIM_DELAY then
      f.counter = 0
      f.y = f.y + ((f.y < f.target) and 1 or -1)
    end
    if f.y == 0 then drop_held_voiceover() end
    return true
  end
  f.counter = 0
  if f.target == 0 then drop_held_voiceover() end
  if f.pending then
    local p = f.pending
    f.pending = nil
    Ui._showing = true
    Ui._oakShown = p.text
    Message.show(p.text, {
      frame = "voiceover",
      hold = true,
      done = function()
        Ui._showing = false
        Ui._oakShown = nil
        if p.cb then p.cb() end
      end,
    })
    return true
  end
  return false
end

local function tick_timed()
  local t = Ui._timed
  if not t then return false end
  local waiting = Message and Message.isWaiting and Message.isWaiting()
  local onLast = waiting and (Message._page or 1) >= #(Message._pages or {})
  if not onLast then
    -- pokefirered/src/text.c:537 TextPrinterWaitAutoMode
    if waiting and Ui._st and (Ui._st.pokedude or Ui._st.link) then
      t.pageFrames = (t.pageFrames or 0) + 1
      if t.pageFrames >= POKEDUDE_AUTO_SCROLL then
        t.pageFrames = 0
        Message.advance(true)
      end
    end
    return true
  end
  t.frames = t.frames + 1
  if t.frames < t.wait then return true end
  Ui._timed = nil
  Ui._showing = false
  Ui._linger = true
  if t.cb then t.cb() end
  return false
end

-- pokefirered/src/battle_message.c:475
local function tick_gated()
  local g = Ui._gated
  if not g then return false end
  local waiting = Message and Message.isWaiting and Message.isWaiting()
  if not (waiting and (Message._page or 1) >= #(Message._pages or {})) then return true end
  if g.gate then
    if g.gate() then return true end
    g.gate = nil
  end
  if not g.pause then
    Ui._gated = nil
    Message._stay = false
    return false
  end
  -- pokefirered/src/battle_message.c:476
  g.frames = g.frames + 1
  if g.frames < g.pause then return true end
  Ui._gated = nil
  Ui._showing = false
  Ui._linger = true
  Message._done = nil
  if g.cb then g.cb() end
  return false
end

function Ui.pump()
  if Ui._headless then
    while #Ui._queue > 0 do
      local _, cb = pop_queue()
      if cb then cb() end
    end
    Ui._showing = false
    Ui._timed = nil
    Ui._gated = nil
    Ui._oak = nil
    return true
  end
  if tick_oak() then return false end
  if tick_timed() then return false end
  if tick_gated() then return false end
  if open_pending_yesno() then return false end
  if message_blocking() then
    return false
  end
  Ui._showing = false
  if #Ui._queue > 0 then
    show_next()
    return false
  end
  return true
end

local function play_select()
  pcall(function()
    local Audio = require("src.core.game3.audio")
    local SE = require("src.core.game3.se_ids")
    Audio.playSe(SE.SE_SELECT)
  end)
end

local function grid_nav(index, input, maxN)
  local c = (index or 1) - 1
  if input:wasPressed("left") or input:wasPressed("right") then
    c = (c % 2 == 0) and (c + 1) or (c - 1)
  elseif input:wasPressed("up") or input:wasPressed("down") then
    c = (c < 2) and (c + 2) or (c - 2)
  else
    return index, false
  end
  if c < 0 or c >= (maxN or 4) then return index, false end
  return c + 1, true
end

local function linear_nav(index, input, maxN)
  local delta
  if input:wasPressed("up") then
    delta = -1
  elseif input:wasPressed("down") then
    delta = 1
  else
    return index, false
  end
  local nextIndex = ((index or 1) - 1 + delta) % (maxN or 4) + 1
  return nextIndex, nextIndex ~= index
end

-- pokefirered/src/battle_controller_player.c:1381
local function move_count(mon)
  local n = 0
  for i = 1, 4 do
    local mv = mon and mon.moves and mon.moves[i]
    if mv and mv ~= 0 and mv ~= "" then n = n + 1 end
  end
  if n < 1 then n = 1 end
  return n
end

-- pokeemerald/src/battle_controller_player.c:599
local function move_swap_input(input, st, battler, id)
  local MoveSwap = require("src.core.game3.battle.move_swap")
  local sw = Ui._swap
  local cur = (Ui._moveIndex or 1) - 1
  if not sw then
    if input:wasPressed("select") and MoveSwap.canStart(st, battler) then
      Ui._swap = { cursor = MoveSwap.initialCursor(cur) }
      return true
    end
    return false
  end
  if input:wasPressed("a") or input:wasPressed("select") then
    play_select()
    if sw.cursor ~= cur then MoveSwap.apply(battler, cur + 1, sw.cursor + 1) end
    Ui._moveIndex = sw.cursor + 1
    if id then Ui._moveCursor[id] = Ui._moveIndex end
    Ui._swap = nil
  elseif input:wasPressed("b") then
    play_select()
    Ui._swap = nil
  else
    local n = MoveSwap.moveCount(battler and battler.mon)
    for _, dir in ipairs({ "left", "right", "up", "down" }) do
      if input:wasPressed(dir) then
        local nc
        if Ui.moveGridNavigation() then
          nc = MoveSwap.step(sw.cursor, dir, n)
        else
          nc = linear_nav(sw.cursor + 1, input, n) - 1
        end
        if nc ~= sw.cursor then
          sw.cursor = nc
          play_select()
        end
        break
      end
    end
  end
  return true
end

-- pokefirered/src/battle_main.c:2380
local function open_move_menu()
  Ui._swap = nil
  if is_double() then
    local id = Ui._active or 0
    local battler = active_battler()
    local mon = battler and battler.mon
    if mon ~= Ui._moveCursorMon[id] then
      Ui._moveCursorMon[id] = mon
      Ui._moveCursor[id] = 1
    end
    local n = move_count(mon)
    local idx = tonumber(Ui._moveCursor[id]) or 1
    if idx < 1 then idx = 1 end
    if idx > n then idx = n end
    Ui._moveCursor[id] = idx
    Ui._moveIndex = idx
    Ui._mode = "moves"
    return
  end
  local battler = Ui._st and Ui._st.player
  if battler ~= Ui._moveIndexBattler then
    Ui._moveIndexBattler = battler
    Ui._moveIndex = 1
  end
  local n = move_count(battler and battler.mon)
  local idx = tonumber(Ui._moveIndex) or 1
  if idx < 1 then idx = 1 end
  if idx > n then idx = n end
  Ui._moveIndex = idx
  Ui._mode = "moves"
end
Ui._openMoveMenu = open_move_menu

local MT = { SELECTED = 0, DEPENDS = 1, USER_OR_SELECTED = 2, RANDOM = 4, BOTH = 8, USER = 16, FOES_AND_ALLY = 32, OPPONENTS_FIELD = 64 }
local MOVE_CURSE = 174
local TYPE_GHOST = 7
local ITEM_PREMIER_BALL = 12
-- pokefirered/src/battle_controller_player.c:171
local TARGET_IDENTITIES = { 0, 2, 3, 1 }

local function band(a, b)
  local bit = require("bit")
  return bit.band(tonumber(a) or 0, tonumber(b) or 0)
end

local function move_num(mv)
  local n = tonumber(mv)
  if n then return n end
  if mv == nil or mv == "" then return 0 end
  if Moves.numForName then
    local norm = Moves.normalizeId and Moves.normalizeId(mv) or mv
    return Moves.numForName(norm) or 0
  end
  return 0
end

local function is_type(b, t)
  return b and (tonumber(b.type1) == t or tonumber(b.type2) == t)
end

-- pokefirered/src/battle_controller_player.c:444
local function move_target_type(battler, mv)
  if move_num(mv) == MOVE_CURSE then
    return is_type(battler, TYPE_GHOST) and MT.SELECTED or MT.USER
  end
  local def = mv and Moves.get(mv)
  return tonumber(def and def.target) or 0
end
Ui.moveTargetType = move_target_type

local function absent(st, id)
  if not st then return true end
  if st.absent and st.absent[id] then return true end
  local b = (id == 0 and st.player) or (id == 1 and st.enemy) or (st.battlers and st.battlers[id])
  return b == nil
end

-- pokefirered/src/pokemon.c:2651
local function count_except_active(st, id)
  local n = 0
  for i = 0, 3 do
    if i ~= id and not absent(st, i) then n = n + 1 end
  end
  return n
end

-- pokefirered/src/battle_controller_player.c:437
function Ui.targetSelection(st, id, slot)
  st = st or Ui._st
  id = tonumber(id) or 0
  local b = (id == 0 and st.player) or (st.battlers and st.battlers[id])
  local mon = b and b.mon
  local mv = mon and mon.moves and mon.moves[slot]
  local tt = move_target_type(b, mv)
  local opposingLeft = (id % 2 == 0) and 1 or 0
  local cursor = (band(tt, MT.USER) ~= 0) and id or opposingLeft
  if not (st and st.double) then return false, cursor, cursor end
  local can = band(tt, MT.RANDOM + MT.BOTH + MT.DEPENDS + MT.FOES_AND_ALLY + MT.OPPONENTS_FIELD + MT.USER) == 0
  local pp = mon and mon.pp and tonumber(mon.pp[slot])
  if pp ~= nil and pp == 0 then
    can = false
  elseif band(tt, MT.USER + MT.USER_OR_SELECTED) == 0 and count_except_active(st, id) <= 1 then
    -- pokefirered/src/pokemon.c:2686
    cursor = absent(st, opposingLeft) and (opposingLeft + 2) or opposingLeft
    can = false
  end
  if not can then return false, cursor, cursor end
  local start
  if band(tt, MT.USER + MT.USER_OR_SELECTED) ~= 0 then
    start = id
  elseif absent(st, opposingLeft) then
    start = opposingLeft + 2
  else
    start = opposingLeft
  end
  return true, cursor, start
end

-- pokefirered/src/battle_main.c:2091
local function start_bounce(kind, id, delta, amp)
  local t = Ui._bounce[kind]
  if t[id] then return end
  t[id] = { idx = (kind == "hb") and 128 or 192, delta = delta, amp = amp, y = 0, fresh = true }
end

-- pokefirered/src/battle_main.c:2132
local function end_bounce(kind, id)
  Ui._bounce[kind][id] = nil
end

local function end_all_bounces()
  Ui._bounce = { hb = {}, mon = {} }
end

-- pokefirered/src/trig.c:4
local function sin_q8(idx, amp)
  local v = math.floor(math.sin((idx % 256) * math.pi / 128) * 256 + 0.5)
  return math.floor(v * amp / 256)
end

-- pokefirered/src/battle_main.c:2159
local function tick_bounces()
  for _, kind in ipairs({ "hb", "mon" }) do
    for _, bo in pairs(Ui._bounce[kind]) do
      if bo.fresh then
        bo.fresh = false
        bo.y = 0
      else
        bo.y = sin_q8(bo.idx, bo.amp) + bo.amp
        bo.idx = (bo.idx + bo.delta) % 256
      end
    end
  end
end

function Ui.bounceOffset(kind, id)
  local bo = Ui._bounce[kind] and Ui._bounce[kind][id]
  return bo and bo.y or 0
end

local PREVIEW_ALL = { [114] = true, [201] = true, [195] = true, [240] = true, [241] = true, [258] = true, [300] = true, [346] = true }
local PREVIEW_ALLIES = { [219] = true, [115] = true, [113] = true, [54] = true, [215] = true, [312] = true }
local MOVE_HELPING_HAND = 270

-- pokefirered/src/battle_controller_player.c:2889
local function preview_targets(st, id, slot)
  local b = active_battler(st)
  local mv = b and b.mon and b.mon.moves and b.mon.moves[slot]
  local tt = move_target_type(b, mv)
  local num = move_num(mv)
  local partner = (id + 2) % 4
  if tt == MT.SELECTED or tt == MT.DEPENDS or tt == MT.USER_OR_SELECTED or tt == MT.RANDOM then
    return { [0] = true, [1] = true, [2] = true, [3] = true }, 0
  elseif tt == MT.BOTH or tt == MT.OPPONENTS_FIELD then
    return { [1] = true, [3] = true }, 8
  elseif tt == MT.USER then
    if PREVIEW_ALL[num] then return { [0] = true, [1] = true, [2] = true, [3] = true }, 8 end
    if PREVIEW_ALLIES[num] then return { [0] = true, [2] = true }, 8 end
    if num == MOVE_HELPING_HAND then return { [partner] = true }, 8 end
    return { [id] = true }, 8
  elseif tt == MT.FOES_AND_ALLY then
    return { [1] = true, [partner] = true, [3] = true }, 8
  end
  return {}, 0
end

local ALL_BATTLERS = { [0] = true, [1] = true, [2] = true, [3] = true }

local function fade_state()
  local f = Ui._preview
  if not f then
    f = { active = false, objY = {}, objToggle = false, mask = {}, y = 0, target = 0,
      delay = 0, delayCounter = 0, finishing = false, finCounter = 0 }
    Ui._preview = f
  end
  return f
end

-- pokefirered/src/palette.c:393
local function fade_update(f)
  if not f.active then return end
  if f.finishing then
    -- pokefirered/src/palette.c:757
    if f.finCounter == 4 then
      f.active, f.finishing, f.finCounter = false, false, 0
    else
      f.finCounter = f.finCounter + 1
    end
    return
  end
  if not f.objToggle then
    if f.delayCounter < f.delay then
      f.delayCounter = f.delayCounter + 1
      return
    end
    f.delayCounter = 0
  else
    for id in pairs(f.mask) do f.objY[id] = f.y end
  end
  f.objToggle = not f.objToggle
  if not f.objToggle then
    if f.y == f.target then
      f.mask = {}
      f.finishing = true
    elseif f.y > f.target then
      f.y = math.max(f.target, f.y - 2)
    else
      f.y = math.min(f.target, f.y + 2)
    end
  end
end

-- pokefirered/src/palette.c:151
local function fade_begin(mask, delay, startY, targetY)
  local f = fade_state()
  if f.active then return false end
  f.mask, f.delay, f.delayCounter = mask, delay, delay
  f.y, f.target = startY, targetY
  f.active = true
  fade_update(f)
  return true
end

-- pokefirered/src/palette.c:349
local function fade_reset_clear()
  local f = fade_state()
  f.active, f.finishing, f.finCounter, f.delayCounter, f.y, f.target = false, false, 0, 0, 0, 0
  fade_begin(ALL_BATTLERS, 0, 0, 0)
end

local function tick_preview()
  if not is_double() then return end
  local f = fade_state()
  if Ui._mode == "moves" then
    -- pokefirered/src/battle_controller_player.c:442
    local mask, y = preview_targets(Ui._st, Ui._active or 0, Ui._moveIndex)
    fade_begin(mask, 8, y, 0)
  end
  fade_update(f)
end

function Ui.previewCoeff(id)
  local f = Ui._preview
  return (f and f.objY[id]) or 0
end

-- pokefirered/src/battle_main.c:2019
local function blink_start(t)
  t.blinkCounter = 8
  t.hidden = false
end

local function tick_target()
  local t = Ui._target
  if not t then return end
  t.blinkCounter = (t.blinkCounter or 8) - 1
  if t.blinkCounter <= 0 then
    t.hidden = not t.hidden
    t.blinkCounter = 8
  end
end

function Ui.targetHidden(id)
  local t = Ui._target
  return t ~= nil and t.cursor == id and t.hidden == true
end

function Ui.targetCursor()
  return Ui._target and Ui._target.cursor or nil
end

function Ui.tick()
  local m = Ui._mode
  if m == "menu" or m == "moves" or m == "target" or m == "selmsg" then
    local id = Ui._active or 0
    if m == "menu" then
      -- pokefirered/src/battle_controller_player.c:223
      start_bounce("hb", id, 7, 1)
      start_bounce("mon", id, 7, 1)
    elseif m == "target" and Ui._target then
      -- pokefirered/src/battle_controller_player.c:326
      local cur = Ui._target.cursor
      start_bounce("hb", cur, 15, 1)
      for i = 0, 3 do
        if i ~= cur then end_bounce("hb", i) end
      end
    end
    tick_bounces()
    tick_target()
    if Ui._st and Ui._st.oldManTutorial and Ui._mode == "menu" and not Ui._headless then
      -- pokefirered/src/battle_controller_oak_old_man.c: SimulateInputChooseAction
      if Ui._oldManSubstate == 0 then
        Ui._oldManTimer = (Ui._oldManTimer or 0) + 1
        if Ui._oldManTimer >= 64 then
          play_select()
          Ui._menuIndex = 2 -- BAG
          Ui._oldManTimer = 0
          Ui._oldManSubstate = 1
        end
      elseif Ui._oldManSubstate == 1 then
        Ui._oldManTimer = (Ui._oldManTimer or 0) + 1
        if Ui._oldManTimer >= 64 then
          play_select()
          Ui._oldManSubstate = nil
          Ui._oldManTimer = nil
          open_old_man_bag()
        end
      end
    end
    if Ui._wally and Ui._st and (m == "menu" or m == "moves") and not Ui._headless then
      require("src.core.game3.battle.tutorial_wally").menuStep(Ui, Ui._st, play_select)
    end
  elseif m ~= "bag" and m ~= "party" then
    end_all_bounces()
  end
  tick_preview()
end

local function finish_move_choice(id, slot, target)
  local err = Commands.selectionError(Ui._st, slot, id)
  if err then
    -- pokefirered/src/battle_main.c:3277
    Ui._selCmd = nil
    Ui._selReturn = "moves"
    Ui._mode = "selmsg"
    Ui.push(err)
    return
  end
  Ui._pendingCommand = Commands.playerAction(Ui._st, 1, slot, id, target)
  Ui._mode = "none"
  end_all_bounces()
end

local function enter_target_mode(id, slot, start, cb)
  Ui._target = { battler = id, slot = slot, cursor = start, cb = cb }
  blink_start(Ui._target)
  Ui._mode = "target"
end

-- pokefirered/src/battle_controller_player.c:493
function Ui.chooseTarget(st, battlerId, moveSlot, cb)
  if st then Ui._st = st end
  local id = tonumber(battlerId) or 0
  Ui._active = id
  local needs, target, start = Ui.targetSelection(Ui._st, id, moveSlot)
  if not needs then
    if cb then cb(target) end
    return false
  end
  Ui._moveIndex = moveSlot
  enter_target_mode(id, moveSlot, start, cb or false)
  return true
end

-- pokefirered/src/battle_controller_player.c:355
local function cycle_target(dir)
  local t = Ui._target
  local st = Ui._st
  local b = active_battler(st)
  local mv = b and b.mon and b.mon.moves and b.mon.moves[t.slot]
  local def = mv and Moves.get(mv)
  local userOrSel = band(def and def.target, MT.USER_OR_SELECTED) ~= 0
  local pos = 1
  for i = 1, 4 do
    if TARGET_IDENTITIES[i] == t.cursor then pos = i break end
  end
  for _ = 1, 8 do
    pos = pos + dir
    if pos < 1 then pos = 4 elseif pos > 4 then pos = 1 end
    local cand = TARGET_IDENTITIES[pos]
    local ok
    if cand % 2 == 0 then
      ok = (cand ~= t.battler) or userOrSel
    else
      ok = true
    end
    if absent(st, cand) then ok = false end
    if ok then
      t.cursor = cand
      break
    end
  end
  blink_start(t)
end

local function handle_target_input(input)
  local t = Ui._target
  if not t then
    Ui._mode = "moves"
    return true
  end
  if input:wasPressed("a") then
    play_select()
    local cur, cb, id, slot = t.cursor, t.cb, t.battler, t.slot
    Ui._target = nil
    end_bounce("hb", cur)
    if cb then
      Ui._mode = "none"
      cb(cur)
    else
      finish_move_choice(id, slot, cur)
    end
    return true
  elseif input:wasPressed("b") then
    play_select()
    local cur, cb, id = t.cursor, t.cb, t.battler
    Ui._target = nil
    -- pokefirered/src/battle_controller_player.c:346
    start_bounce("hb", id, 7, 1)
    start_bounce("mon", id, 7, 1)
    end_bounce("hb", cur)
    if cb then
      Ui._mode = "none"
      cb(nil)
    else
      Ui._mode = "moves"
    end
    return true
  elseif input:wasPressed("left") or input:wasPressed("up") then
    play_select()
    cycle_target(-1)
    return true
  elseif input:wasPressed("right") or input:wasPressed("down") then
    play_select()
    cycle_target(1)
    return true
  end
  return true
end

local function handle_double_input(input)
  local st = Ui._st
  local id = Ui._active or 0
  if Ui._mode == "target" then
    return handle_target_input(input)
  end
  if Ui._mode == "menu" then
    -- pokefirered/src/battle_controller_player.c:219
    local c = (Ui._menuIndex or 1) - 1
    local nc = c
    if input:wasPressed("a") then
      play_select()
      Ui._actionCursor[id] = Ui._menuIndex
      if st and st.safari then
        -- pokefirered/src/battle_controller_safari.c:162
        Ui._pendingCommand = Commands.playerAction(st, Ui._menuIndex, nil, id)
        Ui._mode = "none"
        end_all_bounces()
        return true
      end
      local kind = Commands.MENU[Ui._menuIndex]
      if kind == "FIGHT" then
        local act, msg = Commands.fightShortcut(st, id)
        if act and msg then
          Ui._selCmd = act
          Ui._mode = "selmsg"
          Ui.push(msg)
        elseif act then
          Ui._pendingCommand = act
          Ui._mode = "none"
          end_all_bounces()
        else
          open_move_menu()
        end
      elseif kind == "BAG" then
        open_battle_bag()
      elseif kind == "POKEMON" or kind == "POKéMON" then
        open_battle_party()
      else
        local Engine = package.loaded["src.core.game3.battle.engine"]
        local BattleMod = package.loaded["src.core.game3.battle"]
        local ad = BattleMod and BattleMod._adapter
        local canRun, why = true, nil
        if Engine and Engine.canRun and ad and st then
          canRun, why = Engine.canRun(st, ad, active_battler(st))
        end
        if not canRun and why then
          Ui._selCmd = nil
          Ui._selReturn = "menu"
          Ui._mode = "selmsg"
          Ui.push(why)
          -- pokefirered/src/battle_controller_oak_old_man.c:1782
          Oak.say(st, "noRunning")
        elseif st and (st.link or is_frontier_forfeit(st)) then
          local act = Commands.playerAction(st, Ui._menuIndex, nil, id)
          if is_frontier_forfeit(st) then act.forfeit = true end
          confirm_link_forfeit(act)
        else
          Ui._pendingCommand = Commands.playerAction(st, Ui._menuIndex, nil, id)
          Ui._mode = "none"
          end_all_bounces()
        end
      end
      return true
    elseif input:wasPressed("left") then
      if c % 2 == 1 then nc = c - 1 end
    elseif input:wasPressed("right") then
      if c % 2 == 0 then nc = c + 1 end
    elseif input:wasPressed("up") then
      if c >= 2 then nc = c - 2 end
    elseif input:wasPressed("down") then
      if c < 2 then nc = c + 2 end
    elseif input:wasPressed("b") then
      -- pokefirered/src/battle_controller_player.c:286
      if id == 2 and not (st.absent and st.absent[0]) and not st.multi then
        local pa = Ui._partnerAction
        local refund = nil
        if pa and pa.kind == "bag" then
          local item = tonumber(pa.itemId or pa.item)
          if item and item <= ITEM_PREMIER_BALL then
            refund = item
          else
            return true
          end
        end
        play_select()
        Ui._pendingCommand = { kind = "cancel_partner", battler = id, refundItem = refund }
        Ui._mode = "none"
        end_all_bounces()
      end
      return true
    elseif input:wasPressed("start") then
      -- pokefirered/src/battle_controller_player.c:306
      local Healthbox = require("src.core.game3.battle.healthbox")
      Healthbox.swapHpBarsWithHpText(st)
      return true
    end
    if nc ~= c then
      play_select()
      Ui._menuIndex = nc + 1
      Ui._actionCursor[id] = Ui._menuIndex
    end
    return true
  elseif Ui._mode == "bag" or Ui._mode == "party" then
    return true
  elseif Ui._mode == "moves" then
    local b = active_battler(st)
    if move_swap_input(input, st, b, id) then return true end
    local n = move_count(b and b.mon)
    local c = (Ui._moveIndex or 1) - 1
    local nc = c
    -- pokefirered/src/battle_controller_player.c:511
    if not Ui.moveGridNavigation() then
      nc = linear_nav(c + 1, input, n) - 1
    elseif input:wasPressed("left") then
      if c % 2 == 1 then nc = c - 1 end
    elseif input:wasPressed("right") then
      if c % 2 == 0 and c + 1 < n then nc = c + 1 end
    elseif input:wasPressed("up") then
      if c >= 2 then nc = c - 2 end
    elseif input:wasPressed("down") then
      if c < 2 and c + 2 < n then nc = c + 2 end
    end
    local idx, moved = nc + 1, nc ~= c
    if moved then
      Ui._moveIndex = idx
      Ui._moveCursor[id] = idx
      play_select()
      -- pokefirered/src/battle_controller_player.c:521
      fade_begin(ALL_BATTLERS, 0, 0, 0)
      return true
    end
    if input:wasPressed("a") then
      play_select()
      local slot = Ui._moveIndex
      local needs, target, start = Ui.targetSelection(st, id, slot)
      fade_reset_clear()
      if needs then
        enter_target_mode(id, slot, start, false)
      else
        finish_move_choice(id, slot, target)
      end
      return true
    elseif input:wasPressed("b") then
      play_select()
      fade_reset_clear()
      Ui._mode = "menu"
      return true
    end
  end
  return false
end

function Ui.handleInput(input)
  if not input then return false end
  Ui.tick()

  -- Learn-move / evo YES-NO and forget list
  if Choice and Choice.active then
    if input:wasPressed("up") then
      Choice.move(-1)
      return true
    elseif input:wasPressed("down") then
      Choice.move(1)
      return true
    elseif input:wasPressed("a") then
      Choice.confirm()
      return true
    elseif input:wasPressed("b") then
      Choice.cancel()
      return true
    end
    return true
  end

  if not Ui.waitingForCommand() then return false end
  if Ui._st and Ui._st.oldManTutorial then
    -- Old Man tutorial script controls the actions automatically
    return true
  end
  if Ui._wally then return true end
  if is_double() then return handle_double_input(input) end
  if Ui._mode == "menu" then
    local idx, moved = grid_nav(Ui._menuIndex, input, 4)
    if moved then
      Ui._menuIndex = idx
      Ui._actionCursor[Ui._active] = idx
      play_select()
      return true
    end
    if input:wasPressed("a") then
      play_select()
      Ui._actionCursor[Ui._active] = Ui._menuIndex
      if Ui._st and Ui._st.safari then
        -- pokefirered/src/battle_controller_safari.c:162
        local act = Commands.playerAction(Ui._st, Ui._menuIndex, nil)
        -- pokeruby/src/battle_main.c:4362
        local Runtime = package.loaded["src.core.game3.runtime"]
        local session = Ui._session or (Runtime and Runtime.getSession and Runtime.getSession())
        if act.action == "ball" and require("src.ui.game3.bag_menu").partyAndStorageFull(session) then
          Ui._selCmd = nil
          Ui._selReturn = "menu"
          Ui._mode = "selmsg"
          Ui.push(BattleText.get("STRINGID_BOXISFULL"))
          return true
        end
        Ui._pendingCommand = act
        Ui._mode = "none"
        return true
      end
      local kind = Commands.MENU[Ui._menuIndex]
      if kind == "FIGHT" then
        local act, msg = Commands.fightShortcut(Ui._st)
        if act and msg then
          Ui._selCmd = act
          Ui._mode = "selmsg"
          Ui.push(msg)
        elseif act then
          Ui._pendingCommand = act
          Ui._mode = "none"
        else
          open_move_menu()
        end
      elseif kind == "BAG" then
        open_battle_bag()
      elseif kind == "POKEMON" or kind == "POKéMON" then
        open_battle_party()
      else
        -- pokefirered/src/battle_main.c:3246
        local Engine = package.loaded["src.core.game3.battle.engine"]
        local BattleMod = package.loaded["src.core.game3.battle"]
        local ad = BattleMod and BattleMod._adapter
        local canRun, why = true, nil
        if Engine and Engine.canRun and ad and Ui._st then
          canRun, why = Engine.canRun(Ui._st, ad, Ui._st.player)
        end
        if not canRun and why then
          Ui._selCmd = nil
          Ui._selReturn = "menu"
          Ui._mode = "selmsg"
          Ui.push(why)
          -- pokefirered/src/battle_controller_oak_old_man.c:1782
          Oak.say(Ui._st, "noRunning")
        elseif Ui._st and (Ui._st.link or is_frontier_forfeit(Ui._st)) then
          local act = Commands.playerAction(Ui._st, Ui._menuIndex, nil)
          if is_frontier_forfeit(Ui._st) then act.forfeit = true end
          confirm_link_forfeit(act)
        else
          Ui._pendingCommand = Commands.playerAction(Ui._st, Ui._menuIndex, nil)
          Ui._mode = "none"
        end
      end
      return true
    elseif input:wasPressed("b") then
      return true
    end
  elseif Ui._mode == "bag" or Ui._mode == "party" then
    -- Input owned by BagMenu / PartyMenu via Battle.update
    return true
  elseif Ui._mode == "moves" then
    if move_swap_input(input, Ui._st, Ui._st and Ui._st.player, nil) then return true end
    -- pokefirered/src/battle_controller_player.c:526
    local navigate = Ui.moveGridNavigation() and grid_nav or linear_nav
    local idx, moved = navigate(Ui._moveIndex, input, move_count(Ui._st and Ui._st.player and Ui._st.player.mon))
    if moved then
      Ui._moveIndex = idx
      play_select()
      return true
    end
    if input:wasPressed("a") then
      play_select()
      -- pokefirered/src/battle_main.c:3277
      local err = Commands.selectionError(Ui._st, Ui._moveIndex)
      if err then
        Ui._selCmd = nil
        Ui._mode = "selmsg"
        Ui.push(err)
        return true
      end
      Ui._pendingCommand = Commands.playerAction(Ui._st, 1, Ui._moveIndex)
      Ui._mode = "none"
      return true
    elseif input:wasPressed("b") then
      play_select()
      Ui._mode = "menu"
      return true
    end
  end
  return false
end

local function draw_menu_text(text, x, y, opts)
  opts = opts or {}
  FrlgFont.draw(tostring(text or ""), x, y, {
    small = opts.small ~= nil and opts.small or false,
    colors = opts.colors or FrlgFont.COLOR.NORMAL,
  })
end

local PP_STATE_TO_COLOR_INDEX = {
  [0] = 1,
  [1] = 2,
  [2] = 3,
  [3] = 0,
}

function Ui.moveTypeOf(mon, slot, def)
  local t = mon and mon.moveTypes and mon.moveTypes[slot]
  if t ~= nil then return t end
  return def.type
end

function Ui.ppColorState(currentPp, maxPp)
  currentPp = tonumber(currentPp) or 0
  maxPp = tonumber(maxPp) or 0
  if maxPp == currentPp then return 3 end
  if maxPp <= 2 then
    if currentPp > 1 then return 3 end
    return 2 - currentPp
  elseif maxPp <= 7 then
    if currentPp > 2 then return 3 end
    return 2 - currentPp
  end
  if currentPp == 0 then return 2 end
  if currentPp <= math.floor(maxPp / 4) then return 1 end
  if currentPp > math.floor(maxPp / 2) then return 3 end
  return 0
end

function Ui.ppColorIndex(currentPp, maxPp)
  return PP_STATE_TO_COLOR_INDEX[Ui.ppColorState(currentPp, maxPp)]
end

local function pp_text_colors(currentPp, maxPp)
  local manifest = SummaryChrome.manifest and SummaryChrome.manifest()
  local rows = manifest and manifest.moveTextColors
  local row = rows and rows[Ui.ppColorIndex(currentPp, maxPp)]
  if not row then return FrlgFont.COLOR.NORMAL end
  local function rgb(c)
    return { (c[1] or 0) / 255, (c[2] or 0) / 255, (c[3] or 0) / 255, 1 }
  end
  return { fg = rgb(row.fg), shadow = rgb(row.shadow), bg = FrlgFont.STDPAL[0] }
end

local function draw_prompt_text(text, x, y)
  FrlgFont.draw(tostring(text or ""), x, y, {
    colors = FrlgFont.COLOR.WHITE,
  })
end

local GRAY_SHADER_SRC = [[
vec4 effect(vec4 color, Image tex, vec2 tc, vec2 sc) {
  vec4 c = Texel(tex, tc) * color;
  vec3 c5 = floor(c.rgb * 31.0 + 0.5);
  float g = floor((c5.r + c5.g + c5.b) / 3.0);
  return vec4(vec3(g / 31.0), c.a);
}
]]
local grayShader = nil

-- pokefirered/src/battle_anim_mons.c:1287
local function set_gray_shader()
  if grayShader == nil then
    local ok, sh = pcall(love.graphics.newShader, GRAY_SHADER_SRC)
    grayShader = ok and sh or false
  end
  if not grayShader then return false end
  love.graphics.setShader(grayShader)
  return true
end

local STAT_MASK_SRC = [[
extern Image maskTex;
extern vec2 origin;
extern vec2 size;
extern vec2 scroll;
extern float flip;
extern float eva;
extern float darken;
vec4 effect(vec4 color, Image tex, vec2 tc, vec2 sc) {
  vec4 m = Texel(tex, tc);
  if (m.a < 0.01) discard;
  vec2 t = tc;
  if (flip > 0.5) t.x = 1.0 - t.x;
  vec2 pos = floor(origin + t * size);
  vec4 k = Texel(maskTex, (pos + scroll + vec2(0.5)) / 256.0);
  if (k.a < 0.01) discard;
  if (darken > 0.5) return vec4(0.0, 0.0, 0.0, eva);
  return vec4(k.rgb, eva);
}
]]
local statMaskShader = nil

-- pokefirered/src/battle_anim_utility_funcs.c:526
local function draw_stat_mask(pres, img, cx, cy, sx, sy)
  local sm = pres and pres.statMask
  if not (sm and (tonumber(sm.eva) or 0) > 0) then return end
  local Anim = require("src.core.game3.battle.anim")
  local vm = Anim.vm and Anim.vm()
  if not (vm and vm.active) then return end
  local mask = Anim.statMaskImage(sm.tilemap, sm.pal)
  if not mask then return end
  if statMaskShader == nil then
    local ok, sh = pcall(love.graphics.newShader, STAT_MASK_SRC)
    statMaskShader = ok and sh or false
  end
  if not statMaskShader then return end
  local iw, ih = img:getDimensions()
  local w, h = iw * math.abs(sx), ih * math.abs(sy)
  local ok = pcall(function()
    statMaskShader:send("maskTex", mask)
    statMaskShader:send("origin", { cx - 32 * math.abs(sx), cy - 32 * math.abs(sy) })
    statMaskShader:send("size", { w, h })
    statMaskShader:send("scroll", { tonumber(sm.x) or 0, tonumber(sm.y) or 0 })
    statMaskShader:send("flip", sx < 0 and 1 or 0)
    statMaskShader:send("eva", math.min(1, (tonumber(sm.eva) or 0) / 16))
    statMaskShader:send("darken", 0)
  end)
  if not ok then return end
  local eva = math.min(16, tonumber(sm.eva) or 0)
  local evb = sm.evb and math.min(16, tonumber(sm.evb) or 0) or (16 - eva)
  love.graphics.setShader(statMaskShader)
  love.graphics.setColor(1, 1, 1, 1)
  if eva + evb ~= 16 then
    -- pokefirered/src/battle_anim_utility_funcs.c:306
    pcall(function()
      statMaskShader:send("darken", 1)
      statMaskShader:send("eva", 1 - evb / 16)
    end)
    love.graphics.draw(img, cx, cy, 0, sx, sy, 32, 32)
    pcall(function()
      statMaskShader:send("darken", 0)
      statMaskShader:send("eva", eva / 16)
    end)
    love.graphics.setBlendMode("add", "alphamultiply")
    love.graphics.draw(img, cx, cy, 0, sx, sy, 32, 32)
    love.graphics.setBlendMode("alpha", "alphamultiply")
  else
    love.graphics.draw(img, cx, cy, 0, sx, sy, 32, 32)
  end
  love.graphics.setShader()
end

local MOSAIC_SRC = [[
extern vec2 texSize;
extern float block;
vec4 effect(vec4 color, Image tex, vec2 tc, vec2 sc) {
  vec2 px = floor(tc * texSize / block) * block;
  return Texel(tex, (px + vec2(0.5)) / texSize) * color;
}
]]
local mosaicShader = nil

-- pokefirered/src/battle_anim_effects_3.c:2223
local function set_mosaic_shader(img, level)
  if mosaicShader == nil then
    local ok, sh = pcall(love.graphics.newShader, MOSAIC_SRC)
    mosaicShader = ok and sh or false
  end
  if not mosaicShader then return false end
  local iw, ih = img:getDimensions()
  local ok = pcall(function()
    mosaicShader:send("texSize", { iw, ih })
    mosaicShader:send("block", (tonumber(level) or 0) + 1)
  end)
  if not ok then return false end
  love.graphics.setShader(mosaicShader)
  return true
end

local AFFINE_SRC = [[
extern float m;
extern vec3 off;
vec4 effect(vec4 color, Image tex, vec2 tc, vec2 sc) {
  vec4 c = Texel(tex, tc) * color;
  return vec4(clamp(c.rgb * m + off, 0.0, 1.0), c.a);
}
]]
local affineShader = nil

-- pokefirered/src/palette.c:471
local function set_affine_shader(st)
  if type(st) ~= "table" then return false end
  if affineShader == nil then
    local ok, sh = pcall(love.graphics.newShader, AFFINE_SRC)
    affineShader = ok and sh or false
  end
  if not affineShader then return false end
  local ok = pcall(function()
    affineShader:send("m", tonumber(st.m) or 1)
    affineShader:send("off", { tonumber(st.r) or 0, tonumber(st.g) or 0, tonumber(st.b) or 0 })
  end)
  if not ok then return false end
  love.graphics.setShader(affineShader)
  return true
end

local rowQuads = {}
local function row_quad(iw, ih, r)
  local key = iw * 100000 + ih * 100 + r
  local q = rowQuads[key]
  if not q then
    q = love.graphics.newQuad(0, r, iw, 1, iw, ih)
    rowQuads[key] = q
  end
  return q
end

local faintQuads = {}
local function faint_quad(rows)
  local q = faintQuads[rows]
  if not q then
    q = love.graphics.newQuad(0, 0, 64, rows * 8, 64, 64)
    faintQuads[rows] = q
  end
  return q
end

local function bg_blend_params(bb)
  if type(bb) ~= "table" then return nil end
  local coeff = tonumber(bb.coeff) or 0
  if coeff <= 0 then return nil end
  local c = bb.color
  if type(c) == "number" then
    return coeff, c % 32, math.floor(c / 32) % 32, math.floor(c / 1024) % 32
  elseif type(c) == "table" then
    return coeff, (c[1] or 0) * 31, (c[2] or 0) * 31, (c[3] or 0) * 31
  end
  return coeff, 0, 0, 0
end

--- Draw mon pic at GetBattlerSpriteFinal_Y center (64×64 → TL = center−32).
-- Applies Anim present offsets / alpha / visibility / z (Dig/Fly hide).
function Ui.levelUpSpriteSnapshot(st, id)
  if not st or (id ~= 0 and id ~= 2) or (st.absent and st.absent[id]) then return nil end
  local b = id == 0 and st.player or (st.battlers and st.battlers[id])
  if not b then return nil end
  local key = st.double and id or "player"
  local pres = Anim.present(key)
  if pres and (pres.visible == false or pres.blinkHidden or pres.battlerInvisible or pres.invisible) then return nil end
  if st.double and Ui.targetHidden(id) then return nil end
  local shown = Anim.shownBattler(key, b) or b
  local sp = shown.species or (shown.mon and (shown.mon.species or shown.mon.speciesId))
  if shown.expTransform then
    sp = pres and pres.transformSpecies or (not (pres and pres.pendingTransform) and shown.expTransform.species) or sp
  end
  local base = st.double and ((Anim.coords and Anim.coords(st, id)) or PicCoords.battlerCoords(true, id)) or PLAYER_MON
  local form = tonumber(sp) == SPECIES_CASTFORM and castform_form(key, shown) or 0
  local x, y = battler_sprite_center(st.double and id or "player", sp, base, form, false)
  if pres and pres.substitute and Anim.substituteImage(key) then
    x, y = base.x, pres.substituteY or Anim.substituteY(key)
  end
  x = x + (pres and pres.ox or 0)
  y = y + (pres and pres.oy or 0) + Ui.bounceOffset("mon", id)
  return {x = x, y = y}
end

local function draw_mon_sprite(battler, base, back, id)
  if not battler then return end
  local side = back and "player" or "enemy"
  local key = id or side
  local pres = Anim.present(key)
  if pres and (pres.visible == false or pres.blinkHidden or pres.battlerInvisible or pres.invisible) then return end
  if id and Ui.targetHidden(id) then return end
  battler = Anim.shownBattler(key, battler) or battler

  local sp = battler.species
  if not sp and battler.mon and Pokemon.speciesOf then
    sp = Pokemon.speciesOf(battler.mon)
  elseif not sp and battler.mon then
    sp = battler.mon.species or battler.mon.speciesId
  end
  local tf = nil
  if battler.expTransform then
    tf = pres and pres.transformSpecies
    if not tf and not (pres and pres.pendingTransform) then tf = battler.expTransform.species end
  end
  if tf then sp = tf end
  local ghost = shows_ghost(side, Ui._st)
  local form = (tonumber(sp) == SPECIES_CASTFORM) and castform_form(side, battler) or 0
  local cx, cy = battler_sprite_center(id or side, sp, base, form, ghost)
  if pres then
    cx = cx + (pres.ox or 0)
    cy = cy + (pres.oy or 0)
  end
  cy = cy + Ui.bounceOffset("mon", id or (back and 0 or 1))
  local scale = (pres and pres.scale) or 1
  local darken = (pres and pres.darken) or 0
  local entry
  local dollImg = pres and pres.substitute and Anim.substituteImage(key)
  if dollImg then
    -- pokefirered/src/battle_gfx_sfx_util.c:794
    entry = { image = dollImg }
    cx = base.x + (pres.ox or 0)
    cy = (pres.substituteY or Anim.substituteY(key)) + (pres.oy or 0)
  end
  if not entry and ghost and Pokemon.ghostPic then
    entry = Pokemon.ghostPic()
  end
  local picSp, shiny, personality, mon = pic_args(battler, sp)
  if not entry then
    -- pokefirered/src/battle_gfx_sfx_util.c:341, :390
    entry = Ui.sidePic(back, Ui.ignoreDeoxysForm(side, id, tf ~= nil), picSp, form, shiny, personality, mon)
  end
  if not back and not ghost and not dollImg and pres and (tonumber(pres.monFrame) or 0) ~= 0 then
    -- pokeemerald/src/sprite.c:917
    entry = require("src.core.game3.mon_anim").framePic(picSp, pres.monFrame, shiny, "battle_anim", mon, form) or entry
  end
  if entry and entry.image then
    local a = (pres and pres.alpha) or 1
    local flash = pres and (pres.flash or 0) or 0
    local shade = 1 - darken * (1 - 8 / 255)
    if flash > 0 then
      love.graphics.setColor(1, 1, 1, a * (0.4 + 0.6 * ((flash % 2 == 0) and 1 or 0.3)))
    else
      love.graphics.setColor(shade, shade, shade, a)
    end
    local hFlip = (pres and pres.hFlip) and true or false
    local sx = (hFlip and -1 or 1) * scale * ((pres and pres.sx) or 1)
    local sy = scale * ((pres and pres.sy) or 1)
    local rot = (pres and pres.rotation) or 0
    local blended
    if id then
      blended = BallOpen.setBlendShader(BallOpen.monBlend(id))
      if not blended and id < 2 then blended = BallOpen.setBlendShader(BallOpen.monBlend(side)) end
    else
      blended = BallOpen.setBlendShader(BallOpen.monBlend(side))
    end
    if not blended and pres then
      if pres.palAffine then
        blended = set_affine_shader(pres.palAffine)
      elseif (tonumber(pres.mosaic) or 0) > 0 then
        blended = set_mosaic_shader(entry.image, pres.mosaic)
      elseif pres.grayscale then
        blended = set_gray_shader()
      elseif (tonumber(pres.blendCoeff) or 0) > 0 then
        local c = pres.blendColor or { 1, 1, 1 }
        blended = BallOpen.setBlendShader(pres.blendCoeff * 16, (c[1] or 0) * 31, (c[2] or 0) * 31, (c[3] or 0) * 31)
      end
    end
    if not blended and tf and not dollImg then
      -- pokefirered/src/battle_gfx_sfx_util.c:747
      blended = BallOpen.setBlendShader(6, 31, 31, 31)
    end
    if not blended and id then
      local pc = Ui.previewCoeff(id)
      -- pokefirered/src/battle_controller_player.c:2987
      if pc > 0 then blended = BallOpen.setBlendShader(pc, 31, 31, 31) end
    end
    if pres and type(pres.hShift) == "table" and rot == 0 and sy == 1 then
      local img = entry.image
      local iw, ih = img:getDimensions()
      local top = math.floor(cy - 32 + 0.5)
      for r = 0, ih - 1 do
        local q = row_quad(iw, ih, r)
        local dx = tonumber(pres.hShift[top + r]) or 0
        love.graphics.draw(img, q, cx + dx, top + r, 0, sx, 1, 32, 0)
      end
    elseif pres and pres.faintRows then
      -- pokefirered/src/battle_main.c:2010
      if pres.faintRows > 0 then
        love.graphics.draw(entry.image, faint_quad(pres.faintRows), cx, cy, rot, sx, sy, 32, 32)
      end
    else
      love.graphics.draw(entry.image, cx, cy, rot, sx, sy, 32, 32)
    end
    if blended then love.graphics.setShader() end
    if pres and pres.statMask and not dollImg then draw_stat_mask(pres, entry.image, cx, cy, sx, sy) end
  else
    -- Placeholder silhouette so lunge/shake is visible before full pic extract.
    local a = (pres and pres.alpha) or 1
    local flash = pres and (pres.flash or 0) or 0
    if flash > 0 and flash % 2 == 0 then
      love.graphics.setColor(1, 1, 1, a)
    elseif back then
      love.graphics.setColor(0.35, 0.55, 0.95, a)
    else
      love.graphics.setColor(0.95, 0.45, 0.35, a)
    end
    local hw = 24 * scale
    local rot = (pres and pres.rotation) or 0
    local sx = (pres and pres.sx) or 1
    local sy = (pres and pres.sy) or 1
    if rot ~= 0 or sx ~= 1 or sy ~= 1 then
      love.graphics.push()
      love.graphics.translate(cx, cy)
      love.graphics.rotate(rot)
      love.graphics.scale(sx, sy)
      love.graphics.rectangle("fill", -hw, -hw, hw * 2, hw * 2)
      love.graphics.setColor(1, 1, 1, a * 0.9)
      love.graphics.rectangle("line", -hw, -hw, hw * 2, hw * 2)
      love.graphics.pop()
    else
      love.graphics.rectangle("fill", cx - hw, cy - hw, hw * 2, hw * 2)
      love.graphics.setColor(1, 1, 1, a * 0.9)
      love.graphics.rectangle("line", cx - hw, cy - hw, hw * 2, hw * 2)
    end
  end
end

-- src/battle_message.c:1282
local function menu_labels(key)
  Ui._menuLabels = Ui._menuLabels or {}
  if Ui._menuLabels[key] then return Ui._menuLabels[key] end
  local labels, buf = {}, {}
  local function flush()
    if #buf > 0 then
      local label = table.concat(buf)
      labels[#labels + 1] = Strings(label, key)
      buf = {}
    end
  end
  for _, seg in ipairs(RomText.ir(key)) do
    if seg.t == "text" then
      buf[#buf + 1] = seg.s
    elseif seg.t == "tag" and seg.tag then
      -- pokeemerald/src/battle_message.c:1276
      buf[#buf + 1] = seg.tag
    elseif seg.t == "nl" or (seg.t == "ext" and seg.cmd == 19) then
      flush()
    end
  end
  flush()
  Ui._menuLabels[key] = labels
  return labels
end

local function action_prompt(st, ab)
  local mode = (st and st.safari and "safari") or (st and st.oldManTutorial and "oldman")
    or (st and st.kinds and st.kinds.tutorial == "wally" and "wally") or "pkmn"
  local mon = ab and ab.mon
  local cached = Ui._promptFor
  if cached and cached.st == st and cached.mode == mode and cached.mon == mon and Ui._promptText then
    return Ui._promptText
  end
  local text
  if mode == "safari" then
    -- pokefirered/src/battle_controller_safari.c:446
    text = BattleText.get(require("src.core.game3.battle.profile").of(st).strings.safariPrompt,
      { playerName = st.playerName })
  elseif mode == "oldman" then
    -- pokefirered/src/battle_controller_oak_old_man.c:1825
    text = BattleText.get("gText_WhatWillOldManDo")
  elseif mode == "wally" then
    -- pokeemerald/src/battle_controller_wally.c:1214
    text = BattleText.get("gText_WhatWillWallyDo")
  else
    -- pokefirered/src/battle_controller_player.c:2422
    text = BattleText.get("gText_WhatWillPkmnDo", { active = ab, trainer = st and not st.wild })
  end
  Ui._promptFor = { st = st, mode = mode, mon = mon }
  Ui._promptText = text
  return text
end

local _fontProfile, _fontRow, _fontModule
local function battle_font()
  _fontProfile = _fontProfile or require("src.core.game3.profile")
  local P = _fontProfile.forSession(Ui._session)
  if P ~= _fontRow then
    _fontModule = require(P.font.module)
    _fontRow = P
  end
  return _fontModule
end

function Ui.drawMenuFrames(panelMode)
  BattleChrome.drawMenuFrames(panelMode)
end

local function c5to8(x)
  return (x * 8 + math.floor(x / 4)) / 255
end

local function bgr555_rgba(v)
  v = tonumber(v) or 0
  return { c5to8(v % 32), c5to8(math.floor(v / 32) % 32), c5to8(math.floor(v / 1024) % 32), 1 }
end

-- pokeemerald/src/battle_bg.c:748
local function rse_window_colors(fgIdx, shadowIdx)
  local pal = BattleChrome.manifest().windowTextPal or {}
  return {
    fg = bgr555_rgba(pal[(fgIdx or 13) + 1]),
    shadow = bgr555_rgba(pal[(shadowIdx or 15) + 1]),
    bg = { 0, 0, 0, 0 },
  }
end

-- The default (13, 15) window colours, rebuilt only when the manifest's
-- palette table changes.  Callers must not modify the returned table
-- (rse_pp_colors, which does, builds its own with rse_window_colors).
local _defaultWinColors, _defaultWinPal = nil, nil
local function rse_default_colors()
  local pal = BattleChrome.manifest().windowTextPal or nil
  if not _defaultWinColors or pal ~= _defaultWinPal then
    _defaultWinColors = rse_window_colors()
    _defaultWinPal = pal
  end
  return _defaultWinColors
end

-- pokeemerald/src/battle_message.c:3033
-- Memoized per PP state; an entry is reused only while both palette tables
-- are unchanged and the four raw words it was built from still match.
-- Callers treat the result as read-only.
local EMPTY = {}
local _ppColors = {}
local function rse_pp_colors(pp, maxPp)
  local manifest = BattleChrome.manifest()
  local pp2 = manifest.ppTextPal or nil
  local win = manifest.windowTextPal or nil
  local state = Ui.ppColorState(pp, maxPp)
  local fgV, shV = (pp2 or EMPTY)[state * 2 + 1], (pp2 or EMPTY)[state * 2 + 2]
  local winFg, winSh = (win or EMPTY)[14], (win or EMPTY)[16]
  local e = _ppColors[state]
  if not (e and e.pp2 == pp2 and e.win == win and e.fgV == fgV and e.shV == shV
      and e.winFg == winFg and e.winSh == winSh) then
    local c = rse_window_colors(13, 15)
    c.fg = bgr555_rgba(fgV)
    c.shadow = bgr555_rgba(shV)
    e = { pp2 = pp2, win = win, fgV = fgV, shV = shV, winFg = winFg, winSh = winSh, colors = c }
    _ppColors[state] = e
  end
  return e.colors
end

local function rse_text(win, text, dx, opts)
  local x, y, _, narrow = BattleChrome.textOrigin(win)
  opts = opts or {}
  local F = battle_font()
  local useNarrow = opts.narrow == nil and narrow or opts.narrow
  F.draw(tostring(text or ""), x + (dx or 0), y, {
    font = useNarrow and "narrow" or nil,
    colors = opts.colors or rse_default_colors(),
  })
end

-- Fixed BGR555 constants (no palette input), built once.  Read-only.
local RS_MENU_COLORS = { fg = bgr555_rgba(0x2529), shadow = bgr555_rgba(0x675a), bg = { 0, 0, 0, 0 } }
local function rs_menu_colors()
  return RS_MENU_COLORS
end

-- pokeruby/src/battle_controller_player.c:597 (swap highlight), per base colours.
local _rsSwapHighlight = setmetatable({}, { __mode = "k" })
local function rs_swap_highlight(colors)
  local e = _rsSwapHighlight[colors]
  if not e or e.shadow ~= colors.shadow or e.bg ~= colors.bg then
    e = { shadow = colors.shadow, bg = colors.bg,
      colors = { fg = bgr555_rgba(0x7fe0), shadow = colors.shadow, bg = colors.bg } }
    _rsSwapHighlight[colors] = e
  end
  return e.colors
end

-- pokeruby/src/battle_controller_player.c:2603
local function draw_action_menu_rs(st)
  local ab = st and (is_double(st) and active_battler(st) or st.player)
  local labels = menu_labels((st and st.safari) and "gText_SafariZoneMenu" or "gText_BattleMenu")
  local F, colors = battle_font(), rs_menu_colors()
  F.draw(tostring(action_prompt(st, ab) or ""), 16, 120, { colors = BattleChrome.textboxColors(1, 8) })
  local c = Ui._menuIndex - 1
  require("src.ui.game3.rs.menu_cursor").draw(144 + 46 * (c % 2), 120 + 16 * math.floor(c / 2), 42)
  for i = 1, 4 do
    local cc, rr = (i - 1) % 2, math.floor((i - 1) / 2)
    F.draw(tostring(labels[i] or ""), 144 + 46 * cc, 120 + 16 * rr, { colors = colors })
  end
end

-- pokeemerald/src/battle_controller_player.c:1530
local function draw_action_menu_rse(st)
  local W = BattleChrome.WIN
  local ab = st and (is_double(st) and active_battler(st) or st.player)
  local labels = menu_labels((st and st.safari) and "gText_SafariZoneMenu" or "gText_BattleMenu")
  local px, py = BattleChrome.textOrigin(W.ACTION_PROMPT)
  battle_font().draw(tostring(action_prompt(st, ab) or ""), px, py, { colors = BattleChrome.textboxColors(1, 6) })
  local mx, my = BattleChrome.textOrigin(W.ACTION_MENU)
  local c = Ui._menuIndex - 1
  local col, row = c % 2, math.floor(c / 2)
  Window.cursorPx(8 * (7 * col + 16), my + 16 * row, { colors = rse_default_colors() })
  for i = 1, 4 do
    local cc, rr = (i - 1) % 2, math.floor((i - 1) / 2)
    battle_font().draw(tostring(labels[i] or ""), mx + 56 * cc, my + 16 * rr, { colors = rse_default_colors() })
  end
end

local SWAP_CLEAR = { 0, 0, 0, 0 }
local _swapCursor = setmetatable({}, { __mode = "k" })
-- Cached per base colour table + variant; refreshed if base's fields change.
local function swap_cursor_colors(variant, base)
  local e = _swapCursor[base]
  if not e then
    e = {}
    _swapCursor[base] = e
  end
  local c = e[variant]
  local fg = variant == 27 and base.fg or base.shadow
  if not c or c.fg ~= fg or c.bg ~= base.bg then
    c = { fg = fg, shadow = SWAP_CLEAR, bg = base.bg }
    e[variant] = c
  end
  return c
end

-- pokeemerald/src/battle_controller_player.c:608
local function draw_move_cursors(pos_of, base)
  local cur = Ui._moveIndex - 1
  local sw = Ui._swap
  local p = pos_of(cur)
  if not sw or sw.cursor == cur then
    Window.cursorPx(p[1], p[2], { colors = base })
    return
  end
  Window.cursorPx(p[1], p[2], { colors = swap_cursor_colors(29, base) })
  local q = pos_of(sw.cursor)
  Window.cursorPx(q[1], q[2], { colors = swap_cursor_colors(27, base) })
end

-- Position callback for draw_move_cursors; the result is consumed before the
-- next call, so one scratch table is reused.
local _rseCursorCy = 0
local _rseCursorPos = { 0, 0 }
local function rse_move_cursor_pos(c)
  _rseCursorPos[1] = 8 * (9 * (c % 2) + 1)
  _rseCursorPos[2] = _rseCursorCy + 16 * math.floor(c / 2)
  return _rseCursorPos
end

-- pokeruby/src/battle_controller_player.c:1580
local function draw_move_menu_rs(st)
  local ab = st and (is_double(st) and active_battler(st) or st.player)
  local mon = ab and ab.mon
  local F, colors = battle_font(), rs_menu_colors()
  local cursor = Ui._swap and Ui._swap.cursor or Ui._moveIndex - 1
  require("src.ui.game3.rs.menu_cursor").draw(8 + 80 * (cursor % 2), 120 + 16 * math.floor(cursor / 2), 72)
  for i = 1, 4 do
    local mv = mon and mon.moves and mon.moves[i]
    local label = mv and mv ~= 0 and mv ~= "" and Moves.displayName(mv) or "-"
    local labelColors = colors
    -- pokeruby/src/battle_controller_player.c:597
    if Ui._swap and i == Ui._moveIndex then
      labelColors = rs_swap_highlight(colors)
    end
    F.draw(label, 8 + 80 * ((i - 1) % 2), 120 + 16 * math.floor((i - 1) / 2), { colors = labelColors })
  end
  if Ui._swap then
    F.draw(RomText.plain("gText_BattleSwitchWhich"), 184, 120, { colors = colors })
    return
  end
  local slot = Ui._moveIndex
  local mv = mon and mon.moves and mon.moves[slot]
  if mv and mv ~= 0 and mv ~= "" then
    local def = Moves.get(mv)
    local pp = mon.pp and mon.pp[slot] or 0
    local maxPp = mon.maxPp and mon.maxPp[slot] or (def and def.pp) or pp
    F.draw(RomText.plain("gText_MoveInterfacePP"), 184, 120, { colors = colors })
    F.draw(string.char(0xfc, 0x11, 2, 0xfc, 0x14, 6) .. string.format("%2d/%2d", pp, maxPp),
      200, 120, { colors = colors })
    F.draw(Types.name(Ui.moveTypeOf(mon, slot, def)), 184, 136, { colors = colors })
  end
end

-- pokeemerald/src/battle_controller_player.c:1456
local function draw_move_menu_rse(st)
  local W = BattleChrome.WIN
  local ab = st and (is_double(st) and active_battler(st) or st.player)
  local mon = ab and ab.mon
  local _, cy = BattleChrome.textOrigin(W.MOVE_NAME_1)
  _rseCursorCy = cy
  draw_move_cursors(rse_move_cursor_pos, rse_default_colors())
  for i = 1, 4 do
    local mv = mon and mon.moves and mon.moves[i]
    local label = "-"
    if mv and mv ~= 0 and mv ~= "" then label = Moves.displayName(mv) end
    rse_text(W.MOVE_NAME_1 + i - 1, label)
  end
  if Ui._swap then
    rse_text(W.SWITCH_PROMPT, RomText.plain("gText_BattleSwitchWhich"))
    return
  end
  local slot = Ui._moveIndex
  local mv = mon and mon.moves and mon.moves[slot]
  if mv and mv ~= 0 and mv ~= "" then
    local def = Moves.get(mv)
    local pp = mon.pp and mon.pp[slot] or 0
    local maxPp = mon.maxPp and mon.maxPp[slot] or (def and def.pp) or pp
    -- pokeemerald/src/battle_controller_player.c:1473
    rse_text(W.PP, RomText.plain("gText_MoveInterfacePP"), 0, { colors = rse_pp_colors(pp, maxPp) })
    -- pokeemerald/src/battle_controller_player.c:1479
    rse_text(W.PP_REMAINING, string.format("%2d/%2d", pp, maxPp), 0, { colors = rse_pp_colors(pp, maxPp) })
    -- pokeemerald/src/battle_controller_player.c:1496
    local typeLabel = RomText.plain("gText_MoveInterfaceType")
    rse_text(W.MOVE_TYPE, typeLabel)
    local F = battle_font()
    local tw = F.measure(typeLabel, { font = "narrow" })
    rse_text(W.MOVE_TYPE, Types.name(Ui.moveTypeOf(mon, slot, def)), tw, { narrow = false })
  end
end

local function draw_action_menu(st)
  local L = BattleChrome.layout()
  if L == "rs" then return draw_action_menu_rs(st) end
  if L == "emerald" then return draw_action_menu_rse(st) end
  -- B_WIN_ACTION_PROMPT @ (1,15) after scroll → px (8,120); printer (2,2) → (10,122)
  -- B_WIN_ACTION_MENU @ (17,15) → (136,120); printer (0,2) → (136,122)
  -- ActionSelectionCreateCursorAt: tile (16+7*col, 35+row) → after scroll (128,120);
  -- cursor is a 1×2 BG pip whose ink lines up with printer y=2 text → draw at text Y.
  local ab = st and (is_double(st) and active_battler(st) or st.player)
  local labels = menu_labels((st and st.safari) and "gText_SafariZoneMenu" or "gText_BattleMenu")
  draw_prompt_text(action_prompt(st, ab), 10, 122)
  local positions = {
    { 136, 122 }, { 192, 122 },
    { 136, 138 }, { 192, 138 },
  }
  local c = Ui._menuIndex - 1
  local cursorPos = {
    { 128, 122 }, { 184, 122 },
    { 128, 138 }, { 184, 138 },
  }
  local cp = cursorPos[c + 1] or cursorPos[1]
  Window.cursorPx(cp[1], cp[2], { colors = FrlgFont.COLOR.NORMAL })
  for i, pos in ipairs(positions) do
    draw_menu_text(labels[i], pos[1], pos[2], { small = false, colors = FrlgFont.COLOR.NORMAL })
  end
end

local function draw_move_menu(st)
  local L = BattleChrome.layout()
  if L == "rs" then return draw_move_menu_rs(st) end
  if L == "emerald" then return draw_move_menu_rse(st) end
  local ab = st and (is_double(st) and active_battler(st) or st.player)
  local mon = ab and ab.mon
  local positions = {
    { 16, 122 }, { 88, 122 },
    { 16, 138 }, { 88, 138 },
  }
  local cursorPos = {
    { 8, 122 }, { 80, 122 },
    { 8, 138 }, { 80, 138 },
  }
  draw_move_cursors(function(c) return cursorPos[c + 1] or cursorPos[1] end, FrlgFont.COLOR.NORMAL)
  for i = 1, 4 do
    local mv = mon and mon.moves and mon.moves[i]
    -- pokefirered/src/data/text/move_names.h:2
    local label = "-"
    if mv and mv ~= 0 and mv ~= "" then
      label = Moves.displayName(mv)
    end
    draw_menu_text(label, positions[i][1], positions[i][2], { small = true, colors = FrlgFont.COLOR.NORMAL })
  end
  if Ui._swap then
    draw_menu_text(RomText.plain("gText_BattleSwitchWhich"), 168, 122,
      { small = false, colors = FrlgFont.COLOR.NORMAL })
    return
  end
  local slot = Ui._moveIndex
  local mv = mon and mon.moves and mon.moves[slot]
  if mv and mv ~= 0 and mv ~= "" then
    local def = Moves.get(mv)
    local pp = mon.pp and mon.pp[slot] or 0
    local maxPp = mon.maxPp and mon.maxPp[slot] or (def and def.pp) or pp
    local ppColors = pp_text_colors(pp, maxPp)
    -- pokefirered/src/battle_controller_player.c:1387
    draw_menu_text(RomText.plain("gText_MoveInterfacePP"), 168, 122,
      { small = true, colors = FrlgFont.COLOR.NORMAL })
    -- pokefirered/src/battle_controller_player.c:1402
    draw_menu_text(string.format("%2d/%2d", pp, maxPp), 202, 122, { small = false, colors = ppColors })
    -- pokefirered/src/battle_controller_player.c:1413
    draw_menu_text(RomText.plain("gText_MoveInterfaceType") .. Types.name(Ui.moveTypeOf(mon, slot, def)), 168, 138,
      { small = true, colors = FrlgFont.COLOR.NORMAL })
  end
end


local function draw_enemy_trainer(stage)
  if not stage or not stage.trainer then return end
  local TrainerPic = require("src.core.game3.trainer_pic")
  local te = stage.trainer.enemy
  if te and te.visible then
    -- pokefirered/src/battle_controller_link_opponent.c:1133
    local pics = { { te.pic2, te.x2 }, { te.picId, te.x or 176 } }
    for _, row in ipairs(pics) do
      local picId, x = row[1], row[2]
      if picId ~= nil and x ~= nil then
        local entry = TrainerPic.front(picId)
        if entry and entry.image then
          love.graphics.setColor(1, 1, 1, 1)
          love.graphics.draw(entry.image, x + (te.ox or 0) - 32, 40 + (te.oy or 0) - 32)
        end
      end
    end
  end
end

local function draw_player_trainer(stage)
  if not stage or not stage.trainer then return end
  local TrainerPic = require("src.core.game3.trainer_pic")
  local tp = stage.trainer.player
  if tp and tp.visible and tp.fronts then
    for _, row in ipairs(tp.fronts) do
      local entry = TrainerPic.front(row[1])
      if entry and entry.image then
        love.graphics.setColor(1, 1, 1, 1)
        -- pokeemerald/src/battle_controller_player.c:2335
        love.graphics.draw(entry.image, row[2] + (tp.ox or 0) + 32, 80 + (tp.oy or 0) - 32, 0, -1, 1)
      end
    end
  elseif tp and tp.visible then
    -- pokefirered/src/battle_controller_link_partner.c:1093
    local backs = { { tp.gender2, tp.x2 }, { tp.gender or 0, tp.x or 80 } }
    for _, row in ipairs(backs) do
      local gender, x = row[1], row[2]
      local entry = (gender ~= nil and x ~= nil) and TrainerPic.back(gender) or nil
      if entry and entry.image then
        local maxFrame = math.max(0, (entry.frames or 5) - 1)
        local frame = math.max(0, math.min(maxFrame, tonumber(tp.frame) or 0))
        local key = "back_" .. tostring(gender) .. "_" .. tostring(frame)
        Ui._trainerQuads = Ui._trainerQuads or {}
        if not Ui._trainerQuads[key] then
          local imgH = entry.h or (entry.frames and entry.frames * 64) or 320
          Ui._trainerQuads[key] = love.graphics.newQuad(0, frame * 64, 64, 64, entry.w or 64, imgH)
        end
        love.graphics.setColor(1, 1, 1, 1)
        love.graphics.draw(
          entry.image, Ui._trainerQuads[key],
          x + (tp.ox or 0) - 32, 80 + (tp.oy or 0) - 32)
      end
    end
  end
end

-- pokefirered/src/pokeball.c:59
function Ui.ballSheet()
  if Ui._ballSheet == nil then
    Ui._ballSheet = false
    local d = BallOpen.data()
    if d and d.ballSheet and love and love.image and love.graphics then
      local okE, Extract = pcall(require, "src.import.gba.extract_island1")
      local root = (okE and Extract and Extract.CACHE_ROOT or "data/generated/gba") .. "/" .. BallOpen.CACHE_SUB
      local okD, Dataset = pcall(require, "src.core.game3.dataset")
      local c = okD and Dataset and Dataset.cache and Dataset.cache()
      local rgba = c and c.read and c:read(root .. "/" .. d.ballSheet)
      local w, h = d.ballSheetW, d.ballSheetH
      if type(rgba) == "string" and w and h and #rgba >= w * h * 4 then
        local ok, id = pcall(love.image.newImageData, w, h, "rgba8", rgba)
        local okI, img = false, nil
        if ok and id then okI, img = pcall(love.graphics.newImage, id) end
        if okI and img then
          img:setFilter("nearest", "nearest")
          Ui._ballSheet = img
        end
      end
    end
  end
  return Ui._ballSheet or nil
end

function Ui.ballQuad(ballId, frame)
  local img = Ui.ballSheet()
  if not img then return nil end
  local id = math.floor(tonumber(ballId) or 0)
  if id < 0 or id > 11 then id = 0 end
  frame = math.max(0, math.min(2, math.floor(tonumber(frame) or 0)))
  Ui._ballQuads = Ui._ballQuads or {}
  local key = id * 3 + frame
  local q = Ui._ballQuads[key]
  if not q then
    local iw, ih = img:getDimensions()
    q = love.graphics.newQuad(id * 16, frame * 16, 16, 16, iw, ih)
    Ui._ballQuads[key] = q
  end
  return img, q, id
end

local function draw_ball_entry(ball)
  if not ball or not ball.visible then return end
  local bx = (ball.x or 0) + (ball.ox or 0)
  local by = (ball.y or 0) + (ball.oy or 0)
  local rot = tonumber(ball.rot) or 0
  local frame = math.max(0, math.min(2, tonumber(ball.frame) or 0))
  local darken = tonumber(ball.darken) or 0
  local flash = tonumber(ball.flash) or 0
  local shade = math.max(0, math.min(1, 1 - darken * (1 - 8 / 255)))

  local alpha = tonumber(ball.alpha) or 1
  if flash > 0 and flash % 2 == 0 then
    love.graphics.setColor(1, 1, 1, alpha)
  else
    love.graphics.setColor(shade, shade, shade, alpha)
  end

  local img, quad = Ui.ballQuad(ball.ballId, frame)
  if img then
    local blend = ball.blend
    local blended = blend and BallOpen.setBlendShader(blend.coeff, blend.r, blend.g, blend.b)
    love.graphics.draw(img, quad, bx, by, rot, 1, 1, 8, 8)
    if blended then love.graphics.setShader() end
  end

  love.graphics.setColor(1, 1, 1, 1)
end

-- pokefirered/src/battle_controller_player.c:2105
local function draw_intro_ball(stage)
  if not stage then return end
  draw_ball_entry(stage.ball)
  local balls = stage.balls
  if type(balls) == "table" then
    for id = 0, 3 do
      local e = rawget(balls, id)
      if e and e ~= stage.ball then draw_ball_entry(e) end
    end
  end
end

local function battler_at(st, id)
  if id == 0 then return st.player end
  if id == 1 then return st.enemy end
  return st.battlers and st.battlers[id]
end

-- pokefirered/src/battle_anim_mons.c:1908
local function draw_double_mons(st, stage, Anim, screenFxActive)
  local order = (Anim.monDrawOrder and Anim.monDrawOrder(st)) or PicCoords.DRAW_ORDER
  local band = Anim.particleBand
  local function particles(k)
    local lo, hi
    if band then lo, hi = band(k, st) end
    if not lo then
      lo = (k == 0) and 0 or (k * 100 + 1)
      hi = (k >= #order) and 999 or (k * 100 + 99)
    end
    Anim.drawParticles(lo, hi)
  end
  draw_enemy_trainer(stage)
  particles(0)
  for k, id in ipairs(order) do
    if id % 2 == 0 and k > 1 and order[k - 1] % 2 == 1 then
      draw_player_trainer(stage)
    end
    if not (st.absent and st.absent[id]) then
      local b = battler_at(st, id)
      local base = (Anim.coords and Anim.coords(st, id)) or PicCoords.battlerCoords(true, id)
      draw_mon_sprite(b, base, id % 2 == 0, id)
    end
    if screenFxActive then Anim.beginScreenEffect() end
    particles(k)
  end
end

-- pokefirered/src/battle_interface.c:540
local function draw_double_healthboxes(st, Anim)
  for id = 3, 0, -1 do
    local b = battler_at(st, id)
    if b and not (st.absent and st.absent[id]) then
      Healthbox.draw(id, Anim.shownBattler(id, b), { st = st, oy = Ui.bounceOffset("hb", id) })
    end
  end
end

-- pokefirered/src/battle_interface.c:1080
function Ui.partySummaryCoords(st, battlerId, isSwitchingMons)
  local id = tonumber(battlerId) or 0
  if id % 2 == 0 then return 136, 96 end
  if isSwitchingMons and is_double(st) and id ~= 3 then return 104, 16 end
  return 104, 40
end

local function draw_party_bars(stage)
  if not stage or not stage.partyBar then return end
  local m = BattleChrome.manifest and BattleChrome.manifest() or {}
  local enemy = stage.partyBar.enemy
  if enemy and enemy.visible then
    local pos = m.partyBarOpponent or { x = 104, y = 40 }
    BattleChrome.drawPartyBar(enemy.x or pos.x, enemy.y or pos.y, enemy.balls, enemy.ox, true, enemy)
  end
  local player = stage.partyBar.player
  if player and player.visible then
    local pos = m.partyBarPlayer or { x = 136, y = 96 }
    BattleChrome.drawPartyBar(pos.x, pos.y, player.balls, player.ox, false, player)
  end
end

-- pokeemerald/src/battle_script_commands.c:10131
function Ui.beginCaughtDexScene(caught)
  local Pal = require("src.core.game3.pal_fade")
  caught.pal = Pal.new()
  -- pokefirered/src/battle_script_commands.c:9709
  caught.pal:beginFade(caught.family == "frlg" and 0x1FFFF or Pal.BG, 0, 16, 0, Pal.BLACK)
  Ui._caughtDexScene = caught
end

-- pokeemerald/src/pokedex.c:4079
function Ui.updateCaughtDexScene()
  local c = Ui._caughtDexScene
  if not c then return true end
  local spr = c.sprite
  local centerY = c.family == "frlg" and 64 or 80
  if spr.x < 120 then spr.x = math.min(120, spr.x + 2) end
  if spr.x > 120 then spr.x = math.max(120, spr.x - 2) end
  if spr.y < centerY then spr.y = math.min(centerY, spr.y + 1) end
  if spr.y > centerY then spr.y = math.max(centerY, spr.y - 1) end
  c.pal:updateFade()
  return not c.pal:fadeActive()
end

function Ui.clearCaughtDexScene()
  Ui._caughtDexScene = nil
end

function Ui.drawOverlay()
  if not (love and love.graphics and ModRuntime.wantsHook("battle.overlay")) then return end
  love.graphics.push("all")
  local ok, err = pcall(ModRuntime.call, "battle.overlay", function() end, Ui._st)
  love.graphics.pop()
  if not ok then error(err, 0) end
end

function Ui.draw(w, h, deferOverlay)
  if not (love and love.graphics) then return end
  w = w or Display.W
  h = h or Display.H
  local showBottom = Ui.bottomUIVisible()

  local caught = Ui._caughtDexScene
  if caught then
    -- pokeemerald/src/battle_script_commands.c:10133
    local Fx = require("src.core.game3.gba_fx")
    Fx.draw(function()
      BattleChrome.drawPostDexBg(BattleBg.sheetKey())
      if showBottom then BattleChrome.drawPanel("none") end
    end, caught.pal:fx(0))
    local spr = caught.sprite
    Fx.draw(function()
      love.graphics.setColor(1, 1, 1, 1)
      love.graphics.draw(spr.img, spr.x + (spr.x2 or 0), spr.y + (spr.y2 or 0), 0, 1, spr.scaleY or 1, 32, 32)
    end, caught.pal:fx(16))
    if showBottom and Choice and Choice.active and Choice.draw then Choice.draw() end
    if not deferOverlay then Ui.drawOverlay() end
    return
  end

  local st = Ui._st
  local showStatus = Ui.statusHUDVisible()
  local stage = Anim.stage and Anim.stage()

  local enemyOx = 0
  local playerOx = 0
  if stage and stage.bgSlide then
    enemyOx = stage.bgSlide.enemyOx or 0
    playerOx = stage.bgSlide.playerOx or 0
  end
  -- pokefirered/src/battle_intro.c:139
  local bgOx = 0
  if (enemyOx ~= 0 or playerOx ~= 0) and stage and stage.slide then
    bgOx = math.floor((tonumber(stage.slide) or 0) * 154 * 6 + 0.5)
  end

  local bgDim = (stage and stage.bgDim) or 0
  if bgDim > 0 then
    local s = math.max(0, 1 - bgDim * 0.65)
    love.graphics.setColor(s, s, s, 1)
  else
    love.graphics.setColor(1, 1, 1, 1)
  end

  local screenFxActive = Anim.beginScreenEffect and Anim.beginScreenEffect()

  -- pokefirered/src/battle_anim_special.c:1888
  local bgBlended = not screenFxActive and BallOpen.setBlendShader(BallOpen.bgCoeff(), 31, 31, 31)
  if not bgBlended and not screenFxActive and Anim._bgPalAffine then
    bgBlended = set_affine_shader(Anim._bgPalAffine)
  end
  if not bgBlended and not screenFxActive then
    local bc, br, bg_, bb = bg_blend_params(Anim._bgBlend)
    if bc then bgBlended = BallOpen.setBlendShader(bc, br, bg_, bb) end
  end
  local bg3 = Anim._bg3Scroll
  if bg3 == nil then
    local vm = Anim.vm and Anim.vm()
    bg3 = vm and vm.active and vm.bg3 or nil
  end
  local bg3x = (type(bg3) == "table" and tonumber(bg3.x)) or 0
  local bg3y = (type(bg3) == "table" and tonumber(bg3.y)) or 0
  if bg3x ~= 0 or bg3y ~= 0 then
    love.graphics.push()
    love.graphics.translate(-bg3x, -bg3y)
  end
  if not BattleBg.draw(nil, enemyOx, playerOx, bgOx) then
    love.graphics.setColor(0.92, 0.94, 0.96, 1)
    love.graphics.rectangle("fill", 0, 0, w, 112)
  end
  if bg3x ~= 0 or bg3y ~= 0 then
    love.graphics.pop()
  end
  if bgBlended then love.graphics.setShader() end
  if screenFxActive then Anim.beginScreenEffect() end
  love.graphics.setColor(1, 1, 1, 1)

  -- pret-ish 5-layer z:
  -- 1. Behind Enemy & Background FX (Z: 0 .. 99)
  -- 2. Enemy Mon (Z: 100)
  -- 3. In front of Enemy / Behind Player / Mid-field (Z: 101 .. 199)
  -- 4. Player Mon (Z: 200)
  -- 5. In front of Player & Global Foreground (Z: 201 .. 999)
  local dbl = st and is_double(st)
  if Anim.beginParticleFrame then Anim.beginParticleFrame() end
  if dbl then
    draw_double_mons(st, stage, Anim, screenFxActive)
  else
  draw_enemy_trainer(stage)
  Anim.drawParticles(0, 99)
  if st then
    draw_mon_sprite(st.enemy, ENEMY_MON, false)
  end
  if screenFxActive then Anim.beginScreenEffect() end
  Anim.drawParticles(101, 199)
  -- pokefirered/src/battle_anim_mons.c:1908
  draw_player_trainer(stage)
  -- pokefirered/src/battle_main.c:2565
  if st and not st.safari then
    draw_mon_sprite(st.player, PLAYER_MON, true)
  end
  if screenFxActive then Anim.beginScreenEffect() end
  Anim.drawParticles(201, 999)
  end
  if Anim.endParticleFrame then Anim.endParticleFrame() end
  local entry = stage and stage.entry
  if entry then
    -- pokeemerald/src/battle_bg.c:1198
    BattleChrome.drawEntry(entry.key, entry.x, entry.y, entry.alpha)
  end
  LevelUpStreaks.draw(st)
  draw_intro_ball(stage)
  -- pokefirered/src/pokeball.c:770
  BallOpen.draw()
  if screenFxActive then Anim.endScreenEffect() end
  if showStatus and dbl then
    draw_double_healthboxes(st, Anim)
  elseif showStatus and st then
    Healthbox.draw("enemy", Anim.shownBattler("enemy", st.enemy), { oy = Ui.bounceOffset("hb", 1) })
    Healthbox.draw("player", Anim.shownBattler("player", st.player), { oy = Ui.bounceOffset("hb", 0) })
  end
  draw_party_bars(stage)

  if showBottom then
    local panelMode = "none"
    if Ui._mode == "menu" then
      panelMode = "menu"
    elseif Ui._mode == "moves" or Ui._mode == "target" then
      panelMode = "moves"
    end
    BattleChrome.drawPanel(panelMode)
    Ui.drawMenuFrames(panelMode)

    if Ui._mode == "menu" then
      draw_action_menu(st)
    elseif Ui._mode == "moves" or Ui._mode == "target" then
      draw_move_menu(st)
    end
  end

  -- pokefirered/src/battle_controller_oak_old_man.c:759
  local oakDim = Ui.voiceoverDim()
  if oakDim > 0 then
    love.graphics.setColor(0, 0, 0, oakDim)
    love.graphics.rectangle("fill", 0, 0, w, h)
    love.graphics.setColor(1, 1, 1, 1)
    -- pokefirered/src/battle_controller_pokedude.c:2607
    if showStatus and st and not dbl and Ui.litHealthboxShown() then
      Healthbox.draw("player", Anim.shownBattler("player", st.player), { oy = Ui.bounceOffset("hb", 0) })
    end
  end

  -- pokeemerald/src/battle_main.c:631
  local win0 = stage and stage.win0
  if win0 then
    love.graphics.setColor(0, 0, 0, 1)
    love.graphics.rectangle("fill", 0, 0, w, win0[1])
    love.graphics.rectangle("fill", 0, win0[2], w, h - win0[2])
    love.graphics.setColor(1, 1, 1, 1)
  end

  local BagMenu = package.loaded["src.ui.game3.bag_menu"]
  if not BagMenu then
    local ok, M = pcall(require, "src.ui.game3.bag_menu")
    if ok then BagMenu = M end
  end
  if BagMenu and BagMenu.isOpen and BagMenu.isOpen() and BagMenu.draw then
    require("src.ui.game3.screens").draw("bag", BagMenu)
  end

  if showBottom and Choice and Choice.active and Choice.draw then
    Choice.draw()
  end

  local PartyMenu = package.loaded["src.ui.game3.party_menu"]
  if not PartyMenu then
    local ok, M = pcall(require, "src.ui.game3.party_menu")
    if ok then PartyMenu = M end
  end
  if PartyMenu and PartyMenu.isOpen and PartyMenu.isOpen() and PartyMenu.draw then
    PartyMenu.draw()
  end

  local Pokedex = package.loaded["src.ui.game3.pokedex"]
  if Pokedex and Pokedex.isOpen and Pokedex.isOpen() and Pokedex.draw then
    Pokedex.draw()
  end
  local RseDex = package.loaded["src.ui.game3.rse.pokedex"]
  if RseDex and RseDex.active and RseDex.active() then RseDex.Host.draw() end

  local StatGrowth = package.loaded["src.ui.game3.stat_growth"]
  if StatGrowth and StatGrowth.isOpen and StatGrowth.isOpen() and StatGrowth.draw
      and stat_window_phase() then
    StatGrowth.draw()
  end

  love.graphics.setColor(1, 1, 1, 1)
  if not deferOverlay then Ui.drawOverlay() end
end

function Ui.log()
  return Ui._log
end

-- Test hook: the cached colour/font helpers (see tests/game3_rs_battle_ui_alloc_test.lua).
Ui._cacheProbe = {
  battleFont = battle_font,
  rsMenuColors = rs_menu_colors,
  rsSwapHighlight = rs_swap_highlight,
  rsePpColors = rse_pp_colors,
  swapCursorColors = swap_cursor_colors,
}

return Ui
