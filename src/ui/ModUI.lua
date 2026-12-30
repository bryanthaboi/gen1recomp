-- The widget toolkit as the stable mod-facing surface (mod.ui): the six
-- widgets plus TextBox, Font and Theme, the screen push, and the
-- descriptor-list helpers for the menu-injection hooks.  Widgets load on
-- first touch so a headless loader never drags the render stack in.

local ModUI = {}

local MODULES = {
  Menu = "src.ui.Menu",
  ListMenu = "src.ui.ListMenu",
  ChoiceBox = "src.ui.ChoiceBox",
  QuantityBox = "src.ui.QuantityBox",
  NamingScreen = "src.ui.NamingScreen",
  PicBox = "src.ui.PicBox",
  PokemonIcon = "src.ui.PokemonIcon",
  TextBox = "src.render.TextBox",
  Font = "src.render.Font",
  Theme = "src.ui.Theme",
}

local function onGame3()
  local GameVersion = require("src.core.GameVersion")
  local version = GameVersion.get()
  return version ~= nil and GameVersion.generation(version) == 3
end

local function onDS()
  local GameVersion = require("src.core.GameVersion")
  local version = GameVersion.get()
  local generation = version ~= nil and GameVersion.generation(version)
  return generation == 4 or generation == 5
end

setmetatable(ModUI, { __index = function(t, key)
  local path = MODULES[key]
  if not path then return nil end
  local perGeneration = key == "TextBox" or key == "Font"
  if perGeneration and onGame3() then
    return require("src.ui.game3.mod_ui")[key]
  end
  if key == "PokemonIcon" and onDS() then return require("src.mods.DSScreens").PokemonIcon end
  if key == "TextBox" and onDS() then return require("src.mods.DSScreens").TextBox end
  local module = require(path)
  if not perGeneration then rawset(t, key, module) end
  return module
end })

function ModUI.push(game, id, ...)
  if onGame3() then return require("src.ui.game3.mod_ui").push(game, id, ...) end
  if onDS() then return require("src.mods.DSScreens").push(game, id, ...) end
  return require("src.ui.Screens").push(game, id, ...)
end

local legacy
function ModUI.forApi(apiLevel)
  if (tonumber(apiLevel) or 1) >= 3 then return ModUI end
  if not legacy then
    legacy = setmetatable({
      push = function(game, id, ...)
        return require("src.ui.Screens").push(game, id, ...)
      end,
    }, { __index = function(_, key)
      if key == "TextBox" or key == "Font" then return require(MODULES[key]) end
      return ModUI[key]
    end })
  end
  return legacy
end

local function indexOf(items, label)
  for i, item in ipairs(items) do
    if item.label == label then return i end
  end
  return nil
end

-- anchored on stable labels so mods place entries without counting rows;
-- a missing anchor appends, which keeps the entry reachable either way
function ModUI.insertBefore(items, anchorLabel, item)
  local i = indexOf(items, anchorLabel)
  table.insert(items, i or (#items + 1), item)
  return items
end

function ModUI.insertAfter(items, anchorLabel, item)
  local i = indexOf(items, anchorLabel)
  table.insert(items, i and (i + 1) or (#items + 1), item)
  return items
end

function ModUI.removeLabel(items, label)
  for i = #items, 1, -1 do
    if items[i].label == label then table.remove(items, i) end
  end
  return items
end

-- Oak speech step-list helpers (intro.oak_speech.build).  Anchored on
-- stable step.id values the same way insertBefore anchors on labels.
local function stepIndex(steps, id)
  for i, step in ipairs(steps) do
    if step.id == id then return i end
  end
  return nil
end

function ModUI.insertStepBefore(steps, anchorId, step)
  local i = stepIndex(steps, anchorId)
  table.insert(steps, i or (#steps + 1), step)
  return steps
end

function ModUI.insertStepAfter(steps, anchorId, step)
  local i = stepIndex(steps, anchorId)
  table.insert(steps, i and (i + 1) or (#steps + 1), step)
  return steps
end

function ModUI.removeStep(steps, id)
  for i = #steps, 1, -1 do
    if steps[i].id == id then table.remove(steps, i) end
  end
  return steps
end

return ModUI
