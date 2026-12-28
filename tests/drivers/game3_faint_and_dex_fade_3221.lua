local U = require("tests.drivers.util")
local F = require("tests.drivers.em_fa_util")
local S = F.new("game3_faint_and_dex_fade_3221",
  os.getenv("POKEPORT_SHOT_DIR") or "/tmp/game3_faint_and_dex_fade_3221")

return function(game)
  if not F.boot(game, S) then return S.finish() end
  local Runtime = require("src.core.game3.runtime")
  local Battle = require("src.core.game3.battle")
  local Bridge = require("src.core.game3.battle_bridge")
  local Anim = require("src.core.game3.battle.anim")
  local Ui = require("src.core.game3.battle.ui")
  local Party = require("src.core.game3.party")
  local Dex = require("src.core.game3.dex")
  local Fade = require("src.ui.game3.fade")
  local Message = require("src.ui.game3.message")
  local Choice = require("src.ui.game3.choice")
  local FrlgDex = require("src.ui.game3.pokedex")
  local RseDex = require("src.ui.game3.rse.pokedex")
  local session = Runtime.getSession()
  local version = session.version
  local rse = version ~= "firered" and version ~= "leafgreen"
  local C = require("src.core.game3.constants").of(version)
  local target = C:require("species", "SPECIES_" .. (rse and "WURMPLE" or "PIDGEY"))
  session.party, session.dex = {}, Dex.new()
  Party.giveMon(session, C:require("species", "SPECIES_" .. (rse and "TREECKO" or "CHARMANDER")), 60)
  local tackle = C:require("moves", "MOVE_TACKLE")
  session.party[1].moves = { { id = tackle, pp = 35, maxPp = 35 } }
  if version == "emerald" then
    F.setVar("VAR_LITTLEROOT_INTRO_STATE", 7)
    F.setVar("VAR_LITTLEROOT_TOWN_STATE", 4)
    F.setVar("VAR_ROUTE101_STATE", 3)
    F.setFlag("FLAG_RESCUED_BIRCH", true)
  end
  S.check(F.goTo(game, rse and "EM_ROUTE101" or "FR_ROUTE_1", 10, 10, "down"), "approach map loaded")

  local function start()
    return S.check(Bridge.startWild(Runtime._mod, game, { species = target, level = 3 }) == true,
      "wild encounter started")
  end
  local function toMenu()
    for frame = 1, 6000 do
      if Battle._phase == "command" and Ui._mode == "menu" then return true end
      if Message.isOpen() and not Message.isTyping() and frame % 18 == 0 then U.tap(game, "a") else U.wait(1) end
    end
  end

  if not start() or not S.check(toMenu(), "reached the battle menu") then return S.finish() end
  local rows = Ui.faintRows(1)
  S.check(S.still(game, "3221_01_" .. version .. "_foe_standing.png"), "standing shot")
  local shot = false
  for frame = 1, 6000 do
    if not Battle.isActive() then break end
    local left = Anim.present(1) and Anim.present(1).faintRows
    if left and left <= 3 and left > 0 and not shot then
      shot = true
      S.check(left < rows, "the foe is cut to " .. left .. " of " .. rows .. " tile rows")
      S.check(S.still(game, "3221_02_" .. version .. "_foe_fainting.png"), "fainting shot")
    elseif Battle._phase == "command" and frame % 18 == 0 then
      U.tap(game, "a")
    elseif Message.isOpen() and not Message.isTyping() and frame % 18 == 0 then
      U.tap(game, "a")
    else
      U.wait(1)
    end
  end
  S.check(shot, "the foe fainted")
  S.check(not Battle.isActive(), "the first battle ended")
  U.wait(90)

  if not start() or not S.check(toMenu(), "reached the menu again") then return S.finish() end
  local mon = Battle._st.enemy.mon
  local before = Anim.present(1)
  if before then before.visible = false end
  Battle.startPostCatchFlow({ mon = mon, firstTimeCaught = true, location = "party" })
  local out, into, seenDex = false, false, false
  for _ = 1, 2000 do
    local dexUp = rse and RseDex.active() ~= nil or (not rse and FrlgDex.isOpen())
    if not dexUp and not out and Fade.isActive() and Fade.t >= 6 then
      out = true
      S.check(Fade.mode == (rse and Fade.MODE.TO_BLACK or Fade.MODE.TO_WHITE),
        "the battle fades to " .. (rse and "black" or "white"))
      S.check(S.still(game, "3221_03_" .. version .. "_battle_fading_out.png"), "battle fade shot")
    elseif dexUp then
      seenDex = true
      if rse then break end
      local pal = FrlgDex._regPal
      if pal and FrlgDex._regState == "in" and pal:fadeActive() and not into then
        U.wait(6)
        into = true
        S.check(S.still(game, "3221_04_" .. version .. "_dex_fading_in.png"), "dex fade shot")
      elseif FrlgDex._regState == "input" then
        break
      end
    end
    U.wait(1)
  end
  S.check(out, "the battle faded before the dex")
  S.check(seenDex, "the dex page opened")
  if rse then
    for _ = 1, 900 do
      local ds = RseDex.active()
      if ds and ds.fn == "caughtInput" then break end
      U.wait(1)
    end
  else
    S.check(into, "the dex faded in from white")
  end
  U.wait(4)
  S.check(S.still(game, "3221_05_" .. version .. "_dex_page.png"), "dex page shot")
  for _ = 1, 600 do
    if Battle._phase == "catch_nickname_prompt" and Choice.isOpen() then break end
    if Battle._phase == "pokedex_reg" then U.tap(game, "a") end
    U.wait(1)
  end
  S.check(Battle._phase == "catch_nickname_prompt", "the nickname question follows")
  S.check(S.still(game, "3221_06_" .. version .. "_nickname_prompt.png"), "nickname shot")
  S.finish()
end
