-- The Bicycle and Surf, after player_avatar_movement.c, player_avatar_actions.c
-- and field_use_item.c. p.travel is "bike" while riding, "surf" on the water
-- and absent on foot. p.song is the tune the Bicycle plays instead of the map's
-- own. Both are saved. game.bike holds the speed and the pedals, which start
-- again after every stop.
local Maps = require("src.core.game4.Maps")
local Actors = require("src.core.game4.Actors")
local Forms = require("src.core.game4.Forms")
local BugContest = require("src.core.game4.field.BugContest")
local Movement = require("src.core.game4.field.Movement")
local Phone = require("src.core.game4.field.Phone")
local Roster = require("src.core.game4.battle.Roster")
local Sound = require("src.core.game4.field.Sound")
local DSHooks = require("src.mods.DSHooks")
local DSWorld = require("src.mods.DSWorld")
local Cycling = require("src.core.game4.field.tiles.Cycling")
local Travel = {item=450, song=1013}

-- Field updates per tile at each speed (PlayerAvatar_GetBikeMovement).
local paces = {[0]=6,4,3,2}
local fastest = 3
-- From this speed on the bike rolls on after the direction is let go.
local rolling = 2
-- The Bike Shop calls after this many tiles (field_control.c), once.
local callAfter, shopCall, called = 1024, 2, "2436"
-- Surf: SEQ_GS_NAMINORI, the move, the Fog Badge and the Water type.
local waves, surf, fog, water = 1014, 57, "3", 11
-- FLAG_UNK_99A, set in Cerulean Gym (814): its music goes on while surfing.
local quiet = "2458"
local facing = {up=0,down=1,left=2,right=3}

function Travel.riding(p) return p.travel=="bike" end

-- PLAYER_STATE_* for the scripts: 0 on foot, 1 on the Bicycle, 2 on the water.
function Travel.state(p) return p.travel=="surf" and 2 or Travel.riding(p) and 1 or 0 end

local function allowed(map)
  local row=Maps[map]
  return row~=nil and row.bicycle==true
end

-- SPRITE_CYCLEHERO, SPRITE_SWIMHERO and those of the heroine.
function Travel.sprite(p)
  if p.travel=="surf" then return p.sprite==Actors.female and 179 or 178 end
  if not Travel.riding(p) then return p.sprite end
  return p.sprite==Actors.female and 98 or 21
end

-- What the Bag says when the Bicycle can't be used here (bank and message),
-- or nil. The flags: someone walks along, and the Rocket disguise. On Cycling
-- Road nobody gets off, see ops/Celadon.lua.
function Travel.refusal(game)
  local p=game.player
  if p.flags["2401"] then return 10,118 end
  if p.flags["2409"] then return 10,119 end
  if game.bikeLocked then return 10,57 end
  local tile=(game.world:tile(p.map,p.x,p.z) or 0)%256
  -- Very tall grass and mud.
  if p.travel=="surf" or tile==3 or tile==164 or not allowed(p.map) then return 40,37 end
end

-- With keep the radio plays on instead.
function Travel.music(game,keep,ticks,fadeIn)
  local p,audio=game.player,game.audio
  audio.override=p.travel=="surf" and not p.flags[quiet] and waves or p.song or BugContest.song(p)
  if keep and audio.radio then return end
  if ticks and audio.change then audio:change(p.map,ticks,fadeIn)
  else audio:play(p.map) end
end

-- Gets on ("bike") or off (nil). The partner waits in its Ball and comes out
-- again with the first step on foot.
function Travel.set(game,kind)
  local p=game.player
  if p.travel==kind then return end
  local function go()
    p.travel,p.song=kind,kind and not game.audio.radio and Travel.song or nil
    game.bike=nil
    if kind and game.effect then game:effect(1559) end
    Travel.music(game,true,60)
  end
  local ball=require("src.core.game4.field.PartnerBall")
  if kind and not (game.events and game.events.thread) then
    game.release=nil
    return ball.mount(game,go)
  end
  ball.stow(game)
  if not kind then game.release,game.comeOut=true,p.dir end
  go()
end

-- Another map has music of its own, also for someone who rides on. Water goes
-- on over the edge of a map, but every warp ends on foot. Strength (0x962) ends
-- at both, and Flash and Defog (0x973, 0x974) by a warp out of the caves
-- (field_warp_state.c, which also clears 0x972 at every warp).
function Travel.enter(p,warp)
  p.song=nil
  p.flags["2402"],p.flags[quiet],p.flute=nil,nil,nil
  if warp then
    p.flags["2418"]=nil
    local row=Maps[p.map]
    if not (row and row.kind==3) then p.flags["2419"],p.flags["2420"]=nil,nil end
  end
  if p.travel=="surf" then
    if warp then p.travel=nil end
  elseif not allowed(p.map) then p.travel=nil end
end

-- What a save may hold.
function Travel.prepare(p)
  if p.travel~="surf" and (p.travel~="bike" or not allowed(p.map)) then p.travel=nil end
  if p.travel~="bike" or p.song~=Travel.song then p.song=nil end
  local n=p.bikeSteps
  if type(n)~="number" or n%1~=0 or n<0 or n>callAfter then p.bikeSteps=nil end
end

local function ride(game)
  game.bike=game.bike or {speed=0,phase=0,beat=0}
  return game.bike
end

function Travel.stop(game) game.bike=nil end

-- From a standstill the bike turns before it moves. Returns true if this
-- input was only the turn.
function Travel.turn(game,dir)
  local p,bike=game.player,ride(game)
  if p.dir==dir or bike.moving then return false end
  p.dir=dir
  game.turnGrace=game.time+3/Movement.rate-1e-8
  return true
end

