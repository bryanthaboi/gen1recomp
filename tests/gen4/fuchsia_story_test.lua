-- HEARTGOLD_ROM=/path/to/your.nds luajit tests/gen4/fuchsia_story_test.lua
-- Everything around Fuchsia City but its Gym (fuchsia_gym_test): Routes 11 to
-- 15 and 19, the city, Pal Park's entrance and Suicune on Route 14, with the
-- real maps, scripts and messages. The maps are opened for this test even
-- while the region files keep them shut.
-- TRACE=1 lists every message by bank and number.
local T=require("tests.harness").suite("HeartGold Fuchsia story")
local rom=os.getenv("HEARTGOLD_ROM")
if not rom or rom=="" then T.finish();return end
local R11,R12,R13,R14,R15,R19,CITY=19,20,21,22,23,91,56
local GATE12,GATE15,GATE19,HOUSE12=425,392,424,533
local MART,PALPARK,GYM,HOUSE,CENTER,WARDEN,BASEMENT=478,479,480,481,482,483,485
local mine={R11,R12,R13,R14,R15,R19,CITY,GATE12,GATE15,GATE19,HOUSE12,
  MART,PALPARK,GYM,HOUSE,CENTER,WARDEN,BASEMENT}
local Maps=require("src.core.game4.Maps")
local isMine={}
for _,id in ipairs(mine) do
  isMine[id]=true
  Maps[id]=Maps.all[id]
end
local f=assert(io.open(rom,"rb"))
local cart=require("src.import.gen4.Cart").open(f:read("*a"))
f:close()
local Index=require("src.core.game4.field.ops.Index")
-- Commands of other pieces, for as long as those aren't there: the radio of
-- Kanto, and a man at Pal Park's counter whose DS has no other cartridge.
local flute=false
local pending={}
local function standin(op,entry) if not Index.ops[op] then Index.ops[op]=entry;pending[op]=true end end
standin(509,{"MigratedPokemonIsFull","h",run=function(s,to) s:set(to,0) end})
standin(510,{"MoveMigratedPokemonToPC","",run=function() end})
standin(511,{"PalParkScoreGet","hh",run=function(s,_,to) s:set(to,0) end})
standin(528,{"GetAgbCartridgeVersion","h",run=function(s,to) s:set(to,0) end})
local radio=Index.ops[779]
Index.ops[779]={"RadioMusicIsPlaying","hh",run=function(s,kind,to)
  T.eq(s:get(kind),5,"it is the flute that wakes it")
  s:set(to,flute)
end}
local Run=require("tests.gen4.support.field_run")
local Scripts=require("tests.gen4.support.scripts")
local goldenrod=require("tests.gen4.support.goldenrod_save")
local Profile=require("src.core.game4.Profile")
local Mart=require("src.core.game4.Mart")
local trace=os.getenv("TRACE")
local check,eq=T.check,T.eq
local delta={up={0,-1},down={0,1},left={-1,0},right={1,0}}

local weekday,hour
local date=os.date
os.date=function(format,time)
  local t=date(format,time)
  if type(t)=="table" and not time then t.wday,t.hour=weekday or t.wday,hour or t.hour end
  return t
end

