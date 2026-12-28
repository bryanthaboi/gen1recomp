-- luajit tests/gen4/blackthorn_gym_test.lua
-- HEARTGOLD_ROM=/path/to/your.nds luajit tests/gen4/blackthorn_gym_test.lua
-- The platforms of Blackthorn Gym: first on magma of our own, then in the real
-- room, with a recorded way to Clair. The map is opened for this test even
-- while maps/blackthorn.lua keeps it shut.
-- As in LÖVE, which leaves the compiler off on ARM: one run in a thousand of
-- the solver never ended with it.
if jit and jit.arch=="arm64" then jit.off() end
local T=require("tests.harness").suite("HeartGold Blackthorn Gym")
local Maps=require("src.core.game4.Maps")
for id,row in pairs(Maps.all) do if Maps.region[id]=="blackthorn" then Maps[id]=row end end
local Gym=require("src.core.game4.BlackthornGym")
local check,eq,same=T.check,T.eq,T.same
local GYM,CITY,magma=141,89,44
local compass={N={"up",0,-1},S={"down",0,1},W={"left",-1,0},E={"right",1,0}}

local function poses(p)
  local list={}
  for i,at in ipairs(p.blackthornGym) do list[i]=at.x..","..at.z..","..at.turn end
  return table.concat(list," ")
end
local START="13,75,0 9,58,1 14,32,0"

-- Saves that hold nothing, or nothing usable, get the first state.
for _,bad in ipairs({false,3,{},{{x=1,z=2,turn=0}},{{x=13,z=75,turn=4},{x=9,z=58,turn=1},{x=14,z=32,turn=0}},
    {{x=13.5,z=75,turn=0},{x=9,z=58,turn=1},{x=14,z=32,turn=0}},{{x=13,z=75,turn=0},{x=9,z=-1,turn=1},{x=14,z=32,turn=0}}}) do
  local p={blackthornGym=bad or nil}
  Gym.state(p)
  eq(poses(p),START,"a damaged state is replaced")
end
do
  local p={blackthornGym={{x=20,z=75,turn=2},{x=9,z=58,turn=3},{x=14,z=32,turn=0}}}
  Gym.state(p)
  eq(poses(p),"20,75,2 9,58,3 14,32,0","a good one is kept")
end

