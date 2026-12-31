-- Mod settings on the DS OPTIONS screens whose labels are numbers or whose
-- keys match a row of the screen itself. ROM-free.
love = require("tests.love_stub")
local T = require("tests.harness").suite("DS mod settings")
local Runtime = require("src.mods.Runtime")
require("src.core.GameVersion").set("black")
local game = require("src.core.Game5").new()
game.text = { get = function(_, _, i) return "T" .. i end }
game.menu, game.audio, game.player, game.field = {}, { effect = function() end }, {}, {}
game.writeOptions = function() return true end
local speed
game.options = { drawTop = function(_, _, _, shown) speed = shown end }
game.mods = {
  game = game, events = Runtime.events, hooks = Runtime.hooks, modOptions = {},
  optionSchemas = { tuner = {
    { key = "textSpeed", type = "toggle", default = true },
    { key = "size", label = 7, type = "choice", choices = { { 1, 1 }, { 2, 2 } }, default = 1 },
  } },
  status = function() return { loaded = { { id = "tuner", name = "Tuner" } } } end,
}
local Recomp = require("src.core.game5.Recomp")
local menu = Recomp.new(game)
for i, row in ipairs(menu:top().view) do if row.id == "mods" then menu:top().index = i end end
menu:action("z")
menu:action("z")
local page = menu:top()
T.eq(page.title, "Tuner", "the page of the mod opens")
T.check(pcall(Recomp.drawTop, menu), "a setting named textSpeed draws the upper screen")
T.eq(speed, nil, "and shows no text sample")
menu:action("z")
T.eq(game.mods.modOptions.tuner.textSpeed, false, "its key is kept in the options")
menu:action("down")
menu:action("right")
T.eq(page.view[page.index].label, "7", "a number as a label is shown as text")
T.eq(page.view[page.index].value(page.game), "2", "and so is the name of a choice")
T.eq(game.mods.modOptions.tuner.size, 2, "while its value stays a number")
menu:action("down")
menu:action("z")
T.eq(game.mods.modOptions.tuner.size, 1, "the reset still works")
T.finish()
