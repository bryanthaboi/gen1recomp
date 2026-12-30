-- HEARTGOLD_ROM=/path/to/your.nds luajit tests/gen4/hideout_story_test.lua
-- The Rocket hideout from the shop in Mahogany Town to HM05, with the real
-- maps, scripts and messages. Battles return the result a test asks for, also
-- the one beside Lance. The maps are opened for this test even while the
-- region files keep them shut.
-- TRACE=1 lists every message by bank and number.
local T=require("tests.harness").suite("HeartGold Rocket hideout story")
local rom=os.getenv("HEARTGOLD_ROM")
if not rom then T.finish();return end
local Maps=require("src.core.game4.Maps")
for id,row in pairs(Maps.all) do
  if Maps.region[id]=="hideout" or Maps.region[id]=="mahogany" then Maps[id]=row end
end
local file=assert(io.open(rom,"rb"))
local cart=require("src.import.gen4.Cart").open(file:read("*a"))
file:close()
local Run=require("tests.gen4.support.field_run")
local goldenrod=require("tests.gen4.support.goldenrod_save")
local Profile=require("src.core.game4.Profile")
local Index=require("src.core.game4.field.ops.Index")
local Hideout=require("src.core.game4.field.ops.Hideout")
local Sound=require("src.core.game4.field.Sound")
local trace=os.getenv("TRACE")
local check,eq=T.check,T.eq

local SHOP,B1,B2,B3=116,247,248,249
local SHOPVAR,LANCE,PROGRESS,STATUES,TRAPS,GATE=0x40A8,0x40A9,0x40AC,0x40AD,0x40B2,0x410F
local CLEARED,HM05,PETREL,ARIANA,PARTNER=0xCA,424,488,479,675
local VOLTORB,KOFFING,GEODUDE,ELECTRODE=100,109,74,101

-- The battle beside Lance is only asked for here.
local beside
Index.ops[562]={"MultiBattle","hhhb",run=function(s,partner,first,second,how)
  s:flush()
  beside={s:get(partner),s:get(first),s:get(second),how}
  s.won=coroutine.yield("trainer",beside[2],beside[3])=="won"
end}
-- The Lake of Rage has this one: its water may go down.
Index.ops[530]=Index.ops[530] or {"MapEventKeyAction","hb",run=function() end}

