-- Prepared Gym save. Generate the trainer pose from the movement command
-- without replaying the battle, then save at the upper switch landing.
love=require("tests.love_stub")
local T=require("tests.harness").suite("Black Gym trainer save")
local source=os.getenv("BLACK_ROM")
if not source then print("Black Gym trainer save skipped (set BLACK_ROM)") return end
local file=assert(io.open(source,"rb"))
local cart=require("src.import.gen5.Cart").open(file:read("*a"))
file:close()
local Persistence=require("src.core.game5.Persistence")
local Profile=require("src.core.game5.Profile")
local Dragons=require("src.core.game5.field.Dragons")
local field=require("src.core.game5.Field").new(cart)
local p=Profile.new()
local g={player=p,field=field,battle=require("src.core.game5.Battle").new(cart)}
p.name,p.stage,p.starter="Test",5,495
p.party[1]=g.battle:mon(497,55,20)
p.map,p.rail,p.x,p.y,p.dir="zone:121",41,0,0,"down"
local zone=assert(field:zone(p.map))
local r=require("src.import.gen5.Binary").reader(cart:member("a/0/5/7",zone.script))
local at=0x3ad
assert(zone.script==242 and r.u16(at)==0x64 and r.u16(at+2)==9)
local s={g=g,zone=zone,r=r,moves={{id=9,at=at}}}
local commands=require("src.core.game5.script.Commands")
local animate=coroutine.create(function() commands[0x65](s) end)
assert(coroutine.resume(animate))
assert(field:animate(p,g.walkScene,1))
assert(coroutine.resume(animate))
field:clearAnimation()
local actor=p.services.objects[p.map][9]
T.same(actor,{x=3,y=0,rail=40,dir="up"},"trainer ends on the last rail tile")
p.vars[0x40a9]=1
p.rail,p.x,p.y,p.dir,p.upper=nil,22,27,"right",true
local state=Dragons.initial()
state[2]={state=3,side0=0,side1=1}
Dragons.setState(p,state)
require("src.core.game5.Identity").restore(g.battle.data,p)
assert(Persistence.write(g,"slot1"))
local loaded=assert(Persistence.read(g,"slot1"))
T.same(loaded,p,"Continue preserves the upper plane, switches and trainer")
local fs=love.filesystem
local path="saves/black/slot1.lua"
local original=assert(fs.read(path))
local function refuse(reason)
  local ok,why=Persistence.write(g,"slot1")
  T.check(not ok and why=="invalid" and fs.read(path)==original
    and not fs.getInfo(path..".bak") and not fs.getInfo(path..".tmp"),reason)
end
actor.x,actor.y=1,-2
refuse("grid displacement cannot become a rail lane")
actor.x,actor.y=4,0
refuse("rail endpoint is beyond the last tile")
actor.x,actor.rail=3,41
refuse("wrong actor rail")
actor.rail=40
p.services.dragons[2].state=0
refuse("inconsistent switch state")
p.services.dragons[2].state=3
p.rail=40
refuse("upper plane and rail cannot coexist")
T.same(Persistence.read(g,"slot1"),loaded,"good save still readable")
T.finish()
