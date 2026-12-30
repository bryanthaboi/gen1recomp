-- Prepared street fixtures only. No campaign state or save files.
local path=os.getenv("BLACK_ROM")
if not path then return end
local T=require("tests.harness").suite("Black street crowd")
local Crowd=require("src.core.game5.field.StreetCrowd")
local Clock=require("src.core.game5.Clock")
local Streets=require("src.core.game5.script.Streets")
local file=assert(io.open(path,"rb"))
local cart=require("src.import.gen5.Cart").open(file:read("*a"))
file:close()
local field=require("src.core.game5.Field").new(cart)
local p={map="zone:32",x=15,y=35,season=1,dir="up",stage=5,flags={},vars={}}
local g={cart=cart,player=p,field=field}
local hour,date=8,Clock.date
Clock.date=function() return {month=1,hour=hour} end

local function manager(id)
  local s={id=id,slots={},seed=123}
  for i=1,32 do s.slots[i]={} end
  return s
end
local function count()
  local n=0
  Crowd.draw(field,p,0,function(texture,dir,frame,x,y,lift)
    assert(texture and dir and frame>=0 and frame<=2 and x and y and lift==0)
    n=n+1
  end)
  return n
end

-- A fresh manager and the paired return hook both build an actual crowd.
Streets.open(g,32)
local first=assert(field.street)
T.eq(#first.slots,32,"manager owns a full pool")
T.eq(count(),11,"morning lanes prefilled with six and five walkers")
T.eq(first.slots[2].y,25,"second southbound actor uses floor(55/6)")
T.eq(first.slots[7].y,63,"second lane starts at the opposite end")
local function walk(dir)
  local kind,x,y=field:step(p,dir)
  T.eq(kind,"floor","player retains control")
  p.x,p.y,p.dir=x,y,dir
  Streets.update(g,10/30)
end
walk("up")
walk("down")
T.eq(p.y,35,"player returns to starting tile")
T.eq(first.ticks,20,"crowd advances during player control")
Streets.clear(g)
T.eq(#first.slots,0,"teardown clears slots")
T.eq(count(),0,"no lingering actors")
T.check(Streets.restore(g),"paired setup on return")
T.neq(field.street,first,"new transient manager")
T.eq(count(),11,"return has exactly one crowd")
Streets.clear(g)

local s=manager(32)
field.street,field.activeStreet,field.streetManagers=s,32,{s}
T.check(Crowd.init(field,s,p),"decode street")
for i,a in ipairs(s.slots) do
  assert(a.id==47+i and a.texture==field.models[a.model])
  assert(a.variant>=10350 and a.variant<=10377 and math.abs(a.jitter)<=0.25)
end
local firstDelay=s.delay
Crowd.update(g,s,55/30)
T.eq(s.lanes[1].timer,55,"no early spawn")
Crowd.update(g,s,1/30)
T.eq(s.lanes[1].timer,0,"spawn after interval")
T.eq(s.lanes[2].timer,0,"independent second stream")
T.check(firstDelay>=16 and firstDelay<71,"ambient delay")
local nextMessage=s.delay
Crowd.update(g,s,nextMessage/30)
T.check(s.message and #s.message.line>0,"field text selected")
Crowd.update(g,s,15/30)
T.eq(s.message,nil,"text expires on tick sixteen")
local second=manager(32)
assert(Crowd.init(field,second,p))
Crowd.update(g,second,s.ticks/30)
T.same(second.slots,s.slots,"chunking does not alter actor movement")
field.streetManagers[2]=second
local both=count()
Crowd.release(field,second)
T.eq(2*count(),both,"releasing a second manager leaves the first intact")
T.eq(next(second.slots[1]),nil,"released actor holds no data")
Crowd.release(field,s)

-- Exercise real variant IDs on a prepared adjacent special walker, then
-- observe the lane-edge turn. No story flags or plot triggers are set.
local a=manager(32)
field.street,field.streetManagers=a,{a}
assert(Crowd.init(field,a,p))
local walker=a.slots[1]
walker.special,walker.x,walker.y=true,walker.lane.left,34
p.x,p.y,p.dir=walker.x,35,"right"
Crowd.update(g,a,1/30)
T.eq(Crowd.at(field,p.x,34),walker,"special walker stops facing player")
T.eq(walker.script,walker.variant,"script chosen from model row")
T.eq(Crowd.at(field,p.x+1,34),nil,"only the occupied tile can speak")
Crowd.spoken(walker)
T.eq(Crowd.at(field,p.x,34),nil,"dialogue consumes the special action")
Crowd.update(g,a,7/30)
T.eq(walker.x,walker.lane.left+1,"sidestep turns back at the lane edge")
T.eq(walker.y,34,"sidestep does not consume forward distance")
Crowd.release(field,a)

-- IRBO member 0, 2 and 3 have different street widths, lengths and speeds.
for _,id in ipairs({34,33,254}) do
  p.map=field:mapName(id)
  local b=manager(id)
  assert(Crowd.init(field,b,p))
  field.street,field.activeStreet,field.streetManagers=b,id,{b}
  T.eq(count(),id==34 and 30 or id==33 and 12 or 32,"initial population "..id)
  T.eq(b.duration,id==254 and 2 or 6,"action length "..id)
  Crowd.release(field,b)
end
hour=2
local night=manager(32)
p.map="zone:32"
field.street,field.activeStreet,field.streetManagers=night,32,{night}
assert(Crowd.init(field,night,p))
T.eq(count(),3,"late night interval")
Crowd.release(field,night)
Clock.date=date

local original=cart:archive("a/1/8/6")
for _,index in ipairs({-1,1,5,6}) do
  local damaged=setmetatable({cart={archive=function()
    if index==-1 then error("missing") end
    return {count=7,member=function(i)
      local bytes=original.member(i)
      return i==index and ("\0"):rep(#bytes) or bytes
    end}
  end}}, {__index=field})
  local bad=manager(32)
  local ok,err=Crowd.init(damaged,bad,p)
  T.check(not ok and err=="Missing or damaged street data. Please re-import Black.",
    "reject invalid street resource "..index)
  T.eq(next(bad.slots[1]),nil,"no partial allocation")
end
T.finish()