-- Nothing is held: the direction to roll on in, or nil at the end of it.
function Travel.coast(game)
  if Cycling.slope(game) then
    -- Down the slope at full speed, from a standstill as well. Travel.pace
    -- takes one off before the tile.
    if Cycling.free(game) then
      local bike=ride(game)
      bike.speed,bike.moving=fastest+1,true
      return "down"
    end
    game.player.dir="down"
    return Travel.stop(game)
  end
  local bike=game.bike
  if not bike or not bike.moving then return end
  if bike.speed<rolling then return Travel.stop(game) end
  return game.player.dir
end

function Travel.bump(game)
  local bike=ride(game)
  bike.speed,bike.phase,bike.beat,bike.moving=0,0,0,true
end

-- Where the pedals are after some ticks of a step, out of 16 for both feet.
-- They turn 1, 1, 2 per tick, or 2 at the second speed.
function Travel.pedal(step,ticks)
  ticks=math.floor(ticks+1e-6)
  if step.ticks==4 then return step.phase+2*ticks end
  return step.phase+ticks+math.floor((step.beat+ticks)/3)
end

-- The ticks and the pedals for the next tile. Pedalling speeds up after each
-- one, rolling slows down before it and doesn't count as a ridden step.
function Travel.pace(game,coasting)
  local p,bike=game.player,ride(game)
  if coasting then bike.speed=bike.speed-1 end
  local step={ticks=paces[bike.speed],phase=bike.phase,beat=bike.beat}
  bike.moving=true
  bike.phase=Travel.pedal(step,step.ticks)%16
  if step.ticks~=4 then bike.beat=(bike.beat+step.ticks)%3 end
  if coasting then return step end
  bike.speed=math.min(fastest,bike.speed+1)
  p.bikeSteps=math.min(callAfter,(p.bikeSteps or 0)+1)
  if p.bikeSteps==callAfter and not p.flags[called] and not p.calls[tostring(shopCall)] then
    Phone.trigger(game,shopCall)
  end
  return step
end

-- Whether pressing A here asks about Surf. Without the Badge or the move
-- the water has nothing to say.
function Travel.boards(world,p)
  if p.travel=="surf" or not (p.badgeSet and p.badgeSet[fog]) then return false end
  if not world:canSurf(p.map,p.x,p.z,p.dir,p.y) then return false end
  return DSWorld.moveUser(DSHooks.owner(p),surf,function()
    for _,mon in ipairs(p.party) do
      for _,move in ipairs(not mon.egg and mon.moves or {}) do if move==surf then return mon end end
    end
  end)~=nil
end

local function hasType(cart,species,kind)
  local data=cart:member("a/0/0/2",species)
  return data:byte(7)==kind or data:byte(8)==kind
end

-- Task_Surf: the partner hops and calls, or else a banner shows who carries the
-- player. The partner goes back into its Ball, and the player jumps onto the
-- Pokémon waiting on the water (world.mount). slot counts from zero. Returns a task for the script, which is done on the water.
function Travel.board(game,slot)
  local p,world=game.player,game.world
  local dest=world:canSurf(p.map,p.x,p.z,p.dir,p.y)
  local function wait(ticks)
    local left=ticks/Movement.rate
    while left>1e-8 do left=left-coroutine.yield() end
  end
  local function move(actor,moves,each)
    local tracks={Movement.start(actor,moves)}
    repeat
      local done=Movement.update(tracks,coroutine.yield(),game.audio)
      if each then each() end
    until done
  end
  local function play(actor,id,times,each) move(actor,{{id+facing[actor.dir],times}},each) end
  local run=coroutine.wrap(function()
    if not dest then return true end
    if not p.flags[quiet] and not game.audio.radio then
      game.audio.override=waves
      if game.audio.change then game.audio:change(p.map) else game.audio:play(p.map) end
    end
    wait(11)
    local mon,partner=p.party[slot+1],game.follower
    if partner and not p.travel and Roster.first(p)==slot+1 and game:followerVisible() then
      local swims=hasType(game.cart,Forms.index(mon.species,mon.form),water)
      if swims then mon.mood=math.min(127,(mon.mood or 0)+1) end
      play(partner,48,swims and 2 or 1)
      Sound.cry(game,mon)
      while game.audio.cryPlaying and game.audio:cryPlaying() do coroutine.yield() end
      require("src.core.game4.field.PartnerBall").leap(game,wait,move)
    elseif mon then
      local banner=require("src.core.game4.field.Show").start(game,function(show)
        require("src.core.game4.field.CutIn").banner(show,mon)
        show:recall()
      end)
      repeat until banner:update(coroutine.yield())
    end
    game.follower,game.bike=nil,nil
    Movement.follow(p,nil)
    p.travel,p.song=nil,nil
    world.mount={x=dest.x,z=dest.z,dir=p.dir}
    wait(11)
    local x,z,y=p.x,p.z,p.y
    play(p,52,1,y and dest.y and function()
      p.y=y+(dest.y-y)*(math.abs(p.x-x)+math.abs(p.z-z))
    end)
    p.y,p.travel,world.mount=dest.y,"surf",nil
    Travel.music(game,true,60)
    -- The sea east of Cianwood City is Route 41. Once the script has ended the
    -- player arrives there like after any step over the edge of a map.
    if dest.map~=p.map then
      dest.x,dest.z,dest.warp=p.x,p.z,false
      game.motion={dest=dest,elapsed=0,duration=1/Movement.rate,ticks=8}
    end
    return true
  end)
  return {update=function(_,dt) return run(dt) end}
end

-- Task_StopSurfing ends with the player back on land, and turns the radio off.
function Travel.ashore(game)
  game.player.travel,game.world.mount=nil,nil
  Travel.music(game,game.player.flags[quiet],30)
end

return Travel
