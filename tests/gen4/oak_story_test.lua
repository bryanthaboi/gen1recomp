-- HEARTGOLD_ROM=/path/to/your.nds luajit tests/gen4/oak_story_test.lua
-- Viridian City, Pallet Town and the routes around them, with the real maps,
-- scripts and messages: Oak's call and HM08, his rating of the Pokédex, the
-- Pokémon he gives away after Red, the Jade Orb, Daisy, and a run through
-- every script that these maps have. The maps are opened for this test even
-- while the region file keeps them shut. The basement of the Trainer House has
-- trainer_house_test. TRACE=1 lists every message by bank and number.
local T=require("tests.harness").suite("HeartGold Viridian City and Pallet Town")
local rom=os.getenv("HEARTGOLD_ROM")
if not rom then T.finish();return end
local ours=require("tests.gen4.support.viridian")
local Maps=require("src.core.game4.Maps")
local file=assert(io.open(rom,"rb"))
local cart=require("src.import.gen4.Cart").open(file:read("*a"))
file:close()
local Binary=require("src.import.gen5.Binary")
local Run=require("tests.gen4.support.field_run")
local Scripts=require("tests.gen4.support.scripts")
local goldenrod=require("tests.gen4.support.goldenrod_save")
local House=require("src.core.game4.TrainerHouse")
local Profile=require("src.core.game4.Profile")
local SaveCheck=require("src.core.game4.SaveCheck")
local trace=os.getenv("TRACE")
local check,eq=T.check,T.eq

local date,weekday,hour=os.date,2,12
os.date=function(format,time)
  if format=="%Y%m%d" then return "20261228" end
  local now=date(format,time)
  if format=="*t" and not time then now.wday,now.hour=weekday,hour end
  return now
end
math.randomseed(3)

local ROUTE1,ROUTE21,ROUTE22,PALLET,VIRIDIAN,LAB,DAISY=9,93,27,49,50,505,504
local CALL,GIFT,TOWER,WEST=0x4096,0x4131,0x40F9,0x4121
local HM08,JADE_ORB,TM85=427,532,412

local function start(sprite,change)
  local p=goldenrod(sprite or 0,155)
  p.nationalDex=true
  p.flags[tostring(0x964)]=true
  if change then change(p) end
  local r
  r=Run.new(cart,p,{onMessage=function(s,bank,id)
    if trace then print("",bank.."/"..id,"map "..s.p.map,"event "..tostring(s.ev and s.ev.id)) end
    s.question=bank.."/"..id
    s.said=(s.said or "").." "..bank.."/"..id
  end})
  -- Screens that open: closed again, or the first choice taken.
  r.menu=function(self,menu)
    if menu.update then menu:update(1) end
    if self.game.menu==menu then menu:keypressed(self.pick or "x") end
  end
  r.no={}
  r.refuse=setmetatable({},{__index=function() return r.no[r.question] end})
  return r
end
local function forget(r) r.messages,r.said={},"" end
local function where(r,id) local o=r.w:object(r.p.map,id);return o.x..","..o.z.." "..o.dir end
local function saved(r,what)
  local ok,why=SaveCheck.check(cart,r.p,r.w)
  check(ok,what..": "..tostring(why))
  check(ok and r:continue(),"Continue keeps "..what)
end

-- 1. Viridian City opens the way to the west, and Oak calls after Blue.
do
  local r=start()
  r:go(VIRIDIAN,1032,263)
  check(r:flag(0x12C) and r:var(WEST)==1,"the way to Route 22 is open")
  check(r.said==nil,"nobody calls before Blue: "..tostring(r.said))
  r.w:setPlayer(r.p)
  saved(r,"Viridian City")
  for sprite=0,97,97 do
    r=start(sprite,function(p) p.vars[tostring(CALL)]=1 end)
    r:go(VIRIDIAN,1032,263)
    eq(r.said," 666/12","Oak calls")
    eq(r:var(CALL),2,"once")
    forget(r)
    r:go(VIRIDIAN,1032,263)
    eq(r.said,"","and never again")
    -- HM08, and only from now on.
    r:go(PALLET,1037,378)
    eq(r:var(CALL),2,"he waits")
    r:go(LAB,8,7,"up")
    local girl=sprite==97 and 1 or 0
    eq(r.said," 451/55 40/25 40/89 451/56 451/"..6+girl,"HM08")
    check(r:count(HM08)==1 and r:flag(0x185) and r:flag(0x12B) and r:var(0x4110)==2,"and the way to Mt. Silver")
    saved(r,"HM08")
    forget(r)
    r:talk("up")
    eq(r.said," 451/57","until the player leaves")
    r:go(PALLET,1037,378)
    eq(r:var(CALL),0,"then that is over")
    forget(r)
    r:go(LAB,8,7)
    r.choose=function(_,list) return #list.items end
    r:talk("up")
    eq(r.said," 666/57 666/21","and he is back at the Pokédex")
    eq(r:count(HM08),1,"no second one")
  end
