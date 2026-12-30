-- Prepared positions on both planes of the arch and on the two rail floors.
love=require("tests.love_stub")
local T=require("tests.harness").suite("Black Dragonspiral saves")
local source=os.getenv("BLACK_ROM")
if not source then print("Black Dragonspiral saves skipped (set BLACK_ROM)") return end
local Cart=require("src.import.gen5.Cart")
local Field=require("src.core.game5.Field")
local Profile=require("src.core.game5.Profile")
local Persistence=require("src.core.game5.Persistence")
local file=assert(io.open(source,"rb"))
local cart=Cart.open(file:read("*a"))
file:close()
local p=Profile.new()
local g={player=p,field=Field.new(cart),battle=require("src.core.game5.Battle").new(cart)}
p.name,p.stage,p.starter,p.season="Test",5,495,4
p.party[1]=g.battle:mon(497,45)
local path="saves/black/slot1.lua"
local fs=love.filesystem

local function save(label)
  T.check(Persistence.write(g,"slot1"),"save "..label)
  local q,exists,recovered=Persistence.read(g,"slot1")
  T.check(exists and not recovered,"Continue from the primary "..label)
  T.same(q,p,"retain the exact floor and coordinates "..label)
  return fs.read(path)
end

p.map,p.x,p.y,p.dir="zone:208",13,9,"right"
local lower=save("under the arch")
p.upper=true
local upper=save("on the arch")
T.check(lower~=upper and fs.read(path..".bak")==lower,"same tile retains separate planes")
p.y=10
T.check(not Profile.valid(p,g.field,g.battle),"reject an upper marker beyond the arch")

local stale=Field.new(Cart.new(function(name)
  assert(name~=Cart.rails,"missing rail archive")
  return cart.read(name)
end))
local function checkPath(map,line,distance,lane)
  p.map,p.rail,p.x,p.y,p.upper=map,line,distance,lane,nil
  local primary=save(map)
  local backup=fs.read(path..".bak")
  p.upper=true
  T.check(not Profile.valid(p,g.field,g.battle),"rail cannot also select the upper grid "..map)
  p.upper,p.rail=nil,nil
  T.check(not Profile.valid(p,g.field,g.battle),"line number required "..map)
  p.rail=line
  local old={field=stale,battle=g.battle,player=Profile.new()}
  old.player.name="Test"
  local q,exists,recovered,reason=Persistence.read(old,"slot1")
  T.check(not q and exists and not recovered and reason=="rail","no rollback without the path "..map)
  local ok,err=Persistence.write(old,"slot1")
  T.check(not ok and err=="rail" and fs.read(path)==primary and fs.read(path..".bak")==backup,
    "protect both copies until re-import "..map)
end
checkPath("zone:209",0,2,0)
p.rail,p.x,p.y=4,1,-3
save("upper column landing")
p.y=-4
T.check(not Profile.valid(p,g.field,g.battle),"blocked column edge")
checkPath("zone:211",26,0,0)
p.rail,p.x=4,4
T.check(not Profile.valid(p,g.field,g.battle),"blocked ring exit")
T.finish()
