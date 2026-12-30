-- Waterfalls (19), after Task_Waterfall in player_avatar_actions.c. A fall is
-- one tile deep: the way up ends two tiles north on the water above, the way
-- down two tiles south on the pool.
local Waterfall={}

local fall,ledge,script,move=19,34,10005,127
local offsets={up={0,-1},down={0,1},left={-1,0},right={1,0}}
local splash=1612
-- waterfall_start and waterfall_loop, 14 and 11 in field_move_effects.c: the
-- first one plays once after the two updates it takes to load both.
local first={archive="a/1/3/4",model=14,clips={12,13}}
local loop={archive="a/1/3/4",model=11,clips={9,10}}
local loading,length=2,16
-- Out of 64 parts of the way: the first 32 updates go only up, or only south.
local way,start=64,32

local function kind(world,map,x,z) return (world:tile(map,x,z) or 0)%256 end

-- PLAYER_EVENT_USED_WATERFALL asks for the move alone, never for the Badge.
local function known(p)
  for _,mon in ipairs(p and p.party or {}) do
    for _,id in ipairs(not mon.egg and mon.moves or {}) do
      if id==move then return true end
    end
  end
  return false
end

-- Where a ride up or down ends. Above the falls of Tohjo there is a path
-- behind the water, so the way up takes the highest floor.
local function target(world,p,up)
  local z=p.z+(up and -2 or 2)
  return z,world:height(p.map,p.x,z,up and 0x10000 or 0)
end

-- mon is the Pokémon on the banner, or nil if the water just takes the player
-- down. Returns a task for a script.
function Waterfall.ride(game,mon)
  local Show=require("src.core.game4.field.Show")
  local p,world=game.player,game.world
  -- The script passes on the way the player faces, and only north is up.
  local up=p.dir=="up"
  return Show.start(game,function(show)
    if mon then
      require("src.core.game4.field.CutIn").banner(show,mon)
      game:effect(splash)
      show:wait(1)
    end
    local toZ,toY=target(world,p,up)
    local y,z=world:height(p.map,p.x,p.z,p.y),p.z
    local dy,dz=(toY-y)/way,(toZ-z)/way
    -- Only the picture moves until the end. In between there is no floor.
    function show.position(self,hero,scene)
      hero.z,hero.y=z,y
      return Show.position(self,hero,scene)
    end
    for i=1,start+way do
      show:wait(1)
      if up or i>start then
        y=y+dy
        y=dy>0 and math.min(y,toY) or dy<0 and math.max(y,toY) or toY
      end
      if not up or i>start then
        z=z+dz
        z=dz>0 and math.min(z,toZ) or math.max(z,toZ)
      end
      local age=i-loading
      if age==1 then game:effect(splash) end
      if age>=1 then
        local water=age<length and first or loop
        water.tick=age<length and age or age-length
        water.x,water.y,water.z=p.x*16+8,y,z*16+8
        world.effect=water
      end
    end
    world.effect=nil
    p.z,p.y=toZ,toY
    require("src.core.game4.field.Sound").ambient(game)
  end)
end

function Waterfall.action(world,p)
  if p.travel~="surf" or kind(world,p.map,p.x,p.z)==ledge then return end
  local d=offsets[p.dir]
  if kind(world,p.map,p.x+d[1],p.z+d[2])==fall then return script end
end

-- Whoever swims south over the edge goes down, if somebody knows the move. The
-- way up always takes the A button.
function Waterfall.step(world,at,dir,attr,state)
  if attr%256~=fall or dir~="down" or not (state and state.travel=="surf")
      or not known(world.player) then return end
  local z,y=target(world,at,false)
  return {x=at.x,z=z,y=y,ticks=start+way+1,play=function(game) Waterfall.ride(game) end}
end

-- The command of the script, for ops/FieldMoves.lua.
Waterfall.command={"Waterfall","h",run=function(s,slot)
  local mon=s.p.party[s:get(slot)+1]
  if mon then coroutine.yield("task",Waterfall.ride(s.game,mon)) end
end}

return Waterfall
