package.path = "./?.lua;./?/init.lua;" .. package.path
_G.love = require("tests.love_stub")
local T = require("tests.harness")
local Battle = require("src.core.game3.battle.init")
local Ui = require("src.core.game3.battle.ui")
local Fade = require("src.ui.game3.fade")
local Pokemon = require("src.core.game3.pokemon")
Pokemon.name = function() return "WURMPLE" end
Pokemon.picSpecies = function(sp) return sp end
Pokemon.frontPic = function() return { image = {} } end
local opened
require("src.ui.game3.rse.pokedex").showCaughtMon = function() opened = "rse" end
local Dex = require("src.ui.game3.pokedex")
local show = Dex.showRegistration
Dex.showRegistration = function() opened = "frlg" end
for _, row in ipairs({ { "firered", "frlg", Fade.MODE.TO_WHITE }, { "leafgreen", "frlg", Fade.MODE.TO_WHITE },
  { "emerald", "rse", Fade.MODE.TO_BLACK }, { "ruby", "rse", Fade.MODE.TO_BLACK } }) do
  opened = nil
  Fade.clear()
  Ui.reset({ headless = false })
  local mon = { species = 290, personality = 1, otId = 0, otSecretId = 0 }
  local session = { version = row[1], party = {}, flags = {}, vars = {} }
  package.loaded["src.core.game3.runtime"] = { getSession = function() return session end }
  Battle._active, Battle._headless, Battle._fade = true, false, true
  Battle._st = { session = session, enemy = { mon = mon } }
  Battle.startPostCatchFlow({ mon = mon, firstTimeCaught = true, location = "party" })
  T.eq(opened, nil, row[1] .. " dex waits for the battle fade")
  T.eq(Fade.active and Fade.mode, row[3], row[1] .. " battle fade colour")
  for _ = 1, 20 do Fade.tick(1 / 60) end
  T.eq(opened, row[2], row[1] .. " dex opens after the fade")
end
Fade.clear()
local Data = require("src.core.game3.pokedex_data")
Data.init = function() end
Data.getCategoryPages = function() return {} end
require("src.ui.game3.pokedex_chrome").install = function() end
Pokemon._names = {}
local cries, closed = 0, 0
require("src.core.game3.audio").playCry = function() cries = cries + 1 end
show(19, { session = { dex = {} }, onDone = function() closed = closed + 1 end })
local input = { wasPressed = function(_, b) return b == "a" end }
Dex.handleInput(input)
T.eq(closed, 0, "A is ignored during the fade from white")
T.eq(cries, 0, "cry waits for the fade")
for _ = 1, 40 do Dex.update(1 / 60) end
T.eq(cries, 1, "cry plays once")
Dex.handleInput(input)
T.eq(closed, 0, "closing fades to black first")
for _ = 1, 40 do Dex.update(1 / 60) end
T.eq(closed, 1, "callback fires after the fade")
T.finish()
