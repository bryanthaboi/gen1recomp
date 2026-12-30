-- An ordinary city save can remember an actor on a different, curved map.
-- Seed the older checkpoint directly, without calling the current writer.
love=require("tests.love_stub")
local T=require("tests.harness").suite("Black saved actor positions")
local source=os.getenv("BLACK_ROM")
if not source then print("Black actor saves skipped (set BLACK_ROM)") return end
local Cart=require("src.import.gen5.Cart")
local Field=require("src.core.game5.Field")
local Battle=require("src.core.game5.Battle")
local Profile=require("src.core.game5.Profile")
local Persistence=require("src.core.game5.Persistence")
local Serializer=require("src.core.SaveSerializer")
local file=assert(io.open(source,"rb"))
local cart=Cart.open(file:read("*a"))
file:close()
local fs=love.filesystem
local path="saves/black/slot1.lua"
local p=Profile.new()
local g={player=p,field=Field.new(cart),battle=Battle.new(cart)}
p.name,p.stage,p.starter="Test",5,495
p.party[1]=g.battle:mon(495,20)
p.map,p.x,p.y,p.dir="zone:31",7,33,"up"
p.vars[0x40d3],p.vars[0x40af]=2,2
p.services={care={},claimed={},visited={},objects={["zone:28"]={[10]={x=28,y=-1,dir="up"}}}}
local original=Serializer.encode(p)
fs.write(path,original)
local loaded,exists,recovered=Persistence.read(g,"slot1")
T.check(loaded and exists and not recovered,"Continue accepts the inherited actor rail")
T.same(loaded,p,"loading the old pose preserves all fields")
T.eq(fs.read(path),original,"no rewrite on Continue")
g.player=loaded
local pose=loaded.services.objects["zone:28"][10]
local actor=g.field:zone("zone:28").actors[10]
T.check(actor.rail==4 and pose.rail==nil and pose.x==actor.x and pose.y==actor.y,"actor reference from zone")
T.check(Persistence.write(g,"slot1"),"save original inherited pose")
T.same(Persistence.read(g,"slot1"),loaded,"inherited pose round trip")
pose.rail=actor.rail
T.check(Persistence.write(g,"slot1"),"explicit matching rail")
T.same(Persistence.read(g,"slot1"),loaded,"explicit signed pose round trip")
local main,backup=fs.read(path),fs.read(path..".bak")
local function rejected(label)
  local ok,code=Persistence.write(g,"slot1")
  T.check(not ok and code=="invalid" and fs.read(path)==main and fs.read(path..".bak")==backup,label)
end
pose.rail=3
rejected("wrong rail for actor")
pose.rail,pose.x=nil,65535
rejected("distance past end of original rail")
pose.x,pose.y=28,-32768
rejected("lane outside original rail")
pose.y=-1
local objects=loaded.services.objects
objects["zone:28"]={[65535]=pose}
rejected("no original actor")
objects["zone:28"],objects["zone:31"]=nil,{[10]=pose}
rejected("ordinary map cannot inherit a signed lane")
objects["zone:28"],objects["zone:31"]={[10]=pose},nil
local missing=Cart.new(function(name)
  assert(name~=Cart.rails,"missing rail archive")
  return cart.read(name)
end)
g.field=Field.new(missing)
local accepted,reason=Profile.valid(loaded,g.field,g.battle)
T.check(not accepted and reason=="rail","missing actor map data propagates to profile")
local current,found,restored,err=Persistence.read(g,"slot1")
T.check(not current and found and not restored and err=="rail","request re-import without rolling back")
local saved,code=Persistence.write(g,"slot1")
T.check(not saved and code=="rail" and fs.read(path)==main and fs.read(path..".bak")==backup,
  "unavailable actor data protects both copies")
T.finish()
