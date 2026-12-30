-- Windowed vs borderless (desktop) fullscreen.

local VideoMode = {}

VideoMode.MODES = { "windowed", "borderless" }
VideoMode.DEFAULT = "windowed"

local LABELS = {
  windowed = "WINDOWED",
  borderless = "BORDERLESS",
}

function VideoMode.normalize(mode)
  if mode == "borderless" then return "borderless" end
  return VideoMode.DEFAULT
end

function VideoMode.modeLabel(mode)
  return LABELS[VideoMode.normalize(mode)] or LABELS[VideoMode.DEFAULT]
end

function VideoMode.fixedDisplay()
  if not love or not love.system or not love.system.getOS then return false end
  local osName = love.system.getOS()
  return osName == "Android" or osName == "iOS" or osName == "NX"
    or osName == "PS4"
end

VideoMode.isMobile = VideoMode.fixedDisplay

-- Cycle windowed <-> borderless (dir ignored; two modes).
function VideoMode.cycle(mode, _dir)
  return VideoMode.normalize(mode) == "borderless" and "windowed" or "borderless"
end

-- On macOS updateMode changes the size SDL will restore on leaving
-- fullscreen. Use the windowed size even when only changing Retina density.
local windowed
local enabledRetina = false
function VideoMode.retina(high)
  local win = love and love.window
  if not (win and win.updateMode) or love._os ~= "OS X" or high == enabledRetina then return end
  local w, h, flags = win.getMode()
  if flags.highdpi == high then return end
  local x, y = flags.x, flags.y
  if flags.fullscreen and windowed then
    w, h, x, y = windowed.w, windowed.h, windowed.x, windowed.y
  end
  if win.updateMode(w, h, { highdpi = high, fullscreen = false, x = x, y = y }) then
    enabledRetina = high
    if flags.fullscreen then win.setFullscreen(true, flags.fullscreentype) end
  end
end

-- Push the mode into the live window.  Safe when love.window is missing.
function VideoMode.apply(mode)
  if VideoMode.fixedDisplay() then return end
  if not love or not love.window or not love.window.setFullscreen then return end
  mode = VideoMode.normalize(mode)
  if mode == "borderless" then
    if love._os == "OS X" and love.window.getMode then
      local w, h, flags = love.window.getMode()
      if flags.fullscreen and flags.fullscreentype == "desktop" then return end
      if not flags.fullscreen then windowed = { w = w, h = h, x = flags.x, y = flags.y } end
    end
    -- "desktop" = borderless fullscreen matching the display
    love.window.setFullscreen(true, "desktop")
  else
    love.window.setFullscreen(false)
  end
end

function VideoMode.applyOptions(opts)
  VideoMode.apply(opts and opts.videoMode)
end

return VideoMode
