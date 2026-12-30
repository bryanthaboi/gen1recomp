-- HEARTGOLD_ROM=/path/to/your.nds luajit tests/gen4/climb_test.lua
-- Rock Climb outside battle: asking, the party menu, the climb with and
-- without the partner, and where every wall of the game leads. The maps are
-- opened for this test even while the region files keep them shut.
-- TRACE=1 lists every message by bank and number.
local T=require("tests.harness").suite("HeartGold Rock Climb")
local rom=os.getenv("HEARTGOLD_ROM")
if not rom then T.finish();return end
local Maps=require("src.core.game4.Maps")
for id,row in pairs(Maps.all) do Maps[id]=row end
local file=assert(io.open(rom,"rb"))
local cart=require("src.import.gen4.Cart").open(file:read("*a"))
file:close()
local Climb=require("src.core.game4.field.tiles.Climb")
local CutIn=require("src.core.game4.field.CutIn")
local MenuMoves=require("src.core.game4.field.MenuMoves")
local Run=require("tests.gen4.support.field_run")
local goldenrod=require("tests.gen4.support.goldenrod_save")
local Profile=require("src.core.game4.Profile")
local check,eq=T.check,T.eq

local CLIMB,EARTH,CRUMBLE=431,15,1574
local ISLAND,HILL,MORTAR=57,48,250
local delta={up={0,-1},down={0,1},left={-1,0},right={1,0}}
local back={up="down",down="up",left="right",right="left"}

local banners=0
local banner=CutIn.banner
function CutIn.banner(...) banners=banners+1;return banner(...) end

