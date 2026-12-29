-- HEARTGOLD_ROM=/path/to/your.nds luajit tests/gen4/victory_road_test.lua
-- Victory Road from the reception gate to Indigo Plateau, with the real maps,
-- scripts and messages: the boulders, the holes of the top floor and the rival.
-- Battles return the result a test asks for. The maps are opened for this test
-- even while the region files keep them shut.
-- TRACE=1 lists every message by bank and number.
local T=require("tests.harness").suite("HeartGold Victory Road")
local rom=os.getenv("HEARTGOLD_ROM")
if not rom then T.finish();return end
local Maps=require("src.core.game4.Maps")
for id,row in pairs(Maps.all) do
  local region=Maps.region[id]
  if region=="victoryroad" or region=="tohjo" or region=="league" then Maps[id]=row end
end
local file=assert(io.open(rom,"rb"))
local cart=require("src.import.gen4.Cart").open(file:read("*a"))
file:close()
local Run=require("tests.gen4.support.field_run")
local goldenrod=require("tests.gen4.support.goldenrod_save")
local solve=require("tests.drivers.heartgold_route.boulders")
local Profile=require("src.core.game4.Profile")
local Theme=require("src.core.game4.battle.Theme")
local Trainer=require("src.core.game4.battle.Trainer")
local check,eq=T.check,T.eq
local trace=os.getenv("TRACE")

local GATE,ONE,TWO,THREE,PLATEAU,LOBBY=299,124,178,179,58,300
local STRENGTH,ACTIVE=70,"2402"
local RIVAL,HIDDEN,MET,FELL=0,522,0x40C5,0x40CA
local WHISTLE,CRASH=2180,1606 -- the fall, and the landing

