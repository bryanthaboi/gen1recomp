-- HEARTGOLD_ROM=/path/to/your.nds luajit tests/gen4/whirl_islands_test.lua
-- The four Whirl Islands from door to door, everything that lies in them, the
-- monk before the last floor, and Lugia in its cave with real battles. The
-- maps are opened for this test even while the region file keeps them shut.
-- TRACE=1 lists every message by bank and number.
local T=require("tests.harness").suite("HeartGold Whirl Islands")
local rom=os.getenv("HEARTGOLD_ROM")
if not rom then T.finish();return end
local Maps=require("src.core.game4.Maps")
for id,row in pairs(Maps.all) do if Maps.region[id]=="whirl" then Maps[id]=row end end
local file=assert(io.open(rom,"rb"))
local cart=require("src.import.gen4.Cart").open(file:read("*a"))
file:close()
local Explore=require("tests.gen4.support.explore")
local Legend=require("tests.gen4.support.legend")
local check,eq,same=T.check,T.eq,T.same

local SEA,TOP,FIRST,SECOND,THIRD,BASIN=95,121,242,243,486,244
local maps={[TOP]=true,[FIRST]=true,[SECOND]=true,[THIRD]=true,[BASIN]=true}
local WING,PASSED,LUGIA=0x94,0x106,249
local function inside(map) return maps[map] end

-- The first Pokémon knows what a player needs here.
local function start(map,x,z,dir,change)
  return Legend.start(cart,map,x,z,dir,change)
end

-- 1. Every script of the five maps can run.
for map in pairs(maps) do
  local ready=map~=SECOND and map~=BASIN
    or Legend.can("scripts of map "..map,774,814)
  if ready then eq(Legend.waits(cart,map),"","map "..map.." needs a command that isn't there") end
end

-- 2. The four islands of Route 41. Only from the one in the northeast is
-- there a way to the bottom.
local doors={
  {name="northwest",sea={208,342},cave={11,20},deep={[FIRST]=true,[SECOND]=true}},
  {name="southwest",sea={211,371},cave={8,54},deep={[FIRST]=true}},
  {name="northeast",sea={237,341},cave={37,25},deep={[FIRST]=true,[SECOND]=true,[THIRD]=true,[BASIN]=true}},
  {name="southeast",sea={241,373},cave={52,59},deep={[FIRST]=true}},
}
for _,door in ipairs(doors) do
  local r=start(SEA,door.sea[1],door.sea[2],"up")
  r:press("up")
  check(r:at(TOP,unpack(door.cave)),door.name..": into the cave")
  -- As someone the monk has let pass.
  r.p.flags[tostring(PASSED)]=true
  local seen=Explore.new(r,inside):way()
  local found={}
  for key in pairs(seen) do
    local map=tonumber(key:match("^%d+"))
    if map~=TOP then found[map]=true end
  end
  if door.name=="northeast" then
    r:load(r.p)
    r:go(SECOND,34,30)
    check(Explore.new(r,inside):way(BASIN,16,37),"past the monk to Lugia's cave")
    check(Explore.new(r,inside):way(THIRD,16,28),"and to the room under the stairs")
  else same(found,door.deep,door.name..": how deep it leads") end
  r=start(TOP,door.cave[1],door.cave[2],"down")
  r:press("down")
  if r.p.map==TOP then r:press("down") end
  check(r:at(SEA,unpack(door.sea)),door.name..": and out again")
end

-- 3. The monk stands in the only way down. Nobody jumps from the rock above
-- into the cave mouths below him.
local r=start(TOP,37,24,"up")
local seen=Explore.new(r,inside):way()
check(seen[SECOND..":36,29"] and seen[SECOND..":31,30"],"down to the monk")
check(not seen[SECOND..":36,31"] and not seen[THIRD..":16,28"] and not seen[BASIN..":16,37"],"but not past him")
for _,z in ipairs({30,42}) do
  local w,mouth=r.w,z+1
  local above,below=w:height(SECOND,31,z),w:height(SECOND,31,mouth)
  check(above-below>=48,"rock over the mouth at 31,"..mouth)
  check(not w:step(SECOND,31,z,"down",true,nil,{y=above}),"no way in from above")
  local to=w:step(SECOND,31,mouth+1,"up",true,nil,{y=below})
  check(to and to.warp and to.map~=SECOND,"but from below")
