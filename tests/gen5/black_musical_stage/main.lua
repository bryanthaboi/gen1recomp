-- Isolated muted LÖVE visual check for the offline Pokémon Musical stage
-- (#6001): renders single-screen and dual-screen views across opening,
-- appeal-open, and post-appeal states using supplied cartridge data.
local function verify()
  local file = assert(io.open(assert(os.getenv("BLACK_ROM")), "rb"))
  local cart = require("src.import.gen5.Cart").open(file:read("*a"))
  file:close()

  local Outfit = require("src.core.game5.activities.Outfit")
  local Judging = require("src.core.game5.activities.MusicalJudging")
  local Moving = require("src.core.game5.activities.MusicalStage")
  local Scene = require("src.core.game5.activities.MusicalScene")
  local MusicalView = require("src.core.game5.activities.MusicalView")
  local Font = require("src.core.game5.Font")
  local Text = require("src.core.game5.Text")
  local Battle = require("src.core.game5.Battle")
  local Options = require("src.core.game5.Options")

  local showIdx = 1
  local showArc = assert(cart:archive("a/1/1/" .. showIdx), "missing a/1/1/1 show archive")
  local propArc = assert(cart:archive("a/0/4/5"), "missing a/0/4/5 prop archive")

  local mon = {id = 499, level = 20, form = 0, shiny = true}
  local outfit = assert(Outfit.new(cart, mon))
  assert(Outfit.equip(outfit, 28) and Outfit.equip(outfit, 63) and Outfit.equip(outfit, 8))

  local stage = assert(Judging.new(
    showArc.member(0), showArc.member(2), propArc.member(101), outfit, 0, function() return 0 end))
  stage.mon = mon
  stage.show = showIdx
  stage.title = "A Sweet Soirée"
  stage.outfit = outfit
  stage.appeals = 0
  stage.actors[stage.player].species = mon.id
  stage.moving = Moving.new(stage.timeline, function(i) return cart:member(Moving.archive, i) end,
    stage.actors, stage.player)
  stage.scene = Scene.new(cart, showArc.member(0):byte(1))
  local function step(hand)
    local accepted = stage:step(hand)
    stage.moving:step(stage.window and stage.player)
    return accepted
  end

  local text = Text.new(cart)
  local font = Font.new(cart)
  local small = Font.new(cart, 1)
  local battle = Battle.new(cart, font, small, text)
  local options = Options.new(cart, font, small, text)
  local g = {
    cart = cart,
    text = text,
    font = font,
    small = small,
    battle = battle,
    options = options,
    musical = stage,
    mode = "musical",
    time = 0,
  }

  local topCanvas = love.graphics.newCanvas(256, 192)
  local botCanvas = love.graphics.newCanvas(256, 192)
  local depth = love.graphics.newCanvas(256, 192, {format = "depth24stencil8", readable = false})

  local function render(target, index, label)
    love.graphics.setCanvas({target, depthstencil = depth})
    love.graphics.clear(0, 0, 0, 1, 0, 1)
    MusicalView.draw(g, index)
    love.graphics.setCanvas()
    assert(not stage.error, "render error in " .. label .. ": " .. tostring(stage.error))
    local img = target:newImageData()
    if label and os.getenv("BLACK_FRAMES") then
      local out = assert(io.open(os.getenv("BLACK_FRAMES") .. "/" .. label .. ".png", "wb"))
      out:write(img:encode("png"):getString())
      out:close()
    end
    return img
  end

  local function diffPixels(a, b, x0, y0, x1, y1)
    local n = 0
    for v = y0, y1 do
      for u = x0, x1 do
        local r1, g1, b1 = a:getPixel(u, v)
        local r2, g2, b2 = b:getPixel(u, v)
        if math.abs(r1 - r2) + math.abs(g1 - g2) + math.abs(b1 - b2) > 0.05 then n = n + 1 end
      end
    end
    return n
  end

  local function nonBlack(img, x0, y0, x1, y1)
    local n = 0
    for v = y0, y1 do
      for u = x0, x1 do
        local r, gg, b = img:getPixel(u, v)
        if r + gg + b > 0.25 then n = n + 1 end
      end
    end
    return n
  end

  -- 1. Opening phase (single-screen + dual-screen top/bottom).
  for _ = 1, 400 do step() end
  g.time = stage.tick / 60
  local openSingle = render(topCanvas, nil, "opening_single")
  local openTop = render(topCanvas, 1, "opening_top")
  local openBot = render(botCanvas, 2, "opening_bottom")

  -- 2. Advance into Appeal Open window.
  while stage.tick <= stage.timeline.openTick + 5 do step() end
  g.time = stage.tick / 60
  local readySingle = render(topCanvas, nil, "ready_single")
  local readyBot = render(botCanvas, 2, "ready_bottom")

  -- 3. Trigger Left hand Appeal (slot 7 / marker 14) and render active/spent state.
  assert(step(7), "slot 7 appeal accepted when open")
  stage.appeals = 1
  g.time = stage.tick / 60
  local activeSingle = render(topCanvas, nil, "active_single")
  local activeBot = render(botCanvas, 2, "active_bottom")

  -- 4. Verify render-error capture does not throw out of MusicalView.draw.
  local broken = {
    musical = stage,
    font = {draw = function() error("forced draw failure") end, width = function() return 10 end},
    small = {draw = function() error("forced draw failure") end, width = function() return 10 end},
  }
  MusicalView.draw(broken, nil)
  assert(stage.error and stage.error:find("forced draw failure", 1, true),
    "MusicalView.draw must record stage.error on render failure")
  stage.error = nil

  local stagePx = nonBlack(openSingle, 0, 24, 255, 130)
  local leftBtnPx = nonBlack(readySingle, 16, 144, 48, 176)
  local rightBtnPx = nonBlack(readySingle, 208, 144, 240, 176)
  local openToReadyDiff = diffPixels(openSingle, readySingle, 0, 120, 255, 191)
  local readyToActiveDiff = diffPixels(readySingle, activeSingle, 0, 24, 255, 191)
  local dualBotDiff = diffPixels(openBot, activeBot, 0, 24, 255, 191)
  local topNonBlack = nonBlack(openTop, 0, 24, 255, 160)

  for _, img in ipairs({openSingle, openTop, openBot, readySingle, readyBot, activeSingle, activeBot}) do
    img:release()
  end

  print(string.format(
    "stagePx=%d topPx=%d leftBtnPx=%d rightBtnPx=%d openToReady=%d readyToActive=%d dualBotDiff=%d",
    stagePx, topNonBlack, leftBtnPx, rightBtnPx, openToReadyDiff, readyToActiveDiff, dualBotDiff))
  assert(stagePx >= 2000, "performers/stage not visible (" .. stagePx .. ")")
  assert(topNonBlack >= 2000, "dual-screen top stage not visible (" .. topNonBlack .. ")")
  assert(leftBtnPx >= 400 and rightBtnPx >= 400, "hand buttons not visible")
  assert(openToReadyDiff >= 300, "opening -> ready state not visually distinct")
  assert(readyToActiveDiff >= 250, "ready -> active/used state not visually distinct")
  assert(dualBotDiff >= 250, "dual-screen bottom did not update after Appeal")
end

function love.load()
  local ok, err = xpcall(verify, debug.traceback)
  love.graphics.setCanvas()
  print(ok and "Black Musical stage view passed" or err)
  love.event.quit(ok and 0 or 1)
end
