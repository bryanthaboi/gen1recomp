-- What the Pokémon behind the player does in a script: changing places before
-- a field move, jumping and growing for a moment.
local Movement=require("src.core.game4.field.Movement")
local Roster=require("src.core.game4.battle.Roster")
local bit=require("bit")
local Companion={}
local index={up=0,down=1,left=2,right=3}

-- There, but not inside the player, as it is after a door.
function Companion.visible(game)
  local f,p=game.follower,game.player
  return f~=nil and not f.hidden and (f.x~=p.x or f.z~=p.z)
end

-- MapObjects_SwapPositions. The first walks into the other's place and turns
-- around, and the other ends up looking where the first did.
function Companion.swap(s,mode)
  local p,f=s.p,s.game.follower
  if not Companion.visible(s.game) or p.x~=f.x and p.z~=f.z then return end
  s:flush()
  -- It must not be pulled along by the player's step.
  local held=Movement.start(p,{{index[p.dir],1}}).state.partner
  Movement.follow(p,nil)
  local one,two=p,f
  if mode==2 then one,two=f,p end
  local dir=one.dir
  local way=one.x==two.x and (one.z>two.z and 0 or 1) or one.x>two.x and 2 or 3
  -- talking keeps it in sight while the two pass each other.
  f.turned,f.talking=true,true
  coroutine.yield("move",{Movement.start(one,{{12+way,1},{bit.bxor(way,1),1}}),
    Movement.start(two,{{12+bit.bxor(way,1),1},{index[dir],1}})})
  f.talking=nil
  Movement.follow(p,held)
  if f.y then f.y=s.game.world:height(p.map,f.x,f.z,f.y) end
end

-- FollowMon_JumpOnSpot. Diglett and Dugtrio stay in the ground.
function Companion.jump(s,count)
  local f=s.game.follower
  local lead=s.p.party[Roster.first(s.p) or 1]
  if not f or not lead or lead.species==50 or lead.species==51 then return end
  s:flush()
  local moves={}
  for _=1,count do
    for _,id in ipairs({73,48+index[f.dir],62,74}) do moves[#moves+1]={id,1} end
  end
  f.turned=true
  coroutine.yield("move",{Movement.start(f,moves)})
end

-- FollowMon_StartGrowAndShrink: half as large again, held for ten updates.
function Companion.grow(s)
  local f=s.game.follower
  if not f then return end
  s:flush()
  local time=0
  coroutine.yield("task",{update=function(_,dt)
    time=time+dt*Movement.rate
    local tick=math.floor(time+1e-6)
    f.scale=tick<30 and 1+math.min(tick,10,30-tick)/20 or nil
    return tick>=30
  end})
end

return Companion
