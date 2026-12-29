package.path="./?.lua;./?/init.lua;"..package.path
local path=os.getenv("BLACK_ROM")
if not path then return end
love=require("tests.love_stub")
love.audio=nil
local Game5=require("src.core.Game5")
local Cart=require("src.import.gen5.Cart")
local SaveData=require("src.core.SaveData")
assert(SaveData.persistenceFs()==love.filesystem,"memory-only test")
local file=assert(io.open(path,"rb"))
local cart=Cart.open(file:read("*a"))
file:close()
require("src.core.GameVersion").set("black")
for choice=1,3 do
  local game=Game5.new()
  game:init(cart,{})
  require("tests.support.black_route")(game,choice,function(name)
    if os.getenv("POKEPORT_TEST_VERBOSE") then print(name, game.mode, game.player.map, game.player.stage) end
  end)
  local continued=Game5.new()
  continued:init(cart,{})
  continued:press("a")
  require("tests.support.black_title")(continued)
  assert(continued.mode=="titlesave")
  continued:press("down")
  continued:press("a")
  for _=1,27 do continued:update(1/60) end
  assert(continued.mode=="confirm")
  if continued:printing() then continued:press("a") end
  continued:press("b")
  assert(continued.mode=="title")
  for _=1,5 do continued:update(0.1) end
  continued:press("a")
  for _=1,26 do continued:update(0.1) end
  continued:press("a")
  assert(continued.mode=="startrow")
  for _=1,27 do continued:update(1/60) end
  assert(continued.mode=="season")
  continued:press("a")
  assert(continued.mode=="field" and continued.player.map=="route" and #continued.player.party==2)
  assert(continued.player.starter==game.player.starter)
  continued:reset()
  game:reset()
  local filename=SaveData.saveFilename("black")
  for _,ext in ipairs({"",".tmp",".bak"}) do love.filesystem.remove(filename..ext) end
end
