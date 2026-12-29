-- The hooks for ground with rules of its own (field/tiles), with made-up rules
-- on a small map, so that every later module can count on them.
local T=require("tests.harness").suite("HeartGold tile rules")
love=require("tests.love_stub")
local Game=require("src.core.Game4")
local Input=require("src.core.Input")
local Profile=require("src.core.game4.Profile")
local World=require("src.core.game4.World")
local Route=require("src.core.game4.field.Route")
local Tiles=require("src.core.game4.field.tiles.Index")
local Wander=require("src.core.game4.field.Wander")
local function noop() end

T.eq(#Tiles,11,"eleven kinds of ground")
-- Only made-up rules count here. The real ones have tests of their own.
for _,tile in ipairs(Tiles) do
  for _,hook in ipairs({"step","bump","arrive","action","enter"}) do tile[hook]=nil end
end

-- # wall, i ice, w a tile that a rule looks after.
local grid={
  "############",
  "#..........#",
  "#..iiiii#..#",
  "#..........#",
  "#..iiii....#",
  "#....w.....#",
  "############",
}
local kinds={["."]=0,["#"]=0x8000,i=32,w=19}
local function u16(n) return string.char(n%256,math.floor(n/256)) end
local land={u16(2048),u16(0),string.rep("\0",16)}
for z=0,31 do for x=0,31 do
  land[#land+1]=u16(kinds[(grid[z+1] or ""):sub(x+1,x+1)] or 0x8000)
end end
land[#land+1]="BDHC"..string.rep("\0",12)
land=table.concat(land)
local room=64
local cart={member=function(_,path)
  if path=="a/0/4/1" then return string.char(1,1,0,0,0,0,0) end
  if path=="a/0/6/5" then return land end
  if path=="a/0/3/2" then return string.rep("\0",16) end
  if path=="a/1/4/1" then return "\0\0\0\0" end
  error("unexpected archive")
end}
local heard
local function session(x,z,dir)
  local game=Game.new()
  Input:init(true)
  heard={}
  game.audio={effect=function(_,id) heard[#heard+1]=id end,advance=noop,play=noop}
  game.scene={lifting=noop,update=noop}
  local p=Profile.new(0,"Ethan")
  p.map,p.x,p.z,p.y,p.dir=room,x,z,0,dir
  p.party,p.box,p.starter={{species=155,level=20,hp=50,maxHp=50,friendship=70,moves={33,43},isStarter=true}},{},155
  Profile.prepare(p)
  game.player=p
  game.cart=cart
  game.world=World.new(cart)
  game.world:setPlayer(p)
  game.events={update=noop,step=noop,mapData=function() return {tiles={},background={}} end}
  return game
end
local function run(game,limit)
  local n=0
  while game.motion and n<(limit or 400) do n=n+1;game:step(1/30) end
  return n
end
local function at(game) return game.player.x..","..game.player.z end
local function with(module,hooks,body)
  for k,v in pairs(hooks) do module[k]=v end
  body()
  for k in pairs(hooks) do module[k]=nil end
end
local ice,boulder,falls=Tiles[1],Tiles[3],Tiles[5]
local function onIce(game,dest) return game.world:tile(dest.map,dest.x,dest.z)%256==32 end

-- step: a rule comes before the ordinary ones.
local game=session(5,4,"down")
T.eq(game.world:step(room,5,4,"down",true),nil,"a waterfall is solid without a rule")
local seen
with(falls,{step=function(world,p,dir,attr,state)
  if attr%256~=19 then return end
  seen={p=p,dir=dir,state=state,world=world}
  if p.flags.closed then return false,"tide" end
  return {x=p.x,z=p.z+1,ticks=12}
end},function()
  local state={y=0}
  local dest=game.world:step(room,5,4,"down",true,nil,state)
  T.eq(dest.map..":"..dest.x..","..dest.z..dest.dir,room..":5,5down","the rule says where it leads")
  T.check(dest.y==0 and not dest.warp and dest.ruled,"and the rest is filled in")
  T.check(seen.p.x==5 and seen.p.z==4 and seen.p.map==room and seen.dir=="down" and seen.state==state,"it knows the place")
  T.check(seen.p.name=="Ethan" and seen.p.party==game.player.party,"and the player")
  game.player.travel="surf"
  game.world:step(room,5,4,"down",true,nil,{y=3})
  T.check(seen.p.travel==nil and seen.p.y==3,"but how to get about comes from the state")
  game.player.travel=nil
  game.player.flags.closed=true
  local shut,why=game.world:step(room,5,4,"down",true)
  T.check(shut==nil and why=="tide","or that it is shut")
  game.player.flags.closed=nil
  game:walk("down")
  T.eq(run(game),12,"it may set the time for the step")
  T.eq(at(game),"5,5","and the player gets there")
end)

-- arrive: the ground carries the player on.
local calls=0
local slide={arrive=function(g,dest)
  if onIce(g,dest) then
    calls=calls+1
    return dest.dir,{ticks=4,pose=function(hero,t) hero.dir=t<2 and "left" or "right" end}
  end
end}
with(ice,slide,function()
  game=session(2,4,"right")
  game.route={}
  game:walk("right")
  Input:keypressed("x")
  local frames,turned={},nil
  for _=1,8+4*4 do
    game:step(1/30)
    if game.motion and game.motion.how then
      local hero=game:cast()[1]
      frames[hero.frame],turned=true,turned or hero.dir=="left"
    end
  end
  T.eq(at(game),"7,4","slides to the end of the ice, four updates a tile")
  T.check(not frames[1] and frames[0] and turned,"without walking, looking as the rule says")
  T.check(not game.motion and not game.route and calls==4,"and stands there")
  Input:keyreleased("x")

  -- Against the wall.
  game=session(2,2,"right")
  game:walk("right");run(game)
  T.eq(at(game),"7,2","stops at the wall")
  local bumps=0
  for _,id in ipairs(heard) do if id=="bump" then bumps=bumps+1 end end
  T.eq(bumps,0,"without a bump")

  -- A scene on the way.
  game=session(2,4,"right")
  local scenes=0
  game.events.step=function(self)
    if game.player.x==4 and scenes==0 then scenes,self.thread=1,true;return true end
  end
  game:walk("right");run(game)
  for _=1,5 do game:step(1/30) end
  T.eq(at(game),"4,4","a scene stops the slide")
  game.events.thread=nil
  game:step(1/30)
  T.check(game.motion~=nil,"which goes on afterwards")
  run(game)
  T.eq(at(game),"7,4","to the end")

  -- Somebody in the way of a slide.
  game=session(2,4,"right")
  local block={id=0,x=6,z=4,floor=0,flag=0,sprite=406}
  game.world:allObjects(room)[1]=block
  local pushed
  with(boulder,{bump=function(g,o,dir) pushed={g,o,dir};return true end},function()
    game:walk("right");run(game)
  end)
  T.eq(at(game),"5,4","ice blocks stop the player")
  T.check(pushed and pushed[1]==game and pushed[2]==block and pushed[3]=="right","and can be pushed")
end)

-- bump: an object in the way of a step.
game=session(1,1,"right")
local rock={id=3,x=2,z=1,floor=0,flag=0,sprite=84}
game.world:allObjects(room)[1]=rock
local _,why,other=game.world:step(room,1,1,"right",true)
T.check(why=="object" and other==rock,"a step names who is in the way")
game:walk("right")
T.eq(heard[1],"bump","a rock is a wall")
heard,game.bumpUntil={},nil
local answer=true
with(boulder,{bump=function(g,o,dir) if answer then o.x=o.x+1 end;return answer end},function()
  game:walk("right")
  T.check(rock.x==3 and not heard[1],"until a rule moves it")
  answer=nil
  game.player.x=2
  game:walk("right")
  T.eq(heard[1],"bump","or doesn't")
end)

-- action and enter, which Events asks.
T.eq(Tiles.action(game.world,game.player),nil,"no field moves")
with(falls,{action=function() return 10005 end,enter=function(_,via) seen=via end},function()
  with(ice,{enter=function() calls="ice" end},function()
    T.eq(Tiles.action(game.world,game.player),10005,"a rule has a script")
    Tiles.enter(game,"warp")
    T.check(seen=="warp" and calls=="ice","every rule hears of a new map")
  end)
end)

-- A tap walks up to the ice, not onto it, and the next one slides off.
local function plan(from,x,z)
  game=session(from[1],from[2],"right")
  return Route.plan(game,{map=room,x=from[1],z=from[2],y=0},{map=room,x=x,z=z})
end
local way=plan({1,4},5,4)
local last=way.nodes[#way.nodes]
T.check(way.short and game.world:tile(room,last.x,last.z)==0,"stops before the ice")
way=plan({2,3},2,1)
T.check(not way.short,"other ways stay open")
way=plan({4,1},4,3)
T.check(not way.short,"and lead round it")
for _,n in ipairs(way.nodes) do T.check(game.world:tile(room,n.x,n.z)%256~=32,"dry at "..n.x..","..n.z) end
game=session(2,4,"up")
game.scene=setmetatable({world=game.world,lifting=noop,
  view={x=40,y=0,z=72,ground=0,near=1,sin=1,cos=0,inv=0,scale=2,tall=1}},require("src.core.game4.Scene"))
local pick=Route.pick
Route.pick=function() return {map=room,x=3,z=4} end
Route.tap(game,0,0)
Route.pick=pick
T.check(game.motion and game.motion.dest.x==3 and not game.route,"a tap on the ice beside the player steps onto it")

-- People who move by themselves do so only while the player may.
game=session(1,1,"right")
local moved=0
local update=Wander.update
Wander.update=function() moved=moved+1 end
game:step(1/30);T.eq(moved,1,"once a field update")
game:walk("right");game:step(1/30);T.eq(moved,2,"also while the player walks")
run(game)
moved=0
game.dialog,game.textTime="Hi",0;game:step(1/30)
game.dialog=nil
game.events.thread=true;game:step(1/30);game.events.thread=nil
game.motion={update=noop};game:step(1/30);game.motion=nil
T.eq(moved,0,"but not during talk, scenes and warps")
Wander.update=update
T.finish()
