-- The MODS row in the OPTIONS screen of the DS games: the settings that the
-- running mods define. Rows and saving are the mod manager's (ManagerState),
-- the pages are the screen's own. Mods are turned on and off in the launcher.
local DSHost = require("src.mods.DSHost")
local ManagerState = require("src.mods.ManagerState")
local OptionsMenu = require("src.ui.OptionsMenu")
local Strings = require("src.core.Strings")
local ModSettings = {}

local function settings(loader, host, mod, schema)
  local changed
  local manager = setmetatable({ cursor = 1, notify = function() end, game = {
    mods = loader, save = { options = host.options }, writeOptions = function() changed = true end,
  } }, ManagerState)
  local page = OptionsMenu.new(host, { rows = {} })
  local function build()
    local id = page.view[page.index] and page.view[page.index].id
    local rows = manager:buildOptionRows(mod, schema)
    for i, row in ipairs(rows) do
      -- Apart from the screen's own rows, which Black knows by ID.
      row.id, row.label = "option:" .. row.id, tostring(row.label)
      local value = row.value
      row.value = function() return tostring(value() or "") end
      if row.id == id then page.index = i end
      -- A number and a text open a screen of the Game Boy games there. Here
      -- numbers have the arrows, and text is typed in the launcher.
      local change = row.step or row.id == "option:__reset" and row.activate or function() end
      local function run(...)
        change(...)
        if changed then changed = nil host:writeOptions() end
        build()
      end
      row.step, row.activate = row.step and run, not row.step and run or nil
    end
    page.rows, page.view = rows, rows
  end
  build()
  page.title = mod.name or mod.id
  return page
end

-- nil when no running mod has settings, so without one the screen stays the same.
function ModSettings.row(game)
  local loader = DSHost.active(game)
  if not loader then return nil end
  local list = {}
  for _, mod in ipairs(loader:status().loaded) do
    local schema = ManagerState.schemaFor({ game = { mods = loader } }, mod)
    if type(schema) == "table" and #schema > 0 then
      list[#list + 1] = { id = "mod:" .. mod.id, label = mod.name or mod.id,
        value = function() return Strings("%d OPTIONS", #schema) end,
        activate = function(host) host.stack:push(settings(loader, host, mod, schema)) end }
    end
  end
  if #list == 0 then return nil end
  return { id = "mods", label = Strings("MODS"),
    value = function() return tostring(#list) end,
    activate = function(host) host.stack:push(OptionsMenu.new(host, { rows = list })) end }
end

return ModSettings
