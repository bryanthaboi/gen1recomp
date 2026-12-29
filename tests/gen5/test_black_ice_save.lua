-- A valid switch-room save needs both the switch assets and the track.
-- Seed the copies directly to emulate an older or incomplete cache.
love=require("tests.love_stub")
local T=require("tests.harness").suite("Black Gym switch save recovery")
local source=os.getenv("BLACK_ROM")
if not source then print("Black Gym switch saves skipped (set BLACK_ROM)") return end
local Cart=require("src.import.gen5.Cart")
local Field=require("src.core.game5.Field")
local Profile=require("src.core.game5.Profile")
local Persistence=require("src.core.game5.Persistence")
local Session=require("src.core.game5.offline.Session")
local Serializer=require("src.core.SaveSerializer")
local Save=require("src.core.SaveData")
local file=assert(io.open(source,"rb"))
local cart=Cart.open(file:read("*a"))
file:close()
local battle=require("src.core.game5.Battle").new(cart)
local p=Profile.new()
p.name,p.stage,p.starter="Test",5,495
p.party[1]=battle:mon(495,40)
p.map,p.x,p.y,p.dir="zone:114",17,62,"up"
local gym=Serializer.encode(p)
local home=Profile.new()
home.name,home.cgear="Home",true
local ordinary=Serializer.encode(home)
local fs=love.filesystem
local path="saves/black/slot1.lua"
Save.setActiveSlot("black","slot1")
Save.setActiveSlot("black","slot2")

local function unavailable(archive,bytes)
  local cache=Cart.new(function(name)
    if name==archive then return assert(bytes,"missing archive") end
    return cart.read(name)
  end)
  local g={field=Field.new(cache),battle=battle,player=home,menu={recomp={}}}
  local valid,reason=Profile.valid(p,g.field,battle)
  T.check(not valid and reason=="ice","missing Gym data reported for "..archive)
  local function check(main,staged,backup,readable)
    fs.write(path,main)
    if staged then fs.write(path..".tmp",staged) else fs.remove(path..".tmp") end
    fs.write(path..".bak",backup)
    local loaded,found,recovered,err=Persistence.read(g,"slot1")
    if readable then
      T.check(loaded and found and not recovered and not err,"ordinary primary still readable")
    else
      T.check(not loaded and found and not recovered and err=="ice","never roll back past a Gym save")
    end
    local ok,why=Persistence.write(g,"slot1")
    T.check(not ok and why=="ice","refuse replacement while data unavailable")
    T.check(fs.read(path)==main and fs.read(path..".tmp")==staged and fs.read(path..".bak")==backup,
      "preserve all copies")
  end
  check(gym,nil,ordinary)
  local _,why=Session.new(g,g.menu.recomp):connect("slot1")
  T.eq(why,"Please re-import Black.","trainer card explains missing data")
  check(ordinary,nil,gym,true)
  check("interrupted",gym,ordinary)
end
for _,archive in ipairs({"a/1/5/3",Cart.rails}) do
  unavailable(archive,nil)
  unavailable(archive,"damaged")
end
local restored,exists,recovered=Persistence.read({field=Field.new(cart),battle=battle},"slot1")
T.check(exists and recovered,"recover staged Gym save after re-import")
T.same(restored,p,"resume the saved position and state")
T.finish()
