-- People who move by themselves: when they turn and walk, where they stay, and
-- what the player, a script, a save and a trainer's eyes have to do with it.
-- First on a small made-up map, then with everybody on the player's cartridge
-- if HEARTGOLD_ROM is set.
local T=require("tests.harness").suite("HeartGold people who move")
love=require("tests.love_stub")
require("tests.gen4.support.regions")
local Game=require("src.core.Game4")
local Input=require("src.core.Input")
local Maps=require("src.core.game4.Maps")
local Profile=require("src.core.game4.Profile")
local World=require("src.core.game4.World")
local Events=require("src.core.game4.field.Events")
local Wander=require("src.core.game4.field.Wander")
local function noop() end
local delta={up={0,-1},down={0,1},left={-1,0},right={1,0}}

local grid={
  "################",
  "#..............#",
  "#..............#",
  "#..............#",
  "#..............#",
  "#..............#",
  "#..............#",
  "#######.########",
  "#.......########",
  "################",
}
local function u16(n) n=n%65536;return string.char(n%256,math.floor(n/256)) end
local land={u16(2048),u16(0),string.rep("\0",16)}
for z=0,31 do for x=0,31 do
  land[#land+1]=u16((grid[z+1] or ""):sub(x+1,x+1)=="." and 0 or 0x8000)
end end
land[#land+1]="BDHC"..string.rep("\0",12)
land=table.concat(land)
local room,looking=64,{up=0,down=1,left=2,right=3}
local people
local small={member=function(_,path)
  if path=="a/0/4/1" then return string.char(1,1,0,0,0,0,0) end
  if path=="a/0/6/5" then return land end
  if path=="a/0/3/2" then
    local out={string.rep("\0",4),u16(#people),u16(0)}
    for i,o in ipairs(people) do
      for _,v in ipairs({i-1,o.sprite or 1,o.movement,o.type or 0,0,o.script or 0,looking[o.dir or "down"],
          o.range or 0,o.param1 or 0,0,o.rx or 0,o.rz or 0,o.x,o.z,0,0}) do out[#out+1]=u16(v) end
    end
    return table.concat(out)..string.rep("\0",8)
  end
  -- A small partner, and trainers who fight one to one.
  if path=="a/1/4/1" or path=="a/0/5/5" then return ("\0"):rep(20) end
  error("unexpected archive")
end}
-- dice gives the numbers that math.random would.
local function session(x,z,dir,list,dice)
  people=list
  local game=Game.new()
  Input:init(true)
  game.audio={effect=noop,advance=noop,play=noop}
  game.scene={lifting=noop,update=noop}
  local p=Profile.new(0,"Ethan")
  p.map,p.x,p.z,p.y,p.dir,p.fieldVersion=room,x,z,0,dir,2
  p.party,p.box,p.starter={{species=155,level=20,hp=50,maxHp=50,friendship=70,moves={33,43},isStarter=true}},{},155
  Profile.prepare(p)
  game.player=p
  game.cart=small
  game.world=World.new(small)
  Wander.random=dice or function() return 1 end
  game.world:setPlayer(p)
  -- Arriving on a tile begins nothing else here.
  local events=setmetatable({game=game,step=function() return true end,mapData=function() return {tiles={},background={}} end},{__index=Events})
  -- The scene itself is not part of this.
  events.begin=function(self,id,actor,other)
    Wander.hold(game,actor,other)
    self.thread,self.id,self.who=true,id,actor
    return true
  end
  events.update=function(self,dt) self.waiting=Wander.holding(game,dt) end
  game.events=events
  return game,game.world:allObjects(room)
end
local function run(game,n) for _=1,n do game:step(1/30) end end
local function at(o) return o.x..","..o.z end

-- Someone who looks around: after 16 updates, then after 16 more.
local function dice(list) local i=0;return function(n) i=i+1;return math.min(n,list[i] or 1) end end
local game,o=session(1,8,"up",{{movement=2,x=5,z=3}},dice({1,4,3}))
run(game,15);T.eq(o[1].dir,"down","looks one way for a while")
run(game,1);T.eq(o[1].dir,"left","then another")
run(game,63);T.eq(o[1].dir,"left","for as long as the dice say")
game,o=session(1,8,"up",{{movement=13,x=5,z=3}},math.random)
local seen={}
for _=1,4000 do run(game,1);seen[o[1].dir]=true end
T.check(seen.down and seen.left and seen.right and not seen.up,"and only the ways of the movement type")

-- A walk: one update to stop, 16 to wait, 8 to the next tile.
game,o=session(1,8,"up",{{movement=5,x=5,z=3,rx=1}},dice({1,2,1,2,1,1}))
run(game,16);T.eq(at(o[1]),"5,3","waits first")
run(game,1);T.eq(at(o[1]),"6,3","takes the next tile as the step begins")
T.check(o[1].from.x==5 and game.world:step(room,5,4,"up",true)==nil and game.world:step(room,6,4,"up",true)==nil,
  "and is in the way on both")
T.check(o[1].walk.x>=5 and o[1].walk.x<5.2 and o[1].dir=="right","but is drawn on the way")
local before=o[1].walk.x
game:step(1/60);game:step(1/60)
T.check(o[1].walk.x>before and o[1].walk.x<6 and o[1].walk.sprite==1,"moving on between the updates")
run(game,7)
T.check(not o[1].from and game.world:step(room,5,4,"up",true),"the old tile is free after eight")
run(game,20);T.eq(at(o[1]),"6,3","doesn't leave the range")
T.eq(o[1].dir,"right","but looks there")

-- Smaller time steps come to the same.
local function trace(dt,n)
  local list={}
  local g,w=session(1,8,"up",{{movement=3,x=5,z=3,rx=2,rz=2},{movement=18,x=9,z=3},{movement=20,x=2,z=5,dir="right",rx=4}},
    (function() local s=7;return function(k) s=(s*1103+12345)%65536;return math.floor(s/16)%k+1 end end)())
  for i=1,n do
    g:step(dt)
    if i%math.floor(1/30/dt+0.5)==0 then for _,a in ipairs(w) do list[#list+1]=at(a)..a.dir end end
  end
  return table.concat(list," ")
end
T.eq(trace(1/120,4800),trace(1/30,1200),"the display rate changes nothing")

-- Spinning.
game,o=session(1,8,"up",{{movement=18,x=5,z=3,dir="up"},{movement=19,x=9,z=3,dir="up"}})
run(game,23);T.eq(o[1].dir..o[2].dir,"upup","spins after 24 updates")
run(game,1);T.eq(o[1].dir..o[2].dir,"leftright","one to each side")
run(game,22);T.eq(o[1].dir,"left","and 23 for the next turn")
run(game,1);T.eq(o[1].dir..o[2].dir,"downdown","and on")

-- Back and forth. Only the end of the range turns them.
game,o=session(1,8,"up",{{movement=20,x=2,z=5,dir="right",rx=3}})
local way={}
for _=1,8*12 do run(game,1);if way[#way]~=o[1].x then way[#way+1]=o[1].x end end
T.eq(table.concat(way," "),"3 4 5 4 3 2 3 4 5 4 3 2","to the end of the range and home again")
game,o=session(4,5,"up",{{movement=20,x=2,z=5,dir="right",rx=3}})
run(game,100)
T.check(at(o[1])=="3,5" and o[1].dir=="right" and o[1].walk and o[1].walk.x==3,"walks on the spot before the player")
game.player.x,game.player.z=1,8
run(game,40);T.check(o[1].x~=3 or o[1].dir=="left","and goes on when the way is free")
-- The corridor below has one end only.
game,o=session(1,8,"right",{{movement=20,x=6,z=8,dir="left",rx=5}})
local met,left
for _=1,400 do
  run(game,1)
  if o[1].x==2 then met=true elseif met and o[1].x==6 then left=true end
end
T.check(met and left,"nobody is shut in at a dead end")

-- A round, by the column where it began.
game,o=session(1,8,"up",{{movement=44,x=5,z=2,rx=2,rz=2}})
way={}
for _=1,8*9 do run(game,1);if way[#way]~=at(o[1]) then way[#way+1]=at(o[1]) end end
T.eq(table.concat(way," "),"6,2 7,2 7,3 7,4 6,4 5,4 5,3 5,2 6,2","walks all the way round")
game.player.actors=game.world:snapshot(room)
T.eq(game.player.actors["0"].leg,nil,"the first side needs no note in the save")
run(game,8*4)
local state=game.world:snapshot(room)["0"]
T.check(state.leg and state.x==o[1].x and state.x%1==0 and state.z%1==0 and not state.walk and not state.from,
  "a save has the tile and the side of the round")
local rest={}
for _=1,8*8 do run(game,1);if rest[#rest]~=at(o[1]) then rest[#rest+1]=at(o[1]) end end
local g2,o2=session(1,8,"up",{{movement=44,x=5,z=2,rx=2,rz=2}})
g2.world:restore(room,{["0"]=state})
local again={}
for _=1,8*8+8 do run(g2,1);if again[#again]~=at(o2[1]) then again[#again+1]=at(o2[1]) end end
T.eq(table.concat(again," "):find(table.concat(rest," ",2,6),1,true)~=nil,true,"and Continue goes on with it")
g2.world:restore(room,{["0"]={x=5,z=3,dir="up",leg="x"}})
T.check(at(o2[1])=="5,3" and o2[1].movement==44,"a save from before or a damaged one is no trouble")

-- Everything that stops people.
for name,set in pairs({script=function(g) g.events.thread=true end,message=function(g) g.dialog,g.textTime="hello",0 end,
    menu=function(g) g.menu={update=noop} end,battle=function(g) g.battle={update=noop} end}) do
  game,o=session(1,8,"up",{{movement=20,x=2,z=5,dir="right",rx=9}})
  run(game,4)
  set(game)
  local x,drawn=o[1].x,o[1].walk.x
  run(game,60)
  T.check(o[1].x==x and o[1].walk.x==drawn,"nobody walks during a "..name)
end
-- Only the person spoken to ends the step first.
game,o=session(4,4,"down",{{movement=20,x=2,z=5,dir="right",rx=9},{movement=20,x=2,z=2,dir="right",rx=9}})
run(game,12)
T.eq(at(o[1]),"4,5","someone comes past")
game.events:begin(1,o[1])
run(game,1);T.check(game.events.waiting and o[1].walk,"the message waits for the step")
run(game,8);T.check(not game.events.waiting and not o[1].walk and not o[1].from,"which ends")
T.check(o[2].walk and o[2].from,"while the others stop where they are")
Wander.settle(o[2]);T.check(not o[2].walk and not o[2].from and at(o[2])=="4,2","until a script moves them")

-- A trainer who turns to the player sees him, also when he stands still.
game,o=session(5,6,"up",{{movement=18,x=5,z=3,dir="up",type=1,range=4,script=3010}})
run(game,46);T.check(not game.events.thread,"a trainer who looks away sees nothing")
run(game,1);T.check(game.events.thread and game.events.who==o[1] and game.events.eyes[1].distance==3,"until he turns round")
run(game,60);T.eq(o[1].dir,"down","and stays so")
game,o=session(5,6,"up",{{movement=18,x=5,z=3,dir="up",type=1,range=2,script=3010}})
run(game,200);T.check(not game.events.thread,"as far as he can see")
-- Someone who looks around hears the player run.
local function pass(run_,kind,range)
  local g,w=session(8,5,"left",{{movement=2,x=5,z=3,dir="up",type=kind,range=range,script=3010}},function(n) return n end)
  g.player.shoes,g.player.run=true,run_
  g:walk("left");run(g,2)
  return w[1].dir
end
T.eq(pass(true,1,3),"right","a trainer turns to someone who runs by")
T.eq(pass(false,1,3),"up","not to someone who walks")
T.eq(pass(true,1,1),"up","nor to one too far off")
T.eq(pass(true,0,3),"up","and only trainers do")
-- Coming into view stops everybody until the step ends.
game,o=session(6,6,"left",{{movement=15,x=5,z=3,type=1,range=4,script=3010},{movement=20,x=2,z=2,dir="right",rx=9}})
run(game,3)
local x=o[2].walk.x
game:walk("left");run(game,4)
T.eq(o[2].walk.x,x,"nobody moves once a trainer has seen the player")

-- Trainers who stop to look round.
game,o=session(1,8,"up",{{movement=20,x=2,z=5,dir="right",rx=9,type=4,param1=2,script=3010}})
way={}
for _=1,8*2+32 do
  run(game,1)
  if game.events.thread then break end
  if way[#way]~=o[1].dir then way[#way+1]=o[1].dir end
end
T.eq(table.concat(way," "),"right up down up down right","up and down, twice, after two steps")

-- Two people never share a tile, and the player's is taken.
game,o=session(5,4,"down",{{movement=3,x=3,z=3,rx=-1,rz=-1},{movement=3,x=7,z=3,rx=-1,rz=-1},{movement=3,x=5,z=2,rx=-1,rz=-1}},math.random)
math.randomseed(11)
local clash
local ways={"up","down","left","right"}
for i=1,30*300 do
  if not game.motion and i%5==0 then game:walk(ways[math.random(4)]) end
  run(game,1)
  local used={[game.player.x..","..game.player.z]=true}
  if game.motion then used[game.motion.dest.x..","..game.motion.dest.z]=true end
  for _,a in ipairs(o) do
    if used[at(a)] or a.from and used[at(a.from)] then clash=true end
    used[at(a)]=true
    if a.from then used[at(a.from)]=true end
  end
end
T.check(not clash,"everybody has a tile of their own")

local rom=os.getenv("HEARTGOLD_ROM")
if not rom then return T.finish() end
local file=assert(io.open(rom,"rb"))
local cart=require("src.import.gen4.Cart").open(file:read("*a"))
file:close()

-- Everybody on every open map for some minutes, with nobody to stop them.
Wander.random=math.random
math.randomseed(5)
local walkers,moved,stray,shared,far,door,trigger=0,0,0,0,0,0,0
local where={}
local function bad(map,a) where[#where+1]=map..":"..a.id.."@"..at(a);return 1 end
for map in pairs(Maps) do if type(map)=="number" and Maps[map].events then
  local world=World.new(cart)
  local p={map=map,x=-9,z=-9,flags={},vars={},trainers={},taken={},fieldVersion=2}
  world:setPlayer(p)
  local ev=Events.new({cart=cart})
  local g={player=p,world=world,time=0,events={spotted=noop,sight=noop}}
  local list,crowd={},world:objects(map)
  for _,a in ipairs(crowd) do
    if a.movement>=3 and a.movement<=5 or a.movement>=20 and a.movement<=44 then list[#list+1]=a end
  end
  if list[1] then
    local data=ev:mapData(map)
    local went={}
    for _=1,30*120 do
      Wander.update(g,1/30)
      local used={}
      for _,a in ipairs(crowd) do
        -- Some people stand on one tile from the start, in place of each other.
        if a.walk then used[at(a)]=(used[at(a)] or 0)+1 end
      end
      for _,a in ipairs(list) do if a.walk then
        went[a]=went[a] or a.from~=nil
        local h=a.home
        if h.rangeX~=-1 and math.abs(a.x-h.x)>h.rangeX or h.rangeZ~=-1 and math.abs(a.z-h.z)>h.rangeZ then far=far+bad(map,a) end
        if used[at(a)]>1 then shared=shared+bad(map,a) end
        if (world:tile(map,a.x,a.z) or 0x8000)>=0x8000 or world:cell(map,a.x,a.z).map~=map then stray=stray+bad(map,a) end
        for _,w in ipairs(world.events[map].warps) do if w.x==a.x and w.z==a.z then door=door+bad(map,a) end end
        for _,t in ipairs(data.tiles) do
          if a.x>=t.x and a.x<t.x2 and a.z>=t.z and a.z<t.z2 then trigger=trigger+bad(map,a) end
        end
      end end
    end
    walkers=walkers+#list
    for _ in pairs(went) do moved=moved+1 end
  end
end end
T.check(walkers>50 and moved>40,"people walk on the open maps ("..walkers..", "..moved.." of them leave their tile)")
T.eq(far,0,"in their range")
T.eq(stray,0,"on open ground of their own map")
T.eq(shared,0,"with a tile each")
T.eq(door,0,"never in a doorway")
T.eq(trigger,0,"never where a scene begins")
if where[1] then print(table.concat(where," ",1,math.min(20,#where))) end

-- Whoever can stand before a dead end has another way to go, so the player is
-- never shut in. Water and doors count as no way out here.
local shut={}
for map in pairs(Maps) do if type(map)=="number" and Maps[map].events then
  local world=World.new(cart)
  world:setPlayer({map=map,x=-9,z=-9,flags={},vars={},trainers={},taken={},fieldVersion=2})
  for _,a in ipairs(world:objects(map)) do
    local kinds=({[3]={"up","down","left","right"},[4]={"up","down"},[5]={"left","right"}})[a.movement]
    if kinds then
      local reach,queue={[at(a)]=true},{{x=a.x,z=a.z,floor=a.floor}}
      local h=a.home
      a.hidden=true
      for _,t in ipairs(queue) do for _,dir in ipairs(kinds) do
        local x,z=t.x+delta[dir][1],t.z+delta[dir][2]
        local inside=(h.rangeX==-1 or math.abs(x-h.x)<=h.rangeX) and (h.rangeZ==-1 or math.abs(z-h.z)<=h.rangeZ)
        if inside and not reach[x..","..z] then
          local no,floor=world:barred(map,t,dir)
          if not no then reach[x..","..z]=true;queue[#queue+1]={x=x,z=z,floor=floor} end
        end
      end end
      if queue[2] then for _,t in ipairs(queue) do for _,d in pairs(delta) do
        local px,pz=t.x+d[1],t.z+d[2]
        if world:canStand(map,px,pz) then
          local out,free
          for _,e in pairs(delta) do
            if (px+e[1]~=t.x or pz+e[2]~=t.z) and world:canStand(map,px+e[1],pz+e[2]) then out=true end
          end
          for _,w in ipairs(world.events[map].warps) do
            if math.abs(w.x-px)+math.abs(w.z-pz)<=1 then out=true end
          end
          for _,dir in ipairs(kinds) do
            local x,z=t.x+delta[dir][1],t.z+delta[dir][2]
            if reach[x..","..z] and (x~=px or z~=pz) then free=true end
          end
          if not out and not free then shut[#shut+1]=map..":"..a.id.."@"..px..","..pz end
        end
      end end end
      a.hidden=nil
    end
  end
end end
T.eq(table.concat(shut," "),"","nobody can shut the player in")
-- The real scenes with a trainer who turns: beside him he hears of nothing, but
-- once spoken to he keeps looking at the player, also after Continue.
do
  local Run=require("tests.gen4.support.field_run")
  local r=Run.new(cart,require("tests.gen4.support.goldenrod_save")(0,155))
  local opposite={up="down",down="up",left="right",right="left"}
  local talked,seen=0,0
  for map in pairs(Maps) do if type(map)=="number" and Maps[map].events and talked<6 then
    for _,o in ipairs(World.new(cart):allObjects(map)) do
      if o.trainer and o.type==1 and o.range>1 and (o.movement==2 or o.movement>=6 and o.movement<=13 or o.movement==18 or o.movement==19)
          and not r.p.trainers[tostring(o.trainer)] then
        local function place(dir,far)
          local x,z=o.x+far*delta[dir][1],o.z+far*delta[dir][2]
          if not r.w:canStand(map,x,z) then return end
          -- He must not begin before he is turned the right way.
          r.p.trainers[tostring(o.trainer)]=true
          r:go(map,x,z,nil)
          r.p.trainers[tostring(o.trainer)]=nil
          r.p.dir=opposite[dir]
          local who=r.w:object(map,o.id)
          return who
        end
        local who=place(opposite[o.dir],1)
        if who then
          who.dir=o.dir
          T.check(not r.ev:spotted(),"trainer "..o.trainer.." has his back to the player")
          r:talk()
          T.check(r.p.trainers[tostring(o.trainer)],"battles when spoken to")
          T.eq(who.dir,opposite[r.p.dir],"looks at the player")
          T.eq(who.movement,14+looking[who.dir],"and no longer turns")
          T.check(r:continue(),"which Continue keeps")
          r.p.trainers[tostring(o.trainer)]=nil
          talked=talked+1
        end
        local way
        for dir,d in pairs(delta) do
          if r.w:canStand(map,o.x+d[1],o.z+d[2]) and place(dir,2) then way=dir;break end
        end
        if way then
          who=r.w:object(map,o.id)
          who.dir=way
          T.check(r.ev:sight(),"trainer "..o.trainer.." sees the player")
          r:drain()
          T.check(math.abs(who.x-r.p.x)+math.abs(who.z-r.p.z)==1 and (who.movement==0 or who.movement>=14 and who.movement<=17),
            "and stays where he walked to")
          local x,z=who.x,who.z
          for _=1,200 do Wander.update(r.game,1/30) end
          T.check(who.x==x and who.z==z and not who.walk,"for the rest of the visit")
          r.p.trainers[tostring(o.trainer)]=nil
          seen=seen+1
        end
      end
    end
  end end
  T.check(talked>2 and seen>2,"some trainers turn round ("..talked..", "..seen..")")

  -- Saving in the middle of a step, with everybody in Violet City on the move.
  r:go(73,r.p.x,r.p.z)
  local spot
  for _,w in ipairs(r.w.events[73].warps) do
    if r.w:canStand(73,w.x,w.z+1) then spot=w;break end
  end
  r:go(73,spot.x,spot.z+1)
  local tried=0
  for _=1,3000 do
    Wander.update(r.game,1/30)
    local walking
    for _,o in ipairs(r.w:objects(73)) do walking=walking or o.from end
    if walking and tried<20 then
      tried=tried+1
      local save=r:save()
      if save:find("walk",1,true) or not r:continue(save) then break end
    end
  end
  T.eq(tried,20,"people are saved on the tile they were going to")
end
T.finish()
