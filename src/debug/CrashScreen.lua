-- A small, self-contained crash screen.  No game assets are needed: this can
-- run while the launcher, a mod, or the normal renderer is failing.
local CrashScreen = {}

local PALETTES = {
  red = {
    background = { 0.055, 0.065, 0.085 },
    card = { 0.105, 0.12, 0.15 },
    panel = { 0.075, 0.09, 0.115 },
    accent = { 1, 0.42, 0.43 },
  },
  blue = {
    background = { 0.055, 0.105, 0.17 },
    card = { 0.09, 0.16, 0.245 },
    panel = { 0.065, 0.125, 0.20 },
    accent = { 0.43, 0.76, 1 },
  },
}

local WHITE = { 0.97, 0.98, 1 }
local MUTED = { 0.72, 0.78, 0.85 }
local BORDER = { 0.31, 0.39, 0.48 }

local KICKER = "GEN1RECOMP  /  GAME INTERRUPTED"
local TITLE = "The game ran into a problem"
local CLOSE_LABEL = "Close game"
local COPY_LABEL = "Copy log"
local COPIED_LABEL = "Copied"

local function color(g, value, alpha)
  g.setColor(value[1], value[2], value[3], alpha or 1)
end

local function textFor(report)
  local owner = report.owner or {}
  local isMod = owner.kind == "mod"
  local source = isMod and ("Mod: " .. tostring(owner.name or owner.id or "Unknown mod"))
    or "Game itself (gen1recomp)"
  if isMod and owner.id and owner.name ~= owner.id then
    source = source .. " (" .. tostring(owner.id) .. ")"
  end

  local advice = isMod
    and "Try disabling this mod, then restart the game."
    or "Restart the game. If this happens again, share the error log."
  if not report.saved then
    advice = "The error log could not be saved. Take a photo of this screen."
  end

  return {
    source = source,
    advice = advice,
    logLabel = report.saved and "ERROR LOG" or "ERROR LOG NOT SAVED",
    logPath = tostring(report.logPath or "Save directory unavailable"),
    footer = report.saved and "Share this file when reporting the problem."
      or "Keep this screen open if you need to note the location.",
  }
end

function CrashScreen.fallbackText(report)
  local copy = textFor(report)
  local sourceLine = report.source or ("Likely source: " .. copy.source)
  if report.owner and report.owner.kind == "engine" then
    sourceLine = "Likely source: " .. copy.source
  end
  return table.concat({
    "The game ran into a problem.",
    sourceLine,
    copy.advice,
    (report.saved and "Error log: " or "Could not save error log: ")
      .. copy.logPath,
  }, "\n\n")
end

function CrashScreen.logText(report)
  if type(report.entry) == "string" and report.entry ~= "" then
    return report.entry
  end
  return table.concat({
    CrashScreen.fallbackText(report),
    tostring(report.details or ""),
  }, "\n\n")
end

local function makeFont(g, size)
  local ok, font = pcall(g.newFont, math.max(10, math.floor(size + 0.5)))
  if ok and font then return font end
  return g.getFont and g.getFont() or nil
end

local function touchDevice()
  local system = love.system
  if not system or not system.getOS then return false end
  local ok, osName = pcall(system.getOS)
  return ok and (osName == "Android" or osName == "iOS")
end

function CrashScreen.new(report, variant)
  local g = love and love.graphics
  if not g or not g.getDimensions or not g.rectangle or not g.printf then
    return nil
  end
  local w, h = g.getDimensions()
  local scale = h > w and math.min(1.4, w / 600, h / 900)
    or math.min(1.4, w / 900, h / 620)
  if scale <= 0 then return nil end
  if love.audio and love.audio.stop then pcall(love.audio.stop) end
  if love.mouse and love.mouse.setVisible then pcall(love.mouse.setVisible, true) end
  if g.setCanvas then pcall(g.setCanvas) end
  if g.reset then pcall(g.reset) end
  if g.origin then pcall(g.origin) end
  local fonts = {
    small = makeFont(g, 13 * scale),
    title = makeFont(g, 31 * scale),
    source = makeFont(g, 22 * scale),
    body = makeFont(g, 16 * scale),
    path = makeFont(g, 14 * scale),
  }
  return {
    report = report,
    copy = textFor(report),
    palette = PALETTES[variant] or PALETTES.red,
    fonts = fonts,
    scale = scale,
    scroll = 0,
    touch = touchDevice(),
    canCopy = love.system and love.system.setClipboardText and true or false,
  }
end