-- weak: nobody knows the move.
local function start(map,x,z,dir,change,weak)
  local p=goldenrod(0,155)
  for badge=2,EARTH do Profile.giveBadge(p,badge) end
  p.map,p.x,p.z,p.dir=map,x,z,dir or "up"
  if change then change(p) end
  local r=Run.new(cart,p,{onMessage=function(s,b,i,text)
    s.order[#s.order+1]=b.."/"..i
    if os.getenv("TRACE") then print("",b.."/"..i,(text:gsub("%s+"," "))) end
  end})
  r.order={}
  local mon=r.p.party[1]
  if not weak then mon.moves[4],mon.pp[tostring(CLIMB)]=CLIMB,15 end
  return r
end
local function heard(r)
  local list=table.concat(r.order," ")
  r.order={}
  return list
end
local move
for _,f in ipairs(MenuMoves.of({moves={CLIMB}})) do move=f end

-- 1. Asking a wall.
local r=start(ISLAND,1034,494)
r.refuse[ISLAND..":10003"]=true
r:talk()
check(heard(r)=="211/20" and r:at(ISLAND,1034,494),"No stays below")
r.refuse={}
r:talk()
eq(heard(r),"211/20 211/21","Yes uses Rock Climb")
check(r:at(ISLAND,1034,491) and r.p.y==64 and not r.w.effect,"up two tiles of wall and one beyond")
check(r.sounds[CRUMBLE],"with the sound of stones")
r:press("down")
check(r:at(ISLAND,1034,491),"nobody just walks back down")
r:talk()
check(r:at(ISLAND,1034,494) and r.p.y==32,"but climbs")
r=start(ISLAND,1034,494,nil,nil,true)
r:talk()
check(heard(r)=="211/22" and r:at(ISLAND,1034,494),"nobody knows the move")
r=start(ISLAND,1034,494,nil,function(p) p.badgeSet[tostring(EARTH)]=nil;p.badges=p.badges-1 end)
r:talk()
check(heard(r)=="211/22","nor may anybody without the Earth Badge")
r=start(ISLAND,1034,494,nil,function(p) p.flags["2401"]=true end)
r:talk()
check(heard(r)=="211/23" and r:at(ISLAND,1034,494),"nor with company")
r=start(ISLAND,1033,485,"left")
eq(Climb.action(r.w,r.p),10003,"a wall to the west")
for _,dir in ipairs({"up","down","right"}) do
  r.p.dir=dir
  eq(Climb.action(r.w,r.p),nil,"nothing "..dir)
end
eq(Climb.action(r.w,{map=ISLAND,x=1031,z=486,dir="up"}),nil,"walls to the east or west can't be climbed northwards")

-- 2. From the party menu: the Badge first, then the wall, then who is there.
r=start(ISLAND,1034,494)
eq(MenuMoves.refusal(r.game,move),nil,"the menu offers it in front of a wall")
MenuMoves.use(r.game,move,1)
r:drain()
check(r:at(ISLAND,1034,491),"and climbs")
eq(MenuMoves.refusal(r.game,move),101,"away from one it can't be used here")
r.p.badgeSet[tostring(EARTH)]=nil
eq(MenuMoves.refusal(r.game,move),77,"without the Badge it needs a new one")

-- 3. The climb, one field update at a time.
local function climb(run,slot,watch)
  local n=0
  Climb.go(run.game,slot or 1)
  while run.game.motion do
    run.game:updateMotion(1/30)
    n=n+1
    if watch and run.game.motion then watch(n) end
    assert(n<600,"Endless climb")
  end
  return n
end
r=start(HILL,637,343,"left")
local began,jumps,last,path=nil,0,nil,{}
local stones=0
r.game.effect=function(_,id) if id==CRUMBLE then stones=stones+1 end end
climb(r,1,function(n)
  local rock=r.w.effect
  if not rock then return end
  began=began or n
  path[n-began]={x=r.p.x,y=r.p.y,rock=rock.x,jump=r.p.jump or 0,pieces=#(r.game.motion.pictures)}
  last=n-began
end)
check(path[0].x==637 and path[0].rock==636*16+8,"the rock waits on the first tile of the wall")
check(path[4].jump>0 and path[4].rock==636*16+8,"while the player jumps")
eq(path[9].x,636,"onto it in eight updates")
eq(path[13].rock,path[13].x*16+8,"then it goes along")
eq(path[14].x-path[18].x,1,"a tile in four updates")
eq(last,33,"one jump, four tiles and another jump")
check(path[last].rock==632*16+8 and r:at(HILL,631,343),"and the rock stays on the last one")
check(path[25].pieces==1 and path[26].pieces==0,"no stones fly during the last jump")
eq(stones,7,"stones every fifth update")
eq(r.p.y,32,"the height follows the wall")

-- 4. Who shows up: the partner itself, or a banner.
local function with(species,change)
  local run=start(ISLAND,1034,494,"up",function(p) p.party[1].species=species;if change then change(p) end end)
  run.game.follower={x=1034,z=495,y=run.p.y,dir="up"}
  run.p.party[1].mood=0
  banners=0
  climb(run)
  check(run:at(ISLAND,1034,491) and not run.game.follower,"the partner comes out again with the next step")
  return run
end
r=with(155)
check(banners==0 and r.p.party[1].mood==0,"the partner that leads hops itself")
r=with(161)
check(banners==0 and r.p.party[1].mood==1,"a Normal type likes it")
r=with(155,function(p) p.travel="bike" end)
check(banners==1 and r.p.travel=="bike","from the Bicycle a banner, and the player stays on it")
r=start(ISLAND,1034,494)
r.p.party[2]={species=161,level=9,moves={CLIMB},hp=9,maxHp=9,pp={}}
r.game.follower={x=1034,z=495,y=r.p.y,dir="up"}
banners=0
climb(r,2)
check(banners==1 and r:at(ISLAND,1034,491),"and one for anybody else")

-- 5. Every wall there is ends on ground, whichever way.
local w=r.w
local count=0
for id in pairs(w.names) do
  w:allObjects(id)
  w:renderCell(id,0,0)
  local m=w.matrices[Maps.all[id].matrix]
  for cz=0,(m and m.height or 1)-1 do for cx=0,(m and m.width or 1)-1 do
    local cell=w:cell(id,cx*32,cz*32)
    if cell and cell.map==id then
      for x=cx*32,cx*32+31 do for z=cz*32,cz*32+31 do
        for dir,d in pairs(delta) do
          local wall=d[1]==0 and 75 or 76
          local function kind(n) return (w:tile(id,x+n*d[1],z+n*d[2]) or 0)%256 end
          if kind(0)~=wall and kind(1)==wall and w:canStand(id,x,z,nil,nil,true) then
            local n=1
            while kind(n+1)==wall do n=n+1 end
            local tx,tz=x+(n+1)*d[1],z+(n+1)*d[2]
            count=count+1
            local y=w:height(id,x,z)
            for i=1,16*(n+1) do y=w:height(id,x+i*d[1]/16,z+i*d[2]/16,y) end
            local ok=w:canStand(id,tx,tz,nil,nil,true) and Climb.action(w,{map=id,x=tx,z=tz,dir=back[dir]})==10003
              and w:canStand(id,tx,tz,nil,{y=y},true)
            check(ok,("a way over the wall on %d %d,%d %s"):format(id,x,z,dir))
          end
        end
      end end
    end
  end end
end
eq(count,124,"walls and ways")
r=start(MORTAR,78,59,"up")
if r.w:canStand(MORTAR,78,59) then climb(r);check(r:at(MORTAR,78,55),"a high one in Mt. Mortar") end
T.finish()
