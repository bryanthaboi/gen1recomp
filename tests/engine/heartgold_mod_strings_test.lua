-- The real HeartGold Options screen uses API 3 strings only while enabled.
package.path = "./?.lua;./?/init.lua;" .. package.path
local T = require("tests.harness")
local Session = require("tests.support.heartgold_session")
local c = Session.start({ canRestart = false })
local function drawn(game, label)
  c.enterHgContinueMenu(game)
  local ink = "|" .. c.openHgRecompLabels(game) .. "|"
  T.check(ink:find("|" .. label .. "|", 1, true), "Options draws " .. label .. " in " .. ink)
end

c.files["mods/labels/manifest.json"] = [[
  {"id":"labels","name":"Labels","version":"1.0.0","entry":"main.lua","api":3,"games":["heartgold"]}
]]
c.files["mods/labels/main.lua"] = [[
  local mod = ...
  local e = mod.exports
  e.value, e.reason = mod.content.strings:override("BACK", "EXIT")
  e.allowed = mod:supports("content", "strings")
  e.read = mod.content.strings:get("BACK")
  e.text, e.why = mod:supports("content", "rom_text")
  e.result, e.denied = mod.content.rom_text:override("BACK", "WRONG")
  e.mon, e.detail = mod.content.tilesets:get("OVERWORLD")
]]
local game = c.play("heartgold")
local e = assert(game.mods.exports.labels, table.concat(game.mods.errors, " / "))
T.eq(e.value, "EXIT", "API 3 override: " .. tostring(e.reason))
T.eq(e.allowed, true, "strings capability")
T.eq(e.read, "EXIT", "read the registered string")
T.eq(e.text, false, "cartridge text remains unavailable")
T.eq(e.result, nil, "cartridge text write refused")
T.check(e.why and e.why:find("rom_text", 1, true), "refusal names rom_text")
T.eq(e.denied, e.why, "capability and write agree")
T.eq(e.mon, nil, "species read refused")
T.check(e.detail and e.detail:find("tilesets", 1, true), "refusal names tilesets")
drawn(game, "EXIT")
T.check(love.quit(), "return to launcher")
T.eq(c.Strings("BACK"), "BACK", "launcher restored after API 3")

local red = c.play("red")
T.eq(red.mods.exports.labels, nil, "HeartGold override never enabled the mod on Red")
T.eq(c.Strings("BACK"), "BACK", "subsequent Red has no override")
T.check(love.quit(), "return from Red")
local options = c.SaveData.loadOptions()
c.SaveData.setModEnabled(options, "labels", false, "heartgold")
assert(c.SaveData.saveOptions(options))
local disabled = c.play("heartgold")
T.eq(disabled.mods, nil, "disabled mod leaves no loader")
drawn(disabled, "BACK")
Session.restore()
T.finish("heartgold_mod_strings")
