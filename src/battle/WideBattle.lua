-- Widescreen battle layout (OPTION -> BATTLE LAYOUT -> WIDE).
--
-- The battle simulation, timing, animations and rules stay BattleState's;
-- this module only replaces the composition and asks the renderer for a
-- 304x144 native-pixel UI surface while it is up.  Pictures, font pages,
-- border glyphs, species palettes and HP tiles all resolve through the
-- engine, so a COLORS mode or an asset mod still owns the look.
--
-- The extra 144 pixels of width buy a Gen 3-style arrangement: foe status
-- upper left with its picture upper right, the player's picture lower left
-- with their status lower right, a full-width message window, a split
-- prompt/command window, and a 2x2 move menu with an attached PP/type panel.

local Font = require("src.render.Font")
local HudTiles = require("src.render.HudTiles")
local PaletteFX = require("src.render.PaletteFX")
local Runtime = require("src.mods.Runtime")
local RomText = require("src.core.RomText")
local Strings = require("src.core.Strings")
local TypeChart = require("src.battle.TypeChart")

local WideBattle = {
  WIDTH = 304,
  HEIGHT = 144,
  -- everything above this line is battlefield; the 40 rows below it are
  -- the message / command / move windows
  FIELD_BOTTOM = 104,
}

local function monoMode()
  local m = PaletteFX.mode
  return m == "og" or m == "og_inv" or m == "classic"
      or PaletteFX.forcesRawGrays()
end

local function shownHP(battler)
  return math.max(0, math.floor(battler.shownHP or battler.mon.hp or 0))
end

-- a name truncated to `pixels` with a trailing '.', measured through the
-- font's own advances so a variable-width page still fits
local function fitName(text, pixels)
  local spans = Font.split(text or "")
  local n = Font.spansFitting(spans, pixels)
  if n >= #spans then return text or "" end
  local out = {}
  for i = 1, math.max(0, n - 1) do
    out[#out + 1] = (text or ""):sub(spans[i].from, spans[i].to)
  end
  return table.concat(out) .. "."
end

local function saveScissor()
  if not love.graphics.getScissor then return nil end
  local x, y, w, h = love.graphics.getScissor()
  if x == nil then return false end
  return { x, y, w, h }
end

local function restoreScissor(saved)
  if not love.graphics.setScissor then return end
  if saved and saved ~= false then
    love.graphics.setScissor(saved[1], saved[2], saved[3], saved[4])
  else
    love.graphics.setScissor()
  end
end

-- Draw fn's content translated by (dx, dy) and clipped to a surface rect.
-- The scissor is in canvas space, so it bounds the region itself while the
-- translate moves the classic 160x144 coordinates into it.
local function inRegion(x, y, w, h, dx, dy, fn)
  local g = love.graphics
  local saved = saveScissor()
  g.setScissor(x, y, w, h)
  g.push()
  g.translate(dx, dy)
  fn()
  g.pop()
  restoreScissor(saved)
end

local function levelAt(battle, battler, x, y)
  if battler.shownStatus then
    Font.draw(battle:statusLabel({ status = battler.shownStatus }), x, y)
  else
    HudTiles.tile(0x6E, x, y) -- '<LV>'
    Font.draw(tostring(battler.mon.level), x + 8, y)
  end
end

local function battleIsTopState(battle)
  local stack = battle.game and battle.game.stack
  return not (stack and stack.top) or stack:top() == battle
end

-- engine/menus/party_menu.asm:4
local function coveredByOpaqueState(battle)
  local stack = battle.game and battle.game.stack
  local states = stack and stack.states
  if not states then return false end
  local above = false
  for i = 1, #states do
    if above and states[i] and states[i].isOpaque then return true end
    if states[i] == battle then above = true end
  end
  return false
end

local function anchorHUD(battle, x, y, w, h, anchor)
  if not battle:extendedHUD() or not battleIsTopState(battle) then return end
  local renderer = battle.game and battle.game.renderer
  if not (renderer and renderer.setBattleUIAnchor) then return end
  x = x + (battle.extendedHUDOffsetX or 0)
  y = y + (battle.extendedHUDOffsetY or 0)
  local x2 = math.min(WideBattle.WIDTH, x + w)
  local y2 = math.min(WideBattle.HEIGHT, y + h)
  x, y = math.max(0, x), math.max(0, y)
  w, h = x2 - x, y2 - y
  if w > 0 and h > 0 then
    renderer:setBattleUIAnchor(x, y, w, h, anchor)
  end
end

-- One side's status box: name and level on the first line, a long HP bar
-- under it, and the numeric HP on the player's box only (the foe's exact
-- HP is never shown, like the original).
local function drawStatusPanel(battle, battler, x, y, player)
  local tx, ty = math.floor(x / 8), math.floor(y / 8)
  local tw, th = player and 15 or 16, player and 5 or 4
  Font.drawBox(tx, ty, tw, th)
  love.graphics.setColor(0, 0, 0, 1)

  local nameWidth = player and 64 or 80
  Font.draw(fitName(battler.name, nameWidth), x + 8, y + 8)
  levelAt(battle, battler, x + tw * 8 - 40, y + 8)

  HudTiles.drawHPBar(battle.data, tx + 1, ty + 2, {
    hp = shownHP(battler),
    stats = battler.mon.stats,
  }, nil, monoMode(), tw - 5, battler.shownPx)

  if player then
    Font.draw(("%3d/%3d"):format(shownHP(battler), battler.mon.stats.hp),
      x + tw * 8 - 64, y + 24)
  end
  anchorHUD(battle, x, y, tw * 8, th * 8, player and "bottom" or "top")
