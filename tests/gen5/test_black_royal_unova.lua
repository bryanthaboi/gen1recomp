-- Prepared scripts only. The cartridge supplies all messages, movement,
-- menu choices and awards. Scene and battle outcomes are isolated here.
local T=require("tests.harness").suite("Black Royal Unova")
local Royal=require("src.core.game5.script.RoyalUnova")
local horns=0
local timer={mode="field",player={map="zone:52",royal={ticks=1349,horns=0,partial=0}},
  audio={effect=function(_,id) if id==0x6dd then horns=horns+1 end end}}
Royal.update(timer,1/30)
T.eq(horns,1,"first horn")
Royal.update(timer,1/30)
T.eq(horns,1,"no duplicate horn")

local path=os.getenv("BLACK_ROM")
if not path or path=="" then
  print("Royal Unova script checks require BLACK_ROM")
  return T.finish()
end
local f=assert(io.open(path,"rb"))
local a=require("src.import.gen5.Cart").open(f:read("*a"))
f:close()
local Script=require("src.core.game5.script.Script")
local field=require("src.core.game5.Field").new(a)
local text=require("src.core.game5.Text").new(a)
local function noop() end
local Clock=require("src.core.game5.Clock")
local date={month=1,hour=17,wday=3}
local savedDate,savedView=Clock.date,package.loaded["src.core.game5.field.Cruise"]
Clock.date=function()return date end
local view={available=function()return true end,release=noop,play=function(_,_,ticks)return ticks,0 end}
package.loaded["src.core.game5.field.Cruise"]=view
local g={field=field,text=text,cart=a,time=0,mode="field",say=noop,ask=function()return true end,
  audio={effect=noop,effectPlaying=noop,fanfare=noop,fanfarePlaying=noop},battle={heal=noop},
  place=function(self,t)local p=self.player;p.map,p.x,p.y,p.dir=t.map,t.x,t.y,t.dir end}
local function fresh()
  field:clearAnimation()
  g.player={name="Test",gender="boy",stage=5,flags={[0x960]=true},vars={},money=1000,
    inventory={},balls=0,potions=0,map="zone:39",x=18,y=17,dir="up",townMap=true}
  return g.player
end
local function run(fn,...)
  local co=coroutine.create(fn)
  local ok,result,err=coroutine.resume(co,g,...)
  for _=1,80 do
    assert(ok,result)
    if coroutine.status(co)=="dead" then g.mode="field" return result,err end
    if g.walkScene then assert(field:animate(g.player,g.walkScene,60)) end
    ok,result,err=coroutine.resume(co,g.choices and table.remove(g.choices,1) or 1)
  end
  error("script did not finish")
end
local function entry(i)
  local z=field:zone(g.player.map)
  local object
  for _,v in pairs(z.actors) do if v.script==i then object=v break end end
  return run(Script.run,z,i,object)
end

