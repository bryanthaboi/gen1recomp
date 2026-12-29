-- The player's height through Game4's own steps, doors and saves. Goldenrod
-- Gym has the first bridge that can be crossed and walked under.
local T=require("tests.harness").suite("HeartGold player height")
local rom=os.getenv("HEARTGOLD_ROM")
if not rom then T.finish();return end
local file=assert(io.open(rom,"rb"))
local cart=require("src.import.gen4.Cart").open(file:read("*a"))
file:close()
local Game=require("src.core.Game4")
local Profile=require("src.core.game4.Profile")
local SaveCheck=require("src.core.game4.SaveCheck")
local Encoder=require("src.core.SaveSerializer")
local World=require("src.core.game4.World")
local route=loadfile("tests/gen4/world_test.lua")("tests.gen4.world_test")
local function noop() end
local GYM=137

local function open(p)
  local game=Game.new()
  game.input:init(true)
  game.audio={play=noop,cry=noop,update=noop,effect=noop,ambient=noop,stopEffect=noop}
  game.scene={lifting=noop,update=noop,height=function() return 0 end,world={player=p}}
  game.cart,game.world,game.strict=cart,World.new(cart,function() return 100 end),true
  game.dialogue=require("src.core.game4.Dialogue").new(cart)
  game.font=require("src.core.game4.Font").new(cart)
  game.hud=require("src.core.game4.Hud").new(cart,game.font)
  game.player=p
  game:place()
  return game
end
local function finish(game)
  for _=1,400 do
    if not game.motion and not game.events.thread then return end
    game:update(1/30)
  end
  error("The step never ended")
end
-- Plays the way to a tile with real steps. y picks the floor.
local function walk(game,x,z,y)
  local p=game.player
  for _,dir in ipairs(route(game.world,{map=p.map,x=p.x,z=p.z,y=p.y,liftUp=p.liftUp},
      {map=p.map,x=x,z=z,y=y},p.starter)) do
    game:walk(dir)
    assert(game.motion,"blocked at "..p.x..","..p.z.." "..dir)
    finish(game)
  end
  T.check(p.x==x and p.z==z and p.y==y,("reached %d,%d at height %s, not %s"):format(x,z,tostring(y),tostring(p.y)))
end
-- Saves, checks the file like Continue does, and opens it again.
local function continue(game,label)
  local p=game.player
  p.actors=game.world:snapshot(p.map)
  T.check(SaveCheck.check(cart,p,game.world),label..": can be saved")
  local saved=Encoder.decode(Encoder.encode(p))
  p.actors=nil
  T.eq(Profile.refusal(game.world,saved),nil,label..": Continue accepts it")
  local again=open(saved)
  T.eq(saved.y,p.y,label..": Continue keeps the height")
  return again
end

-- The directions Continue leaves open, with the height each one leads to.
local function ways(game)
  local p,list=game.player,{}
  for _,dir in ipairs({"up","down","left","right"}) do
    local step=game.world:step(p.map,p.x,p.z,dir,true,nil,{y=p.y})
    if step then list[#list+1]=dir.."@"..math.floor(step.y+0.5) end
  end
  return table.concat(list," ")
end

local p=Profile.new(0,"Ethan")
p.party={{species=155,level=20,moves={33,43},isStarter=true}}
p.box,p.starter={},155
p.map,p.x,p.z,p.dir=GYM,6,24,"up"
p.trainers={["71"]=true,["22"]=true,["5"]=true,["70"]=true}
local game=open(p)
T.eq(p.y,nil,"nothing is added when the adventure opens")

-- Under the bridge, then over the same tile.
walk(game,13,10,0)
T.eq(game:cast()[1].floor,0,"drawn under the bridge")
game=continue(game,"under the bridge");p=game.player
T.eq(ways(game),"up@0 down@0","Continue under the bridge goes on along the path")
walk(game,13,10,52)
T.eq(game:cast()[1].floor,52,"drawn on the bridge")
T.eq(game.follower.y,game:cast()[2].floor,"the partner has a floor of its own")
game=continue(game,"on the bridge");p=game.player
T.eq(ways(game),"left@52 right@52","Continue on the bridge goes on across it")
local ahead
for _,dir in ipairs({"up","down","left","right"}) do
  local step=game.world:step(p.map,p.x,p.z,dir,true,nil,{y=p.y})
  if step and not ahead then ahead=dir;T.check(step.y>30,"the way on from the bridge stays up: "..step.y) end
end
local before=p.y
game:walk(ahead)
local dest=game.motion.dest
game:update(game.motion.duration/2)
T.check(math.abs(game:cast()[1].floor-(before+dest.y)/2)<4,"the height changes along the step")
finish(game)
T.eq(p.y,dest.y,"the step ends at the height of its tile")

-- A bad height is dropped, but a floor that isn't there is a missing place.
walk(game,13,10,52)
for _,bad in ipairs({"52",true,math.huge,0/0,{}}) do
  local kept=p.y
  p.y=bad
  T.eq(Profile.refusal(game.world,p),nil,"a height of "..tostring(bad).." doesn't lose the save")
  Profile.prepare(p)
  T.eq(p.y,nil,"and is dropped")
  p.y=kept
end
p.y=26
T.eq(Profile.refusal(game.world,p),"place","no floor halfway up")
p.y=52

-- Doors bring the height of the other side along. Other ways out start anew.
for _,o in ipairs(game.world:allObjects(76)) do if o.flag~=0 then p.flags[tostring(o.flag)]=true end end
game=continue(game,"before leaving");p=game.player
walk(game,6,24,0)
for _=1,2 do if p.map==GYM then game:walk("down");finish(game) end end
T.check(p.map~=GYM,"left the Gym")
T.eq(p.y,game.world:height(p.map,p.x,p.z),"the height outside")
continue(game,"outside")
p.y=99
p.spawn=nil
game.dialog=nil
game:whiteOut()
while game.pc do game.pc:action("z");game.pc:update(1) end
T.eq(p.y,nil,"a blackout forgets the height")

-- Violet Gym has its moving floor instead.
p=Profile.new(0,"Ethan")
p.party={{species=155,level=20,moves={33,43},isStarter=true}}
p.box,p.starter,p.towerCleared={},155,true
p.map,p.x,p.z,p.y,p.dir=135,15,24,16,"up"
game=open(p)
for _,dir in ipairs({"up","down","left","right"}) do
  if not game.motion then
    game:walk(dir)
    if game.motion and not game.motion.dest.warp then finish(game);break end
  end
end
T.check(p.map==135 and p.y==nil,"no height in Violet Gym")
T.finish()
