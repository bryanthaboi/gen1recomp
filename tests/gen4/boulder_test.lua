-- HEARTGOLD_ROM=/path/to/your.nds luajit tests/gen4/boulder_test.lua
-- Strength outside battle and the Ice Path: asking a boulder and the party
-- menu, what may be pushed where and for how long, the holes of B1F with the
-- boulders below them, HM07 and the Kimono Girl. The maps are opened for this
-- test even while the region file keeps them shut.
-- TRACE=1 lists every message by bank and number.
local T=require("tests.harness").suite("HeartGold Strength")
local rom=os.getenv("HEARTGOLD_ROM")
if not rom then T.finish();return end
local Maps=require("src.core.game4.Maps")
for id,row in pairs(Maps.all) do if Maps.region[id]=="icepath" then Maps[id]=row end end
local file=assert(io.open(rom,"rb"))
local cart=require("src.import.gen4.Cart").open(file:read("*a"))
file:close()
local Boulder=require("src.core.game4.field.tiles.Boulder")
local MenuMoves=require("src.core.game4.field.MenuMoves")
local Run=require("tests.gen4.support.field_run")
local goldenrod=require("tests.gen4.support.goldenrod_save")
local Profile=require("src.core.game4.Profile")
local solve=require("tests.drivers.heartgold_route.iceroom")
local check,eq=T.check,T.eq

local ONE,B1F,B2F,B3F,ROUTE=120,237,238,239,46
local STRENGTH,ACTIVE,HM07=70,2402,426
local ROLL,CRASH=1574,2182
local compass={U="up",D="down",L="left",R="right"}

