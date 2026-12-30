-- Prepared League positions. Only the courtyard needs the ramp archive.
love=require("tests.love_stub")
local T=require("tests.harness").suite("Black League save recovery")
local source=os.getenv("BLACK_ROM")
if not source then print("Black League save recovery skipped (set BLACK_ROM)") return end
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
p.name,p.stage,p.starter,p.dir="Test",5,495,"up"
p.party[1]=g.battle:mon(497,55)
local fs=love.filesystem
local path="saves/black/slot1.lua"

p.map,p.x,p.y="zone:137",31,48
assert(Persistence.write(g,"slot1"))
local grid=assert(fs.read(path))
p.rail,p.x,p.y=3,0,0
assert(Persistence.write(g,"slot1"))
local ramp=assert(fs.read(path))
T.eq(fs.read(path..".bak"),grid,"ramp save retains courtyard backup")
T.same(Persistence.read(g,"slot1"),p,"Continue on a ramp")
p.y=-1
T.check(not Profile.valid(p,g.field,g.battle),"single lane only")
p.rail,p.y=4,0
T.check(not Profile.valid(p,g.field,g.battle),"reject scenery line")
p.map,p.x,p.y="zone:143",15,12
T.check(not Profile.valid(p,g.field,g.battle),"room cannot inherit a ramp")
p.rail=nil

local function checkCache(damaged)
  local cache=Cart.new(function(name)
    if name~=Cart.rails then return cart.read(name) end
    if damaged then return "damaged" end
    error("missing archive")
  end)
  local old={field=Field.new(cache),battle=Battle.new(cache),player=p}
  T.check(Persistence.write(old,"slot2"),"room still saves without ramps")
  T.same(Persistence.read(old,"slot2"),p,"room can resume without ramps")
  local room=assert(fs.read("saves/black/slot2.lua"))
  local function protected(primary,staged,backup,readable)
    fs.write(path,primary)
    if staged then fs.write(path..".tmp",staged) else fs.remove(path..".tmp") end
    fs.write(path..".bak",backup)
    local q,exists,recovered,reason=Persistence.read(old,"slot1")
    if readable then
      T.check(q and q.map==p.map and exists and not recovered,"read the valid room primary")
    else
      T.check(not q and exists and not recovered and reason=="rail","no rollback past courtyard")
    end
    local saved,why=Persistence.write(old,"slot1")
    T.check(not saved and why=="rail","no overwrite of an unavailable courtyard save")
    T.check(fs.read(path)==primary and fs.read(path..".tmp")==staged and fs.read(path..".bak")==backup,
      "preserve all copies until re-import")
  end
  protected(grid,nil,room)
  protected(ramp,nil,room)
  protected(room,nil,ramp,true)
  protected("interrupted",grid,room)
end
checkCache(false)
checkCache(true)
local q,exists,recovered=Persistence.read(g,"slot1")
T.check(exists and recovered and q and q.map=="zone:137" and q.rail==nil and q.x==31 and q.y==48,
  "resume staged grid position after re-import")
T.finish()
