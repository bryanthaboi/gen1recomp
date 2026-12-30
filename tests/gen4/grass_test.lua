local T=require("tests.harness").suite("HeartGold grass effects")
local Grass=require("src.core.game4.field.Grass")
local Movement=require("src.core.game4.field.Movement")
local world={}
function world:tile(_,x,z)
  assert(x%1==0 and z%1==0)
  if z==1 then return ({0,0x402,0x103,8})[x] end
end
local grass=Grass.new(nil,world)
function grass:frame(kind,tick) return {kind,math.min(12,tick)} end
local function seen(tick,map)
  local out={}
  grass:each(map or 33,tick/30,function(x,z,pose)
    assert(z==1 and not out[x])
    out[x]=pose
  end)
  return out
end
local a={map=33,x=2,z=1}
local b={map=33,x=3,z=1}
for _,x in ipairs({1,4,5}) do
  local target={map=33,x=x,z=1}
  grass:step(target,0)
  T.check(not grass:cover(33,target),"no blades on ordinary ground, tower or off-map")
end
T.same(seen(0),{},"no effects for other terrain")
T.check(grass:cover(33,a),"standing in grass hides the shadow")
T.same(seen(0),{[2]={2,12}},"no shake on load")
T.same(seen(1),{},"no lingering stationary pose")
grass:step(a,1/30)
T.check(grass:cover(33,{x=1.125,z=1,target=a}),"use the destination during interpolation")
T.same(seen(1),{[2]={2,0}},"start on entry")
grass:step(b,5/30)
T.same(seen(5),{[2]={2,4},[3]={3,0}},"the preceding tile still moves")
T.same(seen(13),{[2]={2,12},[3]={3,8}},"both effects finish independently")
T.same(seen(14),{[3]={3,9}},"earlier patch expires")
grass:step(b,15/30)
T.same(seen(15),{[3]={3,0}},"a follower restarts the same tile")
grass:cover(33,b)
T.same(seen(40),{[3]={3,12}},"hold the last pose after skipped frames")
T.check(grass:cover(33,{target={x=1,z=1},followFrom=b}),"suppress follower shadow on exit")
T.same(seen(41),{},"leaving does not renew the held pose")
T.check(not grass:cover(33,{target=a,jump=5}),"no effect mid-jump")
local tracks={Movement.start({x=1,z=1,dir="right"},{{15,2}})}
for tick=0,16 do
  grass:script(33,tracks,tick/30)
  Movement.update(tracks,1/30)
  if tick==8 then
    T.same(seen(8),{[2]={2,8},[3]={3,0}},"consecutive scripted steps")
  end
end
T.same(seen(16,60),{},"discard on map change")
T.check(not grass:cover(33,{x=4,z=1,dir="right",large=true}),"a very large Pokémon beside grass")
T.same(seen(0),{[3]={3,12}},"has its back in it")
grass:cover(33,{x=4,z=1,dir="up",large=true})
T.same(seen(0),{},"but not when it looks north")
grass:cover(33,{x=4,z=1,dir="right"})
T.same(seen(0),{},"and a smaller one never")

local path=os.getenv("HEARTGOLD_ROM")
if path and path~="" then
  local f=assert(io.open(path,"rb"))
  local cart=require("src.import.gen4.Cart").open(f:read("*a"))
  f:close()
  local live=Grass.new(cart,require("src.core.game4.World").new(cart))
  local function check(kind,tick,size,count)
    local pose=live:frame(kind,tick)
    local n=0
    for i=4,#pose.rgba,4 do if pose.rgba:byte(i)>0 then n=n+1 end end
    T.same({pose.width,pose.height,n},{size,size,count},"grass "..kind.." tick "..tick)
  end
  for i,n in ipairs({133,121,118,117}) do check(2,(i-1)*4,32,n) end
  for i=0,6 do check(3,i*2,16,i%2==0 and 199 or 186) end
  T.eq(live:frame(2,3),live:frame(2,0),"first four field ticks share a texture")
  T.eq(live:frame(2,99),live:frame(2,12),"held pose")
  T.check(not live:cover(33,{x=661,z=403}),"Route 29 verge")
  T.check(live:cover(33,{x=661,z=404}),"Route 29 tall grass")
end
T.finish()
