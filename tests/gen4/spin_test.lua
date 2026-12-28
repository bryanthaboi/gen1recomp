-- HEARTGOLD_ROM=/path/to/your.nds luajit tests/gen4/spin_test.lua
-- The spinners of Viridian Gym. Their rules are tried on a made-up floor
-- first. With the cartridge every slide in the Gym ends, Blue can be reached
-- from the door, and the trainers look up when they should. What people say is
-- in viridian_gym_test.
local T=require("tests.harness").suite("HeartGold spinners")
love=require("tests.love_stub")
local rom=os.getenv("HEARTGOLD_ROM")
local Maps=require("src.core.game4.Maps")
for id,row in pairs(Maps.all) do if Maps.region[id]=="viridian" then Maps[id]=row end end
local Game=require("src.core.Game4")
local Input=require("src.core.Input")
local Profile=require("src.core.game4.Profile")
local World=require("src.core.game4.World")
local Gym=require("src.core.game4.ViridianGym")
local Spin=require("src.core.game4.field.tiles.Spin")
local Ground=require("src.core.game4.field.Ground")
local Reflections=require("src.core.game4.Reflections")
local check,eq=T.check,T.eq
local function noop() end
local function at(o) return o.x..","..o.z end

-- 1. A made-up floor. # wall, o stop, m mirror.
local grid={
  "##########",
  "#........#",
  "#.>.v....#",
  "#........#",
  "#...o....#",
  "#.<......#",
  "#.....^..#",
  "#..>><...#",
  "#.mm..m..#",
  "#........#",
  "##########",
}
local kinds={["."]=0,["#"]=0x8000,[">"]=64,["<"]=65,["^"]=66,v=67,o=77,m=45}
local function u16(n) return string.char(n%256,math.floor(n/256)) end
local land={u16(2048),u16(0),string.rep("\0",16)}
for z=0,31 do for x=0,31 do land[#land+1]=u16(kinds[(grid[z+1] or ""):sub(x+1,x+1)] or 0x8000) end end
land[#land+1]="BDHC"..string.rep("\0",12)
land=table.concat(land)
local stub={member=function(_,path)
  if path=="a/0/4/1" then return string.char(1,1,0,0,0,0,0) end
  if path=="a/0/6/5" then return land end
  if path=="a/0/3/2" then return string.rep("\0",16) end
  if path=="a/1/4/1" then return "\0\0\0\0" end
  error("unexpected archive")
end}
local heard
local function session(x,z,people)
  local game=Game.new()
  Input:init(true)
  heard={}
  game.audio={effect=function(_,id) heard[#heard+1]=tostring(id) end,
    stopEffect=function(_,id) heard[#heard+1]="stop "..id end,advance=noop,play=noop}
  game.scene={lifting=noop,update=noop}
  local p=Profile.new(0,"Ethan")
  p.map,p.x,p.z,p.y,p.dir=Gym.map,x,z,0,"right"
  p.party,p.box,p.starter={{species=155,level=20,hp=50,maxHp=50,friendship=70,moves={33,43},isStarter=true}},{},155
  Profile.prepare(p)
  game.player,game.cart,game.time=p,stub,10
  game.world=World.new(stub)
  game.world:setPlayer(p)
  local list=game.world:allObjects(p.map)
  for i,a in ipairs(people or {}) do
    local o={id=i,sprite=33,x=a[1],z=a[2],dir="down",floor=0,flag=0,movement=15,type=0,script=0}
    list[#list+1],game.world.events[p.map].byId[i]=o,o
  end
  game.events={update=noop,step=noop,sight=noop,spotted=noop,
    mapData=function() return {tiles={},background={}} end}
  return game
end
-- One slide, looked at after every update.
local function ride(game,each)
  local slide,n=Gym.slide(game),0
  if each then each(0) end
  repeat
    n=n+1
    game.time=game.time+1/30
    local over=slide:update(1/30)
    if each then each(n,over) end
  until over or n>400
  return n
end

local game=session(2,2)
local looks,ways,lights={},{},{}
local n=ride(game,function(i)
  local p=game.player
  looks[i]=p.dir:sub(1,1)
  ways[i]=("%g,%g"):format(p.x,p.z)
  local on={}
  for _,l in ipairs(Gym.lights(game.world,Gym.map,game.time)) do on[#on+1]=l.model..":"..l.tick end
  table.sort(on)
  lights[i]=table.concat(on," ")
  if i==4 then eq(game:cast()[1].frame,0,"the player stands on the way") end
end)
eq(n,1+4*8,"one update to begin with and eight for every tile")
eq(at(game.player)..game.player.dir,"4,4down","to the stop, looking the way they came")
eq(table.concat(looks,"",0,n),"r".."rruulldd".."rruulldd".."ddrruull".."ddrruuldd","a quarter turn every two updates")
eq(ways[1].." "..ways[5].." "..ways[9].." "..ways[17].." "..ways[21],"2,2 2.5,2 3,2 4,2 4,2.5","at an even pace")
eq(table.concat(heard," "),"1623 stop 1623","one sound for the whole way")
eq(lights[0],"6:1","a light under the first arrow")
eq(lights[14],"6:15","for fifteen updates")
eq(lights[15],"","and then it is out")
eq(lights[16],"5:1","the next one flares up just before the player is there")
eq(lights[30].."/"..lights[31],"5:15/","and burns out on its own")
check(not game.world.heading and game.player.y==0,"nothing is left over")

-- The rules at the end of a tile.
local function ends(x,z,want,why,people)
  local s=session(x,z,people)
  local ticks=ride(s)
  eq(at(s.player)..s.player.dir,want,why)
  return s,ticks
end
ends(2,5,"1,5left","a wall stops the slide")
ends(6,6,"6,1up","a slide goes on over ordinary floor")
ends(2,2,"4,3down","so does somebody in the way",{{4,4}})
-- Two arrows that face each other go on for ever. The Gym has none like that.
game=session(4,7)
local slide=Gym.slide(game)
local most,over=0,false
for _=1,400 do
  game.time=game.time+1/30
  over=over or slide:update(1/30)
  most=math.max(most,#Gym.lights(game.world,Gym.map,game.time))
end
check(not over,"facing arrows never let go")
eq(most,2,"never more than two lights at once")
-- However long the frames are, the way is the same.
game=session(2,2)
slide=Gym.slide(game)
game.time=game.time+5
check(slide:update(5) and at(game.player)=="4,4" and game.player.dir=="down","in one go")
eq(#Gym.lights(game.world,Gym.map,game.time),0,"without a late light")
game=session(2,2)
Gym.slide(game)
Gym.reset(game.world)
eq(#Gym.lights(game.world,Gym.map,game.time),0,"a new visit starts dark")

-- Mirror images.
local world=session(1,1).world
local ground=Ground.new(nil,world)
local function mirror(x,z,more)
  local a={x=x,z=z}
  for k,v in pairs(more or {}) do a[k]=v end
  return (Reflections.seen(world,Gym.map,a) and "seen" or "-")..(ground:dark(Gym.map,a) and " bare" or "")
end
eq(mirror(2,8),"- bare","on its last row nothing is left to stand before, and there is no shadow")
eq(mirror(2,7),"seen","from the tile behind it")
eq(mirror(2,6),"-","not from farther away")
eq(mirror(1,8),"-","nor from beside")
eq(mirror(1.5,8,{target={x=2,z=8}}),"seen bare","it begins with the step")
eq(mirror(1.5,8,{target={x=1,z=8}}),"-","and is over on the last row")
eq(mirror(2,7.5,{target={x=2,z=8}}),"seen bare","also from behind")
eq(mirror(2,7,{jump=4}),"seen","it stays below someone who hops")
if not rom then T.finish();return end

-- 2. The floor of the Gym.
local file=assert(io.open(rom,"rb"))
local cart=require("src.import.gen4.Cart").open(file:read("*a"))
file:close()
local Script=require("src.core.game4.field.Script")
local Run=require("tests.gen4.support.field_run")
local goldenrod=require("tests.gen4.support.goldenrod_save")
local GYM,BLUE=Gym.map,261
local pupils={681,682,683,684}
local function start(x,z,dir,change)
  local p=goldenrod(0,155)
  p.map,p.x,p.z,p.dir=GYM,x,z,dir or "up"
  for _,id in ipairs(pupils) do p.trainers[tostring(id)]=true end
  if change then change(p) end
  local r=Run.new(cart,p)
  -- The man at the door has said his piece.
  r.p.vars[tostring(0x4127)],r.p.recalled,r.game.follower=1,true,nil
  return r
end
local r=start(5,46)
local w,p=r.w,r.p
local tiles,count={},0
for z=0,48 do for x=0,10 do
  local tile=w:tile(GYM,x,z)
  if tile and tile<0x8000 then tiles[#tiles+1]={map=GYM,x=x,z=z,y=w:height(GYM,x,z)} end
end end
local function follow(from,dir)
  local spot,seen,length=from,{},0
  while true do
    local key=at(spot)..dir
    if seen[key] then return nil,length end
    seen[key]=true
    local on,dest=Gym.next(w,p,spot,dir)
    if not on then return spot,length,dest end
    spot,dir,length=dest,on,length+1
  end
end
local blocked,forever,longest=0,0,0
for _,spot in ipairs(tiles) do
  local arrow=Gym.arrow(w,GYM,spot.x,spot.z)
  if arrow then
    count=count+1
    local last,length=follow(spot,arrow.dir)
    if length==0 then blocked=blocked+1 end
    if not last then forever=forever+1 end
    longest=math.max(longest,length)
  end
end
check(count==139 and forever==0,("no floor position spins for ever: %d arrows, longest way %d tiles"):format(count,longest))
eq(blocked,0,"and no arrow points at an obstacle")

-- Every place that can be come to rest on, with the keys that lead there.
local function explore(x,z)
  local ways,queue,i={[x..","..z]=""},{{map=GYM,x=x,z=z,y=w:height(GYM,x,z)}},1
  while queue[i] do
    local spot=queue[i]
    i=i+1
    for _,dir in ipairs({"up","left","right","down"}) do
      local dest=w:step(GYM,spot.x,spot.z,dir,155,nil,spot)
      if dest and not dest.warp and dest.map==GYM then
        if Gym.arrow(w,GYM,dest.x,dest.z) then dest=follow(dest,dir) end
        if not ways[at(dest)] then
          ways[at(dest)]=ways[at(spot)]..dir:sub(1,1)
          queue[#queue+1]=dest
        end
      end
    end
  end
  return ways,queue
end
local ways,queue=explore(5,46)
check(ways["5,5"],"Blue can be reached from the door")
for _,place in ipairs({"5,39","3,23","3,37","4,45","6,46"}) do check(ways[place],"a way to "..place) end
-- Nobody gets stuck: back to the door from everywhere, too.
local trapped=0
for _,spot in ipairs(queue) do
  local back=explore(spot.x,spot.z)
  if not back["5,46"] or not back["5,5"] then trapped=trapped+1 end
end
eq(trapped,0,"nobody is trapped on the way ("..#queue.." places)")

-- 3. The way to Blue, played key by key. The keys are those of the plan, so
-- the game must slide just as the plan does.
local compass={u="up",d="down",l="left",r="right"}
local function play(r,keys)
  for key in keys:gmatch(".") do
    r.game:walk(compass[key])
    for _=1,600 do
      if r.game.motion then r.game:updateMotion(1/30) end
      r.game.time=r.game.time+1/30
      r.ev:update(1/30)
      if not (r.game.motion or r.ev.thread) then break end
    end
    -- Whoever speaks up on the way is answered.
    r:drain()
  end
end
r=start(5,46)
r.p.repel,r.p.friendshipSteps=50,0
play(r,ways["5,5"])
check(r:at(GYM,5,5),"walked to Blue: "..ways["5,5"])
check(r.p.repel>50-#ways["5,5"]-1 and r.p.repel<50,"a step onto an arrow is not counted")
eq(r.p.repel,50-r.p.friendshipSteps,"nor is the way")
local place=r.game.place
r.game.place=function(game) game.place=nil;return game:place(true) end
check(r:continue(),"Continue in front of Blue")
r.game.place=place

-- Every arrow by itself. The step onto it is the one the ground takes over.
local wrong=0
for _,spot in ipairs(tiles) do
  local arrow=Gym.arrow(w,GYM,spot.x,spot.z)
  if arrow then
    r.p.x,r.p.z,r.p.y=spot.x,spot.z,spot.y
    Spin.arrive(r.game)
    for _=1,100 do if r.ev.thread then r.ev:update(1) end end
    local last,_,dir=follow(spot,arrow.dir)
    if r.ev.thread or at(r.p)~=at(last) or r.p.dir~=dir then wrong=wrong+1 end
  end
end
eq(wrong,0,"every arrow leads where the plan says")

-- 4. Trainers. One who sees the player on an arrow comes first, and the arrow
-- then does nothing. One at the end of a slide looks up when it is over.
r=start(3,12,"right",function(p) p.trainers["684"]=nil end)
r.p.party[2]={species=16,level=20,hp=40,maxHp=40,friendship=70,moves={33}}
play(r,"r")
check(r.battles[684]==1 and r:at(GYM,4,12),"the pair sees the player on the arrow before them")
play(r,"r")
check(not r:at(GYM,4,12),"who can walk on from there")
r=start(3,12,"right",function(p) p.trainers["684"]=nil end)
for i=#r.p.party,2,-1 do r.p.party[i]=nil end
play(r,"r")
check(not r.battles[684] and not r:at(GYM,4,12),"nobody fights a pair with one Pokémon, so the arrow works")
for _,v in ipairs({{681,5,39},{682,3,23},{683,3,37}}) do
  local id,x,z=v[1],v[2],v[3]
  -- The last arrow of a way that ends in front of them.
  local from
  for _,spot in ipairs(tiles) do
    local arrow=Gym.arrow(w,GYM,spot.x,spot.z)
    local last=arrow and follow(spot,arrow.dir)
    if last and at(last)==x..","..z then from=from or spot end
  end
  r=start(from.x,from.z,"up",function(p) p.trainers[tostring(id)]=nil end)
  local during
  r.p.y=from.y
  Spin.arrive(r.game)
  for _=1,600 do
    if at(r.p)~=x..","..z and r.battles[id] then during=true end
    if r.ev.thread or r.ev.checkFrame then r.ev:update(1/30) end
  end
  r:drain()
  check(r.battles[id]==1 and not during and r:at(GYM,x,z),"trainer "..id.." looks up at the end of the slide")
end

-- 5. The commands of the map.
for _,id in ipairs({1,2,3,4,5}) do T.same(Script.missing(cart,GYM,id),{},"script "..id.." has every command") end
T.finish()
