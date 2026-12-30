-- HEARTGOLD_ROM=/path/to/your.nds luajit tests/gen4/cliffs_test.lua
-- Cianwood's back door: the Cliff Edge Gate, Routes 47 and 48, the Cliff Cave
-- and the Embedded Tower, with the real maps, scripts, messages and battles.
-- The maps are opened for this test even while the region file keeps them
-- shut. TRACE=1 lists every message by bank and number.
local T=require("tests.harness").suite("HeartGold cliffs")
local rom=os.getenv("HEARTGOLD_ROM")
if not rom then T.finish();return end
love=love or {graphics={},image={},filesystem={},timer={},audio={},sound={},math={random=math.random}}
local Maps=require("src.core.game4.Maps")
for id,row in pairs(Maps.all) do if Maps.region[id]=="cliffs" then Maps[id]=row end end
local file=assert(io.open(rom,"rb"))
local cart=require("src.import.gen4.Cart").open(file:read("*a"))
file:close()
local Run=require("tests.gen4.support.field_run")
local goldenrod=require("tests.gen4.support.goldenrod_save")
local Scripts=require("tests.gen4.support.scripts")
local Profile=require("src.core.game4.Profile")
local Index=require("src.core.game4.field.ops.Index")
local check,eq=T.check,T.eq

-- os.date, on a weekday of our own (1 is Sunday).
local date,weekday=os.date,3
os.date=function(format,time)
  if format=="%Y%m%d" then return "20261229" end
  local now=date(format,time)
  if format=="*t" and not time then now.wday,now.hour=weekday,12 end
  return now
end

local CIANWOOD,GATE,R47,R48,CAVE,GROUDON,KYOGRE,RAYQUAZA,MRPOKEMON=75,279,151,152,342,524,525,526,143
local SAFARI=174
local TOWER,VISITED,CRY,ORB=0x40F9,0x40EB,0x9C9,535
local CLEAR,ENGAGED,ESCAPED,GOTKYOGRE,GOTRAYQUAZA=0x964,0xA4,0x18B,0x17A,0x17B
local HIDE={kyogre=0x2D1,groudon=0x2D0,rayquaza=0x2D2,hiker=0x2CF,wake=0x2DF,workmen=0x249}
local delta={up={0,-1},down={0,1},left={-1,0},right={1,0}}
local mine={GATE,R47,R48,CAVE,GROUDON,KYOGRE,RAYQUAZA}

