-- The first gym lift can stop on different decks without changing XY.
love=require("tests.love_stub")
local T=require("tests.harness").suite("Black lift saves")
local source=os.getenv("BLACK_ROM")
if not source then print("Black lift saves skipped (set BLACK_ROM)") return end
local file=assert(io.open(source,"rb"))
local Cart=require("src.import.gen5.Cart")
local cart=Cart.open(file:read("*a"))
file:close()
local Profile=require("src.core.game5.Profile")
local Persistence=require("src.core.game5.Persistence")
local Serializer=require("src.core.SaveSerializer")
local Save=require("src.core.SaveData")
local Session=require("src.core.game5.offline.Session")
local Field=require("src.core.game5.Field")
local p=Profile.new()
local g={player=p,field=Field.new(cart),
  battle=require("src.core.game5.Battle").new(cart)}
local fs=love.filesystem
local path="saves/black/slot1.lua"
Save.setActiveSlot("black","slot1")
p.name="Test"
p.liftHeight=800
T.check(not Profile.valid(p,g.field,g.battle),"height outside gym")
p.stage,p.starter=5,495
p.party[1]=g.battle:mon(495,30)
p.map,p.x,p.y,p.dir="zone:97",20,25,"up"

local function save(level)
  p.liftHeight=level
  T.check(Persistence.write(g,"slot1"),"save at height "..level)
  local loaded,found,recovered=Persistence.read(g,"slot1")
  T.check(found and not recovered,"Continue from primary at "..level)
  T.same(loaded,p,"preserve level and platform state at "..level)
  return fs.read(path)
end
p.flags[10]=false
local upper=save(800)
local lobby=Serializer.decode(upper)
lobby.map,lobby.x,lobby.y,lobby.liftHeight="zone:98",7,14,nil
g.player=lobby
T.check(Persistence.write(g,"slot2"),"save in lobby without height")
T.same(Persistence.read(g,"slot2"),lobby,"Continue in lobby")
g.player=p
p.flags[10]=true
local lower=save(640)
T.eq(fs.read(path..".bak"),upper,"keep the upper stop as backup")

local function reject(level)
  p.liftHeight=level
  local ok,reason=Persistence.write(g,"slot1")
  T.check(not ok and reason=="invalid","reject height "..tostring(level))
end
reject(nil)
for _,h in ipairs({false,"640",640.5,32768,-32769,480}) do reject(h) end
reject(800)
T.check(fs.read(path)==lower and fs.read(path..".bak")==upper,"refusals preserve both stops")

-- The coordinates are valid on both decks. The saved platform is down,
-- so an upper-deck marker in the primary must not override its state.
fs.write(path,Serializer.encode(p))
local restored,exists,recovered=Persistence.read(g,"slot1")
T.check(exists and recovered and restored and restored.liftHeight==800,"recover the upper stop")
T.eq(Serializer.encode(restored),upper,"recover the matching lift state")

p.x,p.y,p.flags[15]=15,21,true
save(-944)

-- Missing data prevents rollback to an older save as well as replacement.
local home=Profile.new()
home.name,home.cgear="Home",true
Save.setActiveSlot("black","slot2")
local function unavailable(bytes)
  local cache=Cart.new(function(name)
    if name=="a/1/3/8" then return assert(bytes,"missing lift archive") end
    return cart.read(name)
  end)
  local other={player=home,field=Field.new(cache),battle=g.battle,menu={recomp={}}}
  for _,slot in ipairs({"slot1","slot2"}) do
    local q,found,rolled,err=Persistence.read(other,slot)
    T.check(not q and found and not rolled and err=="lift","re-import for "..slot)
    local ok,reason=Persistence.write(other,slot)
    T.check(not ok and reason=="lift","protect "..slot)
  end
  local _,why=Session.new(other,other.menu.recomp):connect("slot1")
  T.eq(why,"Please re-import Black.","trainer card requests re-import")
end
local before,backup=fs.read(path),fs.read(path..".bak")
local lobbyBytes=fs.read("saves/black/slot2.lua")
unavailable(nil)
unavailable("damaged archive")
T.check(fs.read(path)==before and fs.read(path..".bak")==backup and not fs.read(path..".tmp"),
  "cache refusal preserves both copies")
T.eq(fs.read("saves/black/slot2.lua"),lobbyBytes,"cache refusal preserves lobby")
T.same(Persistence.read(g,"slot1"),p,"re-import restores access")

T.finish()
