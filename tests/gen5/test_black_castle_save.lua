-- Prepared saves on two tiles that exchange walkability after member 556.
-- All slot writes, including the damaged primary, use the memory filesystem.
local source=os.getenv("BLACK_ROM")
if not source then print("Black castle save skipped (set BLACK_ROM)") return end
love=require("tests.love_stub")
local T=require("tests.harness").suite("Black castle save")
local Persistence=require("src.core.game5.Persistence")
local Serializer=require("src.core.SaveSerializer")
local file=assert(io.open(source,"rb"))
local cart=require("src.import.gen5.Cart").open(file:read("*a"))
file:close()
local p=require("src.core.game5.Profile").new()
local g={player=p,field=require("src.core.game5.Field").new(cart),
  battle=require("src.core.game5.Battle").new(cart)}
p.name,p.stage,p.starter="Test",5,495
p.party[1]=g.battle:mon(497,55,20)
p.map,p.x,p.y,p.dir="zone:278",14,8,"up"
p.vars[0x40b6]=5 -- 556 e15 has already placed the castle's visitors
local fs,path=love.filesystem,"saves/black/slot1.lua"
require("src.core.game5.Identity").restore(g.battle.data,p)
assert(Persistence.write(g,"slot1"))
local base=assert(fs.read(path))
local before=assert(Persistence.read(g,"slot1"))
T.same(before,p,"base layout without a selector")
p.x,p.y,p.vars[0x4034]=15,11,0x1209
assert(Persistence.write(g,"slot1"))
local changed=assert(fs.read(path))
local after,exists,recovered=Persistence.read(g,"slot1")
T.check(exists and not recovered,"Continue selects the changed primary")
T.same(after,p,"selector and new floor survive serialization")
T.eq(g.field:cell(after,0,0),608,"restored layout")

-- A well-formed selector can still leave the saved player inside a wall.
p.vars[0x4034]=0
local ok,why=Persistence.write(g,"slot1")
T.check(not ok and why=="invalid","reject a position on the wrong layout")
T.check(fs.read(path)==changed and fs.read(path..".bak")==base and not fs.getInfo(path..".tmp"),
  "failed write leaves both layouts intact")
local invalid=assert(Serializer.decode(changed))
invalid.vars[0x4034]=0
local damaged=Serializer.encode(invalid)
assert(fs.write(path,damaged))
local restored,found,backup=Persistence.read(g,"slot1")
T.check(found and backup,"fall back when the selector and position disagree")
T.same(restored,before,"backup uses its own layout")
T.check(fs.read(path)==damaged and fs.read(path..".bak")==base,"recovery read is non-destructive")
T.finish()
