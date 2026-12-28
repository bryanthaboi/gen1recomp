-- HEARTGOLD_ROM=/path/to/your.nds luajit tests/gen4/silver_test.lua
-- Route 28 with its house, Mt. Silver, the Pokémon Center and every cave up
-- to the Summit, with the real maps, scripts and messages: all items, hidden
-- items and signs, Cameron on his days, Moltres, and the whole way up on foot.
-- Red has red_test. The maps are opened for this test even while the region
-- file keeps them shut. TRACE=1 lists every message by bank and number.
local T=require("tests.harness").suite("HeartGold Mt. Silver")
local rom=os.getenv("HEARTGOLD_ROM")
if not rom then T.finish();return end
local Maps=require("src.core.game4.Maps")
for id,row in pairs(Maps.all) do if Maps.region[id]=="silver" then Maps[id]=row end end
local file=assert(io.open(rom,"rb"))
local cart=require("src.import.gen4.Cart").open(file:read("*a"))
file:close()
local Run=require("tests.gen4.support.field_run")
local goldenrod=require("tests.gen4.support.goldenrod_save")
local HiddenItems=require("src.core.game4.field.HiddenItems")
local Profile=require("src.core.game4.Profile")
local trace=os.getenv("TRACE")
local check,eq=T.check,T.eq

local date,now=os.date,{month=12,day=28,wday=2,hour=12}
os.date=function(format,time)
  local t=date(format,time)
  if format=="*t" and not time then for key,value in pairs(now) do t[key]=value end end
  return t
end

local R28,HOUSE,MOUNTAIN,CENTER,BELOW=32,510,90,514,515
local CAVE,UPPER,LOWER,BELT,MOLTRES,SECOND,THIRD,SUMMIT=122,459,460,461,462,463,464,465
local all={R28,HOUSE,MOUNTAIN,CENTER,BELOW,CAVE,UPPER,LOWER,BELT,MOLTRES,SECOND,THIRD,SUMMIT}

-- All sixteen Badges, the National Pokédex and Rock Climb.
local function start(map,x,z,dir,change)
  local p=goldenrod(0,155)
  for badge=2,15 do Profile.giveBadge(p,badge) end
  p.nationalDex=true
  p.inventory["427"]=1
  p.map,p.x,p.z,p.dir=map,x,z,dir or "up"
  local mon=p.party[1]
  mon.moves,mon.pp={431,127,57,249},{["431"]=15,["127"]=15,["57"]=15,["249"]=15}
  if change then change(p) end
  local r=Run.new(cart,p,{onMessage=function(s,b,i,text)
    if trace then print("",b.."/"..i,"map "..s.p.map,(text:gsub("%s+"," "))) end
    s.said=(s.said or "").." "..b.."/"..i
  end})
  r.said=""
  return r
end
local function heard(r)
  local said=r.said:sub(2)
  r.said=""
  return said
end

