-- Draw the same RECOMP button through the legacy and unified registries.
-- Only this in-memory loader fixture may target the HeartGold preview.
package.path = "./?.lua;./?/init.lua;" .. package.path
local T = require("tests.harness")
local Session = require("tests.support.heartgold_session")
local c = Session.start({ canRestart = false })
local Targets = require("src.mods.ModTargets")
local eligible = Targets.eligible
local options = c.SaveData.loadOptions()
c.SaveData.setModEnabled(options, "labels", true, "heartgold")
c.SaveData.setModForced(options, "labels", true, "heartgold")
assert(c.SaveData.saveOptions(options))
Targets.eligible = function(version, generation)
  if version == "heartgold" then return generation == nil or generation == 4 end
  return eligible(version, generation)
end

local function drawn(game, label)
  c.enterHgContinueMenu(game)
  local ink = "|" .. c.openHgRecompLabels(game) .. "|"
  T.check(ink:find("|" .. label .. "|", 1, true), "RECOMP draws " .. label .. " in " .. ink)
end

for _, api in ipairs({ 2, 3 }) do
  c.files["mods/labels/manifest.json"] = ([=[
    {"id":"labels","name":"Labels","version":"1.0.0","entry":"main.lua","api":%d,"games":["gold"]}
  ]=]):format(api)
  c.files["mods/labels/main.lua"] = [[
    local mod = ...
    local e = mod.exports
    e.value, e.reason = mod.content.strings:override("BACK", "EXIT" .. mod.manifest.api)
    if mod.manifest.api == 3 then
      e.allowed = mod:supports("content", "strings")
      e.read = mod.content.strings:get("BACK")
      e.text, e.why = mod:supports("content", "text")
      e.result, e.denied = mod.content.text:override("BACK", "WRONG")
      e.mon, e.detail = mod.content.pokemon:get("PIKACHU")
    end
  ]]
  local game = c.play("heartgold")
  local e = assert(game.mods.exports.labels, table.concat(game.mods.errors, " / "))
  local label = "EXIT" .. api
  T.eq(e.value, label, "API " .. api .. " override: " .. tostring(e.reason))
  if api == 3 then
    T.eq(e.allowed, true, "strings capability")
    T.eq(e.read, label, "read the registered string")
    T.eq(e.text, false, "cartridge text remains unavailable")
    T.eq(e.result, nil, "cartridge text write refused")
    T.check(e.why and e.why:find("text", 1, true), "refusal names text")
    T.eq(e.denied, e.why, "capability and write agree")
    T.eq(e.mon, nil, "species read refused")
    T.check(e.detail and e.detail:find("pokemon", 1, true), "refusal names pokemon")
  end
  drawn(game, label)
  T.check(love.quit(), "return to launcher")
  T.eq(c.Strings("BACK"), "BACK", "launcher restored after API " .. api)
end

Targets.eligible = eligible
local red = c.play("red")
T.eq(red.mods.exports.labels, nil, "HeartGold override never enabled the mod on Red")
T.eq(c.Strings("BACK"), "BACK", "subsequent Red has no override")
T.check(love.quit(), "return from Red")
local locked = c.play("heartgold")
T.eq(locked.mods, nil, "normal boot still locked")
drawn(locked, "BACK")
Session.restore()
T.finish("heartgold_mod_strings")
