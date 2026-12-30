-- Offline Pokémon Musical stage presentation and accessible hand-action
-- button layout (#6001). Renders only supplied cartridge species sprites,
-- Prop names (bank 79), and live MusicalJudging stage timing/state.
-- MusicalScene draws the stage itself.
local Buttons = require("src.core.game5.menu.Buttons")
local MusicalView = {
  -- IRBO OV132 +0x229C..+0x22D2: button 0 (left, center x=32) -> slot 7
  -- (marker 14); button 1 (right, center x=224) -> slot 8 (marker 15).
  leftButton = {x = 16, y = 144, w = 33, h = 33, x1 = 16, x2 = 48, y1 = 144, y2 = 176, slot = 7, marker = 14},
  rightButton = {x = 208, y = 144, w = 33, h = 33, x1 = 208, x2 = 240, y1 = 144, y2 = 176, slot = 8, marker = 15},
}

local floor = math.floor
local white = {1, 1, 1}
local black = {0, 0, 0}
local dim = {0.72, 0.76, 0.84}
local readyColor = {0.42, 0.92, 0.62}
local activeColor = {0.98, 0.86, 0.34}
local spentColor = {0.58, 0.60, 0.66}

local function contains(rect, x, y)
  return type(x) == "number" and type(y) == "number"
    and x >= rect.x1 and x <= rect.x2 and y >= rect.y1 and y <= rect.y2
end

function MusicalView.hit(x, y)
  if contains(MusicalView.leftButton, x, y) then return 7 end
  if contains(MusicalView.rightButton, x, y) then return 8 end
end

local function label(font, text, x, y, align, color)
  font:draw(text, x, y, {align = align, color = color or white, shadow = black})
end

local function trim(font, text, maxW)
  if font:width(text) <= maxW then return text end
  local chars = {}
  for c in text:gmatch("[^\128-\191][\128-\191]*") do
    chars[#chars + 1] = c
  end
  while #chars > 1 and font:width(table.concat(chars) .. ".") > maxW do
    chars[#chars] = nil
  end
  return table.concat(chars) .. "."
end

local function propName(g, prop)
  if not prop then return "Empty" end
  if g.text and g.text.get then
    local ok, name = pcall(g.text.get, g.text, 79, prop.id + 3)
    if ok and type(name) == "string" and name ~= "" then return name end
  end
  return "Prop " .. tostring(prop.id)
end

local function stagePhase(stage)
  local tl = stage.timeline
  local tick = stage.tick or 0
  if not tl then return "Stage", false end
  if tick <= tl.openTick then return "Opening", false end
  if tick <= tl.closeTick then return "Appeal Open", true end
  if tick <= tl.endTick then return "Finale", false end
  return "Closing", false
end

local function handStatus(stage, slot, isOpen)
  local actor = stage.actors and stage.actors[stage.player]
  local prop = actor and actor.props and actor.props[slot]
  if not prop then return nil, "Empty", false end
  if prop.credited then return prop, "Scored", false end
  if prop.spent then return prop, "Used", false end
  if (actor.busy or 0) > 0 then return prop, "Busy", false end
  if not isOpen then return prop, "Wait", false end
  return prop, "Ready", true
end

local function drawHeader(g, stage)
  local lg = love.graphics
  local title = stage.title or "Musical"
  if g.options and g.options.drawHeader then
    g.options:drawHeader(title)
  else
    lg.setColor(0.16, 0.14, 0.28, 1)
    lg.rectangle("fill", 0, 0, 256, 22)
    lg.setColor(white)
    label(g.font, title, 8, 3)
  end
  local tl = stage.timeline
  local tick = stage.tick or 0
  local total = tl and tl.endTick or 0
  local rem = total > 0 and math.ceil(math.max(0, total - tick) / 60) or 0
  local phase, isOpen = stagePhase(stage)
  label(g.small, phase .. "  " .. rem .. "s", 248, 5, "right", isOpen and readyColor or dim)
end

local function drawProgress(lg, stage, y)
  local tl = stage.timeline
  local total = tl and tl.endTick or 0
  local tick = stage.tick or 0
  local ratio = total > 0 and math.max(0, math.min(1, tick / total)) or 0
  lg.setColor(0.06, 0.06, 0.12, 0.9)
  lg.rectangle("fill", 8, y, 240, 6)
  if tl and total > 0 then
    local xOpen = 8 + floor(240 * math.min(1, tl.openTick / total))
    local xClose = 8 + floor(240 * math.min(1, tl.closeTick / total))
    lg.setColor(0.22, 0.42, 0.56, 0.8)
    lg.rectangle("fill", xOpen, y, math.max(1, xClose - xOpen), 6)
  end
  lg.setColor(0.42, 0.86, 0.96, 1)
  lg.rectangle("fill", 8, y, floor(240 * ratio), 6)
  lg.setColor(white)
end

local function actorName(g, stage, i, actor)
  if stage.names and type(stage.names[i]) == "string" and stage.names[i] ~= "" then
    return stage.names[i]
  end
  if i == stage.player and stage.mon and g.battle and g.battle.label then
    return g.battle:label(stage.mon)
  end
  if actor and actor.species and g.battle and g.battle.name then
    return g.battle:name(actor.species)
  end
  return "Performer " .. tostring(i + 1)
end

local function drawHandButton(g, stage, rect, sideLabel, keyLabel, isOpen)
  local lg = love.graphics
  local prop, status, canUse = handStatus(stage, rect.slot, isOpen)
  g.buttons = g.buttons or Buttons.new(g.cart, g.font)
  local cx = rect.x + floor(rect.w / 2)
  label(g.small, trim(g.small, propName(g, prop), 62), cx, rect.y - 12, "center", prop and white or spentColor)
  if canUse then
    lg.setColor(0.18, 0.44, 0.34, 0.96)
  elseif prop and not prop.spent then
    lg.setColor(0.20, 0.22, 0.34, 0.95)
  else
    lg.setColor(0.14, 0.14, 0.20, 0.92)
  end
  lg.rectangle("fill", rect.x, rect.y, rect.w, rect.h)
  lg.setColor(canUse and readyColor or (prop and dim or spentColor))
  lg.rectangle("line", rect.x + 0.5, rect.y + 0.5, rect.w - 1, rect.h - 1)
  lg.setColor(white)
  label(g.small, sideLabel, cx, rect.y + 4, "center", canUse and readyColor or dim)
  label(g.small, keyLabel, cx, rect.y + 18, "center", canUse and activeColor or dim)
  label(g.small, status, cx, rect.y + rect.h + 2, "center", canUse and activeColor or spentColor)
end

local function drawControls(g, stage, fullBottom)
  local lg = love.graphics
  local phase, isOpen = stagePhase(stage)
  if fullBottom then
    lg.setColor(0.09, 0.08, 0.15, 1)
    lg.rectangle("fill", 0, 0, 256, 192)
    lg.setColor(white)
    drawHeader(g, stage)
    drawProgress(lg, stage, 26)
    local actor = stage.actors and stage.actors[stage.player]
    local equipped = {}
    if actor and actor.props then
      for slot = 0, 8 do
        if actor.props[slot] then
          equipped[#equipped + 1] = propName(g, actor.props[slot])
        end
      end
    end
    label(g.small, "Performer: " .. actorName(g, stage, stage.player, actor), 10, 38, "left", activeColor)
    label(g.small, "Appeals used: " .. tostring(stage.appeals or 0), 10, 52, "left", white)
    if stage.window and stage.window.left then
      label(g.small, "Spotlight: " .. tostring(stage.window.left), 246, 52, "right", readyColor)
    end
    label(g.small, "Props (" .. #equipped .. "):", 10, 70, "left", dim)
    local rows = math.max(3, math.ceil(#equipped / 2))
    for i, name in ipairs(equipped) do
      label(g.small, "- " .. trim(g.small, name, 108), i <= rows and 14 or 132,
        84 + (i - 1) % rows * (rows > 3 and 10 or 13), "left", white)
    end
  else
    drawProgress(lg, stage, 4)
  end

  drawHandButton(g, stage, MusicalView.leftButton, "L", "Left", isOpen)
  drawHandButton(g, stage, MusicalView.rightButton, "R", "Right", isOpen)

  if not fullBottom then
    label(g.small, phase, 10, 12, "left", isOpen and readyColor or white)
    label(g.small, "Appeals: " .. tostring(stage.appeals or 0), 128, 12, "center", white)
    label(g.small, "B: Cancel", 246, 12, "right", white)
    return
  end
  label(g.small, phase, 128, 138, "center", isOpen and readyColor or white)
  label(g.small, "Appeals: " .. tostring(stage.appeals or 0), 128, 152, "center", dim)
  label(g.small, "B: Cancel", 128, 168, "center", dim)
end

local function drawInner(g, stage, index)
  if index == 2 then
    drawControls(g, stage, true)
    return
  end
  stage.scene:draw(g, stage)
  if index == nil then drawControls(g, stage, false) end
end

-- Overlay 132 +0x356 fades in over six ticks. State 4 at +0x3c4 then
-- counts to 60 before the show. The fade at +0x39a ends it.
MusicalView.lead = 67

function MusicalView.shade(stage)
  local shown = MusicalView.lead - (stage.lead or 0)
  if shown < 6 then return 1 - shown / 6 end
  return stage.fade and math.min(1, (7 - stage.fade) / 6) or 0
end

function MusicalView.draw(g, index)
  local stage = g and g.musical
  if not stage or stage.error then return end
  local ok, err = pcall(drawInner, g, stage, index)
  if not ok then stage.error = tostring(err) return end
  local shade = MusicalView.shade(stage)
  if shade > 0 then
    love.graphics.setColor(0, 0, 0, shade)
    love.graphics.rectangle("fill", 0, 0, 256, 192)
    love.graphics.setColor(1, 1, 1, 1)
  end
end

return MusicalView