local function start(map,x,z,dir,change,weak)
  local p=goldenrod(0,155)
  for _,badge in ipairs({2,3,4,5,6}) do Profile.giveBadge(p,badge) end
  p.map,p.x,p.z,p.dir=map,x,z,dir or "up"
  if change then change(p) end
  local r=Run.new(cart,p,{onMessage=function(s,b,i,text)
    s.order[#s.order+1]=b.."/"..i
    if os.getenv("TRACE") then print("",b.."/"..i,(text:gsub("%s+"," "))) end
  end})
  r.order={}
  if not weak then
    r.p.party[1].moves[4]=STRENGTH
    r.p.party[1].pp[tostring(STRENGTH)]=15
  end
  return r
end
local function heard(r)
  local list=table.concat(r.order," ")
  r.order={}
  return list
end
local function rock(r,id)
  local o=r.w:object(r.p.map,id)
  return o.x..","..o.z..(r:shown(id) and "" or " gone")
end
-- Continue begins with a game that knows no save yet.
local function continue(r)
  r.game.adopted=nil
  return r:continue()
end
-- Pushes and follows until the letters are used up: U moves the boulder one
-- tile up and the player after it.
local function push(r,id,way)
  for letter in way:gmatch("%u") do
    local dir=compass[letter]
    local before=rock(r,id)
    r.p.dir=dir
    r:press(dir)
    if rock(r,id)==before then return false,letter end
    if r:shown(id) then r:press(dir) end
  end
  return true
end

-- 1. Asking a boulder.
local r=start(B1F,10,14)
r:press("up")
check(r:at(B1F,10,14) and rock(r,0)=="10,13","a boulder stays put before Strength is used")
r.refuse[B1F..":10002"]=true
r:talk("up")
check(heard(r)=="211/7" and not r:flag(ACTIVE),"No leaves it alone")
r.refuse={}
r:talk("up")
eq(heard(r),"211/7 211/11 211/12","Yes uses Strength")
check(r:flag(ACTIVE) and rock(r,0)=="10,13","which pushes nothing yet")
r:talk("up")
eq(heard(r),"211/10","and it needs no second time")

r=start(B1F,10,14,"up",nil,true)
r:talk("up")
check(heard(r)=="211/9" and not r:flag(ACTIVE),"nobody knows Strength")
r=start(B1F,10,14,"up",function(p) p.badgeSet["2"]=nil;p.badges=p.badges-1 end)
r:talk("up")
check(heard(r)=="211/9" and not r:flag(ACTIVE),"nor may anybody without the Plain Badge")

-- From the party menu.
r=start(B1F,10,14)
r:press("up")
r.ev:begin(10009)
r:drain()
check(r:flag(ACTIVE),"Strength from the party menu")

-- 2. The push itself, one field update at a time.
local function ready(map,x,z,dir)
  local run=start(map or B1F,x or 10,z or 14,dir)
  run.p.flags[tostring(ACTIVE)]=true
  return run
end
r=ready()
local game=r.game
game.follower={x=10,z=15,dir="up"}
game:walk("up")
local o=r.w:object(B1F,0)
check(game.motion and o.x==10 and o.z==12,"the boulder is on its next tile at once")
check(r.sounds[ROLL],"with the sound of stone")
check(not r.w:canStand(B1F,10,13,r.p.liftUp,r.p),"and still stands on the tile it leaves")
eq(o.walk.z,13,"drawn where it was")
for _=1,8 do game:updateMotion(1/30) end
eq(o.walk.z,12.5,"halfway after eight updates")
for _=9,16 do game:updateMotion(1/30) end
check(game.motion and o.walk.z==12,"there after sixteen")
game:updateMotion(1/30)
check(not game.motion and not o.walk and not o.from,"and free after seventeen")
check(r:at(B1F,10,14) and game.follower.x==10 and game.follower.z==15,"nobody else has moved")
check(r:press("up") and r:at(B1F,10,13),"the player follows")

-- A press that only turns the player, and the end of a slide.
r=ready()
r.game.time=5
check(Boulder.bump(r.game,r.w:object(B1F,0),"up","turn") and not r.game.motion,"from a standstill the first press only turns")
check(r.game.turnGrace>5+2/30 and r.game.turnGrace<5+3/30,"for three updates")
r.game.matTime=5
check(Boulder.bump(r.game,r.w:object(B1F,0),"up","turn") and r.game.motion,"somebody already walking pushes at once")
r=ready()
check(not Boulder.bump(r.game,r.w:object(B1F,0),"up","slide") and not r.game.motion,"nobody pushes at the end of a slide")
-- The same through a key: the first press turns, the second pushes.
r=ready(B1F,14,14,"up")
r.game.time=5
r:press("left")
check(r.p.dir=="left" and rock(r,1)=="13,14" and not r.sounds[ROLL],"the first key turns to the boulder")
check(not r.sounds.bump,"without a bump")
r:press("left")
check(rock(r,1)=="12,14" and r.sounds[ROLL],"the next one pushes it")
r=ready(B1F,14,14,"up")
r.game.matTime=r.game.time
r:press("left")
eq(rock(r,1),"12,14","at a walk one key does both")
r=ready(B1F,12,45,"up")
r.game:walk("up",nil,{})
eq(rock(r,4),"12,44","sliding into one doesn't move it")
r:press("up")
eq(rock(r,4),"12,43","but the next key does")
for _,obj in ipairs(r.w:allObjects(B1F)) do
  if obj.sprite~=84 then check(not Boulder.bump(r.game,obj,"up"),"nothing but boulders moves") end
end

-- What stops a boulder: walls, another boulder and people.
r=ready()
check(push(r,0,"UUUU"),"up the corridor")
eq(rock(r,0),"10,9","as far as it goes")
check(not push(r,0,"U") and rock(r,0)=="10,9","but not into the wall")
r=ready()
local other=r.w:object(B1F,1)
other.x,other.z=10,12
r:press("up")
check(rock(r,0)=="10,13" and r:at(B1F,10,14),"nor into another boulder")
other.x,other.z=13,14
r.w:object(B1F,0).x=10
r:press("up")
eq(rock(r,0),"10,12","which was all that stopped it")

-- A push is no step: nothing hatches, wears off or appears.
r=ready()
r.p.repel=10
r:press("up")
eq(r.p.repel,10,"a push counts no step")

-- 3. The holes of B1F, each boulder on its own way.
local ways={
  [0]={from={10,14},way="UUUUR",last="D",hole="11,10",own=490,below=494},
  {from={12,14},way="RDDDDULLLLLD",hole="10,18",last="R",own=491,below=495},
  {from={18,13},way="UURRUUULL",hole="18,7",last="",own=492,below=496},
  {from={26,12},way="LDDDDDLDDDULLLL",hole="19,19",last="",own=493,below=497},
}
-- The player has to get round to the other side between two directions.
local function herd(run,id,way)
  for letter in way:gmatch("%u") do
    local dir=compass[letter]
    local obj=run.w:object(B1F,id)
    local dx=letter=="L" and 1 or letter=="R" and -1 or 0
    local dz=letter=="U" and 1 or letter=="D" and -1 or 0
    if not pcall(run.walk,run,B1F,obj.x+dx,obj.z+dz,nil,true) then return "no way behind it before "..letter.." at "..rock(run,id) end
    local before=rock(run,id)
    run.p.dir=dir
    run:press(dir)
    if rock(run,id)==before then return letter.." is blocked at "..before end
  end
end
for id=0,3 do
  local v=ways[id]
  r=ready(B1F,v.from[1],v.from[2])
  check(not r:flag(v.own) and r:flag(v.below),"boulder "..id.." is upstairs in a new game")
  eq(herd(r,id,v.way..v.last),nil,"boulder "..id.." gets to its hole")
  eq(rock(r,id),v.hole.." gone","and falls in")
  check(r:flag(v.own) and not r:flag(v.below),"to the floor below")
  check(r.sounds[CRASH] and heard(r):find("211/13",1,true),"with a crash and a message")
  check(continue(r) and rock(r,id):find("gone"),"Continue keeps it there")
  r:go(B2F,5,5)
  for below=0,3 do check(not r:shown(below)==(below~=id),"only boulder "..id.." lies on B2F, not "..below) end
  r:go(B1F,v.from[1],v.from[2])
  check(rock(r,id):find("gone")~=nil,"boulder "..id.." doesn't come back upstairs")
end

-- Another boulder's hole is plain floor.
r=ready()
other=r.w:object(B1F,1)
other.x,other.z=11,9
r.p.x,r.p.z,r.p.dir=11,8,"down"
r:press("down")
eq(rock(r,1),"11,10","a boulder rolls over the hole of another")
check(not r:flag(491),"without falling")

-- 4. Half done: Continue keeps every boulder, a new visit puts it back.
r=ready()
push(r,0,"UU")
check(continue(r) and rock(r,0)=="10,11" and r:flag(ACTIVE),"Continue in the middle of it")
check(push(r,0,"U") and rock(r,0)=="10,10","and on it goes")
r:go(ONE,50,10)
check(not r:flag(ACTIVE),"Strength ends at a warp")
r:go(B1F,10,14)
eq(rock(r,0),"10,13","and the boulder is back")
r:press("up")
eq(rock(r,0),"10,13","where it waits for Strength")
r=ready(ROUTE,560,172,"right")
require("src.core.game4.field.Travel").enter(r.p)
check(not r:flag(ACTIVE),"Strength ends at the edge of a map")

-- 5. The player falls too, next to the stairs or not.
local falls={{11,10,12,12},{10,18,10,21},{18,7,20,10},{19,19,21,23}}
for i,v in ipairs(falls) do
  local d=({{0,-1,"down"},{0,1,"up"},{1,0,"left"},{1,0,"left"}})[i]
  local fall
  for _,side in ipairs({d,{0,1,"up"},{0,-1,"down"},{1,0,"left"},{-1,0,"right"}}) do
    r=ready(B1F,v[1]+side[1],v[2]+side[2],side[3])
    if r.w:canStand(B1F,r.p.x,r.p.z,r.p.liftUp,r.p) then r:press(side[3]);fall=true;break end
  end
  check(fall and r:at(B2F,v[3],v[4]),("hole %d,%d leads to B2F %d,%d"):format(unpack(v)))
  check(r:var(0x40AB)==0 and not r:flag(ACTIVE),"after a landing, and without Strength")
end

-- 6. B2F: Strength isn't allowed, and only the boulders open the way down.
local function strength(run)
  for _,field in ipairs(MenuMoves.of(run.p.party[1])) do
    if field.move==STRENGTH then return MenuMoves.refusal(run.game,field) end
  end
  return "unknown"
end
r=start(B2F,12,14,"up",function(p) p.flags["490"],p.flags["494"]=true,false end)
check(strength(r)~=nil and strength(r)~="unknown","Strength is refused on B2F")
r:talk("up")
local said=heard(r)
check(said~="" and not said:find("211/7",1,true) and not r:flag(ACTIVE),"where asking a boulder leads to nothing either")
check(strength(start(B1F,10,14))==nil and strength(start(B1F,10,16)),"above it needs a boulder in front")
local function down(list)
  local run=start(B2F,26,11,"down",function(p)
    for _,id in ipairs(list) do p.flags[tostring(490+id)],p.flags[tostring(494+id)]=true,false end
  end)
  return solve(run.w,run.p,function(x,z) return x==16 and z==17 end)~=nil
end
check(not down({}),"B3F can't be reached without a boulder")
check(down({0}),"with the first one it can")
check(down({1,2,3}),"or with the three others")
check(not down({1,2}) and not down({3}),"but not with fewer of them")
-- 7. A scientist lost HM07 on the ice.
r=start(ONE,46,10,"right")
r:talk("right")
check(r:count(HM07)==1 and r:flag(1111),"HM07 is picked up")
r:go(ONE,46,7,"right")
check(heard(r):find("122/2",1,true) and r:var(0x4100)==1,"and its owner lets the player keep it")
r:talk("right")
check(heard(r):find("122/",1,true)~=nil,"he still has something to say")

-- 8. The Kimono Girl is stuck on the ice.
r=start(ONE,55,28,"down")
r:talk("down")
check(r:var(0x40E8)==1 and r:flag(569),"a Kimono Girl is helped off the ice")

-- 9. Route 44 lists the candy seller of Mahogany once more, under the number
-- of its own first trainer. Olivine does so with somebody on Route 40.
r=start(ROUTE,556,177,"right")
eq(r.w:object(ROUTE,0).trainer,405,"person 0 of Route 44 is its first trainer")
for _,map in ipairs({ROUTE,77}) do
  local twice
  for _,obj in ipairs(r.w:allObjects(map)) do
    if r.w:object(map,obj.id)~=obj or obj.script==65535 then twice=obj.id end
  end
  eq(twice,nil,"everybody on map "..map.." has a number of their own")
end
T.finish()