end
do -- Not before the call.
  local r=start()
  r.choose=function(_,list) return #list.items end
  r:go(LAB,8,7,"up")
  eq(r:count(HM08),0,"no HM08 without the call")
  eq(r.said," 451/0 451/8 666/57 666/21","he asks about the Pokédex instead")
  forget(r)
  r:talk("up")
  eq(r.said," 451/8 666/57 666/21","and greets the player once")
end

-- 2. How full the Pokédex is. Johto has 256, two of which nobody needs.
local numbers=Binary.reader(cart:member("a/1/3/8",0))
local mythical={[151]=true,[251]=true,[385]=true,[386]=true,[489]=true,[490]=true,[491]=true,[492]=true,[493]=true}
local function own(p,many,johto)
  p.seen,p.caught={},{}
  for id=1,493 do
    if many>0 and not mythical[id] and (not johto or numbers.u16(2*id)~=0) then
      p.seen[tostring(id)],p.caught[tostring(id)]=true,true
      many=many-1
    end
  end
  assert(many==0,"not so many")
end
local function rate(sprite,many,johto,done)
  local r=start(sprite,function(p) p.flags[tostring(0x12A)]=true end)
  r:go(LAB,8,7)
  own(r.p,many,johto)
  if done then r.p.flags[tostring(0x987)]=true end
  r.p.seen["151"]=true
  if r.p.dex then r.p.seen["251"],r.p.caught["251"]=true,true end
  local asked
  r.choose=function(_,list)
    local n=#list.items
    if asked then return n end
    asked=n
    return (johto or done) and 1 or 2
  end
  r.sounds={}
  r:talk("up")
  return r,asked
end
for _,row in ipairs({{0,28},{9,28},{10,29},{34,30},{35,31},{109,35},{229,43},{230,44},{244,44},{245,45},{253,45}}) do
  local r=rate(0,row[1],true)
  eq(r.said," 451/8 666/57 666/20 666/"..row[2].." 666/21","Johto, "..row[1])
  check(r.sounds[1194] and not r.sounds[1199] and not r:flag(0x987),"with the small fanfare")
end
for sprite=0,97,97 do
  local r=rate(sprite,254,true)
  eq(r.said," 451/8 666/57 666/20 666/"..(sprite==97 and 23 or 22),"Johto is complete")
  check(r.sounds[1199] and r:flag(0x987),"with the big one")
  check(r.messages["666/20"]:find("256",1,true) and r.messages["666/20"]:find("255",1,true),
    "with everyone that was seen and caught: "..r.messages["666/20"])
  local _,asked=rate(sprite,254,true)
  eq(asked,3,"Johto, everywhere, or neither")
  _,asked=rate(sprite,254,nil,true)
  eq(asked,2,"Johto is no longer asked about")
end
for _,row in ipairs({{100,46},{101,47},{435,53},{436,54},{483,56}}) do
  eq(rate(0,row[1]).said," 451/8 666/57 666/20 666/"..row[2].." 666/21","National, "..row[1])
end
do
  local r=rate(0,484)
  eq(r.said," 451/8 666/57 666/20 666/24 451/4 451/28 451/29 451/30","every one there is")
  check(r:flag(0x988) and r.sounds[1199],"is remembered")
end

-- 3. After Red three Balls are on the table. One of them is for the player.
local spots={[1]={9,2,3},[7]={8,1,4},[4]={7,0,5}}
local function gift(sprite,change)
  local r=start(sprite,function(p)
    p.vars[tostring(GIFT)]=1
    p.flags[tostring(0x12A)],p.flags[tostring(0x185)]=true,true
    for i=0x2FE,0x300 do p.flags[tostring(i)]=false end
    if change then change(p) end
  end)
  r:go(LAB,8,12,"up")
  return r