-- Lance is waiting in the shop. The last people of the Lake are left out.
local function start(sprite,starter,change)
  local p=goldenrod(sprite,starter)
  for badge=2,5 do Profile.giveBadge(p,badge) end
  p.vars[tostring(SHOPVAR)]=1
  p.flags["504"]=false
  p.map,p.x,p.z,p.dir=SHOP,5,8,"up"
  if change then change(p) end
  local r
  r=Run.new(cart,p,{onMessage=function(s,b,i,text)
    if trace then print("",b.."/"..i,"map "..s.p.map,"event "..tostring(s.ev and s.ev.id),(text:gsub("%s"," "))) end
  end})
  r.wild,r.result={},{}
  -- Wild battles are answered too, but come back the way the game does it.
  function r.game.startBattle(_,species,level,after)
    r.wild[#r.wild+1]=species..":"..level
    after(r.result[species] or "won")
  end
  return r
end
local function saved(r,name) check(r:continue(),"Continue keeps everything: "..name) end
-- The entry script turns an open door north and puts Lance in his place, on
-- the first visit and on the first Continue. After that nothing may change.
local function settled(r,name)
  local say=print
  print=function() end
  r:continue()
  print=say
  saved(r,name)
end
local function forget(r) r.messages={} end
local function set(r,var,value) r.p.vars[tostring(var)]=value end
local function hide(p,on,...) for _,id in ipairs({...}) do p.flags[tostring(id)]=on end end

-- Walk up to someone and talk. A trainer who sees the player first comes along.
local delta={up={0,-1},down={0,1},left={-1,0},right={1,0}}
local function meet(r,map,id)
  local o=r.w:object(map,id)
  for _,dir in ipairs({"up","left","right","down"}) do
    local x,z=o.x-delta[dir][1],o.z-delta[dir][2]
    if r.w:canStand(map,x,z) and r:reaches(map,x,z) then
      local ok,why=pcall(r.walk,r,map,x,z)
      if o.trainer and r.p.trainers[tostring(o.trainer)] then return end
      assert(ok,why)
      return r:talk(dir)
    end
  end
  error("No way to talk to person "..id.." on map "..map)
end

-- Where each statue looks from, and the first of its two tiles.
local statues={{44,4},{18,4},{44,11},{44,29},{18,29}}
-- The sixteen traps in the order of their variables.
local traps={{12,17,KOFFING},{13,16,VOLTORB},{15,16,GEODUDE},{16,16,VOLTORB},{11,18,GEODUDE},{16,17,VOLTORB},
  {14,18,VOLTORB},{15,18,KOFFING},{15,20,KOFFING},{13,19,GEODUDE},{14,21,GEODUDE},{12,21,KOFFING},
  {11,22,VOLTORB},{13,21,VOLTORB},{14,22,KOFFING},{16,22,GEODUDE}}
local levels={[VOLTORB]=23,[KOFFING]=21,[GEODUDE]=21}
local sounds={[VOLTORB]=2174,[KOFFING]=2175,[GEODUDE]=2177}

-- 1. The way down, with every statue and every trap going off.
local function down(r)
  r:walk(SHOP,6,4)
  check(r:var(SHOPVAR)==2 and r:flag(504) and r.messages["111/4"] and r.messages["111/7"],"Lance opens the stairs")
  r:walk(B1,50,4)
  for i,at in ipairs(statues) do
    local before=(r.battles[223] or 0)
    eq(r:var(STATUES+i-1),0,"statue "..i.." is awake")
    r.sounds={}
    r:walk(B1,at[1],at[2])
    check(r:var(STATUES+i-1)==2 and r.battles[223]==before+1 and r.battles[224]==before+1,"statue "..i.." calls two Rockets")
    local rocket=r.w:object(B1,1)
      -- The first statue only puts them behind the wall until the next visit.
      check(r.sounds[2173] and r:flag(488) and (i==1 and rocket.x==37 and rocket.z==0 or i>1 and not r:shown(1)),"with the siren, and they leave again "..i)
    eq(r.w:object(B1,({0,2,3,4,5})[i]).dir,"left","the statue looks away "..i)
    r:walk(B1,at[1],at[2]+1)
    eq(r.battles[223],before+1,"and stays quiet")
  end
  for i,trap in ipairs(traps) do
    if r:var(TRAPS+i-1)==0 then
      r.wild,r.sounds={},{}
      r:walk(B1,trap[1],trap[2],nil,true)
      check(r.wild[1]==trap[3]..":"..levels[trap[3]] and #r.wild==1 and r:var(TRAPS+i-1)==1,"trap "..i)
      check(r.sounds[sounds[trap[3]]],"its sound "..i)
    end
    r.wild={}
    local x,z=r.p.x,r.p.z
    for _,dir in ipairs({"up","down"}) do if r:press(dir) then break end end
    r:walk(B1,x,z)
    check(not r.wild[1],"only once "..i)
  end
  saved(r,"after the traps")
end

-- 2. Lance heals, then the passwords on the lowest floor.
local function passwords(r)
  r.p.party[1].hp=1
  -- A tile by the wall sends everybody back to the stairs.
  r:walk(B1,10,29,nil,true)
  r:walk(B2,15,25)
  check(r:var(LANCE)==1 and r:flag(485) and r.messages["113/0"] and r.p.party[1].hp>1,"Lance heals")
  forget(r)
  meet(r,B2,6)
  check(r.messages["113/20"] and not r.messages["113/21"],"the door asks for a password")
  r:walk(B3,46,29)
  check(r:var(PROGRESS)==1 and r:flag(486) and r.messages["114/"..(r.p.sprite==97 and 1 or 0)],"Lance goes ahead")
  saved(r,"on B3F")
  forget(r)
end
local function petrel(r)
  meet(r,B3,3)
  meet(r,B3,4)
  check(r.battles[222]==1 and r.battles[404]==1,"both know the password")
  forget(r)
  -- They only count on the next visit, or at the door itself.
  r:walk(B2,49,29)
  r:walk(B3,46,29)
  eq(r:var(PROGRESS),2,"the password is known")
  r:walk(B3,20,18)
  check(r:var(PROGRESS)==3 and r.messages["114/3"] and r:flag(509) and not r:shown(7),"the rival")
  check(r:at(B3,20,18),"who pushes the player back")
  saved(r,"after the rival")
  meet(r,B3,10)
  check(r.messages["114/12"] and r.sounds[1550]~=false,"the door opens")
  r:walk(B3,23,12)
  check(r.battles[PETREL]==1 and r:var(PROGRESS)==4,"Petrel in Giovanni's coat")
  for i=4,9 do check(r.messages["114/"..i],"message 114/"..i) end
  check(r:flag(500) and r:flag(586) and not r:flag(587),"Murkrow flies off with his voice")
  settled(r,"after Petrel")
  forget(r)
end
local function murkrow(r)
  r:walk(B2,11,4)
  check(r:var(PROGRESS)==5 and r.messages["113/24"] and r:flag(587) and not r:flag(588),"Murkrow on B2F")
  r:walk(B3,50,4)
  check(r:var(PROGRESS)==6 and r.messages["114/10"] and not r:flag(589),"Murkrow on B3F")
  saved(r,"behind Murkrow")
  r:walk(B2,50,29)
  check(r:var(PROGRESS)==7 and r.messages["113/25"] and not r:flag(594),"Murkrow on B2F again")
  r:walk(B2,30,27)
  check(r:var(PROGRESS)==8 and r:var(LANCE)==3 and r.messages["113/26"] and r.messages["113/27"] and r:flag(0xD3),
    "Murkrow says the password")
  check(r.w:object(B2,6).x~=30 and r:reaches(B2,30,20),"and the door opens")
  settled(r,"the open door")
  forget(r)
end
local function ariana(r)
  beside=nil
  r:walk(B2,30,19)
  T.same(beside,{PARTNER,ARIANA,499,1},"Lance's battle against Ariana")
  check(r:var(PROGRESS)==9 and r:var(LANCE)==4 and r:flag(499) and r:flag(498) and r:flag(0x998),"which they win")
  check(r:shown(0) and r:shown(1) and r.w:object(B2,0).x==39 and r.w:object(B2,0).z==18,"Lance takes the right side")
  settled(r,"after Ariana")
  check(r.w:object(B2,0).x==39 and r:shown(0),"where he still waits")
  forget(r)
  r:walk(B2,27,10)
  r:press("right")
  check(r.messages["113/14"] and r:at(B2,27,10),"nobody goes to his side")
end
local function generators(r) local c=r.w.clips;return c.map==B2 and c[149]..c[152]..c[153] end
local function electrodes(r,order)
  eq(generators(r),"111","three generators run")
  for n,i in ipairs(order) do
    local id=8+i
    r.wild={}
    r.result[ELECTRODE]=n==2 and "caught" or "won"
    if n==1 then
      r.result[ELECTRODE]="fled"
      meet(r,B2,id)
      check(r:shown(id) and generators(r)=="111" and not r:flag(0x96A+i),"it stays after a flight")
      r.result[ELECTRODE]="won"
      r.wild={}
    end
    meet(r,B2,id)
    eq(r.wild[1],ELECTRODE..":23","Electrode "..i)
    check(r:flag(0xCA+i) and r:flag(0x96A+i) and r:flag(500+i),"is gone "..i)
    local left={1,1,1}
    for k=1,n do left[order[k]]=2 end
    eq(generators(r),table.concat(left),"and its generator stands still")
    if n<3 then
      check(not r:shown(id) and not r:shown(id+3),"together with its double")
      check(not r:flag(CLEARED) and r:count(HM05)==0,"nothing else yet")
      saved(r,"Electrode "..i)
      eq(generators(r),table.concat(left),"also after Continue")
    end
  end
  check(r:count(HM05)==1 and r:flag(CLEARED) and r:var(PROGRESS)==10 and r:var(GATE)==1,"HM05 and a cleared hideout")
  check(r.messages["113/15"] and r.messages["113/17"] and r.messages["113/"..(r.p.sprite==97 and 19 or 18)],"from Lance")
  check(not r:flag(507) and r:flag(506) and r:flag(505) and r:flag(485) and not r:shown(0),"the gate on Route 43 is free")
  for i=0,15 do if r:var(TRAPS+i)~=1 then check(false,"trap "..(i+1).." is off") end end
  saved(r,"HM05")
end

for i,who in ipairs({{0,155,{1,2,3}},{97,152,{3,1,2}},{0,158,{2,3,1}}}) do
  local r=start(who[1],who[2])
  down(r)
  passwords(r)
  petrel(r)
  murkrow(r)
  ariana(r)
  electrodes(r,who[3])
  forget(r)
  -- The way out, and back in to an empty house.
  r:walk(SHOP,6,5)
  r:walk(B1,44,4)
  r.wild={}
  r:walk(B1,12,17)
  check(not r.wild[1] and r.battles[223]==5,"the traps and the statues stay off "..i)
  eq(r.blackouts,0,"without a single blackout")
end

-- Someone who has been let in. more changes the save before the visit.
local function inside(map,x,z,change)
  return start(0,155,function(p)
    p.vars[tostring(SHOPVAR)]=2
    hide(p,true,504,485,488)
    p.map,p.x,p.z=map,x,z
    if change then change(p) end
  end)
end

-- 3. Every trap can be walked around, and so can three of the five statues.
do
  local r=inside(B1,50,4)
  r:walk(B1,15,8)
  r:walk(B1,10,29,nil,true)
  check(not r.wild[1] and r:var(STATUES+2)==0,"no trap goes off")
  eq(r.battles[223],2,"the first two statues see everyone")
  r=inside(B1,16,29)
  r:press("up")
  check(r:at(B1,50,4) and r.p.dir=="left" and r.sounds[1387],"the tile by the wall leads back to the stairs")
  r:walk(B1,15,8)
  r:walk(B1,16,29,nil,true)
  r:press("up")
  check(r:at(B1,50,4),"every time")
end

-- 4. The computer turns the statues off and on again.
do
  local r=inside(B1,50,4)
  r:walk(B1,44,5)
  r.no={}
  r:walk(B1,37,22,"up",true)
  check(r.messages["112/5"] and r.messages["112/7"] and r.messages["112/9"] and r:flag(0xD6),"the computer")
  local off={}
  for i=0,4 do off[i+1]=r:var(STATUES+i) end
  eq(table.concat(off),"21111","turns the other statues off")
  for _,id in ipairs({2,3,4,5}) do eq(r.w:object(B1,id).dir,"down","their eyes are shut "..id) end
  saved(r,"statues off")
  local before=r.battles[223]
  r:walk(B1,44,11);r:walk(B1,44,29);r:walk(B1,18,4)
  check(r.battles[223]==before,"nobody comes")
  forget(r)
  r:walk(B1,18,4,"up")
  check(r.messages["112/3"],"its eyes are shut")
  r:walk(B1,37,22,"up",true)
  check(r.messages["112/6"] and r.messages["112/10"] and not r:flag(0xD6) and r:var(STATUES)==2 and r:var(STATUES+1)==0,"on again")
  eq(r.w:object(B1,3).dir,"up","the eyes are open")
  r:walk(B1,44,29)
  check(r.battles[223]>before,"and see again")
end

-- 5. Losing any of the battles is a blackout, and the way stays as it was.
for _,case in ipairs({
  {"the first Rocket",223,B1,45,4,"left",STATUES,0},
  {"the second Rocket",224,B1,45,4,"left",STATUES,0},
  {"a trap",KOFFING,B1,12,18,"up",TRAPS,0},
  {"Petrel",PETREL,B3,23,13,"up",PROGRESS,3,function(p) p.vars[tostring(PROGRESS)]=3 end},
  {"Ariana",ARIANA,B2,30,20,"up",PROGRESS,8,function(p)
    p.vars[tostring(LANCE)],p.vars[tostring(PROGRESS)]=3,8
  end},
  {"an Electrode",ELECTRODE,B2,20,12,"right",PROGRESS,9,function(p)
    p.vars[tostring(LANCE)],p.vars[tostring(PROGRESS)]=4,9
    hide(p,false,485)
  end},
}) do
  local name,who,map,x,z,dir,var,value,change=unpack(case)
  local r=inside(map,x,z,function(p)
    p.vars[tostring(LANCE)],p.vars[tostring(PROGRESS)]=1,1
    if change then change(p) end
  end)
  r.lose[who],r.result[who]=true,"lost"
  if who==ELECTRODE then r:talk(dir) else r:press(dir) end
  check(r.blackouts==1 and r.p.map~=map,"a loss to "..name.." is a blackout")
  eq(r:var(var),value,"nothing is won")
  check(not r.w.effect and not r.game.alarm,"no effect stays")
  if map==B2 then check(not r:flag(0x96B) and not r:flag(CLEARED),"the generators run on") end
  saved(r,"after "..name)
  -- And everything can be tried again.
  r.lose,r.result={},{}
  r:go(map,x,z)
  if who==ELECTRODE then r:talk(dir) else r:press(dir) end
  if who==ELECTRODE then check(r:flag(0x96B),"the second try")
  else check(r:var(var)~=value,"the second try: "..name) end
end

-- A trap that was fled from, or whose Pokémon was caught, is gone as well.
for _,how in ipairs({"fled","caught"}) do
  local r=inside(B1,12,18)
  r.result[KOFFING]=how
  r:press("up")
  check(r.wild[1] and r:var(TRAPS)==1 and r.blackouts==0,"a trap after it was "..how)
end

-- 6. Leaving in the middle of Murkrow's flight brings him to the door.
for progress=4,7 do
  local r=inside(B2,50,5,function(p)
    p.vars[tostring(LANCE)],p.vars[tostring(PROGRESS)]=1,progress
    for _,id in ipairs({222,404}) do p.trainers[tostring(id)]=true end
    hide(p,true,486,498,500,586,587,588,589,594)
    hide(p,false,({[4]=587,[5]=588,[6]=589,[7]=594})[progress])
  end)
  r:go(B1,40,4)
  check(r:var(PROGRESS)==8 and r:var(LANCE)==2 and r:flag(587) and r:flag(588) and r:flag(589) and not r:flag(594),
    "Murkrow has gone ahead from "..progress)
  r:walk(B1,15,8)
  r:walk(B1,10,29,nil,true)
  r:walk(B2,28,24)
  check(r:var(LANCE)==3 and r:flag(594) and r:reaches(B2,30,20),"and opens the door "..progress)
  r:walk(B2,30,19)
  check(r:var(PROGRESS)==9,"to Ariana "..progress)
end

-- 7. How long the traps and the alarm take, at 30 updates a second.
do
  local playing={}
  local game={player={map=B1,x=12,z=17,y=0,flags={},vars={}},world={height=function(_,_,_,_,y) return y+3 end},
    effect=function(_,id) playing[id]=true end,
    audio={effectPlaying=function(_,id) return playing[id]==true end}}
  local s={p=game.player,game=game,get=function(_,x) return x end,flush=function() end}
  local function watch(op,arg,each)
    local thread=coroutine.wrap(Hideout.ops[op].run)
    local kind,task=thread(s,arg)
    eq(kind,"task","the script waits")
    local n=0
    repeat
      n=n+1
      local done=task:update(1/30)
      each(n)
      assert(n<300)
    until done
    return n
  end
  for kind,frames in pairs({[0]=30,[1]=61,[2]=41}) do
    local trap,shown=Hideout.traps[kind],{}
    playing={}
    local n=watch(708,kind,function()
      local e=game.world.effect
      if e then
        shown[#shown+1]=e.tick
        check(e.model==trap.model and e.x==200 and e.z==280 and e.y==3,"at the player's feet")
      end
    end)
    check(playing[trap.sound] and n==frames+2 and #shown==frames,"trap "..kind.." takes "..frames.." pictures")
    check(shown[1]==1 and shown[frames-1]==frames-1 and shown[frames]==frames-1 and not game.world.effect,"up to its last")
    -- The clips themselves are as long as that.
    local longest=0
    for _,clip in ipairs(trap.clips) do
      local raw=cart:member("a/1/7/4",clip)
      local b=require("src.import.gen5.Binary").reader(raw)
      local block=b.u32(16)
      longest=math.max(longest,b.u16(block+b.u32(block+8+b.u16(block+8+6)+4)+4))
    end
    eq(longest,frames,"as long as its clips")

  end
  playing={}
  local light={}
  local n=watch(709,nil,function(n)
    light[n]=(game.alarm or 0)*16
    if n==80 then playing[2173]=nil end
  end)
  eq(n,81,"the script waits for the siren")
  local want={0,0}
  for _=1,2 do
    for i=0,12 do want[#want+1]=i end
    for i=11,0,-1 do want[#want+1]=i end
    want[#want+1]=0;want[#want+1]=0
  end
  for i=1,56 do if light[i]~=want[i] then check(false,("light %d is %s, not %s"):format(i,light[i],want[i]));break end end
  check(light[15]==12 and light[42]==12 and light[57]==0,"two flashes of red")
end

-- 8. The generators can be heard, until Lance stops them.
do
  local r=inside(B2,28,24,function(p) p.vars[tostring(LANCE)],p.vars[tostring(PROGRESS)]=4,9 end)
  local sound
  r.game.audio.ambient=function(_,...)
    local a={...}
    for i=1,3 do a[i]=tostring(a[i]) end
    sound=table.concat(a," ")
  end
  local heard={}
  for x=11,50 do for z=3,30 do
    r.p.x,r.p.z=x,z
    Sound.ambient(r.game)
    heard[sound]=(heard[sound] or 0)+1
  end end
  local names={}
  for name in pairs(heard) do names[#names+1]=name end
  table.sort(names)
  eq(table.concat(names,", "),"2141 127 32, 2141 46 96, 2141 96 64, nil nil nil","louder close by, and the music quieter")
  r.p.x,r.p.z=30,18
  Sound.ambient(r.game)
  check(sound:find("^2141"),"in front of them")
  r.p.flags[tostring(CLEARED)]=true
  Sound.ambient(r.game)
  eq(sound,"false nil nil","silent once the Rockets are gone")
end

T.finish()