-- The whole way on foot: steps, warps, water, falls, walls and rocks.
local delta={up={0,-1},down={0,1},left={-1,0},right={1,0}}
local walls={up=75,down=75,left=76,right=76}
local FALL,LEDGE,ROCK,SNOW=19,34,85,168
local function plan(run,map,x,z,beside)
  local p,w=run.p,run.w
  local function kind(m,a,b) return (w:tile(m,a,b) or 0)%256 end
  local function id(s) return s.map.."/"..s.x.."/"..s.z.."/"..(s.y or 0).."/"..(s.travel or "") end
  local first={map=p.map,x=p.x,z=p.z,y=w:height(p.map,p.x,p.z,p.y),travel=p.travel}
  local queue,seen,at={first},{[id(first)]=true},1
  while queue[at] do
    local s=queue[at]
    at=at+1
    if s.map==map and (beside and math.abs(s.x-x)+math.abs(s.z-z)==1 and not s.travel
        or s.x==x and s.z==z) then
      local list={}
      while s.prev do table.insert(list,1,s);s=s.prev end
      return list
    end
    for _,dir in ipairs({"up","down","left","right"}) do
      local d=delta[dir]
      local ax,az=s.x+d[1],s.z+d[2]
      local n=w:step(s.map,s.x,s.z,dir,true,nil,s)
      local asks
      if n then n.travel=not (n.warp or n.land) and s.travel or nil
      elseif s.travel and dir=="up" and kind(s.map,ax,az)==FALL then
        repeat az=az-1 until kind(s.map,ax,az)~=FALL
        n={map=s.map,x=ax,z=az,y=w:height(s.map,ax,az,0x10000),travel="surf"}
        asks=true
      elseif not s.travel and kind(s.map,ax,az)==walls[dir] and kind(s.map,s.x,s.z)~=LEDGE then
        local y=s.y
        repeat
          y=w:height(s.map,ax,az,y)
          ax,az=ax+d[1],az+d[2]
        until kind(s.map,ax,az)~=walls[dir]
        n,asks={map=s.map,x=ax,z=az,y=w:height(s.map,ax,az,y)},true
      elseif not s.travel then
        n=w:canSurf(s.map,s.x,s.z,dir,s.y)
        if n then n.travel,asks="surf",true end
      end
      if n and not seen[id(n)] then
        seen[id(n)]=true
        n.prev,n.press,n.asks=s,dir,asks
        queue[#queue+1]=n
      end
    end
  end
  error(("No way to %d %d,%d from %d %d,%d"):format(map,x,z,p.map,p.x,p.z))
end
-- beside: only next to it, facing it.
local function walk(run,map,x,z,beside)
  for _=1,30 do
    local list=plan(run,map,x,z,beside)
    if not list[1] then
      for dir,d in pairs(delta) do
        if beside and run.p.x+d[1]==x and run.p.z+d[2]==z then run.p.dir=dir end
      end
      return run
    end
    for _,s in ipairs(list) do
      if s.asks then run:talk(s.press) else run:press(s.press) end
      if not run:at(s.map,s.x,s.z) then break end
    end
  end
  error(("Missed %d %d,%d: at %d %d,%d"):format(map,x,z,run.p.map,run.p.x,run.p.z))
end
-- Goes to somebody or something, and says what is answered.
local function ask(run,x,z)
  walk(run,run.p.map,x,z,true)
  heard(run)
  run:talk()
  return heard(run)
end

-- 1. Route 28: the sign, the tree to Cut, and the house behind it.
local r=start(R28,886,266,"left")
eq(ask(r,882,266),"371/0","the sign of Route 28")
check(r:count(362)==0 and not pcall(plan,r,HOUSE,5,7),"a tree to Cut stands in front of the house")
r.p.party[1].moves[4],r.p.party[1].pp["15"]=15,30
eq(ask(r,840,267),"211/0 211/1","it can be cut")
eq(ask(r,865,264),"199/6 199/9","TM35 lies behind it")
check(r:count(362)==1 and r:flag(1280),"in the Bag")
local TM47,GIVEN=374,0x137
walk(r,HOUSE,4,7)
eq(r:var(0x4126),1,"the girl looks up when somebody comes in")
eq(ask(r,5,5),"372/0 372/1 40/25 40/89 372/2","she gives TM47 away to keep her secret")
check(r:count(TM47)==1 and r:flag(GIVEN),"TM47")
eq(ask(r,5,5),"372/2","only once")
eq(ask(r,2,5),"372/3","her Fearow")
walk(r,R28,851,265)
eq(r:var(0x4126),0,"she forgets the visit outside")
r=start(HOUSE,5,6,"up",function(p) p.inventory[tostring(TM47)]=99 end)
heard(r)
r:talk()
check(r:count(TM47)==99 and not r:flag(GIVEN),"a full Bag leaves it with her: "..heard(r))

-- 2. The mountain's foot: the sign, the Center, and Cameron on two days.
r=start(R28,886,266,"left")
check(not r:flag(0x9C6),"the mountain can't be flown to yet")
walk(r,MOUNTAIN,811,262)
heard(r)
check(r:flag(0x9C6),"but from now on")
eq(ask(r,810,262),"636/0","the sign of Mt. Silver")
walk(r,CENTER,8,16)
walk(r,CENTER,2,6)
heard(r)
r:talk("up")
eq(heard(r),"46/149","about the Trainer Card")
walk(r,CENTER,8,13)
r.p.party[1].hp=1
r:talk("up")
check(r.p.party[1].hp>1,"the nurse heals: "..heard(r))
walk(r,BELOW,8,8)
check(r:continue(),"the cellar with the online desks")

local cameron={[4]={MOUNTAIN,820,271},[6]={MOUNTAIN,820,271},[5]={CAVE,12,40}}
for wday=1,7 do
  now.wday=wday
  for _,at in ipairs({cameron[4],cameron[5]}) do
    r=start(at[1],at[2],at[3]+1,"up")
    local there=false
    for _,o in ipairs(r.w:objects(at[1])) do there=there or o.x==at[2] and o.z==at[3] end
    local own=cameron[wday]
    eq(there,own~=nil and own[1]==at[1],"Cameron on day "..wday.." on map "..at[1])
    if there then
      r:talk()
      check(heard(r):sub(1,9)=="30/0 30/1","he takes a photo")
    end
  end
end
now.wday=2

-- 3. Every Ball and hidden item of the caves, on foot.
local found,balls=0,0
local west,east={{3,18},{3,19},{2,20}},{{38,3},{37,2}}
local rocks={["463 Ball 1"]=west,["463 hidden 8078"]=west,["463 hidden 8222"]=east}
local function search(run,map)
  local spots={}
  for _,o in ipairs(run.w:objects(map)) do
    if o.item then spots[#spots+1]={o.x,o.z,o.item,o.quantity,"Ball "..o.id};balls=balls+1 end
  end
  for _,b in ipairs(run.ev:mapData(map).background) do
    if b.kind==2 then spots[#spots+1]={b.x,b.z,HiddenItems[b.id],1,"hidden "..b.id};found=found+1 end
  end
  for _,s in ipairs(spots) do
    -- They are back after every visit to another floor.
    for _,rock in ipairs(rocks[map.." "..s[5]] or {}) do
      if not run.w:canStand(map,rock[1],rock[2]) then ask(run,rock[1],rock[2]) end
    end
    local n=run:count(s[3])
    ask(run,s[1],s[2])
    check(run.p.map==map and run:count(s[3])==n+s[4],s[5].." on map "..map)
  end
end
r=start(R28,886,266,"left")
r.p.party[1].moves[4],r.p.party[1].pp["15"]=15,30
ask(r,840,267)
r.p.party[1].moves[4],r.p.party[1].pp["249"]=249,15
search(r,R28)
walk(r,MOUNTAIN,811,262)
search(r,MOUNTAIN)
for _,at in ipairs({{CAVE,40,60},{LOWER,23,38},{UPPER,14,40},{BELT,5,7},{MOLTRES,10,20},{SECOND,20,20},{THIRD,33,18},{SUMMIT,30,35}}) do
  walk(r,at[1],at[2],at[3])
  if at[1]~=SUMMIT then search(r,at[1]) end
  check(r:continue(),"saved on map "..at[1])
end
check(found==13 and balls==12,"thirteen hidden items and twelve Balls: "..found.." "..balls)

-- 4. Rock Climb is the only way up, and needs the Earth Badge.
r=start(CAVE,44,59,"up",function(p) p.badgeSet["15"]=nil;p.badges=15 end)
heard(r)
r:talk()
check(heard(r)=="211/22" and r:at(CAVE,44,59),"no Rock Climb without the Earth Badge")
-- The three ways down from the lower mountainside end in front of their doors.
for _,way in ipairs({{19,20,55,24},{23,37,53,41},{27,42,51,46}}) do
  r=start(LOWER,way[1]+1,way[2],"left")
  r:press("left")
  check(r:at(CAVE,way[3]-1,way[4]) or r:at(CAVE,way[3],way[4]),
    ("the door at %d,%d leads to %d %d,%d"):format(way[1],way[2],r.p.map,r.p.x,r.p.z))
  check((r:press("left") or r:press("up")) and r.p.map==CAVE,"and on into the cave")
  check(r:continue(),"saved behind it")
end

-- 5. Moltres: caught, beaten, left and lost.
local HIDDEN,CAUGHT,ENGAGED=775,0x16D,0xA4
for how,want in pairs({won={true,false},caught={true,true},fled={true,false},lost={false,false}}) do
  r=start(MOLTRES,10,10,"up")
  local cries,met=0
  r.game.audio.cry=function(_,species) cries=cries+(species==146 and 1 or 0) end
  r.game.startBattle=function(_,species,level,after,_,_,special)
    met=species.."/"..level.."/"..tostring(special.scripted)
    after(how)
  end
  check(r:shown(0),"Moltres waits")
  r:talk()
  check(met=="146/50/true" and cries==1,"it cries and fights at level 50")
  check(r:flag(HIDDEN)==want[1] and r:flag(CAUGHT)==want[2] and (how=="lost" or not r:flag(ENGAGED)),"Moltres "..how)
  if how=="lost" then check(r.blackouts==1 and r.p.map~=MOLTRES,"a lost battle ends elsewhere")
  else check(not r:shown(0) and r:continue(),"it is gone") end
end

-- 6. The weather of the Summit is decided on the way in.
local dust={["1/1"]=true,["1/31"]=true,["2/1"]=true,["2/29"]=true,["3/15"]=true,["10/10"]=true,["12/3"]=true,["12/31"]=true}
r=start(THIRD,13,2,"up")
local days,wrong=0,{}
for month=1,12 do for day=1,31 do
  now.month,now.day=month,day
  r.p.map=SUMMIT
  r.w:reshape()
  local kind=r.w:weather(SUMMIT)
  if kind==8 then days=days+1 end
  if (kind==8)~=(dust[month.."/"..day]==true) or kind~=8 and kind~=5 then wrong[#wrong+1]=month.."/"..day end
end end
check(days==8 and #wrong==0,"diamond dust on eight dates: "..table.concat(wrong," "))
now.month,now.day=12,28
r.w:reshape()
eq(r.w:weather(SUMMIT),5,"and snow again after that")

T.finish()
