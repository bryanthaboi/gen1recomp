-- OPTIONS > MODS on a DS game, for a mod with every kind of setting.
return function(T, game, options, version, new)
  local DSHost = require("src.mods.DSHost")
  local SaveData = require("src.core.SaveData")
  local function find(menu, id)
    local page = menu:top()
    for i, row in ipairs(page.view or page.items) do if row.id == id or row.id == "option:" .. id then page.index = i return row end end
  end
  T.eq(find(new(), "mods"), nil, "without a mod there is no MODS row")

  love.filesystem.write("mods/tuner/manifest.json",
    '{"id":"tuner","name":"Tuner","version":"1.0","api":3,"games":["' .. version .. '"],"entry":"main.lua"}')
  love.filesystem.write("mods/tuner/main.lua", [[
    local mod = ...
    mod.options:define({
      { key = "on", label = "Tuned", type = "toggle", default = true },
      { key = "mode", type = "choice", choices = { { "Low", 1 }, { "High", 2 } }, default = 1 },
      { key = "count", type = "number", min = 1, max = 5, step = 2, default = 4 },
      { key = "name", type = "text", maxLen = 8, default = "Hi" },
      { key = "more", type = "toggle", default = false, visible_if = { key = "mode", equals = 2 } },
    })
    mod.exports.get = function(key) return mod.options:get(key) end
    mod.exports.supported = mod:supports("events", "mod.options_changed")
    mod.exports.heard = {}
    mod.events:on("mod.options_changed", function(ev)
      table.insert(mod.exports.heard, ev.mod .. "." .. ev.key .. "=" .. tostring(ev.value))
    end)
  ]])
  love.filesystem.write("mods/quiet/manifest.json",
    '{"id":"quiet","name":"Quiet","version":"1.0","api":3,"games":["' .. version .. '"],"entry":"main.lua"}')
  love.filesystem.write("mods/quiet/main.lua", "")
  DSHost.start(game, version)
  local out = assert(game.mods and game.mods.exports.tuner)
  T.eq(out.supported, true, "the event is supported")
  local writes, write = 0, game.writeOptions
  game.writeOptions = function() writes = writes + 1 return true end

  local menu = new()
  T.eq(find(menu, "mods").value(), "1", "one mod has settings")
  menu:action("z")
  T.eq(#menu:top().view, 1, "and is listed")
  T.eq(menu:top().view[1].label, "Tuner", "by name")
  menu:action("z")
  T.eq(menu:top().title, "Tuner", "its page opens")
  T.eq(#menu:top().view, 5, "with the settings that apply and the reset")

  T.eq(find(menu, "on").value(), "ON", "a toggle")
  menu:action("z")
  T.eq(out.get("on"), false, "changes in the running mod")
  T.eq(find(menu, "on").value(), "OFF", "and on the screen")
  T.eq(options.modOptions.tuner.on, false, "and in the options")
  T.eq(writes, 1, "which are written once")
  T.eq(out.heard[1], "tuner.on=false", "and the mod is told")
  find(menu, "mode") menu:action("right")
  T.eq(out.get("mode"), 2, "a choice")
  T.eq(#menu:top().view, 6, "brings up the setting that depends on it")
  T.eq(menu:top().view[menu:top().index].id, "option:mode", "and keeps the cursor")
  find(menu, "count") menu:action("right")
  T.eq(out.get("count"), 5, "a number stays inside its limits")
  menu:action("left")
  T.eq(out.get("count"), 3, "and goes back down")
  T.eq(find(menu, "name").value(), "Hi", "text shows")
  menu:action("z")
  T.eq(menu:top().title, "Tuner", "and opens nothing")
  writes = 0
  find(menu, "__reset") menu:action("z")
  T.eq(out.get("on"), true, "the reset puts all back")
  T.eq(#menu:top().view, 5, "with the page")
  T.eq(writes, 1, "in one write")
  menu:action("x") menu:action("x")
  T.check(find(menu, "mods") ~= nil, "B leads back to OPTIONS")
  game.writeOptions = write
  DSHost.close(game)
  love.filesystem.remove("mods/tuner/manifest.json")
  love.filesystem.remove("mods/quiet/manifest.json")
end
