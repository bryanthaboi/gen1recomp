-- Prepared positions on both sides of the same plaza transition.
love=require("tests.love_stub")
local T=require("tests.harness").suite("Black mixed map saves")
local source=os.getenv("BLACK_ROM")
if not source then print("Black mixed map saves skipped (set BLACK_ROM)") return end
local Cart=require("src.import.gen5.Cart")
local Field=require("src.core.game5.Field")
local Battle=require("src.core.game5.Battle")
local Profile=require("src.core.game5.Profile")
local Persistence=require("src.core.game5.Persistence")
local file=assert(io.open(source,"rb"))
local cart=Cart.open(file:read("*a"))
file:close()
local p=Profile.new()
local g={player=p,field=Field.new(cart),battle=Battle.new(cart)}
p.name,p.stage,p.starter="Test",5,495
p.party[1]=g.battle:mon(495,20)
p.map,p.dir="zone:30","up"
local fs=love.filesystem
local path="saves/black/slot1.lua"

local function save(rail,x,y,label)
  p.rail,p.x,p.y=rail,x,y
  T.check(Persistence.write(g,"slot1"),"save "..label)
  local loaded,exists,recovered=Persistence.read(g,"slot1")
  T.check(exists and not recovered,"Continue from primary "..label)
  T.same(loaded,p,"preserve coordinates and marker "..label)
end
save(nil,5,19,"west grid")
save(11,1,-1,"west rail")
save(nil,16,1,"north grid")
local ordinary=fs.read(path)
save(0,1,-4,"line zero")
local primary=fs.read(path)
T.eq(fs.read(path..".bak"),ordinary,"grid backup retained")

local function reject(rail,x,y,label)
  p.rail,p.x,p.y=rail,x,y
  local ok,reason=Persistence.write(g,"slot1")
  T.check(not ok and reason=="invalid",label)
end
reject(nil,1,-4,"negative lane needs a rail")
reject(false,16,1,"false is not a grid marker")
reject(0.5,1,-4,"fractional line")
reject(17,1,-4,"unknown line")
reject(0,1,-32768,"lane outside this line")
T.eq(fs.read(path),primary,"invalid positions leave primary intact")

-- An older cache can still use the ordinary grid. It cannot replace a
-- newer rail position with an ordinary backup or rotate that backup out.
local full=g.field
g.field=Field.new(Cart.new(function(name)
  assert(name~=Cart.rails,"missing rail archive")
  return cart.read(name)
end))
p.rail,p.x,p.y=nil,16,1
T.check(Persistence.write(g,"slot2"),"ordinary grid remains usable without rail data")
T.same(Persistence.read(g,"slot2"),p,"ordinary grid Continue without rail data")
local loaded,exists,recovered,reason=Persistence.read(g,"slot1")
T.check(not loaded and exists and not recovered and reason=="rail","line zero needs re-import")
local ok,why=Persistence.write(g,"slot1")
T.check(not ok and why=="rail","protect line zero against replacement")
T.check(fs.read(path)==primary and fs.read(path..".bak")==ordinary and not fs.read(path..".tmp"),
  "missing archive leaves both copies intact")
g.field=full
local restored=Persistence.read(g,"slot1")
T.check(restored and restored.rail==0 and restored.x==1 and restored.y==-4,"resume line zero after re-import")
T.finish()
