-- Every way between maps, with all regions open at once: doors, lifts, warp
-- panels, escalators, and water that is not simply water.
local T=require("tests.harness").suite("HeartGold warps")
local rom=os.getenv("HEARTGOLD_ROM")
if not rom then T.finish();return end
local file=assert(io.open(rom,"rb"))
local cart=require("src.import.gen4.Cart").open(file:read("*a"))
file:close()
local Maps=require("src.core.game4.Maps")
local today=require("tests.gen4.support.regions").first
for id,row in pairs(Maps.all) do Maps[id]=row end
local Game=require("src.core.Game4")
local Encoder=require("src.core.SaveSerializer")
local Profile=require("src.core.game4.Profile")
local SaveCheck=require("src.core.game4.SaveCheck")
local World=require("src.core.game4.World")
local function noop() end
local delta={up={0,-1},down={0,1},left={-1,0},right={1,0}}

local w=World.new(cart)
w:setPlayer({flags={},taken={}})
-- Nobody is in the way. The scripts of the League and the Pokéathlon put
-- people right behind some doors.
for id in pairs(Maps.all) do
  for _,o in ipairs(w:allObjects(id)) do o.hidden=true end
end
local count,lifts,panels=0,0,0
for id in pairs(Maps.all) do
  local first={}
  for i,warp in ipairs(w.events[id].warps) do
    -- Some tiles have several records. Scripts move away all but one (op 342).
    local spot=warp.x..","..warp.z
    first[spot]=first[spot] or warp
    local name=("warp %d#%d to %d"):format(id,i-1,warp.map)
    if not today(id) then count=count+1 end
    local dest=w:warp(id,warp.x,warp.z)
    if warp.map==4095 then
      lifts=lifts+1
      T.eq(warp.anchor,256,name.." is a lift")
      T.eq(dest,nil,name.." leads nowhere yet")
    elseif Maps.region[id]~="unused" then
      T.check(dest and dest.map==first[spot].map,name)
      T.check(dest and w:canStand(dest.map,dest.x,dest.z),name..": can stop there")
      if dest and dest.panel and w:tile(dest.map,dest.toX,dest.toZ)%256==103 then
        panels=panels+1
        T.check(dest.x==dest.toX and dest.z==dest.toZ and dest.dir=="down",name..": on the other panel")
      end
      if dest and dest.stairs==107 then
        T.check(w:step(dest.map,dest.x,dest.z,dest.dir)~=nil,name..": off the escalator, not back")
        local back=w:step(dest.map,dest.x,dest.z,dest.dir=="right" and "left" or "right")
        T.check(back and back.warp and back.map==id,name..": and back again")
      end
    end
  end
end
T.eq(count,1116,"warps beyond the maps of the first release")
T.eq(lifts,9,"ways out that were not fixed")
T.eq(panels,52,"warp panels")

-- Mt. Silver Cave: the way in has rock on both sides.
local cave=w:step(460,20,20,"left")
T.eq(cave.map..":"..cave.x..","..cave.z..cave.dir,"122:55,24left","stands in the entrance itself")
T.check(not w:step(122,55,25,"up").warp and not w:step(122,55,24,"up").warp,"which one can walk past")
T.eq(w:step(122,55,24,"left"),nil,"rock on the far side")
T.eq(w:step(122,55,24,"right").map,460,"pressing against the wall leaves")

-- Between the maps there is only a wall. A closed map says so.
do
  local walls=0
  for x=640,760 do for z=380,420 do
    local cell=w:cell(60,x,z)
    if cell then
      for dir,d in pairs(delta) do
        local other=w:renderCell(60,x+d[1],z+d[2])
        if other and other.map==0 then
          walls=walls+1
          local dest,why=w:step(cell.map,x,z,dir)
          T.check(dest==nil and why==nil,"wall at "..x..","..z)
        end
      end
    end
  end end
  T.check(walls>20,"borders on the sea and the forest")
end

