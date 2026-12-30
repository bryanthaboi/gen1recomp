-- Game Sync of Black and White, with a server that lives in this file.
love=require("tests.love_stub")
local T=require("tests.harness").suite("Black and White Game Sync")
local Json=require("src.link.Json")
local Recomp=require("src.core.game5.Recomp")
local Link=require("src.core.game5.global.Link")
local Forest=require("src.core.game5.script.DreamForest")
local Dream=require("src.core.game5.offline.Dream")
local Inventory=require("src.core.game5.Inventory")
require("src.core.GameVersion").set("black")

local g=require("src.core.Game5").new()
g.field,g.menu,g.audio,g.time={},{},{effect=function() end},0
g.text={get=function(_,bank,id) return bank.."/"..id end}
g.cart={archive=function() return {} end,member=function() return "" end}
local ratio=127
g.battle={label=function(_,mon) return "MON"..mon.id end,data={personal=function() return {genderRatio=ratio} end}}
local p=require("src.core.game5.Profile").new()
p.name,p.cgear,p.trainerId="Hilbert",true,3
p.party={{id=495,level=10,hp=1},{id=1,egg=true},{id=133,level=5,hp=1}}
Inventory.add(p,155,2)
g.player=p
local writes=0
Link.write=function() writes=writes+1 return true end
require("src.core.game5.Services").care(p)

local sent,answer,down={},nil,false
Link.transport={begin=function(_,req)
  sent[#sent+1]={path=req.url:match("/global/(.+)$"),body=Json.decode(req.body or "{}")}
  return #sent
end,poll=function(_,at)
  if down then return {status="error",err="down"} end
  local out=sent[at].path=="join" and {player=("1"):rep(16),token=("2"):rep(32)} or answer
  return {status="ok",code=200,body=Json.encode(out)}
end,release=function() end}

g.menu.recomp=Recomp.new(g)
local menu=g.menu.recomp
local function press(...) for _,key in ipairs({...}) do menu:action(key) end end
local function wait() for _=1,50 do if not menu:top().downloadJob then return end menu:action("none") end end
local function row(label)
  for i,one in ipairs(menu:top().view) do if one.label==label then menu:top().index=i return one end end
end
press("select","z")
T.check(row("Game Sync"),"on the C-Gear page")
press("z")
T.eq(menu:top().title,"GAME SYNC","the page opens")
T.eq(row("Tuck in").right,"MON495","the first of the party")
press("z")
T.eq(row("Tuck in").right,"MON133","no Egg can be tucked in")
row("Leave a Berry") press("z")
T.eq(row("Leave a Berry").right,"54/155","a Berry of the Bag")

down=true
row("Sleep") press("z") wait()
T.check(menu:top().footer:find("cannot be reached") and not p.services.dream,"closes cleanly without a server")
T.eq(Inventory.count(p,155),2,"and keeps the Berry")
down=false
for _,bad in ipairs({{day=5,area=8,pals={}},{day=5,area=1,found=4,pals={}},{day=5,area=1}}) do
  answer=bad
  row("Sleep") press("z") wait()
  T.check(not p.services.dream,"an answer that makes no sense")
end
answer={day=5,area=3,took=155,found=149,pals={{name="KAZ",species=25,version="white",gender=1},{name="",species=1,version="black"}}}
row("Sleep") press("z") wait()
T.same(sent[#sent].body.species,133,"the species goes out")
T.same(sent[#sent].body.berry,155,"with the Berry")
T.check(not Json.encode(sent[#sent].body):find("Hilbert"),"and no name")
local d=p.services.dream
T.check(d and d.asleep and d.garden and Forest.valid(d),"a dream")
T.eq(Inventory.count(p,155),1,"the Berry is gone")
T.same(d.parcels,{{item=149,count=1}},"and another waits")
T.check(row("KAZ") and row("KAZ").right=="70/25","a pal")
T.check(row("Sparkling Sea"),"the habitat of the day")
row("Sleep") press("z") wait()
T.eq(menu:top().footer,"One dream a day.","once a day")
T.eq(Inventory.count(p,155),1,"for one Berry")

local board=Dream.board
Dream.board=function(game,_,area,_,choose)
  local ids={}
  for i=1,6 do ids[i]=area.ids[i] end
  return {update=function(self) menu:pop() choose(game,menu,ids) end}
end
row("Sparkling Sea") press("z","none")
T.eq(menu:top().title,"INVITE ONE","six visitors to choose from")
press("down","z")
T.eq(menu:top().title,"GAME SYNC","back to the page")
T.check(#d.visitors==1 and d.visitors[1].id==79 and d.visitors[1].room==280 and not d.asleep,"waits near the entrance")
T.check(not row("Sparkling Sea"),"the dream is over")
row("Berry garden") press("z","none","z")
T.check(not d.garden and #d.parcels==2 and d.parcels[2].count==3,"three Berries")
Dream.board=board

T.check(Forest.valid(d),"still sound")
for _,bad in ipairs({{day=0},{area=8},{asleep=1},{visitors={{id=494,gender=0,room=280,seat=1}}},
  {visitors={{id=1,gender=0,room=284,seat=1}}},{visitors={{id=1,gender=0,room=282,seat=11}}},
  {visitors={{id=1,gender=0,room=280,seat=1},{id=2,gender=0,room=280,seat=1}}},{parcels={{item=1,count=1}}}}) do
  local copy={}
  for k,v in pairs(d) do copy[k]=v end
  for k,v in pairs(bad) do copy[k]=v end
  T.check(not Forest.valid(copy),"damaged save")
end
local n=#d.visitors
while Forest.invite(g.battle.data,p,133) do n=n+1 end
T.check(n==90 and Forest.valid(d) and not Forest.room(p),"the forest fills up")

local rom=os.getenv("BLACK_ROM")
if rom then
  local cart=require("src.import.gen5.Cart").open(assert(io.open(rom,"rb")):read("*a"),"black")
  local field=require("src.core.game5.Field").new(cart)
  for zone=280,288 do
    local map=field:mapName(zone)
    for i,v in ipairs(d.visitors) do v.room,v.seat=zone,i end
    if zone~=284 and zone~=286 then
      local most=(zone==282 or zone==283 or zone==285) and 10 or 20
      local all=d.visitors
      d.visitors={}
      for i=1,most do d.visitors[i]={id=133,gender=0,room=zone,seat=i} end
      local list={}
      Forest.append(field,p,zone,list)
      local bad=0
      for _,a in ipairs(list) do
        if not a.texture or not field:walkable({map=map},a.x,a.y) then bad=bad+1 end
      end
      T.check(#list==most and bad==0,"visitors stand on open ground in zone "..zone.." ("..bad..")")
      d.visitors=all
    end
  end
  for _,area in ipairs(Dream.areas) do
    for _,id in ipairs(area.ids) do
      d.visitors={{id=id,gender=1,room=280,seat=1}}
      local list={}
      Forest.append(field,p,280,list)
      if not list[1].texture then T.check(false,"figure of "..id) end
      if cart:member("a/2/2/7",0):byte(id+1)<10 then T.check(false,"level of "..id) end
    end
  end
end
T.finish()
