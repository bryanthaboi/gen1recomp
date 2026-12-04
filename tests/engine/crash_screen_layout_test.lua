package.path = "./?.lua;./?/init.lua;" .. package.path
_G.love = require("tests.love_stub")

local T = require("tests.harness")
local check = T.check

local width, height = 640, 576
love.graphics.getDimensions = function() return width, height end

local ADVANCE = 0.55

local function newFont(a, b)
  local px = (type(a) == "number" and a) or b or 12
  local font = {}
  function font.getHeight() return px end
  function font.getWidth(_, text) return #tostring(text) * px * ADVANCE end
  function font.getWrap(_, text, limit)
    local lines, line = {}, ""
    for token in tostring(text):gmatch("%S+") do
      local word = token
      local joined = line == "" and word or (line .. " " .. word)
      if font:getWidth(joined) <= limit then
        line = joined
      else
        if line ~= "" then lines[#lines + 1] = line end
        local fit = math.max(1, math.floor(limit / (px * ADVANCE)))
        while font:getWidth(word) > limit do
          lines[#lines + 1] = word:sub(1, fit)
          word = word:sub(fit + 1)
        end
        line = word
      end
    end
    if line ~= "" or #lines == 0 then lines[#lines + 1] = line end
    local widest = 0
    for _, l in ipairs(lines) do widest = math.max(widest, font:getWidth(l)) end
    return widest, lines
  end
  return font
end

local font, clipped, texts
love.graphics.newFont = newFont
love.graphics.setFont = function(f) font = f end
love.graphics.getFont = function() return font end
love.graphics.setScissor = function(x) clipped = x ~= nil end
love.graphics.getScissor = function() return nil end
love.graphics.printf = function(value, x, y, limit, align)
  local widest, lines = font:getWrap(tostring(value), limit)
  local left = x
  if align == "right" then left = x + limit - widest
  elseif align == "center" then left = x + (limit - widest) / 2 end
  texts[#texts + 1] = {
    text = tostring(value), x = left, y = y, w = widest,
    h = #lines * font:getHeight(), lines = #lines, clipped = clipped,
  }
end

local function overlaps(a, b)
  return a.x < b.x + b.w - 0.01 and b.x < a.x + a.w - 0.01
    and a.y < b.y + b.h - 0.01 and b.y < a.y + a.h - 0.01
end

local function find(label)
  for _, t in ipairs(texts) do
    if t.text == label then return t end
  end
end

local function corners(screen, hit, t)
  return hit(screen, t.x + 0.5, t.y + 0.5)
    and hit(screen, t.x + t.w - 0.5, t.y + t.h - 0.5)
end

local copied
local osName = "Android"
love.system.getOS = function() return osName end
love.system.setClipboardText = function(value) copied = value end

package.loaded["src.debug.CrashScreen"] = nil
local CrashScreen = require("src.debug.CrashScreen")

local trace = { "src/core/game3/display.lua:642: attempt to index a nil value",
  "stack traceback:" }
for i = 1, 30 do trace[#trace + 1] = "\tsrc/core/game3/frame" .. i .. ".lua:1: in function" end
local function makeReport(fields)
  local r = {
    owner = { kind = "engine", name = "gen1recomp" },
    source = "Likely source: gen1recomp",
    logPath = "/storage/emulated/0/Android/data/com.theboisclub.pokemonred/files/save/pokemon-love2d/lua-error.log",
    details = table.concat(trace, "\n"),
    saved = true,
  }
  for k, v in pairs(fields or {}) do r[k] = v end
  return r
end

local variants = {
  { "touch", "Android", makeReport() },
  { "touch copied", "Android", makeReport(), true },
  { "touch unsaved", "Android", makeReport({ saved = false }) },
  { "touch long mod", "Android", makeReport({ owner = { kind = "mod",
    name = "Extremely Long Community Randomizer Mod Name", id = "extremely_long_randomizer_id" } }) },
  { "keyboard", "OS X", makeReport() },
  { "keyboard copied", "OS X", makeReport(), true },
}
local sizes = {
  { 407, 904, "portrait phone" },
  { 444, 986, "tall portrait phone" },
  { 360, 740, "small portrait phone" },
  { 904, 407, "landscape phone" },
  { 800, 600, "fallback window" },
  { 480, 360, "minimum window" },
  { 1920, 1080, "desktop" },
  { 407, 904, "rotated to landscape", 904, 407 },
  { 904, 407, "rotated to portrait", 407, 904 },
}

local function textsOf()
  local shown = {}
  for _, t in ipairs(texts) do shown[#shown + 1] = t.text end
  return table.concat(shown, "\n")
end

for _, variant in ipairs(variants) do
  for _, size in ipairs(sizes) do
    osName = variant[2]
    width, height = size[1], size[2]
    local screen = CrashScreen.new(variant[3], "red")
    if size[4] then width, height = size[4], size[5] end
    local name = variant[1] .. " " .. size[3] .. " " .. width .. "x" .. height
    if variant[4] and CrashScreen.copyLog then CrashScreen.copyLog(screen) end
    texts = {}
    CrashScreen.draw(screen)
    local free = {}
    for _, t in ipairs(texts) do
      if not t.clipped and t.text ~= "" then free[#free + 1] = t end
    end
    local clash
    for i = 1, #free do
      for j = i + 1, #free do
        if not clash and overlaps(free[i], free[j]) then
          clash = free[i].text .. " | " .. free[j].text
        end
      end
    end
    check(clash == nil, name .. ": no two text blocks overlap (" .. tostring(clash) .. ")")
    local escaped
    for _, t in ipairs(free) do
      if t.x < 0 or t.y < 0 or t.x + t.w > width or t.y + t.h > height then
        escaped = t.text
      end
    end
    check(escaped == nil, name .. ": all text stays on screen (" .. tostring(escaped) .. ")")
    local area = screen.detailArea
    local covered
    for _, t in ipairs(free) do
      if area and overlaps(t, area) then covered = t.text end
    end
    check(covered == nil, name .. ": the details panel is clear of other text ("
      .. tostring(covered) .. ")")
    check(area and area.h >= 3 * (screen.lineHeight or math.huge),
      name .. ": the details panel shows at least three log lines")
    local closeLabel = find("Close game")
    check(closeLabel and closeLabel.lines == 1
        and corners(screen, CrashScreen.hitClose, closeLabel),
      name .. ": Close game sits on one line inside its button")
    local copyLabel = find(variant[4] and "Copied" or "Copy log")
    check(copyLabel and copyLabel.lines == 1 and CrashScreen.hitCopy ~= nil
        and corners(screen, CrashScreen.hitCopy, copyLabel),
      name .. ": the copy button label sits on one line inside its button")
    check(copyLabel and closeLabel and not overlaps(copyLabel, closeLabel),
      name .. ": the copy and close buttons do not overlap")
    local shown = textsOf()
    if variant[2] == "Android" then
      check(not shown:find("Ctrl+C", 1, true) and not shown:find("Esc /", 1, true),
        name .. ": touch devices get no keyboard hints")
      check(shown:find("Tap Copy log", 1, true) ~= nil,
        name .. ": touch devices are told to tap Copy log")
    elseif not variant[4] then
      check(shown:find("Ctrl+C: Copy log", 1, true) ~= nil,
        name .. ": keyboard hints name the full-log copy")
    end
    if variant[4] then
      check(shown:find("copied to clipboard", 1, true) ~= nil,
        name .. ": the screen confirms the copy")
    end
  end
end

osName = "Android"
width, height = 407, 904
love.graphics.isActive = function() return true end
love.graphics.present = function() end
love.graphics.clear = function() end
love.window.isOpen = function() return true end
love.timer.sleep = function() end
package.preload["src.core.LaunchOptions"] = function()
  error("startup probe", 0)
end
package.loaded["src.core.LaunchOptions"] = nil
pcall(dofile, "main.lua")

local pending = {}
love.event = {
  pump = function() end,
  poll = function()
    return function()
      local event = table.remove(pending, 1)
      if event then return unpack(event) end
    end
  end,
}
texts = {}
local loop = love.errorhandler("src/core/game3/display.lua:642: touch copy probe")
check(type(loop) == "function", "the crash screen opens on a touch device")
loop()
local copyLabel = find("Copy log")
check(copyLabel ~= nil, "the crash screen draws a Copy log button")
if copyLabel then
  copied = nil
  pending[1] = { "touchpressed", "finger", copyLabel.x + copyLabel.w / 2,
    copyLabel.y + copyLabel.h / 2, 0, 0, 1 }
  texts = {}
  check(loop() == nil, "tapping Copy log keeps the crash screen open")
  check(type(copied) == "string"
      and copied:find("touch copy probe", 1, true) ~= nil
      and copied:find("stack traceback", 1, true) ~= nil
      and copied:find("lua-error.log", 1, true) ~= nil,
    "tapping Copy log copies the error, traceback and log path")
  local shown = {}
  for _, t in ipairs(texts) do shown[#shown + 1] = t.text end
  check(table.concat(shown, "\n"):find("copied to clipboard", 1, true) ~= nil,
    "the screen confirms the copy")
end

T.finish()