end
local e=Explore.new(r,inside)
check(e:reach(SECOND,36,30),"up to him")
eq(r:heard(),"124/1","he sends the player away without the Silver Wing")
r.p.flags[tostring(WING)]=true
if Legend.can("the Silver Wing",774) then
  r:talk()
  eq(r:heard(),"124/2 124/3","with it he is moved")
  check(r:flag(PASSED),"and remembers")
  check(r.w:object(SECOND,0).x~=36,"he steps aside at once")
  check(e:way(BASIN,16,37),"so that the player can pass")
else r.p.flags[tostring(PASSED)]=true end
check(r:continue(),"Continue in the cave")
r:load(r.p)
local monk=r.w:object(SECOND,0)
same({monk.x,monk.z,monk.dir},{34,29,"right"},"his place on the next visit")
check(e:reach(SECOND,34,29),"he still talks")
eq(r:heard(),"124/4","about Lugia")

-- 4. Everything that lies about, from the first door, on foot, over water and
-- once each. Then Lugia's cave.
local balls={[TOP]=2,[FIRST]=5,[SECOND]=3,[THIRD]=1,[BASIN]=0}
local hidden={[TOP]=1,[FIRST]=4,[SECOND]=1,[THIRD]=0,[BASIN]=0}
r=start(TOP,37,24,"up",function(p) p.flags[tostring(PASSED)],p.flags[tostring(WING)]=true,true end)
e=Explore.new(r,inside)
for _,map in ipairs({TOP,FIRST,SECOND,THIRD}) do Legend.gather(T,r,e,{TOP,37,24},map,balls[map],hidden[map]) end
r.p.travel=nil
r:go(TOP,37,24)
check(e:reach(SECOND,34,29),"past the monk")
check(e:go(BASIN,16,37),"down to Lugia's cave")
Legend.nothingLeft(T,r,{TOP,FIRST,SECOND,THIRD})

-- 5. The caves themselves.
for map,want in pairs({[TOP]={11,0,43},[FIRST]={11,0,44},[SECOND]={0,0,46},[THIRD]={0,10,48},[BASIN]={0,12,false}}) do
  same({r.w:weather(map),r.w:camera(map),Maps[map].land},want,"light, camera and wild Pokémon of map "..map)
end
check(Maps[BASIN].noPartner and Maps[BASIN].escapeRope,"nobody walks along to Lugia, and a rope leads out")
-- Lugia's cave keeps its own music on the water (flag 0x99A).
if Legend.can("the music of Lugia's cave",814) then
  r=start(BASIN,16,37,"up",function(p) p.flags["579"]=false end)
  check(r:flag(0x99A),"the cave asks for its own music")
  check(Explore.new(r,inside):go(BASIN,16,20),"over the water")
  check(r.p.travel=="surf" and not r.game.audio.override,"which goes on while surfing")
end

-- 6. Lugia.
local endings=Legend.can("Lugia",774,814) and {"caught","won","fled","lost"} or {}
for _,how in ipairs(endings) do
  r=start(BASIN,16,37,"up",function(p)
    for id,on in pairs({[579]=false,[581]=true,[572]=true,[WING]=true,[PASSED]=true}) do p.flags[tostring(id)]=on end
  end)
  Legend.battle(T,r,Explore.new(r,inside),how,{name="Lugia",map=BASIN,object=5,species=LUGIA,level=70,
    said="125/4",hide=579,caught=0x117})
  if how~="lost" then
    check(r:flag(0x109) and r:var(0x4081)==3,how..": the story knows")
    for id=6,10 do check(not r:shown(id),how..": the water around it is free") end
    r:go(SECOND,34,30)
    r:heard()
    check(Explore.new(r,inside):reach(SECOND,34,29),how..": back to the monk")
    eq(r:heard(),how=="caught" and "124/7" or "124/4",how..": what the monk says")
  end
end

T.finish()
