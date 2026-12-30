-- Optional BLACK_TEST_SAVE is opened read-only. Only disposable in-memory
-- copies are passed to Black.
love=require("tests.love_stub")
local T=require("tests.harness").suite("Black cartridge save separation")
local fs=love.filesystem
local g=require("src.core.Game5").new()
local profile=require("src.core.game5.Profile").new()
profile.name="Test"
g.player,g.mode=profile,"field"
local bytesBefore=require("src.core.SaveSerializer").encode(profile)
local slot="saves/black/slot1.lua"
local full="saves/black/full/saves/pokeblack.sav"
local partner="saves/black/partner/saves/pokeblack.sav"
local source=os.getenv("BLACK_TEST_SAVE")
local function image()
  if not source then return string.rep("\255",524288) end
  local f=assert(io.open(source,"rb"))
  local bytes=f:read("*a")
  f:close()
  assert(#bytes==524288)
  return bytes
end
local original=image()
fs.write(slot,bytesBefore)
fs.write(full,original)
fs.write(partner,original:reverse())
local writes=0
local function changed() writes=writes+1 end
fs.write,fs.remove=changed,changed
for _,bytes in ipairs({original,original:sub(1,32768),string.rep("\0",524288)}) do
  local file={getSize=function() return #bytes end,read=function() error("dropped file read") end}
  local ok,reason=g:importSave(file)
  T.check(not ok and reason=="unsupported" and g.hint=="Import .sav files from the launcher.","drop explicitly refused")
end
T.eq(writes,0,"no filesystem mutations")
local export
package.loaded["src.import.SaveFileIO"]={exportActiveSlot=function(version) export=version return true,"/saves/exports/black/test.sav" end}
T.check(g:keypressed("f3") and export=="black" and g.hint=="Exported test.sav","F3 exports the last save")
T.eq(fs.read(slot),bytesBefore,"Black slot unchanged")
T.eq(fs.read(full),original,"primary unchanged")
T.eq(fs.read(partner),original:reverse(),"partner unchanged")
T.eq(image(),original,"supplied source intact")
T.eq(g.player,profile,"refusals preserve the active adventure")
T.finish()
