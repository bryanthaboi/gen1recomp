-- Coaster state stays in the slot after leaving the gym. Exercise the
-- actual save codec with an in-memory field and no cartridge dependency.
love=require("tests.love_stub")
local T=require("tests.harness").suite("Black coaster saves")
local Profile=require("src.core.game5.Profile")
local Persistence=require("src.core.game5.Persistence")
local Serializer=require("src.core.SaveSerializer")
local fs=love.filesystem
local path="saves/black/slot1.lua"
local p=Profile.new()
p.name="Test"
p.services={care={},claimed={},visited={},objects={}}
local g={player=p,field={tile=function() return "floor" end}}
T.check(Persistence.write(g,"slot1"),"older save without coaster")
local older=fs.read(path)
local progress={switches={1,0,1,0},trainers={true,false}}
p.services.coaster=progress
T.check(Persistence.write(g,"slot1"),"save coaster state")
local current=fs.read(path)
T.same(Persistence.read(g,"slot1"),p,"Continue preserves switches and trainer gates")
T.eq(fs.read(path..".bak"),older,"older save retained")

local function reject(state,label)
  p.services.coaster=state
  local ok,reason=Persistence.write(g,"slot1")
  T.check(not ok and reason=="invalid",label)
  local bad=Serializer.encode(p)
  fs.write("saves/black/slot2.lua",bad)
  local loaded,found,recovered,err=Persistence.read(g,"slot2")
  T.check(not loaded and found and not recovered and err=="damaged","refuse stored "..label)
end
reject(false,"false record")
reject({switches={1,0,[4]=1},trainers=progress.trainers},"sparse switches")
reject({switches={0,1,0,2},trainers=progress.trainers},"invalid switch")
reject({switches=progress.switches,trainers={true,0}},"non-boolean gate")
reject({switches=progress.switches,trainers=progress.trainers,ride={}},"transient ride")
T.check(fs.read(path)==current and fs.read(path..".bak")==older and not fs.read(path..".tmp"),
  "invalid writes leave both generations intact")

fs.write("saves/black/slot2.lua.bak",current)
local restored,exists,recovered=Persistence.read(g,"slot2")
T.check(exists and recovered and restored,"recover valid backup behind malformed state")
T.same(restored and restored.services.coaster,progress,"restore exact switches and trainer gates")
T.finish()
