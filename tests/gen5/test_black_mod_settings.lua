-- The settings of mods in the OPTIONS screen of the real Black game.
package.path="./?.lua;./?/init.lua;"..package.path
local path=os.getenv("BLACK_ROM")
if not path then print("Black mod settings skipped (set BLACK_ROM)") return end
local T=require("tests.modkit")
love.audio=nil
require("src.core.GameVersion").set("black")
local f=assert(io.open(path,"rb"))
local cart=require("src.import.gen5.Cart").open(f:read("*a"))
f:close()
local game=require("src.core.Game5").new()
game:init(cart,{blackMusicVol=0,blackSfxVol=0})
game:scene("field")
game:press("start")
require("tests.support.ds_mod_settings")(T,game,game.host,"black",function()
  return require("src.core.game5.Recomp").new(game)
end)
T.finish("Black mod settings")