end

-- the party ball rows DrawAllPokeballs puts up with the intro text, moved
-- out to the wide screen's own corners
local function drawIntroBalls(battle)
  if battle.introBalls ~= true then return end
  if battle.enemyParty and
      (battle.kind == "trainer" or battle.kind == "link") then
    battle:drawBallRow(battle.enemyParty, 88, 40, -8)
  end
  battle:drawBallRow(battle.playerParty or battle.game.save.party, 216, 96, 8)
end

local function drawHUDs(battle, slide)
  -- engine/menus/pokedex.asm:581-582
  if battle.fieldCleared then return end
  local showStatus = battle:statusHUDVisible()
  if showStatus and battle.enemy and not battle.showEnemyTrainer
      and not battle.enemySendingOut and not battle:growInScale(battle.enemy)
      and slide == 0 and not battle.introBalls and not battle.enemy.fainted then
    drawStatusPanel(battle, battle.enemy, 0, 0, false)
  end

  -- No player status panel in a safari / old-man battle: no mon of the
  -- player's is out.  Nothing replaces it either -- the ball count is a menu
  -- item, not a HUD element (DisplayBattleMenu prints wNumSafariBalls inside
  -- the battle menu box, engine/battle/core.asm:2074-2079), so it rides in
  -- drawCommandMenu below like the classic layout's (#540).
  -- RemoveFaintedPlayerMon clears the player HUD (core.asm:1024-1026) (#1721)
  if showStatus and not battle.safari and battle.player and not battle.demo
      and not battle.showPlayerBack and slide == 0
      and not battle.player.fainted then
    drawStatusPanel(battle, battle.player, 184, 56, true)
  end
end

local function drawMessageBox(battle)
  Font.drawBox(0, 13, 38, 5)
  love.graphics.setColor(0, 0, 0, 1)
  -- scrollPx counts down in BattleState:tickTextScroll (logic step), not
  -- here, so the scroll speed does not follow the display refresh rate
  local off = battle.scrollPx or 0
  local ys = { 112, 128 }
  for li, line in ipairs(battle.shown or {}) do
    local y = (ys[li] or 128) + off
    local pen = 8
    for i = 1, #line do
      Font.drawCode(line[i], pen, y)
      pen = pen + Font.advanceOf(line[i])
    end
  end
  if (battle.msgWaiting or battle.msgPrompt) and battle.frame % 60 < 30 then
    Font.drawCode(0xEE, 288, 132)
  end
end

local function menuCells(text, at)
  local rows = {}
  for line in (text .. "\n"):gmatch("(.-)\n") do
    local chars = {}
    for ch in line:gmatch("[%z\1-\127\194-\244][\128-\191]*") do chars[#chars + 1] = ch end
    rows[#rows + 1] = {
      (table.concat(chars, "", 1, math.min(at, #chars)):gsub("%s+$", "")),
      (table.concat(chars, "", at + 1, #chars):gsub("^%s+", "")),
    }
  end
  return rows
end

WideBattle.menuCells = menuCells

local function drawMenuCells(text, at, x1, x2)
  for i, cells in ipairs(menuCells(text, at)) do
    Font.draw(cells[1], x1, 96 + i * 16)
    Font.draw(cells[2], x2, 96 + i * 16)
  end
end

local function drawCommandMenu(battle)
  local col = (battle.menuIndex - 1) % 2
  local row = math.floor((battle.menuIndex - 1) / 2)
  if battle.safari then
    Font.drawBox(0, 13, 38, 5)
    love.graphics.setColor(0, 0, 0, 1)
    -- data/text_boxes.asm:72
    drawMenuCells(RomText(battle.data, "SafariZoneBattleMenuText", nil), 12, 16, 168)
    -- wNumSafariBalls immediately after the label, as at hlcoord 7,14
    -- (engine/battle/core.asm:2074-2079) (#540)
    Font.draw(("%2d"):format(battle.safari.balls), 56, 112)
    Font.drawCode(0xED, col == 0 and 8 or 160, 112 + row * 16)
    return
  end

  -- the prompt on the left, the 2x2 commands on the right
  Font.drawBox(0, 13, 20, 5)
  Font.drawBox(20, 13, 18, 5)
  love.graphics.setColor(0, 0, 0, 1)
  -- The old-man / PROF.OAK catch demo has no party, so makeOldManDemo parks
  -- the WILD mon in battle.player as a placeholder (BattleState:1209).  The
  -- classic layout's demo branch never names anyone (DisplayBattleMenu,
  -- core.asm:2038-2049, just draws the menu), so naming it here printed
  -- "What will PIKACHU do?" over Oak's scripted throw (#557).  Leave the
  -- prompt side blank and run the same scripted hand the classic does.
  if battle.demo then
    -- data/text_boxes.asm:68
    drawMenuCells(RomText(battle.data, "BattleMenuText", nil), 6, 176, 240)
    Font.drawCode(0xED, 168, (battle.demoTimer or 0) <= battle:demoDelays() and 112 or 128)
    return
  end
  Font.draw(Strings("What will"), 8, 112)
  local who = battle.player and battle.player.name or ""
  Font.draw(fitName(who, 112) .. Strings(" do?"), 8, 128)
  -- data/text_boxes.asm:68
  drawMenuCells(RomText(battle.data, "BattleMenuText", nil), 6, 176, 240)
  Font.drawCode(0xED, col == 0 and 168 or 232, 112 + row * 16)
end

local function drawMoveDetails(battle, move)
  Font.drawBox(28, 13, 10, 5)
  if not move then return end
  local def = battle.data.moves[move.id]
  if not def then return end
  local maxPP = require("src.pokemon.Pokemon").maxPP(def.pp, move.ppUps)
  love.graphics.setColor(0, 0, 0, 1)
  Font.draw(("PP %2d/%2d"):format(move.pp or 0, maxPP), 232, 112)
  -- battle.data is game.data by reference (BattleState:startBattle sets it
  -- before TypeChart.load(game.data)), so this resolves through the exact
  -- same merged table TypeChart's own cache already has -- a no-op today,
  -- kept only for the same call convention as the pre-battle screens
  -- (SummaryMenu, HallOfFame) that genuinely need the explicit data.
  Font.draw(fitName(TypeChart.displayName(def.type, battle.data), 64), 232, 128)
end

local function drawMoveGrid(battle, moves, selected)
  -- The 8px font needs 28 tiles for two complete twelve-character move
  -- names plus their cursors; the details panel gets the other ten.
  Font.drawBox(0, 13, 28, 5)
  love.graphics.setColor(0, 0, 0, 1)
  for i, move in ipairs(moves or {}) do
    local col = (i - 1) % 2
    local row = math.floor((i - 1) / 2)
    local x, y = col == 0 and 16 or 120, 112 + row * 16
    local def = battle.data.moves[move.id]
    Font.draw(fitName(def and def.name or move.id or "", 96), x, y)
  end
  local col = (selected - 1) % 2
  local row = math.floor((selected - 1) / 2)
  Font.drawCode(0xED, col == 0 and 8 or 112, 112 + row * 16)
  drawMoveDetails(battle, moves and moves[selected])
end

local function drawMoveMenu(battle)
  drawMoveGrid(battle, battle.player.curMoves, battle.moveIndex)
  -- The filled cursor replaces the hollow swap marker when they share a row
  -- (PlaceMenuCursor's tilemap write, home/window.asm:184-185); drawCode blits
  -- black-on-transparent, so skip the 0xEC instead of stacking glyphs (#814).
  if battle.moveSwapIndex and battle.moveSwapIndex ~= battle.moveIndex then
    local col = (battle.moveSwapIndex - 1) % 2
    local row = math.floor((battle.moveSwapIndex - 1) / 2)
    Font.drawCode(0xEC, col == 0 and 8 or 112, 112 + row * 16)
  end
end

local function drawTextArea(battle)
  if not battle:bottomUIVisible() then return end
  if battle.phase == "messages" and (battle.current or battle.animPlaying) then
    drawMessageBox(battle)
  elseif battle.phase == "menu" then
    drawCommandMenu(battle)
  elseif battle.phase == "moveSelect" then
    drawMoveMenu(battle)
  elseif battle.phase == "mimicSelect" then
    drawMoveGrid(battle, battle.mimicMoves, battle.mimicIndex)
  else
    Font.drawBox(0, 13, 38, 5)
  end
  anchorHUD(battle, 0, WideBattle.FIELD_BOTTOM,
    WideBattle.WIDTH, WideBattle.HEIGHT - WideBattle.FIELD_BOTTOM, "bottom")
end

-- Battle animations are authored in the original 160px coordinate space.
-- Shift each complete OAM frame as one rigid group between the new player
-- and enemy anchors: drawing the whole animation through both side regions
-- would duplicate any tiles overlapping the other side's source range (most
-- visibly the send-out POOF reappearing on the far right).
function WideBattle.animationOffset(sprites)
  if not sprites or #sprites == 0 then return 0, 0 end
  local minX, maxX = math.huge, -math.huge
  for _, sprite in ipairs(sprites) do
    minX = math.min(minX, sprite.x - 8)
    maxX = math.max(maxX, sprite.x)
  end
  local center = (minX + maxX) / 2
  local t = math.max(0, math.min(1, (center - 40) / 80))
  return math.floor(20 + 116 * t + 0.5),
         math.floor(8 * (1 - t) + 0.5)
end

local function currentAnimationSprites(battle)
  if battle.animPlaying and battle.animPlayer then
    local step = battle.animPlayer.steps[battle.animPlayer.stepIndex]
    return step and step.sprites
  end
  if battle.lockedBall and battle.animPlayer then
    return battle.lockedBall
  end
end

local function drawAnimationLayer(battle)
  local sprites = currentAnimationSprites(battle)
  if not sprites or #sprites == 0 then return end
  local dx, dy = WideBattle.animationOffset(sprites)
  inRegion(0, 0, WideBattle.WIDTH, WideBattle.FIELD_BOTTOM, dx, dy,
    function() battle:drawAnimLayer(false) end)
end

-- The whole 304x144 composition for one frame.
function WideBattle.draw(battle)
  local g = love.graphics
  local renderer = battle.game and battle.game.renderer
  local extendedHUD = battle:extendedHUD() and renderer
                      and renderer.beginBattleHUDPass
                      and renderer.endBattleHUDPass
  -- The field is the display mode's paper.  Under a forced-mono mode the
  -- whole surface is remapped downstream (WideBattle.zones), so the field
  -- goes down as DMG white and comes out of that pass as the mode's paper;
  -- painting the resolved shade there would run it through the remap twice
  -- and land a shade off the letterbox the renderer fills around it.
  if not (extendedHUD and battle:extendedWorldHUD()) then
    if monoMode() then
      g.setColor(1, 1, 1, 1)
    else
      g.setColor(PaletteFX.paperShade(battle.data))
    end
    g.rectangle("fill", 0, 0, WideBattle.WIDTH, WideBattle.HEIGHT)
  end
  -- AskName clears the field the same way the classic layout does
  if battle.blankForAskName or battle.blackoutBlank or coveredByOpaqueState(battle) then return end

  local fx = battle.fx
  local sx = (fx and fx.shakeX) or 0
  local sy = (fx and fx.shakeY) or 0
  if sx == 0 and sy == 0 and fx and fx.shake and fx.shake > 0 then
    sx = battle.frame % 4 < 2 and 2 or -2
  end
  -- same 2 px/frame silhouette slide the 160px layout uses
  local slide = (battle.introSlide or 0)
                * require("src.core.Timing").BATTLE_SLIDE_PX_PER_FRAME

  -- Each side keeps its original sprite pixels and placement math: the two
  -- 160x144 OAM regions are translated apart and clipped into the wider
  -- battlefield rather than either monster being scaled.  wideRegion tells
  -- drawBattlerPic its own side window is already the clip.  A shake moves
  -- each region's clip with its contents, so a pic pushed toward a region
  -- edge is not sheared off it (a vertical shake used to clip the player's
  -- feet at FIELD_BOTTOM).
  battle.wideRegion = true
  inRegion(sx, 32 + sy, 160, WideBattle.FIELD_BOTTOM - 32, 20 + sx, 8 + sy,
    function() battle:drawPicsLayer(slide, 0, 0, "player", true) end)
  inRegion(160 + sx, sy, 144, WideBattle.FIELD_BOTTOM, 136 + sx, sy,
    function() battle:drawPicsLayer(slide, 0, 0, "enemy", true) end)
  battle.wideRegion = nil
  drawIntroBalls(battle)

  -- A battle sets rWY to 0 (engine/battle/core.asm), so the window the
  -- shakes move IS the whole screen: PredefShakeScreenHorizontally,
  -- PredefShakeScreenVertically and AnimationShakeScreenHorizontallySlow
  -- displace the HUDs and the message window along with the pics, exactly as
  -- drawClassic offsets its whole BG canvas.  Shaking only the two pic
  -- regions left the foe gliding sideways across a nailed-down screen on
  -- every applying-attack shake -- TAIL WHIP and every other status move
  -- (#562).  The OAM anim layer stays put, as it does in drawClassic.
  local function shaken(fn)
    if sx == 0 and sy == 0 then return fn() end
    g.push()
    g.translate(sx, sy)
    battle.extendedHUDOffsetX, battle.extendedHUDOffsetY = sx, sy
    fn()
    battle.extendedHUDOffsetX, battle.extendedHUDOffsetY = nil, nil
    g.pop()
  end
  drawAnimationLayer(battle)

  if extendedHUD then
    local previous = renderer:beginBattleHUDPass()
    shaken(function() drawHUDs(battle, slide) end)
    shaken(function() drawTextArea(battle) end)
    if fx and fx.flash and fx.flash > 0 and battle.frame % 4 < 2 then
      g.setColor(1, 1, 1, 0.85)
      g.rectangle("fill", 0, 0, WideBattle.WIDTH, WideBattle.HEIGHT)
    end
    renderer:endBattleHUDPass(previous)
  else
    shaken(function() drawHUDs(battle, slide) end)
    shaken(function() drawTextArea(battle) end)
  end

  if fx and fx.flash and fx.flash > 0 and battle.frame % 4 < 2 then
    g.setColor(1, 1, 1, 0.85)
    g.rectangle("fill", 0, 0, WideBattle.WIDTH, WideBattle.HEIGHT)
  end
  g.setColor(1, 1, 1, 1)
  if Runtime.wantsHook("battle.overlay") then
    Runtime.call("battle.overlay", function() end, battle)
  end
end

-- The palette zones for the wide surface.  The composition already resolves
-- species colors, paper shade and HP-bar colors itself, so the colorized
-- modes take the trueColor opt-out (`colors = false`) over the whole
-- surface; the forced-mono modes still want their whole-screen remap, and
-- get one sized to the wide surface instead of the 160x144 rectangle
-- PaletteFX.ensureZones would invent (which would leave 144 columns raw).
function WideBattle.zones()
  local w, h = WideBattle.WIDTH, WideBattle.HEIGHT
  if monoMode() then
    -- sendColors runs the mode's own substitution (CLASSIC's pea greens,
    -- the inverted permutation), exactly as it does for ensureZones' zone
    return { PaletteFX.zone(PaletteFX.GRAYS, 0, 0, w / 8 - 1, h / 8 - 1) }
  end
  return { { colors = false, x = 0, y = 0, w = w, h = h } }
end

-- 2x2 move-grid navigation: each direction moves one cell in that direction
-- and holds at the edge or an empty slot.  LEFT/RIGHT change the column and
-- UP/DOWN change the row; neither wraps or toggles to the opposite side.
function WideBattle.moveGridIndex(index, count, direction)
  if count < 1 then return nil end
  local row = math.floor((index - 1) / 2)
  local col = (index - 1) % 2
  local otherRow, otherCol = row, col
  if direction == "left" then
    otherCol = col - 1
  elseif direction == "right" then
    otherCol = col + 1
  elseif direction == "up" then
    otherRow = row - 1
  elseif direction == "down" then
    otherRow = row + 1
  else
    return index
  end
  if otherRow < 0 or otherRow > 1 or otherCol < 0 or otherCol > 1 then
    return index
  end
  local other = otherRow * 2 + otherCol + 1
  return other <= count and other or index
end

-- the slot a directional press selects, or nil when none was pressed (the
-- caller then runs its normal list navigation / A / B / SELECT handling).
-- Opposite directions on the same axis cancel out, so a left+right chord
-- (or a neutral pad reporting both) leaves the cursor where it is.
function WideBattle.navigate(index, count, input)
  local left, right = input:wasPressed("left"), input:wasPressed("right")
  local up, down = input:wasPressed("up"), input:wasPressed("down")
  if left ~= right then
    return WideBattle.moveGridIndex(index, count, left and "left" or "right")
  end
  if up ~= down then
    return WideBattle.moveGridIndex(index, count, up and "up" or "down")
  end
  return nil
end

return WideBattle
