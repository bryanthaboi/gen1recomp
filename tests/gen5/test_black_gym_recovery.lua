-- Older caches may lack a Gym archive. A mid-puzzle slot must survive
-- until re-import, even if a readable older backup is available.
love=require("tests.love_stub")
local T=require("tests.harness").suite("Black Gym save recovery")
local source=os.getenv("BLACK_ROM")
if not source then print("Black Gym recovery skipped (set BLACK_ROM)") return end
local Cart=require("src.import.gen5.Cart")
local Field=require("src.core.game5.Field")
local Profile=require("src.core.game5.Profile")
local Persistence=require("src.core.game5.Persistence")
local Serializer=require("src.core.SaveSerializer")
local file=assert(io.open(source,"rb"))
local cart=Cart.open(file:read("*a"))
file:close()
local battle=require("src.core.game5.Battle").new(cart)
local home=Profile.new()
home.name="Home"
local p=Profile.new()
p.name,p.stage,p.starter="Test",5,495
p.party[1]=battle:mon(495,50)
local fs=love.filesystem
local path="saves/black/slot1.lua"
local full={field=Field.new(cart),battle=battle,player=p}

local function protected(archive,code)
  local primary,backup=Serializer.encode(p),Serializer.encode(home)
  fs.write(path,primary)
  fs.write(path..".bak",backup)
  for _,damaged in ipairs({false,true}) do
    local cache=Cart.new(function(name)
      if name~=archive then return cart.read(name) end
      if damaged then return "damaged" end
      error("missing archive")
    end)
    local g={field=Field.new(cache),battle=battle,player=home}
    local q,exists,recovered,reason=Persistence.read(g,"slot1")
    T.check(not q and exists and not recovered and reason==code,"refuse rollback without "..archive)
    local ok,err=Persistence.write(g,"slot1")
    T.check(not ok and err==code,"refuse overwrite without "..archive)
    T.check(fs.read(path)==primary and fs.read(path..".bak")==backup and not fs.getInfo(path..".tmp"),
      "preserve both copies without "..archive)
  end
  T.same(Persistence.read(full,"slot1"),p,"resume after restoring "..archive)
end

p.map,p.x,p.y,p.dir="zone:108",26,36,"right"
protected("a/1/2/1","cannon")

local Dragons=require("src.core.game5.field.Dragons")
p.map,p.x,p.y,p.upper="zone:121",29,49,true
T.check(Persistence.write(full,"slot2"),"upper deck without stored switches")
local q=assert(Persistence.read(full,"slot2"))
T.check(q.upper and not q.services,"older saves keep the deck without inventing switch records")
local kind,x,y,rail=full.field:step(q,"right")
T.check(kind=="floor" and rail==50,"restored upper deck connects to the tail")
p.x,p.y,p.rail,p.upper=x,y,rail,nil
local switches=Dragons.setState(p,Dragons.initial())
switches[0]={state=0,side0=0,side1=0}
T.check(Persistence.write(full,"slot2"),"save changed switches on the tail")
T.same(Persistence.read(full,"slot2"),p,"retain switch state and rail together")
protected(Cart.rails,"dragon")
protected(Dragons.modelArchive,"dragon")

local saved=fs.read("saves/black/slot2.lua")
local function reject(label)
  local ok,err=Persistence.write(full,"slot2")
  T.check(not ok and err=="invalid",label)
  local restored,reason=Profile.restore(Serializer.decode(Serializer.encode(p)),full.field,battle)
  T.check(not restored and reason=="damaged","refuse reload of "..label)
end
switches[0].state=3
reject("inconsistent switches")
switches[0].state=0
switches[3]=switches[1]
reject("extra dragon")
switches[3]=nil
p.rail=10
reject("inactive path")
T.eq(fs.read("saves/black/slot2.lua"),saved,"invalid puzzle state leaves the save intact")
T.finish()
