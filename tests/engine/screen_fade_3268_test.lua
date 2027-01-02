-- SCREEN FADE (options.screenFade, #3268): CLASSIC keeps the cartridge's white
-- screen changes, BLACK runs the same ones without a bright frame.
--   luajit tests/engine/screen_fade_3268_test.lua

package.path = "./?.lua;./?/init.lua;" .. package.path

local T = require("tests.modkit")
local FadeTone = require("src.render.FadeTone")
local Transition = require("src.render.Transition")
local World = require("src.world.gen2.World")
local BattleState = require("src.ui.gen2.BattleState")
local WildFlash = require("src.ui.gen2.BattleTransition")
local BattleTransition = require("src.render.BattleTransition")
local SaveData = require("src.core.SaveData")
local Save = require("src.core.gen2.Save")

T.eq(SaveData.newGame().options.screenFade, "classic", "Gen 1 starts on CLASSIC")
T.eq(Save.DEFAULT_OPTIONS.screenFade, "classic", "so does Gen 2")
FadeTone.applyOptions({})
T.eq(FadeTone.mode, "classic", "options from before the row keep the white fades")
T.eq(FadeTone.cycle("classic"), "black", "the row steps to BLACK")
T.eq(FadeTone.cycle("black"), "classic", "and back")

-- Runs a Gen 2 door and reports the sheets it used and how long it took.
local function door()
  local w = { roamMonsBeforeLoad = function() end, roamMonsAfterLoad = function() end }
  World.runMapSetup(w, 0xf5, function() return true end)
  local seen, whiten, ticks = {}, false, 0
  while w.mapSetup and ticks < 100 do
    whiten = whiten or w.fadeWhiten == true
    World.updateMapSetup(w)
    if w.fade then seen[w.fade] = true end
    ticks = ticks + 1
  end
  return seen, whiten, ticks
end

-- Steps a Gen 1 wild flash and counts the frames brighter than the map.
local function brightFlashFrames()
  local game = { renderer = {} }
  local flash = setmetatable({ game = game, phase = "flash", t = 0, wipeLen = 1,
    hold = 0 }, BattleTransition)
  local bright = 0
  while flash.phase == "flash" do
    game.renderer.screenVeil = nil
    flash:draw()
    local veil = game.renderer.screenVeil
    if veil and veil[1] == 1 then bright = bright + 1 end
    flash:update()
  end
  return bright
end

local function gen2FlashRows()
  local bright, dark = 0, 0
  for frame = 0, WildFlash.FLASH_SLOT_FRAMES - 1 do
    local pal = WildFlash.flashPal({ phase = "flash", frame = frame })
    local veil = pal and WildFlash.flashVeil(pal) or 0
    if veil < 0 then bright = bright + 1 elseif veil > 0 then dark = dark + 1 end
  end
  return bright, dark
end

local function afterBattle()
  local game = { renderer = {} }
  Transition.battleReturn(game):draw()
  return game.renderer.screenVeil
end

local seen, whiten, classicTicks = door()
T.check(seen.white and not seen.black and whiten, "CLASSIC: a door fades through white")
T.eq(World.screenFade and (function()
  local w = {}; World.screenFade(w, "outWhite"); return w.fade end)(), "white",
  "CLASSIC: a scripted white fade is white")
T.check(brightFlashFrames() > 0, "CLASSIC: the Gen 1 battle flash has its white half")
T.check(gen2FlashRows() > 0, "CLASSIC: so does the Gen 2 one")
T.eq(afterBattle()[1], 1, "CLASSIC: Gen 1 returns from a battle through white")
T.eq(Transition.new({}, nil, nil, nil, { color = { 1, 1, 1 } }).color[1], 1,
  "CLASSIC: FLY fades to white")
T.eq(BattleState.exitFadeBgp({ phase = "fadeout", fadeTick = 20 }), 0x00,
  "CLASSIC: the Gen 2 battle whites its palettes out")

FadeTone.applyOptions({ screenFade = "black" })
local blackTicks
seen, whiten, blackTicks = door()
T.check(seen.black and not seen.white and not whiten, "BLACK: a door fades through black")
T.eq(blackTicks, classicTicks, "BLACK: and takes exactly as long")
for _, arm in ipairs({ "exitMenusFade", "battleReturnFade" }) do
  local w = {}
  World[arm](w)
  T.eq(w.fade, "black", "BLACK: " .. arm)
end
local scripted = {}
World.screenFade(scripted, "outWhite")
T.eq(scripted.fade, "black", "BLACK: a scripted white fade is black")
T.eq(scripted.fadeWhiten, nil, "BLACK: with no whitened background under it")
T.eq(brightFlashFrames(), 0, "BLACK: the Gen 1 battle flash never goes bright")
local bright, dark = gen2FlashRows()
T.eq(bright, 0, "BLACK: nor does the Gen 2 one")
T.check(dark > 0, "BLACK: which still pulses dark")
T.eq(afterBattle()[1], 0, "BLACK: Gen 1 returns from a battle through black")
T.eq(Transition.new({}, nil, nil, nil, { color = { 1, 1, 1 } }).color[1], 0,
  "BLACK: FLY fades to black")
T.eq(BattleState.exitFadeBgp({ phase = "fadeout", fadeTick = 20 }), nil,
  "BLACK: the Gen 2 battle leaves its palettes alone under the black sheet")

FadeTone.setMode("classic")
T.finish("screen fade")
