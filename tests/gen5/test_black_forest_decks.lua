local path=os.getenv("BLACK_ROM")
if not path then return end
love=require("tests.love_stub")
local T=require("tests.harness").suite("Black forest footbridges")
local file=assert(io.open(path,"rb"))
local cart=require("src.import.gen5.Cart").open(file:read("*a"))
file:close()
local Persistence=require("src.core.game5.Persistence")
local field=require("src.core.game5.Field").new(cart)
local p=require("src.core.game5.Profile").new()
local g={player=p,field=field,battle=require("src.core.game5.Battle").new(cart)}
p.name,p.stage,p.starter,p.map="Test",5,495,"zone:155"
p.party[1]=g.battle:mon(495,20)
require("src.core.game5.script.Opening").restore(p)

for _,x in ipairs({72,75}) do
  for _,dy in ipairs({1,-1}) do
    p.x,p.y,p.dir=x,dy==1 and 47 or 56,dy==1 and "down" or "up"
    for _=1,9 do
      local y=p.y+dy
      local kind,_,upper=field:tile(p,x,y)
      T.eq(kind,"floor","walk to "..x..","..y)
      T.eq(upper,y>=50 and y<=53 or nil,"upper grid only over water")
      p.y,p.upper=y,upper
      if upper then
        local side=x==72 and -1 or 1
        T.eq(field:tile(p,x+side,y),"floor","second lane")
        T.eq(field:tile(p,x-side,y),"wall","raised divider")
      end
    end
  end
end
p.x,p.y=71,48
T.eq(field:tile(p,71,49),"actor","occupied approach")
p.x,p.y,p.upper=72,51,true
T.check(Persistence.write(g,"slot1"),"save on deck")
T.same(Persistence.read(g,"slot1"),p,"Continue on deck")
p.upper=nil
T.eq(field:attribute(p,72,51),61,"water remains below")
T.eq(field:tile(p,72,51),"wall","cannot walk through lower water")
T.check(not Persistence.write(g,"slot1"),"invalid lower position")
T.finish()
