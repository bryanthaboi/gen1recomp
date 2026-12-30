-- HEARTGOLD_ROM=/path/to/your.nds luajit tests/gen4/ice_test.lua
-- Ice, the blocks that slide on it, and Mahogany Gym. The rules are tried on a
-- made-up floor first. With the cartridge the three rooms are solved and
-- walked, Pryce is beaten, and Continue finds the blocks where they were.
local T=require("tests.harness").suite("HeartGold ice")
love=require("tests.love_stub")
local rom=os.getenv("HEARTGOLD_ROM")
local Maps=require("src.core.game4.Maps")
for id,row in pairs(Maps.all) do if Maps.region[id]=="mahogany" then Maps[id]=row end end
local Game=require("src.core.Game4")
local Input=require("src.core.Input")
local Profile=require("src.core.game4.Profile")
local World=require("src.core.game4.World")
local Gym=require("src.core.game4.MahoganyGym")
local check,eq=T.check,T.eq
local function noop() end

-- 1. A made-up floor. # wall, i ice.
local grid={
  "##############",
  "#............#",
  "#..iiiiiii#..#",
  "#..iiiiiii...#",
  "#............#",
  "#....i.......#",
  "#............#",
  "##############",
}
local kinds={["."]=0,["#"]=0x8000,i=32}
local function u16(n) return string.char(n%256,math.floor(n/256)) end
local land={u16(2048),u16(0),string.rep("\0",16)}
for z=0,31 do for x=0,31 do
  land[#land+1]=u16(kinds[(grid[z+1] or ""):sub(x+1,x+1)] or 0x8000)
end end
land[#land+1]="BDHC"..string.rep("\0",12)
land=table.concat(land)
local room=140
local stub={member=function(_,path)
  if path=="a/0/4/1" then return string.char(1,1,0,0,0,0,0) end
  if path=="a/0/6/5" then return land end
  if path=="a/0/3/2" then return string.rep("\0",16) end
  if path=="a/1/4/1" then return "\0\0\0\0" end
  error("unexpected archive")
end}
local heard
-- blocks and people are {x,z,dir}.
local function session(x,z,dir,blocks,people)
  local game=Game.new()
  Input:init(true)
  heard={}
  local function note(name) return function(_,id) heard[#heard+1]=name..id end end
  game.audio={effect=note(""),stopEffect=note("stop "),advance=noop,play=noop}
  game.scene={lifting=noop,update=noop}
  local p=Profile.new(0,"Ethan")
  p.map,p.x,p.z,p.y,p.dir=room,x,z,0,dir
  p.party,p.box,p.starter={{species=155,level=20,hp=50,maxHp=50,friendship=70,moves={33,43},isStarter=true}},{},155
  Profile.prepare(p)
  game.player=p
  game.cart=stub
  game.world=World.new(stub)
  game.world:setPlayer(p)
  local list=game.world:allObjects(room)
  local byId=game.world.events[room].byId
  local function add(at,sprite)
    local o={id=#list,sprite=sprite,x=at[1],z=at[2],dir=at[3] or "down",floor=0,flag=0,movement=15,type=0,script=0}
    list[#list+1],byId[o.id]=o,o
    return o
  end
  game.blocks,game.people={},{}
  for i,at in ipairs(blocks or {}) do game.blocks[i]=add(at,Gym.sprite) end
  for i,at in ipairs(people or {}) do game.people[i]=add(at,33) end
  game.events={update=noop,step=noop,sight=noop,spotted=noop,
    mapData=function() return {tiles={},background={}} end}
  return game
end
-- Plays update by update, also from one step into the next.
local function run(game,each)
  local n=0
  while (game.motion or game.slide) and n<600 do
    n=n+1
    game:step(1/30)
    if each then each(n) end
  end
  return n
end
local function at(o) return o.x..","..o.z end
local function sounds() return table.concat(heard," ") end

local game=session(2,2,"right")
game:walk("right")
local walked
eq(run(game,function(n)
  if n==8 then walked=#heard end
  if n>8 and game.motion and game:cast()[1].frame~=0 then walked=false end
end),8+6*4,"eight updates onto the ice and four for each tile of it")
eq(at(game.player),"9,2","to the wall at the end")
check(walked==#heard,"without a sound, a step or a bump")
eq(run(game),0,"and the player stands")
game:walk("down")
run(game)
eq(at(game.player),"9,4","one step sideways slides on, off the ice")
game=session(5,4,"down")
game:walk("down");eq(run(game),8+4,"a single tile of ice carries on too")
eq(at(game.player),"5,6","onto the floor behind")

-- The way counts for nothing, but the last tile may hide something wild.
game=session(1,2,"right")
local Wild=require("src.core.game4.battle.Wild")
local wild,rolls=Wild.step,0
Wild.step=function() rolls=rolls+1 end
game.player.repel,game.player.friendshipSteps=50,0
game:walk("right");run(game)
check(game.player.repel==49 and game.player.friendshipSteps==1 and rolls==1,"an ordinary step counts")
game.follower=nil
game:walk("right")
local walks,stands=false,true
run(game,function(n)
  local cast=game.motion and n>8 and game:cast()
  if cast then
    walks=walks or cast[2] and cast[2].frame~=0
    stands=stands and cast[1].frame==0
  end
end)
check(walks and stands,"the Pokémon behind walks while the player only slides")
check(game.player.repel==49 and rolls==1,"the ice counts nothing up to the wall")
game:walk("down");run(game)
check(at(game.player)=="9,4" and game.player.repel==49 and game.player.friendshipSteps==1 and rolls==2,"nor off it, but wild Pokémon are looked for")
Wild.step=wild

-- The Bicycle brings its speed along.
for before,pace in pairs({[0]=3,[1]=2,[2]=2,[3]=2}) do
  game=session(2,3,"right")
  game.player.travel="bike"
  game.bike={speed=before,phase=0,beat=0,moving=true}
  game:walk("right")
  local first=game.motion.ticks
  eq(run(game),first+7*pace,"by Bicycle at speed "..before)
  eq(at(game.player),"10,3","across the ice")
  check(not game.bike or game.bike.speed==0,"which ends the speed")
end

-- No ice in the game slopes, but the rules for it are the original's.
local function tilt(game,by)
  local height=game.world.height
  game.world.height=function(self,map,x,z,y) return x>5 and (x-5)*by or height(self,map,x,z,y) end
end
game=session(2,3,"right")
tilt(game,-4)
game:walk("right")
eq(run(game),8+4+4+3+2*4,"faster and faster downhill")
game=session(2,3,"right")
tilt(game,4)
game:walk("right")
local looked=true
eq(run(game,function() looked=looked and game:cast()[1].dir=="right" end),8+4+4+16,"uphill it comes to nothing")
check(at(game.player)=="4,3" and looked and game.player.dir=="right","and the player drifts back a tile, looking up")
eq(run(game),0,"and stands there")

-- A trainer beside the ice.
game=session(2,3,"right",nil,{{6,4,"up"}})
local scenes=0
game.events.spotted=function(_,to) if to.x==6 and scenes==0 then return {{actor=game.people[1],dir="up"}} end end
game.events.step=function(self)
  if game.player.x==6 and scenes==0 then
    scenes,self.thread=1,true
    game.player.dir="down"
    return true
  end
end
game:walk("right")
for _=1,40 do game:step(1/30) end
eq(at(game.player),"6,3","a trainer stops the slide")
game.events.thread=nil
looked=true
run(game,function() looked=looked and game:cast()[1].dir=="down" end)
check(at(game.player)=="10,3" and looked and game.player.dir=="down","which goes on afterwards, still looking at them")

-- 2. A block. Two updates before it slides, one before every tile, and two to
-- come to rest.
game=session(2,3,"right",{{6,3}})
local block=game.blocks[1]
game:walk("right")
local places={}
run(game,function(n)
  if game.motion and game.motion.block then
    check(at(game.player)=="5,3","the player waits")
    places[#places+1]=(block.walk or block).x
    game:cast()
  end
end)
eq(at(block)..block.dir,"9,3down","the block slides to the end of the ice")
eq(#places,2+3*9+2,"nine updates for every tile")
eq(places[1]..places[2]..places[3],"666","after two to start")
eq(places[7],6.5,"evenly")
check(places[11]==7 and places[12]==7 and places[13]>7,"stopping for one on each tile")
check(sounds():find("2309 2310 stop 2310$")~=nil,"with a knock and a hum: "..sounds())
check(not block.walk and not block.from and not game.motion,"then everyone is free")
eq(at(game.player),"5,3","the player has not moved")
game:walk("right");run(game)
eq(at(game.player),"8,3","and slides after it")
eq(at(block),"9,3","a block at the end of the ice stays")
heard={}
game:walk("right")
check(not game.motion and sounds()=="bump","leaning on it from beside does nothing")

-- Two blocks freeze together.
game=session(2,3,"right",{{5,3},{8,3}})
game:walk("right");run(game)
local one,two=game.blocks[1],game.blocks[2]
check(at(one)=="7,3" and one.dir=="up" and two.dir=="up" and at(two)=="8,3","two blocks freeze together")
check(sounds():find("2310 2311 stop 2310$")~=nil,"with a sound of its own")
heard={}
game:walk("right");run(game)
check(at(game.player)=="6,3" and at(one)=="7,3" and not sounds():find("2309"),"and can't be pushed any more")
-- One that has slid before stays loose, as in the original.
game=session(2,3,"right",{{5,3},{8,3}})
game.blocks[2].leg=1
game:walk("right");run(game)
check(game.blocks[1].dir=="up" and game.blocks[2].dir=="down","one that has slid before stays loose")
-- A person in the way.
game=session(2,3,"right",{{5,3}},{{8,3}})
game:walk("right");run(game)
check(at(game.blocks[1])=="7,3" and game.blocks[1].dir=="up" and game.people[1].dir=="down","a person stops a block for good")
-- Against a wall there is only the knock.
game=session(2,2,"right",{{9,2}})
game:walk("right");run(game)
check(at(game.blocks[1])=="9,2" and Gym.loose(game.blocks[1]) and sounds():find("2309 2310 stop 2310$"),"nothing moves against a wall")
-- Whoever only stands on the ice does not push.
game=session(4,3,"up",{{5,3}})
game:walk("right")
check(not game.motion and sounds()=="bump","no push from a standstill")
game=session(2,3,"right",{{4,3}})
game:walk("right")
run(game)
eq(at(game.blocks[1]),"9,3","one step onto the ice is enough")
if not rom then T.finish();return end

-- 3. The rooms of the Gym, walked by the solution found from where everybody
-- stands. The solver has rules of its own.
local file=assert(io.open(rom,"rb"))
local cart=require("src.import.gen4.Cart").open(file:read("*a"))
file:close()
local Run=require("tests.gen4.support.field_run")
local goldenrod=require("tests.gen4.support.goldenrod_save")
local solve=require("tests.drivers.heartgold_route.iceroom")
local compass={N="up",S="down",W="left",E="right"}
local FIRST,SECOND,LEADER=397,396,140
local PRYCE,TM07,BADGES,TAKEOVER=32,334,0x4134,0x4077
local beaten={480,481,482,483,484}

local function start(change)
  local p=goldenrod(0,155)
  p.map,p.x,p.z,p.dir=FIRST,4,18,"up"
  p.vars[tostring(BADGES)],p.vars[tostring(TAKEOVER)]=1,0
  if change then change(p) end
  local r=Run.new(cart,p)
  function r:press(dir)
    local game,map,x,z=self.game,p.map,p.x,p.z
    p=self.p
    game:walk(dir)
    for _=1,600 do
      if game.motion then game:updateMotion(1/30)
      elseif game.slide then game:slideOn()
      else break end
      self:drain()
    end
    return p.map~=map or p.x~=x or p.z~=z
  end
  return r
end
local function blocks(r)
  local list={}
  for _,o in ipairs(r.w:allObjects(r.p.map)) do
    if o.sprite==Gym.sprite then list[#list+1]=at(o)..(o.dir=="up" and "u" or "") end
  end
  return table.concat(list," ")
end
-- Presses the keys and compares the end with what the solver thinks.
local function reach(r,x,z,trainers)
  for _=1,8 do
    local fights=r.last
    local way,s=solve(r.w,r.p,function(a,b) return a==x and b==z end)
    if not way then return end
    for letter in way:gmatch("%a") do
      r:press(compass[letter])
      if r.last~=fights then break end
    end
    if r.last==fights then
      check(r:at(r.p.map,x,z),"the way "..way.." leads to "..x..","..z)
      local list={}
      for _,b in ipairs(s.blocks) do list[#list+1]=b[1]..","..b[2]..(b[3]=="frozen" and "u" or "") end
      eq(blocks(r),table.concat(list," "),"with the blocks where the solver has them on map "..r.p.map)
      return way
    end
    check(trainers,"nobody was meant to fight")
  end
end
local function all(p) for _,id in ipairs(beaten) do p.trainers[tostring(id)]=true end end

-- The shortest ways, as the survey found them.
local rooms={{FIRST,4,18,3,3,"NNNWNENNN"},{SECOND,6,14,6,3,"NEEENENWNEENNN"},{LEADER,5,18,7,5,"NENWNWSEENNNN"}}
for _,v in ipairs(rooms) do
  local r=start(all)
  r:go(v[1],v[2],v[3],nil)
  local before=blocks(r)
  eq(solve(r.w,r.p,function(x,z) return x==v[4] and z==v[5] end,true),nil,"map "..v[1].." can't be crossed without a push")
  eq(reach(r,v[4],v[5]),v[6],"the shortest way through map "..v[1])
  local after=blocks(r)
  check(after~=before,"moves blocks")
  check(r:continue() and blocks(r)==after,"Continue keeps them on map "..v[1])
  r:go(v[1],v[2],v[3])
  eq(blocks(r),before,"and the next visit starts afresh")
end

-- A block that slid keeps that over Continue too.
local r=start(all)
r:press("up");r:press("up");r:press("up")
eq(r.w:object(FIRST,0).dir..r.w:object(FIRST,1).dir,"upup","the first two blocks freeze together")
check(r:continue(),"Continue with frozen blocks")
eq(r.w:object(FIRST,0).dir..r.w:object(FIRST,1).dir,"upup","which stay frozen")

-- The whole Gym on foot, with everybody in it still to be met.
r=start()
r:talk("right")
check(r:at(FIRST,4,18),"in through the door")
reach(r,3,3,true)
r:press("up")
check(r:at(SECOND,6,15),"to the second room")
reach(r,6,3,true)
r:press("up")
check(r:at(LEADER,5,19),"to the last room")
-- Out and in again puts the blocks back.
r:press("down")
eq(r.p.map,SECOND,"back out")
check(blocks(r)=="5,10 8,10","where the blocks are back in place")
r:go(LEADER,5,18)
reach(r,7,5,true)
check(not r.battles[PRYCE],"Pryce waits to be asked")
r.lose[PRYCE]=true
r:talk("up")
check(r.blackouts==1 and not Profile.hasBadge(r.p,6),"a loss brings no Badge")
r.lose[PRYCE]=nil
r:go(LEADER,5,18)
r.messages={}
reach(r,7,5,true)
r:talk("up")
eq(r.battles[PRYCE],2,"the second fight")
check(Profile.hasBadge(r.p,6) and r:count(TM07)==1,"Glacier Badge and TM07")
for _,id in ipairs(beaten) do check(r.p.trainers[tostring(id)],"trainer "..id.." counts as beaten") end
check(r:var(BADGES)==2 and r:var(TAKEOVER)==0,"one Badge nearer to the takeover")
check(r.messages["622/2"] and r.messages["622/4"],"and he explains the TM")
r:talk("up")
check(r.battles[PRYCE]==2 and r.messages["622/5"],"afterwards he only talks")
check(r:continue(),"Continue in the leader's room")
-- The third Badge of the four in the middle starts the takeover.
r=start(function(p) all(p);p.vars[tostring(BADGES)]=2 end)
r:go(LEADER,7,5,"up")
check(r:var(BADGES)==3 and r:var(TAKEOVER)==1,"as the third one he sets off the takeover")

-- All ice in the game is level, and no scene waits on it, so neither rule
-- above that says otherwise can be met. Slopes are looked for with every map
-- open, in the rooms that have ice.
for _,map in ipairs({120,140,237,238,396,397,454,455}) do Maps[map]=Maps.all[map] end
package.loaded["src.core.game4.World"]=nil
local w=require("src.core.game4.World").new(cart)
local Events=require("src.core.game4.field.Events")
local tiles,uneven,waiting=0,0,0
for _,map in ipairs({120,140,237,238,396,397,454,455}) do
  local data=Events.mapData({game={cart=cart},maps={}},map)
  for z=0,127 do for x=0,127 do
    if w:cell(map,x,z) and w:tile(map,x,z)%256==32 and w:tile(map,x,z)<0x8000 then
      tiles=tiles+1
      local y=w:height(map,x,z)
      for _,d in ipairs({{.25,0},{-.25,0},{0,.25},{0,-.25}}) do
        if w:height(map,x+d[1],z+d[2],y)~=y then uneven=uneven+1 end
      end
      for _,ev in ipairs(data.tiles) do
        if x>=ev.x and x<ev.x2 and z>=ev.z and z<ev.z2 then waiting=waiting+1 end
      end
    end
  end end
end
check(tiles>1000 and uneven==0 and waiting==0,("level ice without scenes: %d tiles, %d slopes, %d scenes"):format(tiles,uneven,waiting))
T.finish()
