local O=require("src.core.game3.objects")
local queries, rng=0,0
package.loaded["src.core.game3.field"]={locked=false}
package.loaded["src.ui.game3.hud"]={isMenuOpen=function() queries=queries+1 return false end}
package.loaded["src.core.game3.rng"]={Random=function() rng=rng+1 return 0 end}
local game={}
local function actor(movement)
  return {visible=true, movement=movement, bowFrames=4, fadeIn=0, cellX=1,cellY=2,px=16,py=32}
end
local pool={order={},byId={}}
for i=1,32 do pool.order[i],pool.byId[i]=i,actor("STAY") end
O._order,O._byId=pool.order,pool.byId
O.update(game)
O.tickPool(pool,game,{})
for _,v in ipairs(pool.byId) do
  assert(v.bowFrames==2 and v.fadeIn==2 and v.cellX==1 and v.cellY==2 and not v.moving)
end
local idle=queries
pool.byId[1]=actor("IN_PLACE")
O.update(game)
assert(pool.byId[1].moving and rng==0)
assert(idle==0,"stay queries "..idle)
assert(queries==1)