-- Item balls reach to script 7254.
do
  local list={}
  for id in pairs(Maps.all) do
    for _,o in ipairs(w:allObjects(id)) do
      if o.script>=7000 and o.script<=7254 then
        T.check(o.item and o.item>0 and o.quantity>0,"item ball "..id..":"..o.id)
        list[o.script]=true
      end
    end
  end
  T.check(list[7200] and list[7254],"the last ones too")
end

-- Water. The tile word says water for these, but only a field move helps.
local function each(map,kind,run)
  local n,row=0,Maps.all[map]
  w:renderCell(map,0,0)
  local m=w.matrices[row.matrix]
  for cz=0,m.height-1 do for cx=0,m.width-1 do
    local cell=w:cell(map,cx*32,cz*32)
    if cell and cell.map==map then
      for z=cz*32,cz*32+31 do for x=cx*32,cx*32+31 do
        if w:tile(map,x,z)%256==kind then n=n+1;run(x,z) end
      end end
    end
  end end
  return n
end
local surf={travel="surf"}
for map,tiles in pairs({[119]=15,[122]=25,[126]=10,[151]=12}) do
  local crossed,edge
  T.eq(each(map,19,function(x,z)
    for dir,d in pairs(delta) do
      local y=w:height(map,x-d[1],z-d[2])
      local n=w:step(map,x-d[1],z-d[2],dir,true,nil,{travel="surf",y=y})
      if n and n.y~=y then crossed=true end
    end
    -- Down from its own tile, where the map leaves that open.
    local top=w:height(map,x,z)
    local n=w:step(map,x,z,"down",true,nil,{travel="surf",y=top})
    if n and n.y~=top or w:canStand(map,x,z) then crossed=true end
    if w:canStand(map,x,z,nil,surf) then edge=true end
  end),tiles,"waterfall on map "..map)
  T.check(not crossed,"nobody swims up or down it on map "..map)
  T.eq(edge==true,map==122 or map==151,"water up to the edge on map "..map)
end
for map,tiles in pairs({[31]=18,[95]=36,[253]=9}) do
  local crossed
  T.eq(each(map,17,function(x,z)
    if w:canStand(map,x,z,nil,surf) then crossed=true end
  end),tiles,"whirlpools on map "..map)
  T.check(not crossed,"which hold on map "..map)
end

-- Under a bridge there is water, on it there is not.
for map,tiles in pairs({[30]=75,[145]=78,[151]=62,[152]=27}) do
  local bad
  T.eq(each(map,115,function(x,z)
    local low,high=w:height(map,x,z,-9999),w:height(map,x,z,9999)
    if high-low<16 or not w:canStand(map,x,z,nil,{y=high}) or w:canStand(map,x,z,nil,{y=high,travel="surf"})
        or w:canStand(map,x,z,nil,{y=low}) or not w:canStand(map,x,z,nil,{y=low,travel="surf"}) then bad=true end
  end),tiles,"bridge over water on map "..map)
  T.check(not bad,"walk over it and swim below on map "..map)
end

-- Now through Game4, without the maps' own scripts.
local function player(map,x,z,dir)
  local p=Profile.new(0,"Ethan")
  p.party={{species=155,level=20,moves={33,43},isStarter=true}}
  p.box,p.starter={},155
  p.map,p.x,p.z,p.dir=map,x,z,dir
  return p
end
local heard
local function open(p)
  local game=Game.new()
  game.input:init(true)
  heard={}
  game.audio={update=noop,cry=noop,play=noop,stopEffect=noop,effect=function(_,id) heard[id]=(heard[id] or 0)+1 end}
  game.scene={lifting=noop,update=noop,height=function() return 0 end,world={player=p}}
  game.cart,game.world=cart,World.new(cart,function() return 100 end)
  game.world:setPlayer(p)
  game.events={enter=noop,update=noop,step=noop,sight=noop,spotted=noop}
  Profile.prepare(p)
  game.player=p
  game:place()
  return game
