local U = require("tests.drivers.util")
local F = require("tests.drivers.em_fa_util")
local S = F.new("game3_field_fades_3221",
  os.getenv("POKEPORT_SHOT_DIR") or "/tmp/game3_field_fades_3221")

return function(game)
  if not F.boot(game, S) then return S.finish() end
  local Runtime = require("src.core.game3.runtime")
  local Audio = require("src.core.game3.audio")
  local Party = require("src.core.game3.party")
  local Map = require("src.core.game3.map")
  local Player = require("src.core.game3.player")
  local Fade = require("src.ui.game3.fade")
  local Stack = require("src.ui.game3.stack")
  local StartMenu = require("src.ui.game3.start_menu")
  local Message = require("src.ui.game3.message")
  local Dex = require("src.core.game3.dex")
  local SE = require("src.core.game3.se_ids")
  require("src.core.game3.encounters").onStep = function() return nil end
  require("src.core.game3.trainer_sight").check = function() return false end
  local session = Runtime.getSession()
  local version = session.version
  local rse = version ~= "firered" and version ~= "leafgreen"
  local C = require("src.core.game3.constants").of(version)
  local species = C:require("species", "SPECIES_" .. (rse and "TREECKO" or "CHARMANDER"))
  session.party, session.dex = {}, Dex.new()
  Party.giveMon(session, species, 20)
  Dex.setSeen(session.dex, species)
  Dex.setCaught(session.dex, species)
  F.setFlag("FLAG_SYS_POKEDEX_GET", true)
  F.setFlag("FLAG_SYS_POKEMON_GET", true)
  if version == "emerald" then
    F.setVar("VAR_LITTLEROOT_INTRO_STATE", 7)
    F.setVar("VAR_LITTLEROOT_TOWN_STATE", 4)
    F.setVar("VAR_ROUTE101_STATE", 3)
    F.setFlag("FLAG_RESCUED_BIRCH", true)
  elseif not rse then
    F.setVar("VAR_MAP_SCENE_PALLET_TOWN_OAK", 1)
  end
  local town = rse and "EM_LITTLEROOT_TOWN" or "FR_PALLET_TOWN"
  local route = rse and "EM_ROUTE101" or "FR_ROUTE_1"
  local x = rse and 10 or 12
  S.check(F.goTo(game, town, x, 2, "up"), "town loaded")
  U.wait(60)

  local function waitFor(pred, limit)
    for n = 0, limit or 600 do
      if pred() then return n end
      U.wait(1)
    end
  end
  local function menuUp()
    return StartMenu.open and Stack.top() and Stack.top().id == "start" and not Fade.isActive()
  end
  local function pick(id)
    for i, e in ipairs(StartMenu.ENTRIES) do
      if e.id == id then StartMenu.cursor = i return true end
    end
  end

  U.tap(game, "start")
  S.check(waitFor(function() return StartMenu.open end, 120), "start menu opened")
  U.wait(20)
  local base = Stack.top()
  S.note("top id " .. tostring(base and (base.id or base.name)))
  for _, id in ipairs({ "pokedex", "pokemon", "bag", "trainer", "option" }) do
    if S.check(pick(id), id .. " is in the menu") then
      U.tap(game, "a")
      S.check(Fade.isActive() and Fade.mode == Fade.MODE.TO_BLACK and Stack.top() == base,
        id .. " fades the field first")
      waitFor(function() return (Fade.t or 0) >= 8 or Stack.top() ~= base end, 60)
      if id == "option" then S.still(game, "3221_menu_01_" .. version .. "_field_half_faded.png") end
      local n = waitFor(function() return Stack.top() ~= base end, 120)
      S.check(n ~= nil, id .. " opened after the fade")
      U.wait(4)
      if id == "option" or id == "trainer" then S.still(game, "3221_menu_02_" .. version .. "_" .. id .. "_fading_in.png") end
      U.wait(80)
      S.still(game, "3221_menu_03_" .. version .. "_" .. id .. "_open.png")
      for _ = 1, 8 do
        if Stack.top() == base then break end
        U.tap(game, "b")
        waitFor(function() return Stack.top() == base end, 60)
      end
      S.check(Stack.top() == base, id .. " returned to the menu")
      S.check(Fade.isActive() and Fade.mode == Fade.MODE.FROM_BLACK, "the field fades back in after " .. id)
      S.check(waitFor(function() return not Fade.isActive() end, 60) ~= nil, "input is back after " .. id)
    end
  end
  U.tap(game, "b")
  S.check(waitFor(function() return not StartMenu.open end, 60), "start menu closed")
  U.wait(20)

  local beeps, realSe = 0, Audio.playSe
  Audio.playSe = function(id, ...)
    if id == SE.SE_SELECT then beeps = beeps + 1 end
    return realSe(id, ...)
  end
  Message.show("PAGE ONE\\pPAGE TWO", {})
  waitFor(function() return not Message.isTyping() end, 300)
  U.tap(game, "a")
  S.check(waitFor(function() return Message._page == 2 end, 60) ~= nil and beeps == 1, "turning the page beeps once")
  waitFor(function() return not Message.isTyping() end, 300)
  U.tap(game, "a")
  waitFor(function() return not Message.isOpen() end, 60)
  S.check(not Message.isOpen() and beeps == 1, "closing the last page is silent")
  Audio.playSe = realSe
  require("src.core.game3.field").unlock()

  waitFor(function() return not Audio._fadeOut end, 4000)
  local old = Audio.currentMapMusic()
  for _ = 1, 400 do
    if Map.current == route then break end
    U.hold(game, "up", 1)
  end
  game.input.state.up = false
  S.check(Map.current == route, "walked over the border")
  local nextSong = Audio._fadeOut and Audio._fadeOut.nextSong
  S.note("song " .. tostring(old) .. " next " .. tostring(nextSong))
  S.check(nextSong and nextSong ~= old, "the old song fades out with the route's song queued")
  S.check(waitFor(function() return Audio._currentSong and Audio._currentSong.id == nextSong end, 60000) ~= nil,
    "the route's song starts after the fade")

  if not rse then
    U.wait(200)
    local Q = require("src.core.game3.quest_log")
    local Recorder = require("src.core.game3.quest_log_recorder")
    Recorder.event(session, "ArrivedInLocation", { "ROUTE 1" })
    for _ = 1, 60 do U.wait(1) end
    game:saveGame()
    local songs, realPlay = 0, Audio.playSong
    Audio.playSong = function(...)
      if game.phase == "quest_log" then songs = songs + 1 end
      return realPlay(...)
    end
    game:_handleBootAction({ action = "continue" })
    local p = game.questPlayback
    if S.check(p ~= nil and game.phase == "quest_log", "Continue opens the recap") then
      S.check(p.fade == 16, "the recap starts black")
      waitFor(function() return p.fade <= 8 end, 60)
      S.still(game, "3221_quest_01_scene_fading_in.png")
      waitFor(function() return not p.fadeStep end, 60)
      S.still(game, "3221_quest_02_scene.png")
      local peak = 0
      U.tap(game, "b")
      S.check(waitFor(function()
        peak = math.max(peak, p.fade)
        return p:isFinal()
      end, 120) ~= nil and peak == 16, "B fades to black before the last scene")
      waitFor(function() return p.done or p.fade <= 8 end, 60)
      S.still(game, "3221_quest_03_last_scene_fading_in.png")
      S.check(waitFor(function() return game.phase == "field" end, 300) ~= nil, "the field takes over")
      S.check(not Fade.isActive(), "no second fade from black")
      S.still(game, "3221_quest_04_field.png")
      S.check(songs == 0, "the recap is silent")
      waitFor(function() return false end, 120)
      local px, py = Player.cellX, Player.cellY
      for _, dir in ipairs({ "down", "left", "right", "up" }) do
        U.hold(game, dir, 40)
        U.wait(20)
        if Player.cellX ~= px or Player.cellY ~= py then break end
      end
      S.check(Player.cellX ~= px or Player.cellY ~= py, "the player can move after the recap")
    end
    Audio.playSong = realPlay
  end
  return S.finish()
end