function CrashScreen.copyLog(screen)
  if not screen.canCopy then return false end
  local ok, result = pcall(love.system.setClipboardText,
    CrashScreen.logText(screen.report))
  if ok and result ~= false then screen.copied = true end
  return screen.copied == true
end

local function write(g, font, value, x, y, width, ink, align)
  if font and g.setFont then g.setFont(font) end
  color(g, ink)
  g.printf(value, x, y, width, align or "left")
end

local function clamp(value, low, high)
  return math.max(low, math.min(value, high))
end

local function wrappedLines(font, value, width)
  local lines = {}
  for raw in (tostring(value or "") .. "\n"):gmatch("(.-)\n") do
    local ok, _, wrapped = false, nil, nil
    if font and font.getWrap then
      ok, _, wrapped = pcall(font.getWrap, font, raw, width)
    end
    if ok and type(wrapped) == "table" and #wrapped > 0 then
      for _, line in ipairs(wrapped) do lines[#lines + 1] = line end
    elseif font and font.getWidth then
      local line = ""
      for i = 1, #raw do
        local nextLine = line .. raw:sub(i, i)
        if line ~= "" and font:getWidth(nextLine) > width then
          lines[#lines + 1] = line
          line = raw:sub(i, i)
        else
          line = nextLine
        end
      end
      lines[#lines + 1] = line
    else
      lines[#lines + 1] = raw
    end
  end
  return lines
end

local function fontHeight(font, fallback)
  return (font and font.getHeight and font:getHeight()) or fallback
end

local function textWidth(font, value, fallback)
  if font and font.getWidth then return font:getWidth(value) end
  return #value * fallback
end

local function blockHeight(font, value, width, fallback)
  return #wrappedLines(font, value, width) * fontHeight(font, fallback)
end

local function hints(screen)
  local copy = screen.copy
  local footer, controls, scrollHint
  if screen.touch then
    footer = screen.canCopy and "Tap Copy log, then paste it into your report."
      or copy.footer
    scrollHint = "Drag to scroll"
  else
    footer = copy.footer
    controls = "Esc / Start / Back: Close"
    if screen.canCopy then controls = controls .. "  /  Ctrl+C: Copy log" end
    scrollHint = "Scroll for details"
  end
  if screen.copied then controls = "Error log copied to clipboard." end
  return footer, controls, scrollHint
end

local function layout(screen)
  local g = love.graphics
  local w, h = g.getDimensions()
  local s = screen.scale
  local fonts, copy = screen.fonts, screen.copy
  local cardW = math.min(w - 32 * s, 840 * s)
  local cardH = h > w and math.min(h - 48 * s, math.max(500 * s, cardW * 1.6))
    or math.min(h - 24 * s, 500 * s)
  local x, y = (w - cardW) / 2, (h - cardH) / 2
  local left, usable = x + 34 * s, cardW - 68 * s
  local smallH = fontHeight(fonts.small, 13 * s)
  local bodyH = fontHeight(fonts.body, 16 * s)
  local box = {
    w = w, h = h, s = s, x = x, y = y,
    cardW = cardW, cardH = cardH, left = left, usable = usable,
  }

  local cy = y + 22 * s
  box.kickerY = cy
  cy = cy + blockHeight(fonts.small, KICKER, usable, 13 * s) + 6 * s
  box.titleY = cy
  cy = cy + blockHeight(fonts.title, TITLE, usable, 31 * s) + 12 * s
  box.ruleY = cy
  cy = cy + 17 * s
  box.sourceLabelY = cy
  cy = cy + smallH + 4 * s
  box.sourceY = cy
  cy = cy + blockHeight(fonts.source, copy.source, usable, 22 * s) + 8 * s
  box.adviceY = cy
  cy = cy + blockHeight(fonts.body, copy.advice, usable, 16 * s) + 16 * s
  box.panelY = cy

  local footer, controls, scrollHint = hints(screen)
  box.footer, box.controls = footer, controls
  local padX, padY, gap = 16 * s, 10 * s, 12 * s
  local buttonH = math.max(43 * s, bodyH + 2 * padY)
  local closeW = math.max(150 * s, textWidth(fonts.body, CLOSE_LABEL, 9 * s) + 2 * padX)
  local copyW = 0
  if screen.canCopy then
    copyW = math.max(150 * s, textWidth(fonts.body, COPY_LABEL, 9 * s) + 2 * padX)
  end
  local buttonsW = closeW + (screen.canCopy and (copyW + gap) or 0)
  local hintW = usable - buttonsW - 24 * s
  local stacked = hintW < usable * 0.45
  if stacked then
    hintW = usable
    if screen.canCopy then
      copyW = (usable - gap) / 2
      closeW = usable - gap - copyW
    else
      closeW = usable
    end
  end
  local footerH = blockHeight(fonts.small, footer, hintW, 13 * s)
  local controlsH = controls and blockHeight(fonts.small, controls, hintW, 13 * s) or 0
  local hintsH = footerH + (controls and (4 * s + controlsH) or 0)
  local bottom = y + cardH - 22 * s
  local buttonY, hintY, panelBottom
  if stacked then
    buttonY = bottom - buttonH
    hintY = buttonY - 12 * s - hintsH
    panelBottom = hintY - 14 * s
  else
    local rowH = math.max(buttonH, hintsH)
    buttonY = bottom - rowH + (rowH - buttonH) / 2
    hintY = bottom - rowH + (rowH - hintsH) / 2
    panelBottom = bottom - rowH - 16 * s
  end
  box.hintY, box.hintW = hintY, hintW
  box.controlsY = hintY + footerH + 4 * s
  box.close = { x = left + usable - closeW, y = buttonY, w = closeW, h = buttonH }
  if screen.canCopy then
    box.copy = { x = box.close.x - gap - copyW, y = buttonY, w = copyW, h = buttonH }
    box.copyLabel = screen.copied and COPIED_LABEL or COPY_LABEL
  end

  box.panelH = math.max(0, panelBottom - box.panelY)
  box.innerX, box.innerW = left + 18 * s, usable - 36 * s
  box.labelY = box.panelY + 12 * s
  local labelW = textWidth(fonts.small, copy.logLabel, 7 * s)
  local hintRoom = box.innerW - labelW - 12 * s
  if textWidth(fonts.small, scrollHint, 7 * s) <= hintRoom then
    box.scrollHint = scrollHint
    box.scrollHintX, box.scrollHintW = box.innerX + labelW + 12 * s, hintRoom
  end
  box.pathY = box.labelY + smallH + 6 * s
  local detailY = box.pathY
    + blockHeight(fonts.path, copy.logPath, box.innerW, 14 * s) + 8 * s
  box.area = {
    x = box.innerX, y = detailY,
    w = box.innerW,
    h = math.max(1, box.panelY + box.panelH - 10 * s - detailY),
    barX = left + usable - 23 * s,
    textW = usable - 59 * s,
  }
  return box
end

CrashScreen.layout = layout

local function point(box, x, y)
  if type(x) ~= "number" or type(y) ~= "number" then return nil, nil end
  -- Some touch hosts send normalized coordinates instead of pixels.
  if x >= 0 and x <= 1 and y >= 0 and y <= 1 then
    return x * box.w, y * box.h
  end
  return x, y
end

local function inside(rect, x, y)
  return rect ~= nil and x ~= nil
    and x >= rect.x and x <= rect.x + rect.w
    and y >= rect.y and y <= rect.y + rect.h
end

function CrashScreen.scroll(screen, amount)
  screen.scroll = clamp((screen.scroll or 0) + amount, 0,
    screen.scrollMax or math.huge)
end

function CrashScreen.scrollTo(screen, endOfLog)
  screen.scroll = endOfLog and (screen.scrollMax or math.huge) or 0
end

function CrashScreen.pointerPressed(screen, id, x, y)
  local area = screen.detailArea
  if not area then return false end
  x, y = point(layout(screen), x, y)
  if not x or x < area.x or x > area.x + area.w
      or y < area.y or y > area.y + area.h then return false end
  screen.drag = { id = id, y = y }
  if screen.scrollMax and screen.scrollMax > 0
      and x >= area.barX - 6 * screen.scale then
    screen.scroll = clamp(((y - area.y) / area.h) * screen.scrollMax,
      0, screen.scrollMax)
  end
  return true
end

function CrashScreen.pointerMoved(screen, id, x, y)
  if not screen.drag or screen.drag.id ~= id then return false end
  local _, movedY = point(layout(screen), x, y)
  y = movedY
  if not y then return false end
  CrashScreen.scroll(screen, screen.drag.y - y)
  screen.drag.y = y
  return true
end

function CrashScreen.pointerReleased(screen, id)
  if screen.drag and screen.drag.id == id then screen.drag = nil end
end

function CrashScreen.hitClose(screen, x, y)
  local box = layout(screen)
  x, y = point(box, x, y)
  return inside(box.close, x, y)
end

function CrashScreen.hitCopy(screen, x, y)
  local box = layout(screen)
  x, y = point(box, x, y)
  return inside(box.copy, x, y)
end

local function button(g, font, rect, label, fill, ink, s)
  color(g, fill)
  g.rectangle("fill", rect.x, rect.y, rect.w, rect.h, 8 * s, 8 * s)
  write(g, font, label, rect.x,
    rect.y + (rect.h - fontHeight(font, 16 * s)) / 2, rect.w, ink, "center")
end

function CrashScreen.draw(screen)
  local g = love.graphics
  local box = layout(screen)
  local s, x, y = box.s, box.x, box.y
  local cardW, cardH, left, usable = box.cardW, box.cardH,
    box.left, box.usable
  local palette, copy, fonts = screen.palette, screen.copy, screen.fonts

  g.origin()
  color(g, palette.background)
  g.clear(palette.background[1], palette.background[2], palette.background[3])
  color(g, { 0, 0, 0 }, 0.22)
  g.rectangle("fill", x + 5 * s, y + 9 * s, cardW, cardH, 14 * s, 14 * s)
  color(g, palette.card)
  g.rectangle("fill", x, y, cardW, cardH, 14 * s, 14 * s)
  color(g, palette.accent)
  g.rectangle("fill", x, y, cardW, 6 * s, 14 * s, 14 * s)

  write(g, fonts.small, KICKER, left, box.kickerY, usable, palette.accent)
  write(g, fonts.title, TITLE, left, box.titleY, usable, WHITE)
  color(g, BORDER, 0.55)
  g.rectangle("fill", left, box.ruleY, usable, 1 * s)

  write(g, fonts.small, "Likely source", left, box.sourceLabelY, usable, MUTED)
  write(g, fonts.source, copy.source, left, box.sourceY, usable, WHITE)
  write(g, fonts.body, copy.advice, left, box.adviceY, usable, MUTED)

  color(g, palette.panel)
  g.rectangle("fill", left, box.panelY, usable, box.panelH, 9 * s, 9 * s)
  write(g, fonts.small, copy.logLabel,
    box.innerX, box.labelY, box.innerW, palette.accent)
  if box.scrollHint then
    write(g, fonts.small, box.scrollHint,
      box.scrollHintX, box.labelY, box.scrollHintW, MUTED, "right")
  end
  write(g, fonts.path, copy.logPath, box.innerX, box.pathY, box.innerW, WHITE)

  local area = box.area
  screen.detailArea = area
  if screen.wrapWidth ~= area.textW then
    screen.detailLines = wrappedLines(fonts.path,
      screen.report.details or "No further details available.", area.textW)
    screen.wrapWidth = area.textW
  end
  local font = fonts.path
  local lineH = fontHeight(font, 12 * s) * 1.25
  screen.lineHeight = lineH
  screen.scrollMax = math.max(0, #screen.detailLines * lineH - area.h)
  screen.scroll = clamp(screen.scroll or 0, 0, screen.scrollMax)
  local clipX, clipY, clipW, clipH
  if g.getScissor then clipX, clipY, clipW, clipH = g.getScissor() end
  if g.setScissor then
    g.setScissor(math.floor(area.x), math.floor(area.y),
      math.ceil(area.textW), math.ceil(area.h))
  end
  local first = math.floor(screen.scroll / lineH) + 1
  local last = math.min(#screen.detailLines,
    math.ceil((screen.scroll + area.h) / lineH) + 1)
  for i = first, last do
    write(g, font, screen.detailLines[i], area.x,
      area.y + (i - 1) * lineH - screen.scroll, area.textW, MUTED)
  end
  if g.setScissor then
    if clipX then g.setScissor(clipX, clipY, clipW, clipH)
    else g.setScissor() end
  end
  if screen.scrollMax > 0 then
    color(g, BORDER, 0.7)
    g.rectangle("fill", area.barX, area.y, 4 * s, area.h, 2 * s, 2 * s)
    local thumbH = math.min(area.h, math.max(15 * s,
      area.h * area.h / (area.h + screen.scrollMax)))
    local thumbY = area.y + (area.h - thumbH)
      * (screen.scroll / screen.scrollMax)
    color(g, palette.accent)
    g.rectangle("fill", area.barX, thumbY, 4 * s, thumbH, 2 * s, 2 * s)
  end

  write(g, fonts.small, box.footer, left, box.hintY, box.hintW, MUTED)
  if box.controls then
    write(g, fonts.small, box.controls, left, box.controlsY, box.hintW, WHITE)
  end
  if box.copy then
    button(g, fonts.body, box.copy, box.copyLabel, BORDER, WHITE, s)
  end
  button(g, fonts.body, box.close, CLOSE_LABEL, palette.accent,
    palette.background, s)
end

return CrashScreen