local p=fresh()
p.flags[0x960]=nil
assert(entry(2))
T.check(p.money==1000 and not p.royal,"before first clear")
p.flags[0x960]=true
p.money=999
assert(entry(2))
T.check(p.money==999 and not p.flags[0xac2],"insufficient funds")
p.money=1000
g.choices={2,3}
assert(entry(2))
T.check(#g.choices==0 and p.money==1000 and not p.flags[0xac2],"information then cancel")
p.cgearActive=true
g.ask=function() return false end
assert(entry(2))
T.check(p.cgearActive and p.money==1000 and not p.royal,"decline C-Gear shutdown")
g.ask=function() return true end
local available=view.available
local missing="Missing or damaged cruise data. Please re-import Black."
view.available=function() return nil,missing end
local boarded,reason=entry(2)
T.check(not boarded and reason:find(missing,1,true) and p.money==1000 and not p.flags[0xac2]
  and p.cgearActive and not p.royal,"missing assets block the fare")
view.available=available
local play=view.play
view.play=function() return nil,"scene error" end
local ok,msg=entry(2)
T.check(not ok and msg:find("scene error") and p.map=="zone:39" and p.money==1000 and
  p.cgearActive and not p.flags[0xac2] and not p.royal,"scene failure rolls back ticket and party")
view.play=play

for season,hours in ipairs({{17,20},{19,21},{17,20},{17,19}}) do
  p=fresh()
  p.season=season
  for _,hour in ipairs({hours[1]-1,hours[2]}) do
    date.hour=hour
    assert(entry(2))
    T.check(not p.royal and not p.flags[0xac2],"outside season "..season.." hours")
  end
  date.hour=hours[2]-1
  assert(entry(2))
  T.check(p.royal and p.money==0,"last evening hour "..season)
  assert(entry(2))
  T.check(p.map=="zone:39" and not p.royal and not next(p.inventory),"leave without reward")
end

date.hour=17
local awards={50,42,43,42,54,42,504}
for day,count in ipairs({7,4,3,4,5,4,6}) do
  p=fresh()
  p.vars[0x4020]=7
  date.wday=day
  assert(entry(2))
  local trip=assert(p.royal)
  T.check(p.map=="zone:52" and p.flags[0xac2] and p.money==0,"ticket "..day)
  local stats=trip.stats
  T.check(stats[5]==count and stats[1]+stats[2]==count and stats[3]+stats[4]==count,
    "trainer hints "..day)
  local seen,battles={},0
  local slow,short
  for i,slot in ipairs(trip.slots) do
    assert(p.vars[0x401f+i]==slot.model)
    if slot.kind==0 then
      g.fight=function(_,kind,options)
        assert(kind=="trainer" and options.trainerId==slot.trainer and not seen[slot.trainer])
        seen[slot.trainer]=true
        battles=battles+1
        return "win"
      end
      assert(entry(11+i))
      assert(entry(11+i))
    elseif slot.kind==2 then slow=11+i
    else short=11+i end
  end
  T.check(battles==count and stats[6]==count and trip.ticks==0,"distinct wins only "..day)
  if day==1 then
    assert(entry(short))
    T.eq(trip.ticks,300,"short conversation")
    trip.ticks=1200
    assert(entry(short))
    T.eq(trip.ticks,1349,"defer horn")
    Royal.update(g,1/30)
    assert(entry(slow))
    T.check(trip.horns==2 and trip.ticks==2700,"long conversation already sounds horn")
  end
  assert(entry(2))
  T.check(p.map=="zone:39" and p.x==17 and p.y==16 and p.vars[0x4135]==0 and
    not p.royal and p.vars[0x4020]==7,"return clears ship state "..day)
  T.eq(p.inventory[awards[day]],1,"script award "..day)
  p.money=1000
  assert(entry(2))
  T.check(p.money==1000 and not p.royal,"no second ticket "..day)
end

require("src.core.game5.script.Postgame").resetDaily(p)
assert(entry(2))
T.check(p.royal and p.royal.stats[6]==0,"new day resets roster")
view.play=function(_,id) assert(id==1) return 2701,0 end
assert(entry(28))
T.check(p.royal.ticks==2701 and p.royal.horns==2,"deck time resumes")
local returns=0
g.event=function(_,fn) returns=returns+1 run(fn) end
p.royal.ticks,p.royal.horns=5399,3
Royal.update(g,1/30)
T.check(p.royal and p.royal.horns==4,"final horn before timeout")
Royal.update(g,1/30)
Royal.update(g,1/30)
T.check(p.map=="zone:39" and not p.royal and returns==1 and not g.scriptError,"one automatic landing")

view.play=play
p=fresh()
assert(entry(2))
view.play=function()return 5400,2 end
assert(entry(28))
T.check(p.map=="zone:39" and not p.royal and not next(p.inventory),"timeout during deck scene")

view.play=play
p=fresh()
assert(entry(2))
g.fight=function() return "lose" end
for i,slot in ipairs(p.royal.slots) do
  if slot.kind==0 then
    assert(entry(11+i))
    break
  end
end
T.check(p.map=="home" and not p.royal and p.flags[0xac2] and not next(p.inventory),
  "blackout clears the trip and retains daily use")
Clock.date,package.loaded["src.core.game5.field.Cruise"]=savedDate,savedView
T.finish()
