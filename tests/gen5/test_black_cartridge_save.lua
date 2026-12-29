-- Optional BLACK_TEST_SAVE is opened read-only. Only disposable in-memory
-- copies are passed to the Lua host. No compatibility engine is required.
love=require("tests.love_stub")
local T=require("tests.harness").suite("Black cartridge save separation")
local fs=love.filesystem
local g=require("src.core.Game5").new()
local profile=require("src.core.game5.Profile").new()
profile.name="Test"
g.player,g.mode=profile,"field"
local lua=require("src.core.SaveSerializer").encode(profile)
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
fs.write(slot,lua)
fs.write(full,original)
fs.write(partner,original:reverse())
local writes=0
local function changed() writes=writes+1 end
fs.write,fs.remove=changed,changed
for _,bytes in ipairs({original,original:sub(1,32768),string.rep("\0",524288)}) do
  local file={getSize=function() return #bytes end,read=function() error("dropped file read") end}
  local ok,reason=g:importSave(file)
  T.check(not ok and reason=="unsupported" and g.hint:find("--black-compat",1,true),"drop explicitly refused")
end
local ok,reason=g:keypressed("f3")
T.check(not ok and reason=="unsupported" and g.hint:find(".sav",1,true),"no partial cartridge export")
T.eq(writes,0,"no filesystem mutations")
T.eq(fs.read(slot),lua,"Lua slot unchanged")
T.eq(fs.read(full),original,"primary unchanged")
T.eq(fs.read(partner),original:reverse(),"partner unchanged")
T.eq(image(),original,"supplied source intact")
T.check(not package.loaded["src.core.game5.native.Client"],"no compatibility client")
T.finish()
