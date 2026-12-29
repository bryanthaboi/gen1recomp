-- Two legal positions share the same coordinates at the forest crossing.
-- Exercise Continue against the supplied map with only in-memory saves.
love=require("tests.love_stub")
local T=require("tests.harness").suite("Black forest crossing saves")
local source=os.getenv("BLACK_ROM")
if not source then print("Black forest crossing skipped (set BLACK_ROM)") return end
local file=assert(io.open(source,"rb"))
local cart=require("src.import.gen5.Cart").open(file:read("*a"))
file:close()
local Profile=require("src.core.game5.Profile")
local Persistence=require("src.core.game5.Persistence")
local p=Profile.new()
local g={player=p,field=require("src.core.game5.Field").new(cart),
  battle=require("src.core.game5.Battle").new(cart)}
local fs=love.filesystem
local path="saves/black/slot1.lua"
p.name,p.stage,p.starter="Test",5,495
p.party[1]=g.battle:mon(495,20)
p.map,p.x,p.y,p.dir="zone:155",25,48,"right"
p.flags[551],p.flags[636],p.vars[0x40aa]=true,true,3
T.check(Persistence.write(g,"slot1"),"save beneath the log")
local lower=fs.read(path)
T.same(Persistence.read(g,"slot1"),p,"Continue below")
p.upper,p.dir=true,"up"
T.check(Persistence.write(g,"slot1"),"save on log")
local upper=fs.read(path)
T.same(Persistence.read(g,"slot1"),p,"Continue above")
T.eq(fs.read(path..".bak"),lower,"previous layer retained")
for _,bad in ipairs({false,0,1,"true"}) do
  p.upper=bad
  T.check(not Persistence.write(g,"slot1"),"malformed upper marker "..tostring(bad))
end
p.x,p.y,p.upper=22,53,true
T.check(not Persistence.write(g,"slot1"),"no upper plane away from the log")
T.eq(fs.read(path),upper,"refused writes keep upper copy")
T.eq(fs.read(path..".bak"),lower,"refused writes keep lower backup")
fs.write(path,"damaged")
local restored,_,recovered=Persistence.read(g,"slot1")
T.check(recovered and restored and not restored.upper and restored.x==25 and restored.y==48,
  "recovery uses the layer in the backup")
T.finish()
