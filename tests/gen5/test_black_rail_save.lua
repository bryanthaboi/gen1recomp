-- Real rail maps, isolated saves. Simulate an older cache by withholding
-- the rail archive alone, then verify the next boot with a complete cache.
love=require("tests.love_stub")
local T=require("tests.harness").suite("Black rail saves")
local source=os.getenv("BLACK_ROM")
if not source then print("Black rail saves skipped (set BLACK_ROM)") return end
local Cart=require("src.import.gen5.Cart")
local Field=require("src.core.game5.Field")
local Battle=require("src.core.game5.Battle")
local Profile=require("src.core.game5.Profile")
local Persistence=require("src.core.game5.Persistence")
local Session=require("src.core.game5.offline.Session")
local Save=require("src.core.SaveData")
local file=assert(io.open(source,"rb"))
local cart=Cart.open(file:read("*a"))
file:close()
local fs=love.filesystem
local path="saves/black/slot2.lua"
local p=Profile.new()
local g={player=p,field=Field.new(cart),battle=Battle.new(cart)}
p.name,p.stage,p.starter,p.cgear="Test",5,495,true
p.party[1]=g.battle:mon(495,20)
Save.setActiveSlot("black","slot2")
T.check(Persistence.write(g,"slot2"),"ordinary location")
local ground=fs.read(path)
p.map,p.rail,p.x,p.y,p.dir="zone:249",12,3,-2,"up"
T.check(Persistence.write(g,"slot2"),"signed rail lane")
T.same(Persistence.read(g,"slot2"),p,"rail position survives Continue")
local main=fs.read(path)
T.eq(fs.read(path..".bak"),ground,"retains previous ordinary save")
for key,bad in pairs({rail={-1,0.5,65536,999},x={-1,65536,1.5},y={-32769,32768,-10,0.5},upper={true}}) do
  local old=p[key]
  for _,value in ipairs(bad) do
    p[key]=value
    T.check(not Persistence.write(g,"slot2"),"reject "..key.." "..tostring(value))
  end
  p[key]=old
end
p.rail,p.x,p.y=nil,3,0
T.check(not Persistence.write(g,"slot2"),"rail ID required even for nonnegative lane")
p.rail,p.x,p.y=12,4,0
T.check(not Persistence.write(g,"slot2"),"blocked rail tile")
T.eq(fs.read(path),main,"invalid locations cannot overwrite slot")
p.map,p.rail,p.x,p.y="zone:28",1,3,-1
T.check(Persistence.write(g,"slot3"),"second rail map")
T.same(Persistence.read(g,"slot3"),p,"second signed lane")
local home=Profile.new()
home.name,home.cgear="Local",true
home.rail=0
T.check(not Profile.valid(home,g.field,g.battle),"ordinary map refuses rail marker")
home.rail,home.y=nil,-1
T.check(not Profile.valid(home,g.field,g.battle),"ordinary map refuses negative Y")
home.y=6
Save.setActiveSlot("black","slot1")
local function unavailable(bytes)
  local cache=Cart.new(function(name)
    if name==Cart.rails then return assert(bytes,"missing archive") end
    return cart.read(name)
  end)
  local active={player=home,field=Field.new(cache),battle=Battle.new(cache),menu={recomp={}}}
  T.check(Persistence.write(active,"slot1"),"manual save remains available on ordinary tile")
  local profile,exists,recovered,reason=Persistence.read(active,"slot2")
  T.check(not profile and exists and not recovered and reason=="rail","no fallback over missing data")
  local session=Session.new(active,active.menu.recomp)
  local _,why=session:connect("slot2")
  T.eq(why,"Please re-import Black.","trainer cards explain unavailable map data")
  local saved,code=Persistence.write(active,"slot2")
  T.check(not saved and code=="rail","refuse replacement by ordinary save")
  active.player=p
  saved,code=Persistence.write(active,"slot3")
  T.check(not saved and code=="rail","active rail save requests re-import")
  T.eq(fs.read(path),main,"original rail bytes unchanged")
  T.eq(fs.read(path..".bak"),ground,"ordinary backup unchanged")
  T.eq(fs.read(path..".tmp"),nil,"no staging on refusal")
  -- An interrupted write may leave the only rail copy in either sibling.
  active.player=home
  for _,suffix in ipairs({".tmp",".bak"}) do
    local other="saves/black/slot4.lua"
    fs.write(other,"damaged")
    fs.write(other..suffix,main)
    local ok,err=Persistence.write(active,"slot4")
    T.check(not ok and err=="rail" and fs.read(other..suffix)==main,"protect "..suffix)
    fs.remove(other..suffix)
  end
  local primary="saves/black/slot5.lua"
  fs.write(primary,ground)
  fs.write(primary..".bak",main)
  T.check(Persistence.read(active,"slot5")~=nil,"older rail backup permits reading ordinary main")
  local ok,err=Persistence.write(active,"slot5")
  T.check(not ok and err=="rail" and fs.read(primary..".bak")==main,"do not rotate out protected backup")
end
unavailable(nil)
unavailable("damaged archive")
local restored=assert(Persistence.read(g,"slot2"))
T.check(restored.map=="zone:249" and restored.rail==12 and restored.y==-2,
  "complete cache can resume the same save")
T.finish()