-- A sea of magma with walls where a test wants them -------------------------
local walls={}
local function room(i,turn)
  walls={}
  local p={map=GYM,x=40,z=40,y=48,
    blackthornGym={{x=5,z=90,turn=0},{x=90,z=90,turn=0},{x=90,z=5,turn=0}}}
  local at=p.blackthornGym[i]
  at.x,at.z,at.turn=40,40,turn or 0
  local world={player=p,objects=function() return {} end,height=function() return 48 end,
    tile=function(_,_,x,z) return walls[x..","..z] or magma end}
  local log={}
  local game={player=p,world=world,effect=function(_,id) log[#log+1]=id end,
    audio={stopEffect=function(_,id) log[#log+1]=-id end}}
  return p,at,world,game,log
end
-- Every place that keeps something from moving, seen from the middle button
-- of a platform that hasn't turned. The numbers are from blackthorn.c.
local function every(ask,world,at,way)
  local found={}
  for z=-12,12 do for x=-12,12 do
    local a,b=x,z
    for _=1,at.turn do a,b=-b,a end
    local name=(at.x+a)..","..(at.z+b)
    walls[name]=0
    local n=ask(world,at,way)
    if n~="free" then found[#found+1]=x..","..z..(n and "="..n or "") end
    walls[name]=nil
  end end
  table.sort(found)
  return table.concat(found," ")
end
local function box(list,x1,x2,z1,z2,mark)
  for x=x1,x2 do for z=z1,z2 do list[#list+1]=x..","..z..(mark and mark(x,z) or "") end end
end
for i=1,3 do
  local long=i==2
  -- Turning: what blocks it for good, then how far it gets elsewhere.
  local list={}
  box(list,-2,long and 1 or 2,-3,-3)
  box(list,-2,long and 1 or 2,long and 6 or 5,long and 6 or 5)
  box(list,-3,-3,-2,long and 5 or 4)
  if long then box(list,2,2,-2,0) else box(list,3,3,-2,1) end
  local sweep=long and {[-4]={5,8,9,10,14,19,26,37,51},[-5]={4,17,19,23,28,35,46,55},[-6]={2,30,35,41,49,57},
      [3]={1,46,30,20}}
    or {[-4]={4,10,10,13,18,25,38,51},[-5]={2,23,28,35,45,55},[3]={2,42}}
  for x,row in pairs(sweep) do
    for n=2,#row do list[#list+1]=x..","..(row[1]-n+2).."="..row[n] end
  end
  table.sort(list)
  local slides={}
  for _,side in ipairs({"right","left"}) do
    slides[side]={}
    local first=side=="right" and (long and 2 or 3) or (long and -6 or -7)
    box(slides[side],first,first+(long and 3 or 4),-2,long and 5 or 4,function(x)
      return "="..(side=="right" and x-first or -3-x)
    end)
    table.sort(slides[side])
  end
  for turn=0,3 do
    local _,at,world=room(i,turn)
    local name="platform "..i.." after "..turn.." turns: "
    eq(every(function(w,a)
      local far=Gym.turning(w,i,a)
      return far==64 and "free" or far
    end,world,at),table.concat(list," "),name.."what a turn meets")
    for n,side in ipairs({"right","left"}) do
      local way=({"right","down","left","up"})[(turn+(n-1)*2)%4+1]
      eq(every(function(w,a,to)
        local tiles,want=Gym.sliding(w,i,a,to)
        return tiles==want and "free" or tiles
      end,world,at,way),table.concat(slides[side]," "),name.."what a push to the "..side.." meets")
    end
  end
end
-- Floor and buttons.
for turn=0,3 do
  local p=room(1,turn)
  local floor,buttons=0,{}
  for z=30,50 do for x=30,50 do
    if Gym.under(p,x,z)==1 then floor=floor+1 end
    local i,what=Gym.button(p,x,z)
    if i then buttons[#buttons+1]=(x-40)..","..(z-40)..what end
  end end
  eq(floor,18,"three tiles by six")
  eq(table.concat(buttons," "),({[0]="-1,0left 0,0turn 1,0right","0,-1up 0,0turn 0,1down",
    "-1,0left 0,0turn 1,0right","0,-1up 0,0turn 0,1down"})[turn],"buttons after "..turn.." turns")
end
do
  -- A wall with the top bit counts even if there is magma below it.
  local _,at,world=room(1)
  walls["43,40"]=0x8000+magma
  eq(Gym.sliding(world,1,at,"right"),0,"a wall over magma stops it")
end

-- The rides, update by update: what is heard when, and where everything is.
local function ride(i,action,wall)
  local p,at,world,game,log=room(i)
  if wall then walls[wall]=0 end
  local task=Gym.ride(game,i,action)
  local heard,path={},{}
  local function note(n)
    for _,id in ipairs(log) do heard[#heard+1]=n..":"..id end
    for k in pairs(log) do log[k]=nil end
    local x,z,turn=Gym.place(world,i)
    path[n]=p.x-40+(turn%4)*100
    if action~="turn" then eq(x,p.x,"the platform carries the player");eq(z,p.z,"on the same row") end
  end
  note(0)
  local n=0
  while true do
    local done=task:update(1/30)
    n=n+1
    note(n)
    if done then break end
    assert(n<200)
  end
  check(not world.ride,"over")
  return n,table.concat(heard," "),path,p,at
end
local n,heard,path,p,at=ride(1,"right")
eq(n..";"..heard,"17;0:2306 16:-2306","a push over five tiles")
eq(p.x..","..at.x,"45,45","five tiles on")
-- Drawn one update late: the first moves half a tile between updates 1 and 2.
same({path[1],path[2],path[3],path[4],path[5],path[14],path[15],path[16]},{0,0.5,1,1,1.5,4.5,5,5},"half a tile per update")
n,heard,path,p,at=ride(2,"left")
eq(n..";"..heard,"14;0:2306 13:-2306","four tiles for the second platform")
eq(p.x..","..at.x,"36,36","four tiles on")
n,heard,path,p,at=ride(1,"right","45,41")
eq(n..";"..heard,"14;0:2306 7:2324 13:-2306","a wall after two tiles sends it back")
eq(p.x..","..at.x..","..math.max(unpack(path,0,n)),"40,40,2","back where it began")
n,heard,path,p,at=ride(1,"left","37,40")
eq(n..";"..heard..";"..p.x,"4;0:2306 1:2324 3:-2306;40","a wall right beside it")
n,heard,path,p,at=ride(1,"turn")
eq(n..";"..heard,"18;0:2306 17:-2306","a quarter turn")
eq(p.x..","..at.x..","..at.turn,"40,40,1","the player stays in the middle")
eq(path[9],50,"half of it after eight updates")
n,heard,path,p,at=ride(1,"turn","36,43")
eq(n..";"..heard..";"..at.turn,"8;0:2306 0:2324 7:-2306;0","ten 64ths, and back")
eq(math.max(unpack(path,0,n)),100*10/64,"as far as the wall")
n,heard,path,p,at=ride(1,"turn","40,45")
eq(n..";"..heard..";"..at.turn,"2;0:2306 1:-2306;0","no room at all")

local rom=os.getenv("HEARTGOLD_ROM")
if not rom or rom=="" then T.finish();return end

-- The real room --------------------------------------------------------------
local f=assert(io.open(rom,"rb"))
local cart=require("src.import.gen4.Cart").open(f:read("*a"))
f:close()
local World=require("src.core.game4.World")
local Run=require("tests.gen4.support.field_run")
local goldenrod=require("tests.gen4.support.goldenrod_save")
local solve=require("tests.drivers.heartgold_route.platforms")
local function start(change)
  local p=goldenrod(97,155)
  p.map,p.x,p.z,p.dir=CITY,p.x,p.z,"up"
  -- Nobody speaks up on the way, except where a test wants it.
  for _,id in ipairs({110,111,112,117,119}) do p.trainers[tostring(id)]=true end
  -- The guard stands aside once the Radio Tower is free.
  p.flags["512"],p.flags["513"]=true,nil
  if change then change(p) end
  p.map,p.x,p.z=GYM,13,87
  return Run.new(cart,p)
end
local function keys(r,way)
  for letter in way:gmatch(".") do r:press(compass[letter][1]) end
end

-- Continue, as the title starts it.
local function continues(r)
  local place=r.game.place
  r.game.place=function(game) game.place=nil;return game:place(true) end
  local same=r:continue()
  r.game.place=place
  return same
end

-- The way to Clair, as found once by route/platforms.lua: nine rides.
local WAY="NNNNNNNNNNNNWESNENNNNNNNNNNNNNWWWWWWWNNNNNEESEWWEESSSEENNENNNNNNNNNWNNNNNNWWWWWNNNNNNNWNWENSEWNSNSNSEWNSNWWWWWNNWW"
do
  local r=start()
  eq(poses(r.p),START,"every visit starts the same")
  eq(solve(r.w,r.p,function(x,z) return x==12 and z==4 end),WAY,"the solver still finds the recorded way")
  keys(r,WAY)
  check(r:at(GYM,12,4),"the recorded way ends before Clair")
  local left=poses(r.p)
  check(left~=START,"the platforms have moved")
  check(continues(r) and poses(r.p)==left,"Continue keeps them where they are")
  r.p.map,r.p.x,r.p.z,r.p.y,r.p.dir=GYM,13,87,nil,"down"
  r.w:setPlayer(r.p)
  r:press("down")
  eq(r.p.map,CITY,"out into the city")
  r:press("up")
  eq(r.p.map,GYM,"and back in")
  eq(poses(r.p),START,"leaving puts them back")
end

-- Everywhere the player can get to, from every way the platforms can lie: the
-- game's own steps and rides reach exactly what the solver reaches, and never
-- the magma.
do
  local r=start()
  local p,w,game=r.p,r.w,r.game
  local function name(x,z,s)
    local list={x..","..z}
    for _,at in ipairs(s) do list[#list+1]=at.x..","..at.z..","..at.turn end
    return table.concat(list," ")
  end
  local want,count={},0
  solve(w,p,function(x,z,s) want[name(x,z,s)]=true;count=count+1 end)
  check(count>1000 and next(want),"a good many places")
  local traps={["5,9"]=true,["23,41"]=true,["3,62"]=true,["8,83"]=true}
  local function copy(s)
    local t={}
    for i,at in ipairs(s) do t[i]={x=at.x,z=at.z,turn=at.turn} end
    return t
  end
  local queue,seen={{x=p.x,z=p.z,gym=copy(p.blackthornGym)}},{}
  seen[name(p.x,p.z,p.blackthornGym)]=true
  local wet,rides,stuck=0,0,0
  for _,s in ipairs(queue) do
    for _,d in pairs(compass) do
      p.x,p.z,p.y,p.blackthornGym=s.x,s.z,48,copy(s.gym)
      local to=w:step(GYM,s.x,s.z,d[1],true,nil,{y=48})
      if to and to.map==GYM and not traps[to.x..","..to.z] then
        if w:tile(GYM,to.x,to.z)%256==magma and not Gym.under(p,to.x,to.z) then wet=wet+1 end
        p.x,p.z=to.x,to.z
        local i,what=Gym.button(p,p.x,p.z)
        if i then
          local before=name(0,0,p.blackthornGym)
          local task=Gym.ride(game,i,what)
          while not task:update(100) do end
          rides=rides+1
          if name(0,0,p.blackthornGym)==before then stuck=stuck+1 end
        end
        local key=name(p.x,p.z,p.blackthornGym)
        if not seen[key] then
          seen[key]=true
          queue[#queue+1]={x=p.x,z=p.z,gym=copy(p.blackthornGym)}
        end
      end
    end
  end
  eq(wet,0,"no step onto the magma")
  eq(#queue,count,"as many places as the solver finds")
  local missing=0
  for key in pairs(want) do if not seen[key] then missing=missing+1 end end
  eq(missing,0,"and the same ones")
  check(rides>100 and stuck>10 and stuck<rides,"with rides that work and rides that don't: "..rides..", "..stuck)
  -- No way the platforms can lie shuts the player in.
  local ways,shut={},0
  for _,s in ipairs(queue) do ways[name(0,0,s.gym)]=s end
  for _,s in pairs(ways) do
    p.x,p.z,p.blackthornGym=s.x,s.z,copy(s.gym)
    if not solve(w,p,function(x,z) return x==12 and z==4 end) then shut=shut+1 end
  end
  eq(shut,0,"Clair stays within reach whatever the player does")
end
T.finish()
