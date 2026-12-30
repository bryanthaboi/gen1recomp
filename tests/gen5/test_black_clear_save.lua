-- Prepared save boundary only. Run the supplied home-return script once,
-- without simulating a battle outcome, playing credits or opening user slots.
love=require("tests.love_stub")
love.audio=nil
local T=require("tests.harness").suite("Black first-clear save")
local source=os.getenv("BLACK_ROM")
if not source then print("Black first-clear save skipped (set BLACK_ROM)") return end
require("src.core.GameVersion").set("black")
local Save=require("src.core.SaveData")
local Serializer=require("src.core.SaveSerializer")
local Runtime=require("src.mods.Runtime")
local Lifecycle=require("src.core.game5.Lifecycle")
local Persistence=require("src.core.game5.Persistence")
local Script=require("src.core.game5.script.Script")
local file=assert(io.open(source,"rb"))
local cart=require("src.import.gen5.Cart").open(file:read("*a"))
file:close()
local fs=love.filesystem
assert(Save.persistenceFs()==fs)
Save.setActiveSlot("black","slot1")
local path="saves/black/slot1.lua"
local g=require("src.core.Game5").new()
g:init(cart,{blackMusicVol=0,blackSfxVol=0})
local p=g.player
p.name,p.stage,p.starter="Test",5,495
p.party[1]=g.battle:mon(497,55)
p.party[1].hp=1
-- Start from a restored profile, including any earlier opening migrations.
assert(require("src.core.game5.Profile").restore(p,g.field,g.battle))
g.mods={game=g,events=Runtime.events,hooks=Runtime.hooks,modSave={probe={value=7}},migrations={}}
g.modStatus={loaded={{id="probe",version="1.0",api=3}}}
Lifecycle.enter(g,true)
local modData=p.modData
T.check(Lifecycle.write(g),"ordinary save before the event")
local before=assert(fs.read(path))
T.check(not Lifecycle.firstClear(g) and fs.read(path)==before,"being at home cannot grant a clear")

p.dir="up"
assert(Script.clearEvent(g))
T.check(p.flags[0x960] and p.party[1].hp==p.party[1].maxHp,"script unlocked and healed")
T.check(p.map=="bedroom" and p.x==5 and p.y==6 and p.dir=="down","script returned home")
T.check(not p.postgame and p.credits==0 and fs.read(path)==before,"script alone has not saved")
local ready=Serializer.encode(p)
local meta=p.meta
local function interrupt(suffix)
  local write=fs.write
  fs.write=function(name,bytes)
    if name==path..suffix then return write(name,bytes:sub(1,20)) end
    return write(name,bytes)
  end
  local ok,reason=Lifecycle.firstClear(g)
  fs.write=write
  T.check(not ok and reason=="io","detect interrupted write to slot1"..suffix)
  T.check(Serializer.encode(p)==ready and p.meta==meta,"retry retains exact pre-write state")
  T.check(g.player==p and p.modData==modData and g.mods.modSave==modData,"keep adopted mod storage")
end
interrupt(".tmp")
local prior,_,recovered=Persistence.read(g)
T.check(prior and not prior.postgame and not recovered and fs.read(path)==before,
  "failed staging leaves the previous save usable")
interrupt("")
local staged,exists,fromStage=Persistence.read(g)
T.check(staged and exists and fromStage and staged.postgame and staged.credits==1,
  "Continue recovers the first clear after an interrupted main write")
T.eq(fs.read(path..".bak"),before,"previous save remains the backup")
T.check(Lifecycle.firstClear(g),"retry the write without replaying the event")
local committed=assert(fs.read(path))
T.check(not fs.getInfo(path..".tmp") and p.postgame and p.credits==1,"one committed clear")
T.check(g.player==p and p.modData==modData and g.mods.modSave==modData,"commit preserves adoption")
local q,hasFile,fromBackup=Persistence.read(g)
T.check(hasFile and not fromBackup,"Continue uses the committed save")
T.same(q,p,"Continue preserves the script state and party")
T.same(q.flags,staged.flags,"identical unlocks after recovery and retry")
T.same(q.vars,staged.vars,"recovery and retry agree before script return")
T.eq(q.vars[0x40b6],Serializer.decode(ready).vars[0x40b6],"later script assignment stays deferred")
T.check(q.modData.probe.value==7 and q.meta.playthroughId==meta.playthroughId,"same mod data and identity")
g.player=q
Lifecycle.enter(g,false)
local backup=fs.read(path..".bak")
T.check(not Lifecycle.firstClear(g) and q.credits==1,"Continue cannot issue a second first clear")
local resumed=Serializer.encode(q)
T.check(not Script.clearEvent(g) and Serializer.encode(q)==resumed and g.mods.modSave==q.modData,
  "repeat entry cannot award unlocks or detach the adopted save")
T.check(fs.read(path)==committed and fs.read(path..".bak")==backup,"no rotation on duplicate clear")
T.finish()
