-- HEARTGOLD_ROM=/path/to/your.nds luajit tests/gen4/cerulean_cave_test.lua
-- Cerulean Cave from the door to Mewtwo: who may go in, which field moves the
-- way needs, everything that lies there, and real battles with four endings.
-- The maps are opened for this test even while the region files keep them
-- shut. TRACE=1 lists every message by bank and number.
local T=require("tests.harness").suite("HeartGold Cerulean Cave")
local rom=os.getenv("HEARTGOLD_ROM")
if not rom then T.finish();return end
local Maps=require("src.core.game4.Maps")
for id,row in pairs(Maps.all) do
  if Maps.region[id]=="ceruleancave" or Maps.region[id]=="cerulean" then Maps[id]=row end
end
local file=assert(io.open(rom,"rb"))
local cart=require("src.import.gen4.Cart").open(file:read("*a"))
file:close()
local Explore=require("tests.gen4.support.explore")
local Legend=require("tests.gen4.support.legend")
local check,eq,same=T.check,T.eq,T.same

local CITY,DOOR,UPSTAIRS,DEPTHS=52,145,450,451
local GUARD,MEWTWO=783,150
local maps={[DOOR]=true,[UPSTAIRS]=true,[DEPTHS]=true}
local function inside(map) return maps[map] end
local function start(...) return Legend.start(cart,...) end

for map in pairs(maps) do eq(Legend.waits(cart,map),"","map "..map.." needs a command that isn't there") end

-- 1. The door. Its guard leaves after the last Badge of Kanto.
local r=start(CITY,1290,110,"up")
local guard
for _,o in ipairs(r.w:allObjects(CITY)) do if o.flag==GUARD then guard=o end end
check(guard,"somebody watches the cave")
local function door(open)
  r=start(CITY,1290,110,"up",function(p) p.flags[tostring(GUARD)]=open end)
  return Explore.new(r,function(map) return map==CITY or map==DOOR end):way()
end
check(not door(false)[DOOR..":49,42"],"nobody gets past him")
check(door(true)[DOOR..":49,42"],"and later the way is free")
r=start(CITY,1290,108,"up",function(p) p.flags[tostring(GUARD)]=true end)
r:press("up")
check(r:at(DOOR,49,42),"through the door")
r:press("down")
if r.p.map==DOOR then r:press("down") end
check(r.p.map==CITY,"and out again")

-- 2. What the way needs.
local function reach(can)
  r=start(DOOR,49,41,"up")
  return Explore.new(r,inside,can):way()
end
local near=Explore.beside
local seen=reach({})
check(not near(seen,DEPTHS,56,24),"without Surf nobody gets far")
seen=reach({surf=true})
check(near(seen,DEPTHS,56,24),"Surf is enough for Mewtwo")
check(not near(seen,UPSTAIRS,56,17),"but not for the TM")
check(not near(seen,DEPTHS,28,26) and not near(seen,DEPTHS,58,8),"nor for the two ledges in the rock")
seen=reach({surf=true,smash=true})
check(near(seen,UPSTAIRS,56,17),"which is behind rocks")
check(not near(seen,DEPTHS,28,26),"and Rock Smash is no help there")
seen=reach({surf=true,smash=true,climb=true})
check(near(seen,DEPTHS,28,26) and near(seen,DEPTHS,58,8),"Rock Climb is")

-- 3. Everything that lies about.
r=start(DOOR,49,41,"up")
local e=Explore.new(r,inside)
for _,row in ipairs({{DOOR,4,3},{UPSTAIRS,4,6},{DEPTHS,5,3}}) do
  Legend.gather(T,r,e,{DOOR,49,41},unpack(row))
end
Legend.nothingLeft(T,r,{DOOR,UPSTAIRS,DEPTHS})

-- 4. The cave itself.
for map,want in pairs({[DOOR]={11,0,139},[UPSTAIRS]={11,0,140},[DEPTHS]={11,0,141}}) do
  same({r.w:weather(map),r.w:camera(map),Maps[map].land},want,"light, camera and wild Pokémon of map "..map)
end
r=start(DOOR,49,41,"up",function(p) p.party[2].moves[1]=148 end)
local MenuMoves=require("src.core.game4.field.MenuMoves")
local flash
for _,field in ipairs(MenuMoves.of(r.p.party[2])) do if field.move==148 then flash=field end end
check(not MenuMoves.refusal(r.game,flash),"Flash is of use here")

-- 5. Mewtwo.
for _,how in ipairs({"caught","won","fled","lost"}) do
  r=start(DEPTHS,56,25,"up")
  Legend.battle(T,r,Explore.new(r,inside),how,{name="Mewtwo",map=DEPTHS,object=14,species=MEWTWO,level=70,
    hide=773,caught=0x16B})
end

T.finish()