-- A player who has just come from Johto, with all eight Badges.
local function start(change)
  local p=goldenrod(0,155)
  for b=2,7 do Profile.giveBadge(p,b) end
  p.flags["2404"]=true
  table.insert(p.party,2,require("tests.gen4.support.route33_save")(0,152).party[1])
  p.map,p.x,p.z,p.dir,p.spawn=CENTER,8,13,"up",20
  if change then change(p) end
  local r=Run.new(cart,p,{onMessage=function(s,b,i,text)
    if trace then print("",b.."/"..i,"map "..s.p.map,"event "..tostring(s.ev and s.ev.id),(text:gsub("%s"," "))) end
  end})
  r.wild={}
  function r.game.startBattle(_,species,level,after)
    r.wild[#r.wild+1]=species..":"..level
    after(r.result or "won")
  end
  return r
end
local function said(r,bank,...)
  for _,n in ipairs({...}) do if not r.messages[bank.."/"..n] then return false end end
  return true
end
local function saw(r) local n=0;for _ in pairs(r.messages) do n=n+1 end;return n end
-- Stand next to someone and talk, across a counter if there is one.
local function meet(r,map,id,from)
  local o=r.w:object(map,id)
  for _,dir in ipairs(from and {from} or {"up","left","right","down"}) do
    for reach=1,2 do
      local x,z=o.x-delta[dir][1]*reach,o.z-delta[dir][2]*reach
      local swim=not r.w:canStand(map,x,z) and r.w:canStand(map,x,z,nil,{travel="surf"})
      if (swim or r.w:canStand(map,x,z)) and (reach==1 or r.w:tile(map,x+delta[dir][1],z+delta[dir][2])%256==128) then
        r.p.travel=swim and "surf" or nil
        r:go(map,x,z)
        r.messages={}
        return r:talk(dir)
      end
    end
  end
  error("Nobody can stand next to person "..id.." of map "..map)
end

-- Those who only work with another DS or over Wi-Fi don't answer.
local online={[9001]=true,[9003]=true,[9202]=true,[9203]=true,[10201]=true}

-- 1. No script of these maps asks for a command that isn't there.
do
  local unknown={}
  local world=require("src.core.game4.World").new(cart)
  -- Presents of the lady at Pal Park, for owners of an older game in the other
  -- slot: they ask for a wallpaper (407).
  local away={}
  for _,at in ipairs({"053D","057E","05B9","05F2","062B"}) do away["812/"..at]=true end
  for _,map in ipairs(mine) do
    local count=0
    for _,one in ipairs(Scripts.of(world,cart,map)) do
      if one.id>0 and one.id<65535 and not online[one.id] then
        local ops,missing=Scripts.read(cart,map,one.id,away)
        check(ops,"script "..one.id.." of map "..map)
        for op in pairs(missing or {}) do unknown[#unknown+1]=op.." on map "..map..", "..one.what end
        count=count+1
      end
    end
    check(count>0,"map "..map.." has scripts")
  end
  eq(table.concat(unknown,", "),"","unknown commands")
end

-- 2. Everyone who can be seen says or does something, and so does every sign.
do
  weekday=3 -- Tuesday: Cameron is in the city
  for _,map in ipairs(mine) do
    local r=start()
    r.menu=function(_,menu) r.opened=true;(menu.close or menu.onClose or function() menu:keypressed("x") end)(menu);r.game.menu=nil end
    r:go(map,1,1)
    local list={}
    for _,o in ipairs(r.w:objects(map)) do list[#list+1]={o.id,o.script,o.trainer} end
    for _,one in ipairs(list) do
      if one[2]~=0 and one[2]~=65535 and not online[one[2]] and map~=GYM then
        r=start()
        r.menu=function(_,menu) r.opened=true;if menu.onClose then menu.onClose() end;r.game.menu=nil end
        meet(r,map,one[1])
        check(saw(r)>0 or r.opened or next(r.battles),"person "..one[1].." of map "..map.." answers")
        if one[3] then check(next(r.battles) or not one[3],"and is a trainer") end
      end
    end
  end
  weekday=nil
end

-- 3. What lies around, each once.
local function pick(r,map,id,item,count)
  local before=r:count(item)
  meet(r,map,id)
  eq(r:count(item),before+(count or 1),"item "..item.." on map "..map)
  check(not r:shown(id),"and it is gone")
end
do
  local r=start()
  pick(r,R11,6,413) -- TM86
  pick(r,R12,9,49);pick(r,R12,10,66)
  pick(r,R15,11,51);pick(r,R15,12,318)
  pick(r,R19,17,382) -- TM55
  -- Hidden ones, by script number: the item, and nothing the second time.
  local hidden={[R11]={8104},[R12]={8112},[R13]={8111},[CITY]={8134},[R19]={8178,8179,8180,8207,8208}}
  local HiddenItems=require("src.core.game4.field.HiddenItems")
  for map,ids in pairs(hidden) do
    r:go(map,1,1)
    for _,id in ipairs(ids) do
      local sign
      for _,b in ipairs(r.ev:mapData(map).background) do if b.id==id then sign=b end end
      check(sign,"hidden item "..id)
      local x,z,dir
      for _,d in ipairs({"up","down","left","right"}) do
        local a,b=sign.x-delta[d][1],sign.z-delta[d][2]
        if r.w:canStand(map,a,b,nil,nil,true) then x,z,dir=a,b,d end
      end
      local item=HiddenItems[id]
      local before=r:count(item)
      r:go(map,x,z,dir)
      eq(r:count(item),before+1,"hidden item "..id.." is item "..item)
      r:talk(dir)
      eq(r:count(item),before+1,"only once")
    end
  end
end

-- 4. Suicune on Route 14, from every tile the scene can start on.
local WAIT,ROUTE25,SUICUNE,EUSINE,LATER=0x4086,0x4089,672,677,684
local function suicune(p)
  p.vars[tostring(WAIT)]=1
  p.flags[tostring(SUICUNE)]=false
end
do
  local entries=0
  for z=409,415 do for x=1358,1361 do
    for dir,d in pairs(delta) do
      local fx,fz=x-d[1],z-d[2]
      local inside=fx>=1358 and fx<1362 and fz>=409 and fz<416
      local cascade=entries%2==1
      local r=start(function(p) suicune(p);if cascade then Profile.giveBadge(p,9) end end)
      r:go(R14,1,1)
      if not inside and r.w:canStand(R14,x,z) and r.w:canStand(R14,fx,fz) then
        r:go(R14,fx,fz)
        check(r:shown(11) and not r:shown(12),"Suicune stands there alone")
        local cries={}
        r.game.audio.cry=function(_,species) cries[#cries+1]=species end
        if r:press(dir) then
          entries=entries+1
          local from=(" from %d,%d %s"):format(x,z,dir)
          check(said(r,351,6),"Eusine speaks"..from)
          check(cries[1]==245,"Suicune cries"..from)
          check(not r:shown(11) and r:shown(12) and not r:shown(13),"it runs, he stays"..from)
          -- All ways end on the tile where they talk.
          eq(r.p.x..","..r.p.z..","..r.p.dir,"1361,411,left","the player's place"..from)
          local him=r.w:object(R14,12)
          eq(him.x..","..him.z,"1358,411","his place"..from)
          check(r:var(WAIT)==0 and r:flag(SUICUNE) and r:flag(EUSINE) and r:flag(LATER)==false and r:flag(0x14D),"done"..from)
          -- Route 25 is next, once Misty has been beaten.
          eq(r:flag(673),not cascade,"Suicune on Route 25"..from)
          eq(r:var(ROUTE25),cascade and 1 or 0,"and the scene there"..from)
          check(r:continue(),"Continue"..from)
        end
      end
    end
  end end
  check(entries>=4,"entered "..entries.." ways")
  local r=start(suicune)
  r:go(R14,1,1)
  -- Coming back he stands by the road, and has the same to say.
  r=start(function(p) p.flags[tostring(LATER)]=false end)
  meet(r,R14,13)
  check(said(r,351,7),"Eusine later")
end

-- 5. The woman on Route 14 who loves Chansey.
do
  local CHANSEY,PUNCH,GOT=113,256,0x15C
  local r=start()
  meet(r,R14,17)
  check(said(r,351,0,1) and not said(r,351,2),"without Chansey")
  local function lead(p,species) p.party[1].species=species end
  r=start(function(p) lead(p,CHANSEY) end)
  meet(r,R14,17)
  check(said(r,351,0,2,3) and r:count(PUNCH)==1 and r:flag(GOT),"with Chansey in front")
  r:talk()
  check(said(r,351,4) and r:count(PUNCH)==1,"then she admires it")
  lead(r.p,152)
  meet(r,R14,17)
  check(said(r,351,5),"or asks after it")
  -- A Chansey that has fainted isn't the one in front.
  r=start(function(p) lead(p,CHANSEY);p.party[1].hp=0 end)
  meet(r,R14,17)
  check(said(r,351,1) and r:count(PUNCH)==0,"a fainted one doesn't count")
  r=start(function(p) lead(p,CHANSEY);p.inventory[tostring(PUNCH)]=999 end)
  meet(r,R14,17)
  check(not r:flag(GOT),"with a full Bag it waits")
end

-- 6. The Super Rod on Route 12.
do
  local ROD=447
  local r=start()
  r.refuse[1]=true
  meet(r,HOUSE12,0)
  check(said(r,349,0,3) and r:count(ROD)==0,"no is an answer")
  r.refuse[1]=nil
  meet(r,HOUSE12,0)
  check(said(r,349,0,1,2) and r:count(ROD)==1,"the Super Rod")
  meet(r,HOUSE12,0)
  check(said(r,349,2) and not said(r,349,0) and r:count(ROD)==1,"only one")
end

-- 7. Berries for Shards in the city.
do
  local shards={72,73,74,75}
  local berries={{156,164,169},{165,170,175},{168,173,178},{167,172,182}}
  local r=start()
  meet(r,CITY,6)
  check(said(r,512,7) and not said(r,512,8),"without a Shard")
  for from=1,2 do
    local offered={}
    r=start(function(p) for i,id in ipairs(shards) do p.inventory[tostring(id)]=i==1 and 2 or 1 end end)
    r.choose=function(_,list) offered[#offered+1]=#list.items;return 1 end
    meet(r,CITY,6,from==1 and "left" or nil)
    check(said(r,512,8,9,10,11,12,13,14),"all four colours")
    eq(table.concat(offered," "),"5 5 4 3 2","the colours that are left, and one to stop")
    for i,list in ipairs(berries) do
      eq(r:count(shards[i]),0,"shard "..shards[i])
      for _,id in ipairs(list) do eq(r:count(id),i==1 and 2 or 1,"berry "..id) end
    end
  end
  r=start(function(p) p.inventory["72"]=1 end)
  meet(r,CITY,6)
  check(said(r,512,8,10) and r:count(72)==1,"stopping costs nothing")
  r=start(function(p) p.inventory["72"]=1;p.inventory["169"]=999 end)
  r.choose=function() return 1 end
  meet(r,CITY,6)
  check(said(r,512,15) and r:count(72)==1 and r:count(156)==0,"no room, no trade")
end

-- 8. Snorlax: asleep, and what is left when the flute has woken it.
do
  local HIDE11,HIDE12,ENGAGED=609,795
  local function gone(r,map,ids)
    for _,id in ipairs(ids) do if r:shown(id) then return false end end
    return r.p.map==map
  end
  local spots={{R11,{4,7,8,9},HIDE11,346,2,3},{R12,{15,16,17,18},HIDE12,348,2,3}}
  for _,s in ipairs(spots) do
    local map,ids,hide,bank=s[1],s[2],s[3],s[4]
    local r=start(function(p) p.flags[tostring(hide)]=false end)
    for _,id in ipairs(ids) do meet(r,map,id) end
    check(saw(r)>0 and #r.wild==0 and r:shown(ids[1]),"asleep on map "..map)
    flute=true
    for _,result in ipairs({"won","caught","fled"}) do
      r=start(function(p) p.flags[tostring(hide)]=false end)
      r.result=result
      meet(r,map,ids[1])
      eq(table.concat(r.wild),"143:50","Snorlax on map "..map)
      check(gone(r,map,ids) and r:flag(hide) and r:flag(0xF9),"it is gone after "..result)
      eq(r:flag(0x173),result=="caught","and only counts as caught if it was")
    end
    r=start(function(p) p.flags[tostring(hide)]=false end)
    r.result="lost"
    meet(r,map,ids[1])
    eq(r.blackouts,1,"a loss")
    r:go(map,1,1)
    check(r:shown(ids[1]) and not r:flag(0xF9),"and it still lies there")
    flute=false
  end
  -- The man at the gate knows.
  local r=start()
  meet(r,GATE12,0)
  check(said(r,347,0),"the gate before")
  r.p.flags[tostring(0xF9)]=true
  meet(r,GATE12,0)
  check(said(r,347,1) and not said(r,347,0),"and after")
end

-- 9. The road to Cinnabar, closed and open.
do
  local r=start(function(p) p.flags["613"],p.flags["665"],p.flags["666"]=false,false,true end)
  meet(r,R19,13)
  check(said(r,740,0),"closed")
  meet(r,R19,14)
  check(said(r,740,2),"for construction")
  check(not r.w:canStand(R19,1204,458),"the fence bars the way")
  meet(r,GATE19,0)
  check(said(r,741,0),"the gate before the Volcano Badge")
  r=start(function(p)
    p.flags["613"],p.flags["665"],p.flags["666"]=true,true,false
    Profile.giveBadge(p,14)
  end)
  meet(r,R19,15)
  check(said(r,740,1),"open")
  meet(r,R19,16)
  check(said(r,740,3),"and thanks")
  check(r.w:canStand(R19,1204,458) and r.w:canStand(R19,1204,457),"the way south is free")
  meet(r,GATE19,0)
  check(said(r,741,1),"the gate after")
end

-- 10. Cameron, on his days.
do
  local days={[R12]={[2]=true,[4]=true},[R14]={[5]=true,[1]=true},[CITY]={[3]=true,[7]=true}}
  local who={[R12]=13,[R14]=10,[CITY]=5}
  for map,list in pairs(days) do
    for day=1,7 do
      weekday=day
      local r=start()
      r:go(map,1,1)
      eq(r:shown(who[map]),list[day]==true,"Cameron on map "..map..", day "..day)
      if list[day] then
        local sides=0
        for _,dir in ipairs({"up","down","left","right"}) do
          local ok=pcall(meet,r,map,who[map],dir)
          if ok then
            sides=sides+1
            check(said(r,30,0,1,2),"a picture from "..dir)
          end
        end
        check(sides>0,"he can be reached")
        r.refuse[1],r.refuse[7]=true,true
        meet(r,map,who[map])
        check(said(r,30,5),"or none")
      end
    end
  end
  weekday=nil
end

-- 11. The shop, the Pokémon Center and the houses.
do
  local stock
  local r=start()
  r.menu=function(run,menu) stock=Mart.stock(run.p,menu.clerk);menu.onClose() end
  meet(r,MART,0)
  check(stock and #stock>0,"the first counter")
  local first=table.concat(stock," ")
  meet(r,MART,1)
  check(stock and #stock>0 and table.concat(stock," ")~=first,"the second sells something else")
  if trace then print("mart",first,"|",table.concat(stock," ")) end
  r.p.party[1].hp=1
  meet(r,CENTER,0)
  check(r.p.party[1].hp>1,"the Pokémon are healed")
  meet(r,CENTER,6)
  check(said(r,515,2,3),"the girl who would be Janine")
  local cries={}
  r.game.audio.cry=function(_,species) cries[#cries+1]=species end
  for id=1,3 do meet(r,WARDEN,id) end
  eq(table.concat(cries," "),"190 190 190","three Aipom")
  r:walk(CITY,1222,436)
  r:press("up")
  eq(r.p.map,WARDEN,"the warden's door")
end

-- 12. Pal Park's entrance, on a DS with nothing in its other slot.
do
  local PARKED=0x136
  local r=start()
  r:walk(CITY,1214,404)
  r:press("up")
  eq(r.p.map,PALPARK,"the way in")
  check(r:var(0x4123)==2000 and r:flag(0x9CD),"2000 points to beat")
  r.choose=function(_,list) return #list.items end
  meet(r,PALPARK,6)
  check(said(r,516,0,2,6,12) and r:flag(PARKED),"the man at the counter finds no Pokémon")
  local pages={}
  r.choose=function(_,list) pages[#pages+1]=#list.items;return #pages==1 and 2 or #list.items end
  meet(r,PALPARK,6)
  check(said(r,516,8,13,6,12) and table.concat(pages," ")=="3 4","the second time he asks what it is about")
  r.choose=function() return 3 end
  meet(r,PALPARK,6)
  check(said(r,516,8,7) and not said(r,516,12),"or he is told goodbye")
  r.choose=function() return 1 end
  meet(r,PALPARK,6)
  check(said(r,516,8,12) and r.p.map==PALPARK,"and nobody gets in")
  -- Six free places in the Boxes are needed even to ask.
  local full={}
  for i=1,535 do full[i]=r.p.party[1] end
  r.p.box=full
  meet(r,PALPARK,6)
  check(said(r,516,15) and not said(r,516,12),"without six places")
  r.p.box={}
  for i=1,3 do
    -- What there is to know, one by one.
    local step=0
    r.p.flags[tostring(PARKED)]=nil
    r.choose=function(_,list) step=step+1;return step==1 and i or #list.items end
    meet(r,PALPARK,6)
    check(said(r,516,2+i,6),"explanation "..i)
  end
  r.p.flags[tostring(PARKED)]=nil
  r.refuse[4]=true
  meet(r,PALPARK,6)
  check(said(r,516,7) and not said(r,516,2),"or not now")
  r.refuse[4]=nil
  meet(r,PALPARK,0)
  check(said(r,516,34),"the lady knows no other game")
  meet(r,PALPARK,5)
  check(said(r,516,25),"the record")
  check(r:continue(),"Continue at Pal Park")
end

-- 13. Every door leads where its other side leads back from, on foot.
do
  local r=start(function(p) p.flags["613"]=true;p.flags["665"]=true end)
  local doors={{CITY,1197,417,"up",MART},{CITY,1195,440,"up",GYM},{CITY,1200,440,"up",HOUSE},{CITY,1209,440,"up",CENTER},
    {CITY,1240,422,"right",GATE15},{CITY,1203,444,"down",GATE19},{R12,1429,319,"up",HOUSE12},{R12,1409,305,"left",GATE12},
    {R11,1400,305,"right",GATE12},{R15,1249,422,"left",GATE15},{R19,1203,454,"up",GATE19}}
  for _,d in ipairs(doors) do
    r:go(d[1],d[2],d[3])
    for _=1,2 do if r.p.map==d[1] then r:press(d[4]) end end
    eq(r.p.map,d[5],("the door at %d,%d of map %d"):format(d[2],d[3],d[1]))
    check(r:continue(),"Continue behind it")
  end
  -- Along the coast from Route 11 to the beach, through every gate. The gate's
  -- doors are the only way between Route 11 and Route 12.
  r:go(R11,1390,303)
  for _,spot in ipairs({{R12,1410,303},{R13,1410,376},{R14,1348,400},{R15,1330,433},{CITY,1210,425},{R19,1204,456}}) do
    check(r:walk(unpack(spot)),"on foot to map "..spot[1])
  end
end

Index.ops[779]=radio
os.date=date
T.finish()
