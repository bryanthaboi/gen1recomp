-- The partner's Ball (field_follow_mon_ball.c): in before the Bicycle, before a
-- door to where it can't walk and for scripts, out again with the next step.
local T=require("tests.harness").suite("HeartGold partner's Ball")
local rom=os.getenv("HEARTGOLD_ROM")
if not rom then T.finish();return end
local file=assert(io.open(rom,"rb"))
local cart=require("src.import.gen4.Cart").open(file:read("*a"))
file:close()
local Game=require("src.core.Game4")
local Ball=require("src.core.game4.field.PartnerBall")
local Commands=require("src.core.game4.field.Commands")
local Follower=require("src.core.game4.field.Follower")
local Profile=require("src.core.game4.Profile")
local Travel=require("src.core.game4.field.Travel")
local World=require("src.core.game4.World")
local function noop() end
local tick=1/30

local function open(map,x,z,dir,species,level)
  local p=Profile.new(0,"Ethan")
  p.party={{species=species or 155,level=level or 20,moves={33,43},isStarter=true}}
  p.box,p.starter,p.repel={},155,250
  p.map,p.x,p.z,p.dir=map,x,z,dir
  Profile.prepare(p)
  local game=Game.new()
  game.input:init(true)
  game.audio={cry=noop,update=noop,ambient=noop,stopEffect=noop,play=noop,effect=noop}
  game.scene={lifting=noop,update=noop,height=function() return 0 end,world={player=p}}
  game.cart,game.world=cart,World.new(cart,function() return 100 end)
  game.dialogue=require("src.core.game4.Dialogue").new(cart)
  game.font=require("src.core.game4.Font").new(cart)
  game.hud=require("src.core.game4.Hud").new(cart,game.font)
  game.player=p
  game:place()
  for _=1,15 do game:update(tick) end
  assert(not game.events.thread and not game.dialog,"the map opened with a scene")
  return game,p
end
local function finish(game) for _=1,400 do if not game.motion then return end game:update(tick) end error("still moving") end
local function step(game,dir) game:walk(dir);assert(game.motion,"no way "..dir);finish(game) end
-- Out into view, or out of the Ball.
local game,p=open(73,471,275,"down")
T.eq(game.follower,nil,"it is not to be seen before the first step")
game:walk("down")
local cast=game:cast()
T.check(cast[2] and cast[2].x==471 and cast[2].z==275 and not cast[2].hidden,"it appears where the first step began")
game:update(tick);game:update(tick)
cast=game:cast()
T.check(cast[2].z==275 and cast[2].frame==0 and cast[1].z>275,"and waits there for that step")
finish(game)
T.eq(game.world.ball,nil,"without a Ball")
step(game,"down")
T.eq(game.follower.z,276,"then it follows")
p.dir="left"
T.eq(game:cast()[2].dir,"down","it keeps looking the way it walked")

-- The Bicycle.
Travel.set(game,"bike")
T.check(not p.travel and game.motion,"the Bicycle waits")
local seen={}
for i=1,40 do
  game:update(tick)
  local a=game:cast()[2]
  local what=Ball.model(game.world,p.map,game.time)
  seen[i]=(a and (a.hidden and "-" or (a.white and "w" or "o")..math.floor(100/(a.scale or 1)+0.5)) or "x")
    ..(what and what.model==0x81 and "B" or "")
  if p.travel then T.eq(i,22,"until it is in");break end
end
T.eq(table.concat(seen," ",1,9),"w100 w200 w300 xB xB xB xB x x","white, smaller, and a Ball in its place")
T.eq(p.travel,"bike","then the ride begins")
Travel.set(game,nil)
T.check(game.release and not p.travel,"it comes out when the player walks again")
game:walk("down")
seen={}
for i=1,40 do
  local a,what=game:cast()[2],Ball.model(game.world,p.map,game.time)
  seen[i]=(a.hidden and "-" or "o")..(what and (what.model==0x81 and "B" or "L"..what.tick) or "")
  if not what then break end
  game:update(tick)
