local T = require("tests.harness").suite("HeartGold scripted movement")
local Binary = require("src.import.gen5.Binary")
local Movement = require("src.core.game4.field.Movement")

local function actor()
  return {x=4,z=3,dir="right"}
end
local function step(tracks,ticks,audio)
  return Movement.update(tracks,ticks/Movement.rate,audio)
end

T.eq(Movement.rate,30,"field updates per second")
T.eq(Movement.pose(3.9,8,1),0,"normal walk starts with feet together")
T.eq(Movement.pose(4,8,1),1,"first normal stride")
T.eq(Movement.pose(8,16,2),2,"second slow stride")
T.eq(Movement.pose(8,8,1),0,"foot returns to rest")
T.eq(Movement.start(nil,{{0,1}}),nil,"absent actor")
T.raises(function() Movement.read(Binary.reader(string.rep("\0",1024)),0) end,
  "Unterminated","unterminated commands are bounded")

for i,delay in ipairs({1,2,4,8,15,16,32}) do
  local a=actor()
  local tracks={Movement.start(a,{{59+i,1}})}
  T.check(not step(tracks,delay) and a.frame==0 and a.dir=="right","Delay"..delay.." keeps pose")
  T.check(step(tracks,1) and not a.frame,"Delay"..delay.." completes on next update")
end

