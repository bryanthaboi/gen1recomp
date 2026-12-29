local U = require("tests.drivers.util")
local ForgetMoveList = require("src.ui.gen2.ForgetMoveList")
local Mon = require("src.battle.gen2.Mon")
local WideBattle = require("src.ui.gen2.WideBattle")

return function(game)
  local out = os.getenv("POKEPORT_SHOT_DIR") or "/tmp/gen2-wide-forget"
  local failures = 0
  local function check(label, condition, detail)
    print((condition and "PASS " or "FAIL ") .. label
      .. (condition and "" or " " .. tostring(detail)))
    if not condition then failures = failures + 1 end
  end
  local function finish()
    love.event.quit(failures == 0 and 0 or 1)
    while true do coroutine.yield() end
  end

  U.wait(45)
  love.window.setMode(1920, 1080, { resizable = true })
  U.wait(6)
  local options = game.options
  options.battleLayout, options.battleHud = "wide", "extended"
  options.battleFit, options.battleBg = "fill", "white"

  local player = Mon.new(game.data, "QUILAVA", 21)
  player.moves = {}
  for _, id in ipairs({ "TACKLE", "LEER", "SMOKESCREEN", "EMBER" }) do
    Mon.learnMove(player, id, game.data)
  end
  check("QUILAVA knows four moves", #player.moves == 4, #player.moves)
  game.save.party = { player }

  assert(game.world:startBattle({ wild = Mon.new(game.data, "PIDGEY", 4) }))
  local battle
  for _ = 1, 900 do
    local top = game.stack:top()
    if top and top.battle then battle = top break end
    U.wait(1)
  end
  check("the battle opened", battle ~= nil)
  if not battle then finish() end
  for _ = 1, 2000 do
    if battle.phase == "menu" then break end
    U.tap(game, "a")
    U.wait(2)
  end
  check("the battle reached the menu", battle.phase == "menu", battle.phase)

  battle.pendingLearn = { index = 1, move = "QUICK_ATTACK", moveName = "QUICK ATTACK" }
  battle.phase = "ask-forget"
  battle:answerForgetPrompt(true)
  U.wait(4)
  check("the forget list is up", battle.phase == "choose-forget", battle.phase)
  check("the extended HUD is docked", WideBattle.docked(battle) == true)

  local clip
  local realClip = require("src.ui.gen2.Chrome").clipTo
  require("src.ui.gen2.Chrome").clipTo = function(x, y, w, h)
    if y > 0 then clip = { y = y, h = h } end
    return realClip(x, y, w, h)
  end
  for _ = 1, 2000 do
    if clip then break end
    U.wait(1)
  end
  require("src.ui.gen2.Chrome").clipTo = realClip
  check("the clip clears the top of the list",
    clip and clip.y <= ForgetMoveList.y * 8, clip and clip.y)
  U.still(game, out .. "/3220_01_forget_list_extended_fill.png")

  options.battleFit = "fixed"
  love.window.setMode(1280, 840, { resizable = true })
  U.wait(8)
  U.still(game, out .. "/3220_02_forget_list_extended_fixed.png")
  options.battleHud = "standard"
  U.wait(8)
  U.still(game, out .. "/3220_03_forget_list_standard.png")
  finish()
end
