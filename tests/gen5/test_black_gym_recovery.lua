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
T.finish()
