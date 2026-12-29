-- Prepared grid approaches. Walk to each save point using real stair steps.
love=require("tests.love_stub")
local T=require("tests.harness").suite("Black tower saves")
local source=os.getenv("BLACK_ROM")
if not source then print("Black tower saves skipped (set BLACK_ROM)") return end
local Cart=require("src.import.gen5.Cart")
local Field=require("src.core.game5.Field")
local Rails=require("src.core.game5.field.Rails")
local Profile=require("src.core.game5.Profile")
local Persistence=require("src.core.game5.Persistence")
local file=assert(io.open(source,"rb"))
local cart=Cart.open(file:read("*a"))
file:close()
local p=Profile.new()
local g={player=p,field=Field.new(cart),battle=require("src.core.game5.Battle").new(cart)}
p.name,p.stage,p.starter="Test",5,495
p.party[1]=g.battle:mon(495,35)
local fs=love.filesystem
local path="saves/black/slot1.lua"

local function walk(dir)
  local kind,x,y,rail,err,upper=g.field:step(p,dir)
  assert(kind=="floor" and not upper,err or p.map.." "..dir)
  p.x,p.y,p.rail,p.dir=x,y,rail,dir
end

local function stairs(zone,x,y,dir,steps,line,distance)
  local map="zone:"..zone
  p.map,p.x,p.y,p.rail,p.dir=map,x,y,nil,dir
  T.check(Persistence.write(g,"slot1"),"save grid approach "..map)
  local grid=fs.read(path)
  for _=1,steps do walk(dir) end
  walk(dir=="left" and "down" or "up")
  T.check(p.rail==line and p.x==distance and p.y==-1,"negative lane before exit "..map)
  local world={Rails.world(g.field,p,p.x,p.y)}
  T.check(world[2]>0 and not p.upper and not p.liftHeight,"elevation comes from the path "..map)
  T.check(Persistence.write(g,"slot1"),"save on stairs "..map)
  local primary=fs.read(path)
  g.field=Field.new(cart)
  local q,exists,recovered=Persistence.read(g,"slot1")
  T.check(q and exists and not recovered,"Continue from stair save "..map)
  T.same(q,p,"preserve line, distance and lane "..map)
  T.same({Rails.world(g.field,q,q.x,q.y)},world,"same world position on reload "..map)
  local dest=g.field:step(q,dir)
  T.check(type(dest)=="table" and dest.map=="zone:"..(zone+1),"resume into next floor "..map)
  q.x=q.x+1
  T.check(not Profile.valid(q,g.field,g.battle),"cannot stand on the warp row "..map)
  T.check(fs.read(path)==primary and fs.read(path..".bak")==grid,"grid backup retained "..map)
end

stairs(338,14,25,"left",23,0,22)
stairs(339,15,8,"right",20,0,7)
stairs(340,16,22,"left",17,0,7)
stairs(341,14,10,"right",17,2,6)
local primary,backup=fs.read(path),fs.read(path..".bak")
local roof=g.field:step(p,"right")
p.map,p.x,p.y,p.dir=roof.map,roof.x,roof.y,roof.dir
T.check(not Profile.valid(p,g.field,g.battle),"roof refuses a stale stair marker")
p.rail=nil
g.field=Field.new(Cart.new(function(name)
  assert(name~=Cart.rails,"missing rail archive")
  return cart.read(name)
end))
T.check(Profile.valid(p,g.field,g.battle),"ordinary roof remains usable without stair data")
local loaded,exists,recovered,reason=Persistence.read(g,"slot1")
T.check(not loaded and exists and not recovered and reason=="rail","no rollback to last grid")
local ok,why=Persistence.write(g,"slot1")
T.check(not ok and why=="rail","cannot overwrite a stair save without its path")
T.check(fs.read(path)==primary and fs.read(path..".bak")==backup and not fs.getInfo(path..".tmp"),
  "missing paths leave both copies intact")
T.finish()