end
local function finish(game)
  local n=0
  while game.motion do
    n=n+1
    assert(n<600,"never arrived")
    game:update(1/30)
  end
  return n
end
local function at(p) return p.map..":"..p.x..","..p.z..p.dir end

-- Goldenrod Department Store: up by the escalator, then the lift.
local p=player(191,12,7,"right")
local game=open(p)
game:walk("right");finish(game)
T.eq(at(p),"192:19,7right","the escalator lets off the way it was taken")
T.eq(heard.escalator,2,"with its sound")
T.eq(game.blockedDir,nil,"a held key walks on")
p.x,p.z,p.dir=19,3,"up"
game:place()
game:walk("up");finish(game)
T.eq(at(p),"441:3,6up","into the lift")
T.same(p.dynamicWarp,{map=192,warp=2,x=19,z=2,dir="up"},"which remembers the floor")
game:walk("down");finish(game)
T.eq(at(p),"192:19,3down","and opens there again")
game:walk("up");finish(game)
p.dynamicWarp={map=196,warp=1,x=19,z=3,dir=1} -- what op 240 sets for the sixth floor
p.actors=nil
local fine,why=SaveCheck.check(cart,p,game.world)
T.check(fine,"can save in the lift, "..tostring(why or ""))
local saved=Encoder.decode(Encoder.encode(p))
T.eq(Profile.refusal(game.world,saved),nil,"and continue there")
p=saved
game=open(p)
T.eq(at(p),"441:3,6up","still in the lift")
game:walk("down");finish(game)
T.eq(at(p),"196:19,3down","to the floor that was chosen")
p=player(441,3,6,"up")
game=open(p)
game:walk("down")
T.check(not game.motion and p.map==441,"a lift that came from nowhere stays shut")

-- Saffron Gym's panels.
p=player(410,18,23,"up")
game=open(p)
game.follower={x=18,z=24,dir="up"}
game:walk("up")
local balled=false
local top,turns,last,partner=0,{},nil,false
for _=1,200 do
  if not game.motion then break end
  game:update(1/30)
  local cast=game:cast()
  local hero=cast[1]
  balled=balled or game.world.ball~=nil and game.world.ball.kind=="recall"
  if game.motion and game.motion.tick>=0 and not game.motion.recall then
    top=math.max(top,hero.jump or 0)
    if hero.dir~=last then turns[#turns+1],last=hero.dir,hero.dir end
    partner=partner or cast[2]~=nil
  end
end
T.eq(at(p),"410:28,25down","down on the panel it leads to")
T.eq(table.concat(turns," ",1,5),"up left down right up","spinning anticlockwise")
T.check(top>200 and not partner,"up out of sight, without the partner")
T.check(balled and game.release and game.comeOut=="down","which went into its Ball and comes out of it again")
T.eq(heard[1614],2,"heard on both sides")
T.check(game.world:canStand(410,28,25),"a panel can be stood on and saved on")
game:walk("down");finish(game)
T.eq(at(p),"410:28,26down","step off")
game:walk("up");finish(game)
T.eq(at(p),"410:18,22down","and on again to go back")

-- Strength ends at every warp and edge, the light of Flash outside the caves.
p=player(99,27,43,"down")
game=open(p)
for _,id in ipairs({"2402","2418","2419"}) do p.flags[id]=true end
game:walk("down");finish(game)
T.eq(p.map,36,"out of Union Cave")
T.check(not (p.flags["2402"] or p.flags["2418"] or p.flags["2419"]),"nothing is left of the visit")
p=player(73,471,287,"down")
game=open(p)
p.flags["2402"],p.flags["2419"]=true,true
game:walk("down");finish(game)
T.check(p.map==36 and not p.flags["2402"] and p.flags["2419"],"Strength ends at the edge of a map too")
p=player(110,10,15,"up")
game=open(p)
p.flags["2402"],p.flags["2419"]=true,true
game:walk("up");finish(game)
T.check(p.map==155 and not p.flags["2402"] and p.flags["2419"],"Flash lasts up the stairs")
T.finish()