-- What New Bark Town's first script hides, for a save that is older than it.
local function start(map,x,z,dir,tower,change)
  local p=goldenrod(0,155)
  for badge=2,15 do Profile.giveBadge(p,badge) end
  p.map,p.x,p.z,p.dir,p.spawn=map,x,z,dir or "up",11
  p.nationalDex=true
  p.flags[tostring(CLEAR)]=true
  for _,id in ipairs({HIDE.wake,0x2CE,0x2D0,0x2D1,0x2D2,0x2D3,0x2D4,0x304,HIDE.workmen}) do p.flags[tostring(id)]=true end
  p.vars[tostring(TOWER)]=tower or 0
  if (tower or 0)>1 then p.inventory[tostring(ORB)]=1 end
  if change then change(p) end
  local r=Run.new(cart,p,{onMessage=function(s,b,i,text)
    s.order[#s.order+1]=b.."/"..i
    if os.getenv("TRACE") then print("",b.."/"..i,(text:gsub("%s+"," "))) end
  end})
  return r
end
local new=Run.new
function Run.new(c,p,opts)
  -- load speaks before new returns
  local on=opts.onMessage
  opts.onMessage=function(s,...) s.order=s.order or {};return on(s,...) end
  local r=new(c,p,opts)
  r.order=r.order or {}
  return r
end
local function heard(r)
  local list=table.concat(r.order," ")
  r.order={}
  return list
end
local function saved(r,label) check(r:continue(),"Continue keeps everything: "..label) end
local function where(r,id) local o=r.w:object(r.p.map,id);return o.x..","..o.z.." "..o.dir end
local function warps(r) local list={};for i=5,7 do list[#list+1]=r.w.events[R47].warps[i].z end;return table.concat(list," ") end

-- 1. Every script of the seven maps can run to its end.
do
  local r=start(GATE,30,40)
  local idle={}
  for _,map in ipairs(mine) do
    for _,s in ipairs(Scripts.of(r.w,cart,map)) do if s.id>0 and s.id<65535 then
      local ops,unknown=Scripts.read(cart,map,s.id)
      local where=("map %d, %s, script %d"):format(map,s.what,s.id)
      check(ops,"there is a script: "..where)
      check(not next(unknown or {}),"no unknown command: "..where)
      for op in pairs(ops or {}) do if Index.waiting[op] then idle[#idle+1]=op end end
    end end
  end
  -- 615 is the camera, a piece of its own. Take this out together with it.
  for _,op in ipairs(idle) do check(op==615 or op==618,"command "..op.." does something") end
end

-- 2. What can be reached from Cianwood's door, and what it takes.
do
  local r=start(R47,87,390,"left",3) -- the visit that puts the tower's door in its place
  local w,inside=r.w,{}
  for _,m in ipairs(mine) do inside[m]=true end
  local function search(can)
    for id=1,6 do local o=w:object(CAVE,id);if not can.smash then o.x,o.z=30,30 end end
    local seen,at,q={},{},{}
    local function add(map,x,z,y,travel)
      local key=table.concat({map,x,z,travel,math.floor(y+.5)},",")
      if inside[map] and not seen[key] then
        seen[key],at[map..":"..x..","..z]=true,true
        q[#q+1]={map,x,z,y,travel}
      end
    end
    add(GATE,40,22,w:height(GATE,40,22),"foot")
    local i=1
    while q[i] do
      local map,x,z,y,travel=unpack(q[i]);i=i+1
      for dir,d in pairs(delta) do
        local t=w:step(map,x,z,dir,true,nil,{y=y,travel=travel})
        if t then add(t.map,t.x,t.z,t.y or w:height(t.map,t.x,t.z,y),(t.land or t.warp) and "foot" or travel) end
        local boat=can.surf and travel=="foot" and w:canSurf(map,x,z,dir,y)
        if boat then add(boat.map,boat.x,boat.z,boat.y or y,"surf") end
        local wall,cx,cz,cy,n=(dir=="up" or dir=="down") and 75 or 76,x+d[1],z+d[2],y,0
        while can.climb and travel=="foot" and (w:tile(map,cx,cz) or 0)%256==wall do
          cy=w:height(map,cx,cz,cy);cx,cz,n=cx+d[1],cz+d[2],n+1
        end
        if n>0 then add(map,cx,cz,w:height(map,cx,cz,cy),"foot") end
        if can.fall and travel=="surf" and dir=="up" and (w:tile(map,x,z-1) or 0)%256==19 then
          add(map,x,z-2,w:height(map,x,z-2,1e5),"surf")
        end
      end
    end
    return function(map,x,z)
      if at[map..":"..x..","..z] then return true end
      for _,d in pairs(delta) do if at[map..":"..x+d[1]..","..z+d[2]] then return true end end
      return false
    end
  end
  local foot,surf=search({}),search({surf=true})
  local climb,fall=search({surf=true,climb=true}),search({surf=true,fall=true})
  -- The road itself needs nothing: through the cave and over the bridge.
  for _,at in ipairs({{GATE,18,45,"the gate's lower door"},{R47,149,385,"Route 47"},{CAVE,6,28,"the cave"},{R48,100,343,"Cameron"},
      {R48,75,336,"the Nugget"},{R47,117,395,"the Revive"},{R47,108,385,"the Lagging Tail"},{R47,99,390,"Crasher Wake"},{R48,85,320,"the end of Route 48"}}) do
    check(foot(at[1],at[2],at[3]),at[4].." can be walked to")
  end
  for _,at in ipairs({{GATE,40,25,"the hidden Big Pearl"},{R47,78,399,"the Wave Incense"},{R47,80,396,"the hidden Stardust"},
      {R47,86,390,"the hiker"},{KYOGRE,16,12,"the Embedded Tower"}}) do
    check(not surf(at[1],at[2],at[3]) and climb(at[1],at[2],at[3]),at[4].." takes Rock Climb")
  end
  for _,at in ipairs({{R47,78,363,"the White Flute"},{R47,80,371,"Chuck"}}) do
    check(not climb(at[1],at[2],at[3]) and fall(at[1],at[2],at[3]),at[4].." takes Waterfall")
  end
  check(not foot(R47,112,395) and surf(R47,112,395),"the hidden Pearl takes Surf")
end

-- 3. The gate, in its three moods.
for _,case in ipairs({
    {"while the Safari Zone is being built",nil,false,"136/0","136/10"},
    {"once it is open",nil,true,"136/1 136/2","136/11"},
    {"after a visit",1,true,"136/4","136/11"}}) do
  local r=start(GATE,34,20,"up",3,function(p) p.vars[tostring(VISITED)],p.flags[tostring(0xF5)]=case[2],case[3] end)
  r:talk()
  eq(heard(r),case[4],"the woman "..case[1])
  check(not r:shown(3),"Chuck isn't there")
  for _,b in ipairs(r.ev.data.background) do if b.id==4 then
    for dir,d in pairs(delta) do
      local x,z=b.x-d[1],b.z-d[2]
      if r:reaches(GATE,x,z) and dir=="up" then
        r:walk(GATE,x,z,dir)
        eq(heard(r),case[5],"the sign at "..b.x..","..b.z.." "..case[1])
      end
    end
  end end
  saved(r,"in the gate "..case[1])
end
do
  local r=start(GATE,34,20,"up",3,function(p) p.flags[tostring(0xF5)]=true end)
  r.refuse[GATE..":1"]=true
  r:talk()
  eq(heard(r),"136/1 136/3","the woman, told no")
  check(not r:shown(0) and not r:shown(1),"no workmen before the Safari Zone opens")
  r=start(GATE,31,21,"left",3,function(p) p.flags[tostring(HIDE.workmen)]=false end)
  r:talk()
  r:walk(GATE,31,22,"left")
  eq(heard(r),"136/5 136/6","the workmen on their way there")
end

-- 4. Chuck, who has heard of the Orb, from both of the gate's doors.
for _,side in ipairs({{CIANWOOD,171,347,"left","from Cianwood","40,21 down"},{R47,149,385,"up","from Route 47","18,46 up"}}) do
  local r=start(side[1],side[2],side[3],side[4],2)
  r:press(side[4])
  eq(heard(r),"136/7 136/8 136/9","Chuck speaks to a player "..side[5])
  check(r:var(TOWER)==3 and r:flag(0x2CE) and not r:shown(3) and r.sounds[1538],"and leaves, "..side[5])
  eq(r.p.x..","..r.p.z.." "..r.p.dir,side[6],"where that leaves the player, "..side[5])
  saved(r,"after Chuck, "..side[5])
  r:go(GATE,30,40)
  eq(heard(r),"","only once, "..side[5])
end

-- 5. Mr. Pokémon has the Orb: this version's is blue.
do
  local r=start(MRPOKEMON,4,9,"up",1)
  local list=heard(r)
  check(list:find("377/21",1,true) and list:find("377/26",1,true),"Mr. Pokemon calls the player over")
  check(r:count(ORB)==1 and r:count(534)==0 and r:var(TOWER)==2,"the Blue Orb")
  saved(r,"with the Orb")
end

-- 6. Route 47: the tower's door is one of three, by version and by story.
do
  for _,case in ipairs({{0,"385 389 385"},{3,"385 389 385"},{4,"385 389 385"},{5,"385 385 389"},{7,"385 385 389"},{9,"385 385 389"}}) do
    local r=start(R47,87,390,"up",case[1])
    eq(warps(r),case[2],"the tower's doors at "..case[1])
    saved(r,"before the tower at "..case[1])
    eq(warps(r),case[2],"and after Continue at "..case[1])
    r:press("up")
    local room=case[1]>=5 and RAYQUAZA or KYOGRE
    check(r.p.map==room and r.p.x==16,"the room behind it at "..case[1])
    if case[1]~=5 then
      r:walk(room,16,29)
      r:press("down")
      check(r.p.map==R47 and r.p.x==87,"and out again at "..case[1])
    end
  end
  local r=start(R47,87,390,"left",3)
  check(r:var(VISITED)==1 and r:flag(CRY),"the Pokegear knows the two routes now")
  r:talk();r:talk()
  eq(heard(r),"407/0 407/1","the hiker, twice")
  check(r:flag(0x151),"he remembers")
  r=start(R47,87,390,"left",4,function(p) p.flags[tostring(HIDE.hiker)]=true end)
  check(not r:shown(4),"he has gone to see for himself")
end

-- 7. Crasher Wake on the bridge, whom the Celadon Department Store sends.
for _,side in ipairs({{"up",99,391},{"right",98,390},{"left",100,390}}) do
  local r=start(R47,side[2],side[3],side[1],3,function(p) p.flags[tostring(HIDE.wake)]=false;p.y=208 end)
  r.p.y=208
  r.p.dir=side[1]
  r:talk()
  eq(heard(r),"407/2 407/3 407/4","Wake, spoken to "..side[1])
  check(r:flag(0x157) and r.w:object(R47,5).dir=="up","he looks at the water again")
  r:talk()
  eq(heard(r),"407/4","and has less to say, "..side[1])
end
check(not start(R47,99,391,"up",3):shown(5),"no Wake without his fan")

-- 8. Chuck below his waterfall: Sundays, after the League, when he isn't
-- waiting for a rematch, and only as long as the towers aren't on his mind.
local function chuck(day,tower,change)
  weekday=day
  local r=start(R47,80,372,"up",tower,change)
  weekday=3
  return r
end
check(chuck(1,0):shown(12) and chuck(1,4):shown(12),"Chuck trains on Sundays")
for day=2,7 do check(not chuck(day,0):shown(12),"not on day "..day) end
for _,tower in ipairs({2,3,5,7,9}) do check(not chuck(1,tower):shown(12),"nor at "..tower) end
check(not chuck(1,0,function(p) p.flags[tostring(CLEAR)]=false end):shown(12),"nor before the League")
do
  local r=chuck(1,0)
  r.refuse[R47..":5"]=true
  r:talk()
  eq(heard(r),"407/5 407/8","no picture")
  r.refuse={}
  r:talk()
  eq(heard(r),"407/5 407/6 407/7","a picture")
  check(not r:flag(0x189) and not r.game.fade,"and everything is back")
  weekday=1;saved(r,"beside Chuck");weekday=3
end

-- 9. Cameron on Route 48, Fridays and Sundays, from all sides.
for day=1,7 do
  weekday=day
  check(start(R48,101,344,"up"):shown(1)==(day==1 or day==6),"Cameron on day "..day)
end
weekday=6
for _,side in ipairs({{"up",101,344},{"down",101,342},{"left",102,343}}) do
  local r=start(R48,side[2],side[3],side[1])
  r.refuse[R48..":1"]=true
  r:talk()
  check(r:at(R48,side[2],side[3]) and #r.order==2,"no picture, "..side[1])
  r.refuse,r.order={},{}
  r:talk()
  check(#r.order==3 and r.p.x==101 and r.p.dir=="down" and r.p.z<343 and not r:flag(0x189),"a picture, "..side[1])
  saved(r,"after the picture, "..side[1])
end
weekday=3
do
  local r=start(R48,86,320,"up")
  for i,b in ipairs(r.ev.data.background) do
    r.order={}
    r:go(R48,b.x,b.z+1,"up")
    eq(heard(r),"408/0","sign "..i.." of Route 48")
  end
end

-- 10. Items, seen and hidden, each once.
for _,item in ipairs({{R47,117,395,28},{R47,108,385,279},{R47,78,399,317},{R47,78,363,69},{R48,75,336,92},
    {R47,80,396,90},{R47,112,395,88},{GATE,40,25,89},{CAVE,9,30,2}}) do
  local map,x,z,id=unpack(item)
  local label=("item %d on map %d"):format(id,map)
  local got
  for dir,d in pairs(delta) do
    local r=start(map,x-d[1],z-d[2],dir)
    local cell=(r.w:tile(map,x-d[1],z-d[2]) or 32768)
    if cell<32768 and not got then
      local before=r:count(id)
      r:talk()
      if r:count(id)==before+1 then
        got=true
        r:talk()
        eq(r:count(id),before+1,label.." is there once")
        saved(r,"with "..label)
        r:go(map,x-d[1],z-d[2],dir)
        eq(r:count(id),before+1,label.." doesn't come back")
      end
    end
  end
  check(got,label.." can be picked up")
end

-- 11. Trainers: two pairs and two on their own.
for _,t in ipairs({{730,R47,130,384,"right"},{730,R47,130,383,"right"},{732,R47,118,390,"left"},
    {729,R47,100,365,"up"},{729,R47,101,365,"up"},{731,R47,135,393,"up"}}) do
  local id,map,x,z,dir=unpack(t)
  local r=start(map,x,z,dir,0,function(p) p.party[2]={species=161,level=30} end)
  r:talk()
  eq(r.battles[id],1,("trainer %d, spoken to at %d,%d"):format(id,x,z))
  -- What trainers say themselves doesn't come from the map's messages.
  local pages,advance=0,r.game.advance
  function r.game.advance(...) pages=pages+1;return advance(...) end
  r:talk()
  check(r.battles[id]==1 and pages>0,"trainer "..id.." fights once and talks after")
end

-- 12. The cave: a man, and rocks that wait for the National Dex.
do
  local r=start(CAVE,6,4,"up")
  r:talk()
  eq(heard(r),"144/0","the man in the cave")
  eq(where(r,2),"28,13 up","rocks with the National Dex")
  r=start(CAVE,6,4,"up",0,function(p) p.nationalDex=nil end)
  for id=1,6 do eq(where(r,id):match("%S+"),"30,30","rock "..id.." is out of the way without it") end
  saved(r,"in the cave without rocks")
  eq(where(r,3):match("%S+"),"30,30","and stays there")
end

-- 13. The tower. Real battles, with the keys a player has.
local strong={species=157,level=100,moves={87,9},isStarter=true}
local weak={species=161,level=5,moves={45},isStarter=true}
local function meet(room,tower,mon,x,z,dir,change)
  return start(room,x or 16,z or 12,dir or "up",tower,function(p)
    p.party={{species=mon.species,level=mon.level,moves={unpack(mon.moves)},isStarter=true}}
    p.inventory["1"]=1
    if change then change(p) end
  end)
end
local function fight(r,how)
  local update,game,fought=r.ev.update,r.game,0
  r.menu=function(_,menu) menu:keypressed("z");if r.game.menu==menu then menu:update(0.5) end end
  function r.ev.update(ev,dt)
    local battle=game.battle
    if not battle then return update(ev,dt) end
    fought=fought+1
    r.foe=battle
    for _=1,40000 do
      if game.battle~=battle or game.menu then return end
      if battle.phase=="choose" and battle.menu=="command" and how~="fight" then
        if how=="ball" then battle:useItem(1) else battle:keypressed("x");battle:keypressed("z") end
      else battle:keypressed("z") end
      if game.battle==battle then battle:update(0.1) end
    end
    error("The battle didn't end")
  end
  r:talk()
  r.ev.update=nil
  return fought>0
end

for _,room in ipairs({GROUDON,KYOGRE}) do
  local r=start(room,16,28,"up",3)
  check(r:shown(0)==(room==KYOGRE) and not r:shown(1),"only Kyogre lives in HeartGold, room "..room)
end
check(not start(KYOGRE,16,28,"up",0):shown(0),"and nobody without the Orb")
do
  local r=meet(KYOGRE,3,strong)
  saved(r,"before Kyogre")
  check(fight(r,"fight"),"a battle with Kyogre")
  eq(heard(r):match("^%S+").." "..(r.messages["149/1"] and "gone" or "-"),"149/0 gone","Kyogre is beaten")
  check(not r:shown(0) and r:flag(ESCAPED) and r:var(TOWER)==3 and not r:flag(ENGAGED),"and disappears")
  check(not r:flag(GOTKYOGRE),"without being caught")
  saved(r,"after Kyogre")
  r:go(KYOGRE,16,28)
  check(not r:shown(0),"it stays away")
  -- The League's credits send it back.
  r.p.flags[tostring(ESCAPED)]=false
  r:go(KYOGRE,16,28)
  check(r:shown(0),"until the League is won again")
end
do
  local r=meet(KYOGRE,3,strong)
  check(fight(r,"run") and r:flag(ESCAPED) and r.messages["149/1"] and not r:shown(0),"running from Kyogre loses it as well")
  r=meet(KYOGRE,3,weak)
  check(fight(r,"fight") and r.blackouts==1 and r.p.map~=KYOGRE,"a loss to Kyogre")
  check(not r:flag(ESCAPED) and not r:flag(ENGAGED) and r:var(TOWER)==3,"changes nothing")
  r:go(KYOGRE,16,13)
  check(r:shown(0),"and Kyogre still waits")
end
for _,side in ipairs({{16,12,"up",16,13},{15,11,"right",15,11},{17,11,"left",17,11}}) do
  local r=meet(KYOGRE,3,strong,side[1],side[2],side[3])
  check(fight(r,"ball"),"a ball for Kyogre, "..side[3])
  local list=heard(r)
  eq(list:sub(-17),"149/2 149/3 149/4","the hiker tells of the tower, "..side[3])
  check(r:at(KYOGRE,side[4],side[5]) and r.p.dir=="down","the player turns to him, "..side[3])
  check(not r:shown(0) and not r:shown(1) and r:var(TOWER)==4 and r:flag(GOTKYOGRE) and r:flag(HIDE.hiker),"both are gone, "..side[3])
  local mon=r.p.party[2]
  T.same({mon.species,mon.level},{382,50},"Kyogre is the player's, "..side[3])
  saved(r,"with Kyogre, "..side[3])
  r:go(KYOGRE,16,28)
  check(not r:shown(0) and not r:shown(1),"nobody is left, "..side[3])
end
do
  local r=meet(KYOGRE,3,strong,16,12,"up",function(p)
    for i=2,6 do p.party[i]={species=161,level=5,moves={45}} end
  end)
  check(fight(r,"ball") and #r.p.party==6 and r:var(TOWER)==4,"Kyogre with a full party")
  local boxed
  for _,mon in pairs(r.p.box) do if type(mon)=="table" and mon.species==382 then boxed=true end end
  check(boxed,"goes to the Box")
end

-- 14. Rayquaza, for a player to whom Oak has given the Jade Orb.
do
  local r=meet(R47,5,strong,87,390)
  r:press("up")
  eq(heard(r),"150/0","Rayquaza calls out")
  check(r:at(RAYQUAZA,16,13) and r.p.dir=="up" and r:var(TOWER)==6 and r:shown(0),"sixteen steps to it")
  r:press("up")
  saved(r,"before Rayquaza")
  eq(heard(r),"","once only")
  check(fight(r,"fight"),"a battle with Rayquaza")
  check(r.messages["150/1"] and r:var(TOWER)==9 and not r:shown(0) and not r:flag(ENGAGED),"beaten")
  saved(r,"after Rayquaza")
  r:go(RAYQUAZA,16,28)
  check(not r:shown(0),"gone")
  r.p.flags[tostring(HIDE.rayquaza)]=false
  r:go(RAYQUAZA,16,28)
  check(r:shown(0) and r:at(RAYQUAZA,16,28),"and back after the League, without a scene")
  r=meet(RAYQUAZA,6,strong)
  check(fight(r,"ball"),"a ball for Rayquaza")
  T.same({r.p.party[2].species,r.p.party[2].level,r:var(TOWER),r:flag(GOTRAYQUAZA),r:shown(0)},{384,50,7,true,false},"caught")
  saved(r,"with Rayquaza")
  r=meet(RAYQUAZA,6,weak)
  check(fight(r,"fight") and r.blackouts==1 and r:var(TOWER)==6 and not r:flag(ENGAGED),"a loss to Rayquaza")
  r:go(RAYQUAZA,16,13)
  check(r:shown(0),"which can be tried again")
end

-- 15. Over the edges. The Safari Zone's gate is a region of its own.
do
  local r=start(R48,102,350,"up",3)
  check(r:reaches(R48,83,320),"to the end of Route 48")
  r:walk(R48,83,320)
  if not Maps[SAFARI] then check(not r:press("up"),"which is shut until the Safari Zone opens") end
end

T.finish()
