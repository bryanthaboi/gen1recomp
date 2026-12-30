-- The train between Gear Station and Anville Town, its visitors and the maps.
local T=require("tests.harness")
love=require("tests.love_stub")
local Trains=require("src.core.game5.script.Trains")
local Train=require("src.core.game5.field.SubwayTrain")

-- Overlay 21 +0x51ade by day of the month and +0x51ad4 for five dates.
local seen={}
for day=1,31 do
  local visit=Trains.visitor({month=3,day=day})
  T.eq(visit,({[0]=9,1,3,5,4,2,6,8,0,7})[day%10],"train on the "..day)
  seen[visit]=true
end
T.check(seen[0] and not seen[10],"some days have no train")
for _,date in ipairs({{10,1},{10,14},{12,30},{2,1},{6,12}}) do
  T.eq(Trains.visitor({month=date[1],day=date[2]}),10,"Hyperspeed Train on "..date[1].."/"..date[2])
end
T.check(Trains.visitor({month=10,day=2})~=10,"an ordinary October day")
local p={map="zone:418",vars={}}
T.eq(Trains.parked(p,117),nil,"an empty turntable")
for visit,model in ipairs({117,118,133,248,249,250,251,252,253,254}) do
  p.vars[0x4112]=visit
  T.eq(Trains.parked(p,117),model,"visiting train "..visit)
  T.eq(Trains.parked(p,132),132,"the turntable stays")
end
T.eq(Trains.parked({map="zone:62",vars={}},117),117,"other maps keep their models")

local path=os.getenv("BLACK_ROM")
if not path then
  print("Black Anville Town scripts skipped (set BLACK_ROM)")
  T.finish("Black Anville Town")
  return
end
local Script=require("src.core.game5.script.Script")
local Scenes=require("src.core.game5.Scenes")
local file=assert(io.open(path,"rb"))
local cart=require("src.import.gen5.Cart").open(file:read("*a"))
file:close()
local Clock=require("src.core.game5.Clock")
local g
local function start(map,x,y,dir)
  local player=require("src.core.game5.Profile").new()
  player.stage,player.starter,player.name=5,498,"Metro"
  player.map,player.x,player.y,player.dir=map,x,y,dir
  player.vars,player.flags=player.vars or {},player.flags or {}
  g={player=player,cart=cart,time=0,said={},sounds={},banners=0,
    field=require("src.core.game5.Field").new(cart),battle=require("src.core.game5.Battle").new(cart),
    text=require("src.core.game5.Text").new(cart)}
  g.audio=setmetatable({effect=function(_,id) g.sounds[#g.sounds+1]=id end,
    fanfarePlaying=function() return false end},{__index=function() return function() end end})
  g.player.party={g.battle:mon(498,20)}
  function g:say(line) self.said[#self.said+1]=line end
  function g:ask(line) self.said[#self.said+1]=line return self.answer end
  function g:music() end
  function g:scene() end
  function g:place(t)
    local q=self.player
    q.map,q.x,q.y,q.dir=t.map,t.x,t.y,t.dir
    self.field:clearAnimation()
  end
  g.walks=require("tests.gen5._black_scenes")(g)
  Scenes.timed=function(self,_,duration) self.time=self.time+duration end
end
local function run(entry,id)
  local zone=g.field:zone(g.player.map)
  local actor
  for _,a in ipairs(g.field:actors(g.player)) do if a.id==id then actor=a end end
  local ok,err
  local co=coroutine.create(function() ok,err=Script.run(g,zone,entry,actor) end)
  local alive,why=coroutine.resume(co)
  assert(alive,why)
  return co,function() return ok,err end
end

-- Every side of the attendant, member 882 entry 11.
for _,at in ipairs({{12,14,"down"},{12,16,"up"},{11,15,"right"},{13,15,"left"}}) do
  start("zone:74",at[1],at[2],at[3])
  g.answer=true
  local _,result=run(10340,0)
  local ok,err=result()
  T.check(ok,err)
  T.check(g.player.map=="zone:418" and g.player.x==22 and g.player.y==54 and g.player.dir=="left","arrive in Anville Town")
  T.eq(g.player.vars[0x4112],Trains.visitor(Clock.date(g.player)),"today's visitor")
  local walk=g.walks[#g.walks].player
  T.check(walk.x==16 and walk.y==13 and walk.hidden,"board through the door")
  T.check(not g.field.subwayTrain and not g.blackHold and not g.player.services.objects["zone:74"],"the platform is left tidy")
end
start("zone:74",11,15,"right")
g.answer=false
do
  local _,result=run(10340,0)
  local ok,err=result()
  T.check(ok,err)
  T.check(g.player.map=="zone:74" and not g.player.vars[0x4112],"stay on the platform")
end
T.eq(Train.model(g.player),92,"the local train")

-- And back, member 836 entry 8 and member 882 entry 13.
for _,at in ipairs({{21,52,"right"},{22,51,"down"},{22,53,"up"}}) do
  start("zone:418",at[1],at[2],at[3])
  g.answer=true
  local _,result=run(8,2)
  local ok,err=result()
  T.check(ok,err)
  T.check(g.player.map=="zone:74" and g.player.x==11 and g.player.y==15,"walk back from the train")
  T.check(not g.field.subwayTrain and not g.blackHold and g.reveal,"the platform comes back into view")
  T.eq(g.sounds[#g.sounds],0x7b4,"the train arrives")
end

-- Weekends, weekdays and every visiting train.
for visit=0,10 do
  start("zone:418",24,44,"up")
  g.answer=true
  g.player.vars[0x4112]=visit
  local ok,err=Script.enter(g,g.field:zone("zone:418"))
  T.check(ok,err)
  for _,talk in ipairs({{1,0},{16,11},{17,7}}) do
    local _,result=run(talk[1],talk[2])
    ok,err=result()
    T.check(ok,"train "..visit..": "..tostring(err))
  end
  T.check(#g.said>=3,"the engineer speaks about train "..visit)
end

-- The three traders, entries 18 to 20.
for _,trade in ipairs({{18,12,78,2,28,1},{19,14,91,1,51,1},{20,13,4,20,23,1}}) do
  local entry,id,wanted,count,given,number=unpack(trade)
  start("zone:418",24,44,"up")
  g.answer=true
  local Inventory=require("src.core.game5.Inventory")
  local _,result=run(entry,id)
  local ok,err=result()
  T.check(ok,err)
  T.eq(Inventory.count(g.player,given),0,"nothing to trade")
  Inventory.add(g.player,wanted,count)
  _,result=run(entry,id)
  ok,err=result()
  T.check(ok,err)
  T.check(Inventory.count(g.player,given)==number and Inventory.count(g.player,wanted)==0,"trade "..entry)
end

-- The wall maps wait for a button after their fade.
for _,map in ipairs({{"zone:74",3},{"zone:418",6}}) do
  start(map[1],6,16,"up")
  do
    local co,result=run(map[2])
    T.check(coroutine.status(co)=="suspended" and g.mode=="railMap" and not Trains.ready(g),"the map opens")
    g.time=g.time+16/60
    T.check(Trains.ready(g),"the map can be closed")
    assert(coroutine.resume(co))
    local ok,err=result()
    T.check(ok and not g.railMapAt,err)
  end
end
T.finish("Black Anville Town")
