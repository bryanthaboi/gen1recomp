-- SCREEN FADE: the colour a screen change fades through.
--
-- The cartridges white the palettes out on most screen changes, which on a
-- backlit display is a full-window flash (#3268).  CLASSIC keeps that; BLACK
-- runs the same fades for the same number of frames, but through black.

local FadeTone = {}

-- Set from applyOptions on both generations, like Letterbox.mode.
FadeTone.mode = "classic"

FadeTone.MODES = { "classic", "black" }

local LABELS = { classic = "CLASSIC", black = "BLACK" }

function FadeTone.normalize(mode)
  return mode == "black" and "black" or "classic"
end

function FadeTone.label(mode)
  return LABELS[FadeTone.normalize(mode)]
end

function FadeTone.cycle(mode)
  return FadeTone.normalize(mode) == "black" and "classic" or "black"
end

function FadeTone.setMode(mode)
  FadeTone.mode = FadeTone.normalize(mode)
  return FadeTone.mode
end

function FadeTone.applyOptions(options)
  return FadeTone.setMode(options and options.screenFade)
end

function FadeTone.isBlack() return FadeTone.mode == "black" end

-- What a fade authored as white is called and painted with: the grey level
-- of a flat sheet, and the key of the fade tables.
function FadeTone.shade() return FadeTone.isBlack() and 0 or 1 end
function FadeTone.name() return FadeTone.isBlack() and "black" or "white" end

return FadeTone
