-- The settings of mods in the OPTIONS screen of the real HeartGold game.
package.path="./?.lua;./?/init.lua;"..package.path
local cart=require("tests.gen4.support.johto").open()
if not cart then print("HeartGold mod settings skipped (set HEARTGOLD_ROM or SOULSILVER_ROM)") return end
local version=cart.version
local T=require("tests.modkit")
love.audio=nil
require("src.core.GameVersion").set(version)
local game=require("tests.gen4.support.field_run").new(cart,require("tests.gen4.support.goldenrod_save")(0,155)).game
game.options=game.options or require("src.core.SaveData").defaultOptions()
game.effect,game.applyOptions=function() end,function() end
require("tests.support.ds_mod_settings")(T,game,game.options,version,function()
  return require("src.core.game4.Recomp").new(game)
end)
T.finish("gen4 mod settings")