local function start(map,x,z,dir,change,starter,sprite)
  local p=goldenrod(sprite or 0,starter or 155)
  for badge=0,7 do Profile.giveBadge(p,badge) end
  p.flags[tostring(HIDDEN)]=true -- hidden until he follows the player
  p.map,p.x,p.z,p.dir=map,x,z,dir or "up"
  if change then change(p) end
  local r=Run.new(cart,p,{onMessage=function(s,b,i,text)
    s.said[#s.said+1]=b.."/"..i
    if trace then print("",b.."/"..i,(text:gsub("%s+"," "))) end
  end})
  r.said={}
  r.p.party[1].moves[4]=STRENGTH
  r.p.party[1].pp[tostring(STRENGTH)]=15
  return r
end
local function heard(r)
  local list=table.concat(r.said," ")
  r.said={}
  return list
end
-- Continue begins with a game that knows no save yet.
local function continue(r)
  r.game.adopted=nil
  return r:continue()
end
local function rock(r,id)
  local o=r.w:object(r.p.map,id)
  return o.x..","..o.z
end
local function lies(r)
  local list={}
  for _,o in ipairs(r.w:allObjects(r.p.map)) do if o.sprite==84 then list[#list+1]=o.id..":"..o.x..","..o.z end end
  return table.concat(list," ")
end
-- Asks the boulder that comes first and pushes through to a place.
local function cross(r,x,z,avoid)
  local map=r.p.map
  local way=assert(solve(r.w,r.p,function(a,b) return a==x and b==z end,avoid),"No way to "..x..","..z.." on map "..map)
  local pushes=0
  for _,step in ipairs(way) do
    if step.push then
      if not r:flag(ACTIVE) then r:talk(step.dir) end
      local before=rock(r,step.push)
      for _=1,2 do if rock(r,step.push)==before then r:press(step.dir) end end
      assert(rock(r,step.push)~=before,"Boulder "..step.push.." did not move "..step.dir)
      pushes=pushes+1
    else assert(r:press(step.dir),"Blocked at "..r.p.x..","..r.p.z.." going "..step.dir) end
    if r.p.map~=map then return pushes end
  end
  return pushes
end

-- Walks up to a hole on 3F and steps into it.
local delta={up={0,-1},down={0,1},left={-1,0},right={1,0}}
local function fall(r,x,z)
  for _,dir in ipairs({"down","up","left","right"}) do
    local d=delta[dir]
    if pcall(r.walk,r,THREE,x-d[1],z-d[2],nil,true) then return r:press(dir) end
  end
  error("No way to the hole at "..x..","..z)
end

-- 1. From the gate through all three floors, the only way there is.
do
  local r=start(GATE,11,4,"up",function(p) p.vars[tostring(0x4110)]=1 end)
  r:press("up")
  r:press("up")
  check(r:at(ONE,46,59),"the gate leads into Victory Road")
  check(not r:reaches(ONE,19,8),"where a boulder shuts the corridor")
  eq(lies(r),"3:43,52 4:25,17 5:24,15","three of them lie on 1F")
  eq(cross(r,19,8),1,"one push opens it")
  eq(heard(r),"211/7 211/11 211/12","after Strength was asked for")
  check(continue(r) and r:flag(ACTIVE) and rock(r,3)~="43,52","Continue keeps the boulder where it lies")
  r:press("up");r:press("up")
  check(r:at(TWO,7,30),"up to 2F")
  check(not r:flag(ACTIVE),"where Strength has to be used again")
  eq(lies(r),"3:9,25 4:50,28","two boulders lie there")
  local function open(x,z) return solve(r.w,r.p,function(a,b) return a==x and b==z end)~=nil end
  check(not open(8,17) and not open(26,44) and not open(55,22),"from the west only one stair can be reached")
  check(r:walk(THREE,49,38),"the one in the middle")
  check(not r:reaches(PLATEAU,912,217),"which doesn't lead out on 3F")
  fall(r,55,42)
  check(r:at(TWO,57,42) and r:var(FELL)==0,"but to a hole down to the east of 2F")
  check(not r:reaches(TWO,55,22),"a boulder lies before the next stair")
  eq(cross(r,55,22),2,"and takes two pushes")
  check(r:walk(THREE,54,21),"up again")
  check(not r:reaches(PLATEAU,912,217),"still no way out")
  fall(r,26,38)
  check(r:at(TWO,28,38) and r:walk(THREE,25,44),"another hole and the last stair")
  heard(r)
  r:walk(THREE,38,21)
  check(r.battles[272]==1,"the rival waits there")
  check(r:walk(PLATEAU,912,217),"and behind him is Indigo Plateau")
  check(r:walk(PLATEAU,912,201),"to the doors of the Pokémon League")
  r:press("up")
  check(r:at(LOBBY,11,25),"and in")
end

-- The boulder in the west of 2F opens from the other side only, on the way back.
do
  local r=start(TWO,8,17,"down")
  eq(cross(r,8,31),2,"from the north it can be pushed out of the way")
  check(r:at(TWO,8,31),"down to the entrance")
  r=start(ONE,19,8,"down")
  check(cross(r,46,58)>=1,"and the way back down to the gate is open")
  -- A new visit puts them back.
  r:go(TWO,8,17)
  r:go(ONE,46,58,"up")
  eq(lies(r),"3:43,52 4:25,17 5:24,15","boulders are back on the next visit")
end

-- Without the move, or the Badge, nothing opens.
do
  local r=start(ONE,43,53,"up",function(p) p.badgeSet["2"]=nil;p.badges=p.badges-1 end)
  r:talk("up")
  check(heard(r)=="211/9" and not r:flag(ACTIVE),"nobody may use Strength without the Plain Badge")
end

-- 2. Five holes, each with its place on the floor below.
local holes={{55,42,57,42},{26,38,28,38},{29,44,31,44},{20,18,22,17},{56,28,58,28}}
for _,hole in ipairs(holes) do
  local x,z,bx,bz=unpack(hole)
  local fell=0
  for _,dir in ipairs({"up","down","left","right"}) do
    local d=delta[dir]
    local r=start(THREE,x-d[1],z-d[2],dir)
    if r.w:canStand(THREE,r.p.x,r.p.z,nil,r.p) and r.w:step(THREE,r.p.x,r.p.z,dir,155,nil,{y=r.p.y}) then
      r.game.follower={x=r.p.x-d[1],z=r.p.z-d[2],dir=dir}
      r:press(dir)
      check(r:at(TWO,bx,bz),("hole %d,%d leads to %d,%d going %s"):format(x,z,bx,bz,dir))
      eq(r.p.dir,dir,"still looking that way")
      check(r:var(FELL)==0 and not r.p.hidden and not r.p.jump,"back on their feet")
      check(r.sounds[WHISTLE] and r.sounds[CRASH],"with a fall and a crash")
      check(heard(r)=="","without a word")
      check(continue(r),"Continue below the hole")
      fell=fell+1
    end
  end
  check(fell>=1,"somebody can fall in at "..x..","..z)
end
-- Seen one field update at a time: gone on the way down, then from above.
do
  local r=start(THREE,55,41,"down")
  r.dt=1/30
  local game,hidden,high,below=r.game,0,0,0
  game:walk("down")
  game:updateMotion(5)
  for _=1,600 do
    if game.dialog or not (r.ev.thread or r.ev.checkFrame) then break end
    r.ev:update(1/30)
    if r.p.map==THREE and r.p.hidden then hidden=hidden+1 end
    if r.p.map==TWO and r.p.hidden then below=below+1 end
    if r.p.map==TWO and (r.p.jump or 0)>200 then high=high+1 end
  end
  check(hidden>0,"the player goes out of sight in the hole")
  check(below>0,"stays so while the floor below fades in")
  check(high>0,"and comes from above")
  check(r:at(TWO,57,42) and not r.p.hidden and not r.game.world.quake,"until everything stands still")
end

-- 3. The rival, with the team for the player's first Pokémon.
local team={[152]=268,[155]=272,[158]=264}
for starter,trainer in pairs(team) do
  for column=37,39 do
    local r=start(THREE,column,23,"up",nil,starter)
    r.p.rivalName="Silver"
    check(not r:shown(RIVAL),"nobody is there at first")
    r:press("up")
    check(not r.ev.thread,"nor from the row before")
    local seen
    r.onMessage=function(s,b,i)
      s.said[#s.said+1]=b.."/"..i
      if i==0 then
        local o=s.w:object(THREE,RIVAL)
        seen=("%d,%d %d,%d"):format(s.p.x,s.p.z,o.x,o.z)
      end
    end
    r:press("up")
    eq(seen,column..",22 "..column..",23","he comes up from behind, column "..column)
    eq(heard(r),"128/0 128/1","and speaks before and after")
    check(r.battles[trainer]==1,"starter "..starter.." meets team "..trainer)
    check(r:var(MET)==1 and r:flag(HIDDEN) and not r:shown(RIVAL),"then he is gone")
    r:press("down");r:press("up")
    check(r.battles[trainer]==1,"for good")
    check(continue(r),"Continue after the rival")
  end
  local party=Trainer.load(cart,{},trainer).party
  local rival=({[152]=157,[155]=160,[158]=154})[starter]
  local found
  for _,mon in ipairs(party) do found=found or mon.species==rival end
  eq(#party,6,"team "..trainer.." has six")
  check(found,"with the last form of the starter he took")
end
do
  local r=start(THREE,38,22,"up",function(p) p.spawn=11 end,158)
  r.lose[264]=true
  r:press("up")
  check(r.blackouts==1 and r.p.map==293 and r:var(MET)==0 and r:flag(HIDDEN),"a loss sends the player back to the last Center")
  r.lose={}
  r:go(THREE,38,22)
  r:press("up")
  check(r.battles[264]==2 and r:var(MET)==1,"and he waits for another try")
end

-- 4. What lies about, and what lives there. Items by their numbers in the
-- cartridge: Max Revive, Full Heal, Potion, TM26, HP Up, Full Restore, Ultra
-- Ball, TM79 and Rare Candy.
local balls={[ONE]={29,27,17},[TWO]={353,45,23},[THREE]={2,406,50}}
for map,items in pairs(balls) do
  local r=start(map,1,1)
  local found={}
  for _,o in ipairs(r.w:allObjects(map)) do
    if o.item then
      local had=r:count(o.item)
      for dir,d in pairs(delta) do
        if r.w:canStand(map,o.x-d[1],o.z-d[2]) then
          r:go(map,o.x-d[1],o.z-d[2],dir)
          break
        end
      end
      check(r:count(o.item)==had+1 and r:flag(o.flag),"item "..o.item.." is picked up on map "..map)
      found[#found+1]=o.item
    end
  end
  eq(table.concat(found,","),table.concat(items,","),"what lies on map "..map)
  local n=0
  for _,ev in ipairs(r.ev:mapData(map).background) do
    if ev.kind==2 then
      n=n+1
      r.p.map,r.p.x,r.p.z=map,ev.x,ev.z+1
      r.ev:begin(ev.id);r:drain()
      check(r:flag(ev.id-7200),"hidden item "..ev.id.." can be taken")
    end
  end
  eq(n,({[ONE]=2,[TWO]=3,[THREE]=2})[map],"hidden items on map "..map)
  local at=({[ONE]={46,56},[TWO]={8,31},[THREE]={38,25}})[map]
  -- Low rolls only: something is always there.
  r.w.random=function() return 1 end
  local species,level=r.w:encounter(map,at[1],at[2],12)
  check(species and level>=30,"wild Pokémon live on map "..map)
end
do
  local r=start(PLATEAU,914,203)
  r:talk("up")
  eq(heard(r),"521/0","the sign of Indigo Plateau")
end
T.finish()
