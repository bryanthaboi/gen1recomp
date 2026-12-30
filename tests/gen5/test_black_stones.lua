-- Prepared approaches, with coordinates and collision from the supplied data.
local source=os.getenv("BLACK_ROM")
if not source then print("SKIP Black cave stones (BLACK_ROM required)") return end
love=require("tests.love_stub")
local T=require("tests.harness").suite("Black cave stones")
local Stones=require("src.core.game5.field.Stones")
local file=assert(io.open(source,"rb"))
local rom=file:read("*a")
file:close()
local code,base=require("src.import.gen4.Overlay").read(rom,51)
local r=require("src.import.gen5.Binary").reader(code)
local field=require("src.core.game5.Field").new(require("src.import.gen5.Cart").open(rom))

local function player(zone,x,y,dir)
  return {map=field:mapName(zone),x=x,y=y,dir=dir,stage=5,flags={},vars={},services={objects={}}}
end

for zone=195,197 do
  local header=0x6f4+(zone-195)*12
  T.eq(r.u32(header),zone,"stone table zone")
  local first,count=r.u32(header+8)-base,0
  for _,a in ipairs(field:actors(player(zone))) do
    if a.kind=="stone" then
      local at=first+count*12
      T.same({a.stone,a.model,a.x,a.level,a.y},{count,253,r.s32(at),r.s32(at+4),r.s32(at+8)},
        zone.." stone "..count)
      count=count+1
    end
  end
  T.eq(count,r.u32(header+4),"stone count")
end

local function push(p,tx,ty)
  local g={field=field,player=p,time=0,audio={effect=function() end}}
  local x,y=p.x,p.y
  local name=p.map.." "..x..","..y.." "..p.dir
  local co=coroutine.create(Stones.push)
  assert(coroutine.resume(co,g,p.dir))
  local m=assert(field.stoneMotion,name)
  local a=assert(field:objectAt(p,m.x,m.y))
  T.check(g.mode=="stone" and a.kind=="stone" and not a.still,name.." holds origin")
  T.check(not Stones.push(g,p.dir),name.." ignores repeat")
  if not tx then
    T.check(m.failed and g.duration==45/30,name.." shake")
  elseif m.count==3 then
    local px,py=Stones.position(field,a,8/30)
    T.check(px==m.x+m.dx and py==m.y+m.dy and g.duration==16/30,name.." first step")
  end
  local ok,moved=coroutine.resume(co)
  assert(ok,moved)
  T.eq(moved,tx~=nil,name.." outcome")
  T.check(p.x==x and p.y==y and not field.stoneMotion,name.." stationary player")
  if tx then
    local dest=field:objectAt(p,tx,ty)
    T.check(dest and dest.stone==a.stone and dest.still,name.." latched at magnet")
    T.check(not field:objectAt(p,m.x,m.y) and Stones.valid(p,field),name.." committed")
  else
    T.check(not p.services.stones and field:tile(p,m.x,m.y)=="stone",name.." unchanged")
  end
end

local p=player(195,16,39,"left")
T.check(not Stones.push({field=field,player=p},"right"),"must face push direction")
push(p,12,39)
p.x=13
T.check(not Stones.push({field=field,player=p},"left"),"latched stone stays put")
push(player(195,14,39,"right")) -- wall
local blocked=player(195,16,39,"left")
blocked.services.objects[blocked.map]={[10]={x=14,y=39,dir="right"}}
T.eq(field:objectAt(blocked,14,39).id,10,"actor occupies path")
push(blocked)
push(player(195,24,15,"down")) -- stone behind stone
push(player(195,25,16,"left"),18,16)
push(player(196,43,50,"up"),43,46)
push(player(197,9,24,"up"),9,18)
push(player(197,9,22,"down"),9,27)
T.finish()