-- Direction changes have a separate animation sequence. Repeating a
-- command and starting another one in the same direction must agree.
for _,moves in ipairs({{{15,3}},{{15,2},{15,1}},{{15,1},{15,2}}}) do
  local a=actor()
  local tracks={Movement.start(a,moves)}
  for i=1,3 do
    step(tracks,4)
    T.eq(a.frame,i%2==1 and 1 or 2,"foot alternates across same-direction commands")
    T.eq(a.x,3.5+i,"normal step midpoint")
    step(tracks,4)
    T.check(not a.frame or a.frame==0,"returns to standing each step")
  end
  T.check(#tracks==0 and a.x==7 and a.z==3,"end at exact tile")
end

for i,duration in ipairs({32,16,8,4,2}) do
  local a=actor()
  local tracks={Movement.start(a,{{20+4*i,1}})}
  step(tracks,math.min(8,duration/2))
  T.check(a.dir=="up" and a.x==4 and a.z==3 and a.frame==1,"animated in-place step at speed "..i)
  T.check(step(tracks,duration+1-math.min(8,duration/2)) and not a.frame,"on-spot duration "..i)
  tracks={Movement.start(a,{{4*i,1}})}
  step(tracks,duration/2)
  T.eq(a.z,2.5,"walk speed "..i)
  T.check(step(tracks,duration/2) and a.z==2,"walk length "..i)
end

local a=actor()
local tracks={Movement.start(a,{{71,1},{78,1},{72,1},{12,1}})}
step(tracks,3)
T.check(a.dir=="right" and a.x==4-5/16,"locked walk faces backward and uses nonuniform offsets")
step(tracks,5)
T.check(a.dir=="up" and a.x==3,"locked facing released")
T.check(step(tracks,8) and a.z==2,"resumes forward walking")

tracks={Movement.start(a,{{69,1},{73,1},{89,1},{74,1},{70,1},{89,1}})}
step(tracks,4)
T.check(a.hidden and a.dir=="down" and a.z==2.5 and a.frame==0,"hidden actor advances with animation paused")
step(tracks,6)
T.check(not a.hidden and a.z==3.5 and a.frame==1,"visible actor resumes running")
T.check(step(tracks,2) and a.z==4,"run ends at four ticks")
a=actor()
tracks={Movement.start(a,{{83,1}})}
step(tracks,1)
T.eq(a.x,4+5/16,"three-tick walk first displacement")
step(tracks,1)
T.eq(a.x,4+11/16,"three-tick walk second displacement")
T.check(step(tracks,1) and a.x==5,"three-tick walk avoids drift")

local sounds={}
local audio={effect=function(_,id) sounds[#sounds+1]=id end}
a=actor()
a.z=2
tracks={Movement.start(a,{{75,1},{57,1},{49,1}})}
step(tracks,10,audio)
T.check(a.emote==9 and a.frame==0,"emote does not walk")
step(tracks,33,audio)
T.check(not a.emote and a.jump==12 and a.z==2.75,"two-tile jump arc")
step(tracks,10,audio)
T.check(a.z==4 and a.jump==0,"jump lands before next command")
T.check(step(tracks,8,audio) and not a.jump and a.z==4,"in-place jump does not drift")
T.same(sounds,{1501,1546,1606,1546,1606},"one sound at each transition")
tracks={Movement.start(a,{{100,1}})}
step(tracks,7)
T.eq(a.frame,3,"nurse bow")
step(tracks,1)
T.check(a.frame==0 and a.dir=="down","nurse faces patient again")
T.check(step(tracks,2) and not a.frame,"nurse bow ends")

local path=os.getenv("HEARTGOLD_ROM")
if path and path~="" then
  local file=assert(io.open(path,"rb"))
  local cart=require("src.import.gen4.Cart").open(file:read("*a"))
  file:close()
  local world=require("src.core.game4.World").new(cart)
  local actors=require("src.core.game4.Actors").new(cart)
  local bank=Binary.reader(cart:member("a/0/1/2",845))
  local mom=world:object(63,0)
  local player={x=3,z=3,dir="left"}
  local function movement(a,offset) return Movement.start(a,Movement.read(bank,offset)) end
  -- Read the actual blocks at T20R0201's four ApplyMovement targets.
  tracks={movement(player,0xA4),movement(mom,0xB0)}
  step(tracks,4)
  T.check(mom.frame==1 and mom.dir=="up" and player.dir=="left","Mom turns before the hero")
  step(tracks,5)
  T.check(#tracks==1 and not mom.frame and player.dir=="down" and player.frame==1,
    "hero animates in place as Mom finishes")
  T.check(step(tracks,5) and player.x==3 and player.z==3 and not player.frame,"both turn tracks joined")
  tracks={movement(mom,0xB8)}
  local feet={}
  for i=1,6 do
    step(tracks,4)
    feet[i]=mom.frame
    local idle=actors:frame(mom.sprite,mom.dir,0)
    local stride=actors:frame(mom.sprite,mom.dir,mom.frame)
    T.check(stride.rgba~=idle.rgba,"Mom's actual stride differs from idle on tile "..i)
    step(tracks,4)
  end
  T.same(feet,{2,1,1,2,1,1},"same facing keeps phase, new facing resets")
  T.check(#tracks==0 and mom.x==player.x and mom.z==player.z+1 and mom.dir=="up","Mom stops in front of hero")
  tracks={movement(mom,0xC8)}
  for _=1,130 do Movement.update(tracks,1/60) end
  T.check(#tracks==1 and mom.x==6 and mom.z==7 and mom.dir=="up","final turn at 60 Hz")
  T.check(step(tracks,1) and not mom.frame,"return trip takes 66 field ticks")
end
-- A partner that mirrors the player makes the same moves from its own tile,
-- looks where it goes although the player is locked, and stays for turns.
do
  local p,f=actor(),{x=4,z=4,dir="up"}
  Movement.follow(p,f,true)
  local moves={{3,1},{71,1},{58,1},{72,1},{64,1},{12,2},{90,1}}
  local list={Movement.start(p,moves)}
  step(list,2)
  step(list,8)
  T.check(p.dir=="right" and f.dir=="left" and f.turned and f.moving,"only the player keeps facing")
  T.check(p.x==3 and f.x==3 and f.z==4 and f.jump==p.jump and f.jump>0,"the same leap at the same time")
  step(list,8)
  T.check(p.x==2 and f.x==2 and not f.moving and not f.frame and not f.jump,"it lands as well")
  step(list,17+1)
  T.check(p.x==2 and f.x==2,"nobody moves during a wait")
  repeat until step(list,1)
  T.check(p.x==1 and p.z==1 and f.x==1 and f.z==2,"every step is copied")
  Movement.follow(p,nil)
  list={Movement.start(p,{{12,1}})}
  step(list,8)
  T.check(p.z==0 and f.z==2,"until it follows again")
end

T.finish()