end
for sprite=0,97,97 do
  local girl=sprite==97 and 1 or 0
  for species,spot in pairs(spots) do
    local r=gift(sprite)
    check(r.said:find("^ 451/"..39+girl.." 451/41 451/42"),"Oak shows them: "..r.said)
    eq(r:var(GIFT),2,"once")
    local count=#r.p.party
    -- No, then yes with a name.
    local line=({[1]=45,[7]=44,[4]=43})[species]
    r:walk(LAB,spot[1],4)
    forget(r)
    r.no["451/"..line]=true
    r:talk("up")
    eq(r.said," 451/"..line.." 451/47","not that one, "..species)
    eq(#r.p.party,count,"nothing yet")
    r.no,r.names.pokemon={},"Kanto"
    forget(r)
    r:talk("up")
    eq(r.said," 451/"..line.." 451/46 451/48 451/49 451/50 451/52","this one, "..species)
    local mon=r.p.party[count+1]
    check(mon and mon.species==species and mon.level==5 and mon.nickname=="Kanto","it has its name")
    check(r.sounds[1187],"with a fanfare")
    eq(r:var(GIFT),spot[3],"which one it was");eq(r:var(TOWER),1,"and the next story")
    check(r.p.caught[tostring(species)],"in the Pokédex")
    saved(r,"the gift, "..species)
    -- The others are the rival's to take.
    local left=0
    for id=4,6 do if r:shown(id) then left=left+1 end end
    eq(left,2,"two are left")
    for other,at in pairs(spots) do if other~=species then
      r:walk(LAB,at[1],4)
      forget(r)
      r:talk("up")
      eq(r.said," 451/54","not another one")
    end end
    r:go(PALLET,1037,378)
    r:go(LAB,8,12)
    eq(r:var(GIFT),6,"and next time the table is empty")
    for id=4,6 do check(not r:shown(id),"no Ball "..id) end
  end
end
do -- No room, and no name.
  local r=gift(0,function(p) while #p.party<6 do p.party[#p.party+1]={species=16,level=5,moves={33},pp={}} end end)
  r:walk(LAB,8,4)
  forget(r)
  r:talk("up")
  eq(r.said," 451/44 451/51","a full party")
  check(#r.p.party==6 and r:var(GIFT)==2 and r:shown(5),"it stays on the table")
  table.remove(r.p.party)
  forget(r)
  r.no["451/49"]=true
  r:talk("up")
  eq(r.said," 451/44 451/46 451/48 451/49 451/52","without a name")
  check(r.p.party[6].species==7 and not r.p.party[6].nickname,"Squirtle")
end

-- 4. Kyogre from this game and Groudon from the other one: the Jade Orb.
local function tower(party)
  local r=start(0,function(p)
    p.vars[tostring(TOWER)]=4
    p.flags[tostring(0x12A)],p.flags[tostring(0x185)]=true,true
    for _,mon in ipairs(party) do p.party[#p.party+1]=mon end
  end)
  r.choose=function(_,list) return #list.items end
  r:go(LAB,8,7,"up")
  return r
end
local function legend(species,game,egg)
  return {species=species,level=50,moves={33},pp={},metGame=game,egg=egg}
end
for i,row in ipairs({{},{legend(382)},{legend(382),legend(383)},{legend(383,8)},{legend(382,8),legend(383,8)}}) do
  local r=tower(row)
  eq(r:count(JADE_ORB),0,"no Orb, "..i)
  check(r.said:find("451/11 451/13 451/14 451/15",1,true),"what he looks for: "..r.said)
end
do
  local r=tower({legend(382),legend(383,8)})
  eq(r:count(JADE_ORB),1,"both of them")
  eq(r:var(TOWER),5,"and Rayquaza is next")
  saved(r,"the Jade Orb")
end

-- 5. Daisy has time at three in the afternoon.
do
  local r=start(0,function(p) for i=2,3 do p.party[i]={species=16,level=5,moves={33},pp={}} end end)
  r:go(DAISY,5,6,"right")
  eq(r.said," 449/0","at noon she only talks")
  hour=15
  forget(r)
  local mon=r.p.party[1]
  mon.friendship=100
  r.pick="z"
  r:talk("right")
  eq(r.said," 449/1 449/2 449/3 449/4","she grooms one")
  check(mon.friendship>100 and r:var(0x4122)==1,"which it likes")
  forget(r)
  r:talk("right")
  eq(r.said," 449/5","once a day")
  hour=12
end

-- 6. The man with TM85, and the days that Cameron comes.
do
  local r=start()
  r:go(VIRIDIAN,1008,265,"up")
  check(r.said:find("^ 452/5") and r.said:find("452/6$") and r:count(TM85)==1,"TM85: "..r.said)
  forget(r)
  r:talk("up")
  eq(r.said," 452/6","once")
  -- Weekdays from Sunday, as the scripts count them.
  local days={[ROUTE1]={1036,318,"1 2 6"},[ROUTE22]={952,272,"0 4"},[PALLET]={1033,364,"3 4 5"},[VIRIDIAN]={1032,263,"3 5"},[ROUTE21]={1040,405,"0 1"}}
  for map,spots in pairs(days) do
    local list,want={},spots[3]
    for d=0,6 do
      weekday=d+1
      r:go(map,spots[1],spots[2])
      if not r:flag(0x27E) then list[#list+1]=d end
    end
    eq(table.concat(list," "),want,"Cameron on map "..map)
  end
  weekday=2
end

-- 7. Every door leads in and out again, and all of it can be walked to.
do
  local r=start()
  local doors=0
  for _,map in ipairs(ours) do
    r.w:allObjects(map)
    for _,door in ipairs(r.w.events[map].warps) do
      local into=r.w:warp(map,door.x,door.z)
      check(into or not Maps[door.map],"door "..door.x..", "..door.z.." of map "..map)
      if into and Maps.region[into.map]=="viridian" then
        r.w:allObjects(into.map)
        local out=r.w:warp(into.map,into.toX,into.toZ)
        check(out and out.map==map and math.abs(out.toX-door.x)<=1 and out.toZ==door.z,"and out by the same one, map "..map)
        doors=doors+1
      end
    end
  end
  check(doors>=26,"doors, "..doors)
  r:go(PALLET,1033,364)
  for _,at in ipairs({{LAB,8,7},{506,8,4},{507,4,4},{DAISY,5,6},{ROUTE1,1036,318},{VIRIDIAN,1032,263},{ROUTE22,950,268},
      {497,5,7},{499,8,12},{500,4,6},{502,8,7}}) do
    check(r:reaches(at[1],at[2],at[3]),"on foot from Pallet Town to map "..at[1])
  end
end

-- 8. Every script there is on these maps runs to its end, with Yes and with
-- No, before and after the League.
local real=House.fight
House.fight=function(_,done) done("won") end
local ran=0
-- The desks of the link rooms and the Mystery Gift man don't answer.
local online={[9001]=true,[9003]=true,[9202]=true,[9203]=true,[10201]=true}
for _,map in ipairs(ours) do
  for round=1,2 do
    local r=start(97*(round-1),function(p)
      for i=0,7 do Profile.giveBadge(p,i) end
      if round==2 then for i=8,15 do Profile.giveBadge(p,i) end end
    end)
    r.refuse=setmetatable({},{__index=function() return round==2 end})
    local w=r.w
    w:allObjects(map)
    local at=w.events[map].warps[1] or w:allObjects(map)[1]
    for _,s in ipairs(Scripts.of(w,cart,map)) do if s.id>0 and s.id<65535 and not online[s.id] then
      local label="map "..map..", "..s.what..", script "..s.id
      local _,unknown=Scripts.read(cart,map,s.id)
      eq(next(unknown or {}),nil,"no unknown command: "..label)
      local id=tonumber(s.what:match("^person (%d+)$"))
      r:go(map,at.x,at.z+1)
      local ok,why=pcall(function()
        r.ev:begin(s.id,id and r.w:object(map,id) or nil)
        r:drain()
      end)
      check(ok,label..": "..tostring(why))
      if not ok then r.ev.thread=nil end
      ran=ran+1
    end end
  end
end
House.fight=real
check(ran>250,"scripts played, "..ran)
os.date=date
T.finish()
