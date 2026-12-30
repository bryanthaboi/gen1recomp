_G.love = require("tests.love_stub")
local payload
love.system = {getOS=function() return "Android" end,
  updateShortcuts=function(list) payload=table.concat(list,",") return true end}
love.filesystem.getInfo=function() end
love.filesystem.read=function() end
love.filesystem.getDirectoryItems=function() return {} end
require("src.core.SaveData").saveOptions=function() return true end
require("src.import.SecretGames").HIDDEN = {}
local R=require("src.import.RomImporter")
local versions=require("src.core.GameVersion").ORDER
local checks, missing={}, "red"
R.isReady=function(v)
  checks[v]=(checks[v] or 0)+1
  return v~=missing
end
for _,force in ipairs({false,true}) do
  checks={}
  local r=R.new(nil,{forceImport=force})
  assert(payload=="blue,yellow,gold,silver",payload)
  assert(not r.ready.red and r.ready.blue==not force)
  for _,v in ipairs(versions) do assert(checks[v]==1,v.." checks "..tostring(checks[v])) end
end
missing="blue"
assert(R.syncAndroidShortcuts("crystal"))
assert(payload=="crystal,red,yellow,gold",payload)