end
T.eq(table.concat(seen," ",1,5),"-B -B -B oL1 oL2","the Ball opens in a light")
T.check(#seen>8 and seen[#seen]=="o","which goes out")
finish(game)
T.eq(game.release,nil,"once only")
local alone=game.world.ball
step(game,"down")
T.check(alone==game.world.ball or game.world.ball==nil,"no second Ball")

-- What scripts do with it. Returns the updates that a command takes.
local function run(op,...)
  local n,args=0,{...}
  local s=setmetatable({p=p,game=game,cart=cart,flush=noop,get=function(_,v) return v end,set=noop},{__index=game.events})
  game.events.id=0
  game.events.thread=coroutine.create(function() Commands.run(s,op,0,unpack(args)) end)
  repeat game:update(tick);n=n+1 until not game.events.thread or n>200
  return n
end
local n=run(600)
T.check(n>=22 and n<=24 and not game.follower and game.tucked,"600 waits for it to go in (got "..n..")")
step(game,"down")
T.eq(game.follower,nil,"and it stays there on the way")
run(606)
T.check(game.release and not game.tucked,"606 lets it out with the next step")
game:walk("down")
T.check(game.follower and game.follower.dir=="down" and game.world.ball.kind=="release","from its Ball, looking south")
finish(game)
for _=1,30 do game:update(tick) end
run(608)
T.check(game.world.ball and game.world.ball.kind=="release" and game.follower,"608 opens a Ball around it")
for _=1,30 do game:update(tick) end
-- From below the player it walks around to the counter.
p.dir="down"
local top,far=0,0
local f=game.follower
T.eq(f.z,p.z-1,"it stands above")
f.x,f.z=p.x,p.z+1
local s=setmetatable({p=p,game=game,cart=cart,flush=noop,get=function(_,v) return v end},{__index=game.events})
game.events.id=0
game.events.thread=coroutine.create(function() Commands.run(s,599,0) end)
local kinds={}
for _=1,120 do
  if not game.events.thread then break end
  game:update(tick)
  top,far=math.max(top,f.jump or 0),math.min(far,f.x-p.x)
  if game.world.ball then kinds[game.world.ball.kind]=true end
end
T.check(top==15 and far==-1 and f.x==p.x and f.z<p.z,"599 leaps from the west side in front of the player")
T.check(kinds.hop and not kinds.recall and not game.follower and game.release,"into its Ball, and out with the next step")
T.eq(run(599),1,"nothing waits for one that is in")

-- Big ones do not fit into houses. It goes in on the step before the door.
local door
for species,wanted in pairs({[155]=false,[208]=true}) do
  game,p=open(73,471,275,"down",species)
  if not door then
    for _,w in ipairs(game.world.events[73].warps) do door=door or game.world:tile(73,w.x,w.z)%256==105 and w end
    assert(door,"no door")
  end
  game,p=open(73,door.x,door.z+2,"up",species)
  step(game,"up")
  game:walk("up")
  local ball,out,updates=false,false,0
  while game.motion and p.map==73 do
    ball=ball or game.world.ball~=nil and game.world.ball.kind=="recall"
    if game.world.ball and game.motion.opacity and game.motion.opacity>0 then out=true end
    game:update(tick);updates=updates+1
  end
  finish(game)
  T.eq(ball,wanted,species.." in its Ball before the door")
  T.check(not out,"before the screen goes dark")
  T.eq(game.follower,nil,"nobody at the door inside")
  T.eq(game.release,nil,"no Ball waits inside")
  for _=1,20 do if not game.events.thread then break end game:update(tick) end
  -- And out again.
  p.dir="down"
  game:walk("down")
  finish(game)
  if p.map==73 then
    T.eq(game.release,wanted or nil,"outside it "..(wanted and "comes out of its Ball" or "is just there"))
    step(game,"down")
    T.check(game.follower~=nil,"behind the player again")
  else T.check(false,"the way out") end
end

-- Down a ledge it takes two hops while the player walks on.
T.eq(Follower.hop({cart=cart,player=p},{species=155},0,8),0,"a hop starts on the ground")
T.eq(Follower.hop({cart=cart,player=p},{species=155},4,8),12,"and is highest in the middle")
T.eq(Follower.hop({cart=cart,player=p},{species=155},2.5,4),12,"faster when running")
T.finish()
