-- HEARTGOLD_ROM=/path/to/your.nds luajit tests/gen4/fuchsia_gym_test.lua
-- Fuchsia Gym: the unseen walls against the ground they stand on, how they
-- flash, the four pupils dressed up as Janine, and Janine herself.
local T=require("tests.harness").suite("HeartGold Fuchsia Gym")
local rom=os.getenv("HEARTGOLD_ROM")
if not rom or rom=="" then T.finish();return end
local Maps=require("src.core.game4.Maps")
for id,row in pairs(Maps.all) do if Maps.region[id]=="fuchsia" then Maps[id]=row end end
local f=assert(io.open(rom,"rb"))
local cart=require("src.import.gen4.Cart").open(f:read("*a"))
f:close()
local Gym=require("src.core.game4.FuchsiaGym")
local Profile=require("src.core.game4.Profile")
local goldenrod=require("tests.gen4.support.goldenrod_save")
local check,eq=T.check,T.eq

-- The hour is a test's own: Janine goes out in the afternoon.
local hour=12
local date=os.date
os.date=function(format,time)
  local t=date(format,time)
  if type(t)=="table" and not time then t.hour=hour end
  return t
end

local GYM,CITY,CENTER=Gym.map,56,482
local walls=Gym.walls(cart)

-- What the Scene draws while a wall flashes. This comes first: what draws keeps
-- the love it was loaded with.
do
  local original=love
  local function noop() end
  local offset,drawn={0,0,0},{}
  local function resource()
    return {setPixel=noop,setFilter=noop,setWrap=noop,release=noop,
      send=function(_,name,v) if name=="offset" then offset=v end end,
      setTexture=function(self,t) self.texture=t end,getTexture=function(self) return self.texture end,
      setVertices=function(self,v)
        self.vertices={}
        for i,p in ipairs(v) do self.vertices[i]={unpack(p)} end
      end}
  end
  love={
    graphics={newImage=resource,newQuad=resource,newShader=resource,
      newCanvas=function() local c=resource(); c.canvas=true; return c end,
      newMesh=function() local m=resource(); m.mesh=true; return m end,
      getSystemLimits=function() return {multicanvas=4} end,
      getSupported=function() return {multicanvasformats=true} end,
      getCanvasFormats=function() return {rgba16f=true} end,
      setCanvas=noop,clear=noop,push=noop,pop=noop,scale=noop,translate=noop,
      setShader=noop,setDepthMode=noop,setMeshCullMode=noop,setColor=noop,setBlendMode=noop,
      getColor=function() return 1,1,1,1 end,rectangle=noop,ellipse=noop,line=noop,
      setLineStyle=noop,setLineWidth=noop,
      draw=function(v) if v.mesh and v.vertices then drawn[#drawn+1]={v=v.vertices,at=offset} end end},
    image={newImageData=resource},
  }
  local world=require("src.core.game4.World").new(cart)
  local p=goldenrod(0,155)
  p.map,p.x,p.z=GYM,3,21
  world:setPlayer(p)
  local scene=require("src.core.game4.Scene").new(cart,world)
  local game={player=p,world=world,cart=cart,time=5,effect=noop}
  local function look(time)
    drawn={}
    scene:update(0)
    scene:draw(GYM,p.x,p.z,{{x=p.x,z=p.z,dir="up",sprite=0,frame=0}},time)
    return #drawn
  end
  p.x,p.z=3,21
  local none=look(5)
  for id=0,59 do
    local wall=walls[id]
    world.walls=nil
    p.x,p.z=wall.x,wall.z+1
    Gym.bump(game,"up")
    none=look(4)
    check(look(5)>none,"wall "..id.." is drawn")
    look(5+13.5/30)
    eq(look(5+14.5/30),none,"and gone again")
  end
  love=original
end

local Run=require("tests.gen4.support.field_run")
local BADGE,TM84,GOT=12,411,301
local JANINE,OLD=257,0x400B
-- The numbers of a pupil dressed up and as they are, their hide flags, the
-- trainer, and the lines before and after the battle.
local pupils={
  {name="Linda",suit=8,own=1,hidden=614,dressed=618,before=7,after=8},
  {name="Barry",suit=7,own=5,hidden=615,dressed=619,before=9,after=10},
  {name="Alice",suit=9,own=4,hidden=616,dressed=620,first=11,before=12,after=13},
  {name="Cindy",suit=6,own=0,hidden=617,dressed=621,first=14,before=15,after=16},
}
local delta={up={0,-1},down={0,1},left={-1,0},right={1,0}}

local function start(change)
  local p=goldenrod(0,155)
  for b=2,7 do Profile.giveBadge(p,b) end
  p.flags["2404"]=true
  p.map,p.x,p.z,p.dir,p.spawn=GYM,7,24,"up",20
  if change then change(p) end
  return Run.new(cart,p)
end

-- 1. The walls and the ground.
do
  local r=start()
  local listed=0
  for id=0,59 do
    local wall=walls[id]
    listed=listed+(walls[wall.x..","..wall.z]==id and 1 or 0)
    check(r.w:tile(GYM,wall.x,wall.z)>=0x8000,"wall "..id.." bars the way")
    check(wall.model<12 and Gym.clips[wall.model],"and has a shape")
    for other in pairs(wall.near) do
      check(walls[other],"its neighbours are walls")
    end
    -- What is shown lies on the wall or right beside it.
    check(math.abs(wall.px-wall.x)<=1 and math.abs(wall.pz-wall.z)<=1,"it flashes where it stands")
  end
  eq(listed,60,"sixty walls, each on a tile of its own")
  check(walls[60]==nil,"and no more")
  -- Everything else in the room that bars the way can be seen: the two statues
  -- and the rim of the floor.
  local unseen={}
  for z=3,24 do for x=1,13 do
    local solid=r.w:tile(GYM,x,z)>=0x8000
    if solid and not walls[x..","..z] then unseen[#unseen+1]=x..","..z end
  end end
  eq(table.concat(unseen," "),"5,22 9,22 5,23 9,23","only the statues stand there besides")
  -- Janine and all her pupils can be reached around them.
  for _,o in ipairs(r.w:objects(GYM)) do
    local reached
    for _,d in pairs(delta) do reached=reached or r:reaches(GYM,o.x+d[1],o.z+d[2]) end
    check(reached,"person "..o.id.." can be reached")
  end
end

-- 2. A flash: when, how long, which sound.
do
  local r=start()
  local game=r.game
  local heard={}
  game.audio.effect=function(_,id) heard[#heard+1]=id end
  local BUMP="bump"
  local function sounds() local s=table.concat(heard," ");heard={};return s end
  local function lit(time)
    local list={}
    Gym.each(r.w,r.p.map,time or game.time,function(slot,model,_,n,x,y,z)
      list[#list+1]=("%d:%d:%d@%d,%d"):format(slot,model,n,(x-8)/16,(z-8)/16)
    end)
    return table.concat(list," ")
  end
  local update=1/30
  local function at(x,z,dir,time)
    r.p.x,r.p.z,r.p.dir=x,z,dir
    game.bumpUntil,game.time=nil,time or game.time
    game:walk(dir)
    assert(not game.motion,"the wall gave way")
  end
  -- The south side of the wall across the room, at the west end.
  local id=assert(walls["3,20"])
  local wall=walls[id]
  at(3,21,"up",10)
  eq(sounds(),tostring(Gym.hit),"a wall has a sound of its own")
  eq(lit(),("1:%d:1@%d,%d"):format(wall.model,wall.px,wall.pz),"and flashes at once")
  for n=1,14 do
    check(lit(10+(n-1)*update+0.001):find((":%d@"):format(n),1,true),"picture "..n.." in update "..n)
  end
  eq(lit(10+14*update+0.001),"","gone after fourteen updates")
  eq(lit(10+99),"","and it stays out")
  -- Again while it is lit: nothing, not even a sound. Then it starts anew.
  at(3,21,"up",10+5*update)
  eq(sounds(),"","silent while it is lit")
  at(3,21,"up",10+17*update)
  eq(sounds(),tostring(Gym.hit),"and again the next time")
  check(lit():find(":1@",1,true),"from the beginning")
  -- A wall that lies in the way of another's flash puts it out.
  r.w.walls=nil
  local pair,apart
  for a=0,59 do for b=0,59 do
    if a~=b then
      if walls[a].near[b] then pair=pair or {a,b} else apart=apart or {a,b} end
    end
  end end
  local function hit(id,time)
    -- Straight to the rule: not every wall can be reached from every side.
    r.p.x,r.p.z,game.time=walls[id].x,walls[id].z+1,time
    check(Gym.bump(game,"up"),"wall "..id)
  end
  hit(pair[2],20);hit(pair[1],20+3*update)
  local now=lit()
  check(not now:find(" ",1,true) and now:find("^2:"),"only the new one is lit: "..now)
  r.w.walls=nil
  hit(apart[2],30);hit(apart[1],30+3*update)
  check(lit():find("^1:%d+:4@.* 2:%d+:1@"),"two that are apart flash together: "..lit())
  -- Three at once is the most. A fourth is only heard.
  r.w.walls=nil
  sounds()
  local free={0}
  for a=1,59 do
    local ok=true
    for _,b in ipairs(free) do if walls[a].near[b] or walls[b].near[a] then ok=false end end
    if ok then free[#free+1]=a end
  end
  for n=1,4 do hit(free[n],40) end
  local _,count=lit():gsub("@","")
  eq(count,3,"three flashes at the most")
  eq(sounds(),("2307 2307 2307 2307"),"four sounds")
  -- What can be seen has the ordinary sound, and there is none of this outside.
  r.w.walls=nil
  at(5,24,"up",50)
  eq(sounds(),BUMP,"a statue is an ordinary wall")
  at(1,24,"left",51)
  eq(sounds(),BUMP,"so is the side of the room")
  eq(lit(),"","and nothing flashes")
  at(3,21,"up",60)
  r.p.map=CITY
  eq(lit(),"","a flash stays in the Gym")
  r.p.map=GYM
  r:go(GYM,3,21)
  eq(lit(),"","and is gone after coming back")
  -- Walking against it for a while: one bump every seventeen updates.
  sounds()
  r.p.dir="up"
  game.bumpUntil,game.time=nil,70
  for n=0,34 do
    game.time=70+n*update+1e-4
    game:walk("up")
  end
  eq(#heard,3,"holding the button bumps every seventeen updates")
end

-- 3. The clips the Scene plays on them can all be read.
do
  local Props=require("src.core.game4.Props")
  local read
  for model=0,11 do
    eq(#Gym.clips[model],model==0 and 3 or 4,"the clips of shape "..model)
    for _,clip in ipairs(Gym.clips[model]) do
      local ok,one=pcall(Props.load,cart,clip,Gym.archive)
      check(ok and one,"clip "..clip)
      read=ok
    end
  end
  check(read,"all of them")
  check(not pcall(Props.load,cart,36,Gym.archive),"the one left out is empty")
end

-- 4. The pupils.
local function meet(r,id)
  local o=r.w:object(GYM,id)
  for _,dir in ipairs({"up","left","right","down"}) do
    local x,z=o.x-delta[dir][1],o.z-delta[dir][2]
    if r:at(GYM,x,z) or r:reaches(GYM,x,z) then return r:walk(GYM,x,z,dir),dir end
  end
  error("Nobody can reach person "..id)
end
local function said(r,...)
  for _,n in ipairs({...}) do if not r.messages["514/"..n] then return false end end
  return true
end
for _,one in ipairs(pupils) do
  local r=start()
  local suit=r.w:object(GYM,one.suit)
  check(r:shown(one.suit) and not r:shown(one.own),one.name.." is dressed up")
  -- From every side that can be stood on, each with a spin of its own.
  local sides=0
  for _,dir in ipairs({"up","down","left","right"}) do
    local s=start()
    local x,z=suit.x-delta[dir][1],suit.z-delta[dir][2]
    if s:reaches(GYM,x,z) then
      sides=sides+1
      s:walk(GYM,x,z,dir)
      check(s:shown(one.own) and not s:shown(one.suit) and said(s,one.before,one.after)
        and (not one.first or said(s,one.first)),one.name.." is unmasked from "..dir)
      eq(next(s.battles) and s.battles[next(s.battles)],1,"and fights once")
      check(s:continue(),"Continue after "..one.name)
    end
  end
  check(sides>0,"some side is free")
  -- Lost: the disguise is back on, and the battle has to be fought again.
  meet(r,one.suit)
  local id=next(r.battles)
  r=start()
  r.lose[id]=true
  meet(r,one.suit)
  eq(r.blackouts,1,one.name.." wins")
  eq(r.p.map,CENTER,"back at the Pokémon Center")
  check(not r.p.trainers[tostring(id)] and r:flag(one.hidden) and not r:flag(one.dressed),"and dresses up again")
  r.lose[id]=nil
  r:go(GYM,7,24)
  check(r:shown(one.suit) and not r:shown(one.own),"as before")
  meet(r,one.suit)
  check(r.p.trainers[tostring(id)] and r:shown(one.own),"beaten the second time")
  r.messages={}
  meet(r,one.own)
  check(r.battles[id]==2 and said(r,one.after) and not said(r,one.before),"then only talks")
  r:go(CITY,1,1):go(GYM,7,24)
  check(r:shown(one.own) and not r:shown(one.suit),"and stays unmasked")
  one.trainer=id
end

-- 5. Janine.
do
  -- Two pupils are left, and all are unmasked while she is fought.
  local r=start()
  meet(r,pupils[1].suit)
  r.lose[JANINE]=true
  meet(r,2)
  eq(r.blackouts,1,"she wins")
  check(not Profile.hasBadge(r.p,BADGE) and r:count(TM84)==0,"no Badge")
  r:go(GYM,7,24)
  check(r:shown(pupils[2].suit) and r:shown(pupils[1].own),"and nobody else gave up the disguise")
  r.lose[JANINE]=nil
  r.messages={}
  meet(r,2)
  check(Profile.hasBadge(r.p,BADGE) and said(r,0,1,2,3,4),"the Soul Badge")
  check(r:count(TM84)==1 and r:flag(GOT),"and TM84")
  eq(r:var(OLD),0,"nothing is left open")
  for _,one in ipairs(pupils) do
    check(r:shown(one.own) and not r:shown(one.suit) and r.p.trainers[tostring(one.trainer)],
      one.name.." has given up")
  end
  check(r:continue(),"Continue after the Badge")
  r.messages={}
  meet(r,2)
  check(said(r,4) and r.battles[JANINE]==2,"afterwards she only talks")
  meet(r,3)
  check(said(r,6),"the guide is pleased")
  r.messages={}
  r:walk(GYM,5,24,"up")
  check(said(r,18),"the statue names the player")
  -- Hours: from four to six she is out, once her number is known from six to eight.
  local function here(at,number)
    hour=at
    r.p.contacts["26"]=number or nil
    r:go(CITY,1,1):go(GYM,7,24)
    return r:shown(2)
  end
  for h=0,23 do
    eq(here(h,false),not (h==16 or h==17),"with the Badge at "..h)
    eq(here(h,true),not (h==18 or h==19),"with her number at "..h)
  end
  hour=17
  check(start():shown(2),"before the Badge she never goes out")
  hour=12
end
-- Without the Badge the statue and the guide say something else.
do
  local r=start()
  r:walk(GYM,9,24,"up")
  check(said(r,17),"the statue without the player")
  meet(r,3)
  check(said(r,5),"the guide warns")
end
-- No room for the TM: it waits.
do
  local r=start(function(p) p.inventory[tostring(TM84)]=99 end)
  meet(r,2)
  check(Profile.hasBadge(r.p,BADGE) and not r:flag(GOT) and r:count(TM84)==99,"no room for TM84")
  r.p.inventory[tostring(TM84)]=nil
  meet(r,2)
  check(r:flag(GOT) and r:count(TM84)==1,"she still has it")
end

os.date=date
T.finish()
