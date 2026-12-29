package.path = "./?.lua;./?/init.lua;" .. package.path

local T = require("tests.harness")
local check, eq = T.check, T.eq
love = love or require("tests.love_stub")
require("tests.fixture_data.game3_items").install()
require("tests.fixture_data.game3_map_sections").install()
require("src.core.GameVersion").set("firered")

local RomText = require("src.core.game3.rom_text")
for _, name in ipairs({ "plain", "box", "ascii", "at", "key" }) do
  RomText[name] = function(key, i) return i and (key .. i) or key end
end
RomText.has = function() return true end
local played = {}
package.loaded["src.core.game3.audio"] = setmetatable({
  playSe = function(id) played[#played + 1] = id end,
}, { __index = function() return function() end end })
local SE = require("src.core.game3.se_ids")
local Fade = require("src.ui.game3.fade")
local Stack = require("src.ui.game3.stack")
local function tick(n) for _ = 1, n do Fade.tick(1 / 60) end end

local Message = require("src.ui.game3.message")
Message.show("PAGE ONE\\pPAGE TWO", {})
eq(#Message._pages, 2, "two pages")
Message.skipReveal()
played = {}
Message.advance()
eq(Message._page, 2, "A turned the page")
eq(table.concat(played, ","), tostring(SE.SE_SELECT), "turning a page beeps once")
Message.skipReveal()
played = {}
Message.advance()
eq(Message.isOpen() and true or false, false, "A closed the last page")
eq(#played, 0, "closing the last page is silent")
Message.show("PAGE ONE\\pPAGE TWO", {})
Message.skipReveal()
Message.advance(true)
eq(#played, 0, "a timed page turn is silent")
Message.close()

local StartMenu = require("src.ui.game3.start_menu")
local Screens = require("src.ui.game3.screens")
local opened, openedWith
local realGet = Screens.get
Screens.get = function(id)
  return { show = function(...)
    opened = id
    openedWith = select(select("#", ...), ...)
  end }
end
local function choose(id)
  opened = nil
  Fade.clear()
  for i, e in ipairs(StartMenu.ENTRIES) do if e.id == id then StartMenu.cursor = i end end
  eq(StartMenu.ENTRIES[StartMenu.cursor].id, id, id .. " is in the menu")
  StartMenu.confirm()
end
local Schema = require("src.core.game3.save_schema_firered")
local session = Schema.newGame({ rngSeed = 1 })
session.dex = { seen = { [1] = true }, owned = {}, caught = {} }
session.party = { { species = 1, hp = 1, maxHp = 1, level = 5, moves = {} } }
local Space = require("src.core.game3.scripting.space")
local Flags = require("src.core.game3.scripting.flags")
Space.store = Space.store or Flags.newStore()
local IDS = Screens.flags(session).IDS
for _, name in ipairs({ "SYS_POKEDEX_GET", "SYS_POKEMON_GET" }) do
  if IDS[name] then Flags.setFlag(Space.store, nil, IDS[name], true) end
end
StartMenu.show({ session = session })
for _, id in ipairs({ "pokedex", "pokemon", "trainer", "option", "bag" }) do
  local has = false
  for _, e in ipairs(StartMenu.ENTRIES) do has = has or e.id == id end
  if check(has, "the menu offers " .. id) then
    choose(id)
    eq(opened, nil, id .. " waits for the field to fade")
    eq(Fade.isActive() and Fade.mode, Fade.MODE.TO_BLACK, id .. " fades to black")
    local at = StartMenu.cursor
    StartMenu.move(1)
    StartMenu.confirm()
    eq(StartMenu.cursor, at, "input is ignored during the fade")
    tick(16)
    eq(opened, id == "trainer" and "trainer_card" or id == "pokemon" and "party" or id, id .. " opens at full black")
    if id ~= "bag" then
      eq(openedWith.menuFade, true, id .. " is told to fade itself")
      openedWith.onClose()
      eq(Fade.isActive() and Fade.mode, Fade.MODE.FROM_BLACK, "the menu fades back in after " .. id)
      StartMenu.move(1)
      eq(StartMenu.cursor, at, "input waits for the menu to come back")
      tick(16)
      StartMenu.move(1)
      check(StartMenu.cursor ~= at, "input works again after " .. id)
    end
  end
end
choose("save")
eq(opened, "save", "SAVE opens at once, with no fade")
eq(Fade.isActive(), false, "SAVE does not fade")
Screens.get = realGet
Stack.clear()

local input = { wasPressed = function(_, k) return k == "b" end }
local closed
for _, row in ipairs({
  { "src.ui.game3.option_menu", 16 }, { "src.ui.game3.rse.option_menu", 16 },
  { "src.ui.game3.trainer_card", 16 },
}) do
  local screen = require(row[1])
  local ScreenFade = require("src.ui.game3.screen_fade")
  closed = false
  local ok, err = pcall(screen.show, { session = session, menuFade = true, onClose = function() closed = true end })
  if check(ok, row[1] .. " opens " .. tostring(err)) then
    check(ScreenFade.active(screen), row[1] .. " fades in")
    screen.handleInput(input)
    for _ = 1, 40 do screen.update(1 / 60) end
    check(not ScreenFade.active(screen) and not closed, row[1] .. " ignored B while fading in")
    screen.handleInput(input)
    check(ScreenFade.active(screen) and not closed, row[1] .. " fades out before it closes")
    for _ = 1, 40 do screen.update(1 / 60) end
    check(closed, row[1] .. " closes at full black")
    closed = false
    screen.show({ session = session, onClose = function() closed = true end })
    screen.handleInput(input)
    check(closed, row[1] .. " opened elsewhere still closes at once")
  end
end

T.finish("game3 menu fades and page beep (#3221)")
