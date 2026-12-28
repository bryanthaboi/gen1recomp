-- Each ApplyMovement starts a separate track. WaitMovement joins all
-- tracks before the next instruction. The game cannot save mid-track.
-- map_object_movement_commands.c counts field updates, not display
-- refreshes. HeartGold normally waits for two VBlanks per field update.
local Movement = {rate=30}
local dirs = {[0]="up","down","left","right"}
local offsets = {up={0,-1},down={0,1},left={-1,0},right={1,0}}
local delays = {1,2,4,8,15,16,32}
local speeds = {[0]=32,16,8,4,2}
local emotes = {[75]=9,[103]=8}
local jumpHeight = {[0]=4,6,8,10,11,12,12,12,11,10,9,8,6,4,0,0}
-- The legendary beasts bound away in several hops (StartJumpByOffset): tiles
-- east, south and up, the way they face, and field updates.
local leaps = {
  [105]={{0,5,1,"down",15},{4,0,0,"right",12},{0,-5,0,"up",15},{-2,-3,0,"up",9},{-4,-4,1,"left",12}},
  [106]={{2,0,1,"right",6},{-1,5,0,"down",12},{-3,0,0,"left",6},{-3,0,0,"left",9}},
  [107]={{3,-1,1,"right",6},{0,4,0,"down",9},{-4,0,0,"left",12},{0,-4,-1,"up",6},
    {1,-3,1,"up",9},{3,0,0,"right",9},{0,4,0,"down",12}},
  [108]={{2,5,1,"down",9},{1,5,0,"down",12}},
  [110]={{2,4,1,"down",9},{1,5,0,"down",12}},
  -- Suicune springs around the player and away over the sea.
  [111]={{0,2,0,"down",6},{2,0,0,"right",6},{3,0,0,"right",9},{0,2,0,"down",6},{0,2,0,"down",6},
    {-3,0,0,"left",9},{-3,0,0,"left",9},{0,-2,0,"up",6},{0,-3,0,"up",9},{3,1,0,"down",9}},
  [112]={{4,0,0,"right",9},{4,0,0,"right",9},{4,0,0,"right",9}},
}
leaps[109]={unpack(leaps[107],1,6)}
leaps[109][7]={0,5,0,"down",12}
-- A sequence can resume in a later ApplyMovement. Keep its phase and
-- control flags on the live object only, outside the serialized player.
local states = setmetatable({}, {__mode="k"})

-- A script can temporarily hand a locked partner back to the player's
-- walking track. This also handles turns inside one ApplyMovement. With
-- mirror the partner makes every move of the player's too, from where it is.
function Movement.follow(actor,partner,mirror)
  local state=states[actor] or {dir=actor.dir,foot=1}
  states[actor]=state
  state.partner,state.mirror=partner,partner and mirror
end

function Movement.read(r, pos)
  local list = {}
  for _=1,256 do
    local id = r.u16(pos)
    if id == 254 then return list end
    for _,hop in ipairs(leaps[id] or {false}) do
      list[#list+1] = {id, hop and 1 or r.u16(pos+2), hop=hop or nil}
    end
    pos = pos + 4
  end
  error("Unterminated field movement")
end

-- The 16-tick NPC and player sequences are stand, foot 1, stand, foot 2,
-- each for four ticks. The seven-tick walk advances two ticks at the start.
function Movement.pose(tick,duration,foot)
  local change = duration==7 and 3 or math.ceil(duration/2)
  if tick<change or tick>=duration then return 0 end
  return foot
end

-- Ticks, signed displacement in tiles along the command direction, and
-- ticks per stride. In-place walks and delays have a final completion
-- update. WalkSlower advances the same half-speed animation as WalkSlow.
local function timing(id)
  if id<4 then return 1,0 end
  if id<44 then
    local speed = speeds[math.floor((id-4)%20/4)]
    local walk = id<24
    return walk and speed or speed+1,walk and 1 or 0,math.min(16,speed)
  end
  if id<48 then return 16,0,16 end -- JumpOnSpotSlow
  if id<52 then return 8,0,8 end
  if id<56 then return 8,1,8 end
  if id<60 then return 16,2,8 end
  if id<67 then return delays[id-59]+1,0 end
  if id==67 or id==68 then return 20,0 end
  if emotes[id] then return 37,0 end
  if id<76 then return 1,0 end
  if id<80 then return 6,1,6 end
  if id<84 then return 3,1,3 end
  if id<88 then return 1,1 end
  if id<92 then return 4,1,4 end
  if id<94 then return 16,1,16 end
  if id<96 then return 12,3,12 end
  if id<100 then return 7,1,7 end
  if id==100 then return 10,0 end -- NurseJoyBow
  if id==101 then return 9,0 end -- RevealTrainer
  if id==102 then return 22,0 end -- PlayerGive
  if id==104 then return 22,0,16 end -- PlayerReceive
  return 1,0
end

-- Cumulative DS model units for the two nonuniform walking speeds.
local distances = {
  [6]={[0]=0,2,5,8,10,13,16},
  [3]={[0]=0,5,11,16},
}
local function progress(tick,duration)
  local curve = distances[duration]
  if curve then
    local i=math.floor(tick)
    return (curve[i]+(curve[i+1]-curve[i])*(tick-i))/16
  elseif duration==7 then
    -- WalkEverSoSlightlyFast advances 2.3125, then six times 2.28125.
    return (tick*2.28125+math.min(tick,1)/32)/16
  end
  return tick/duration
end

local function begin(t)
  local a,s = t.actor,t.state
  if t.left==0 then
    t.index=t.index+1
    local cmd=t.moves[t.index]
    if not cmd then a.frame=nil;return false end
    t.id,t.left=cmd[1],math.max(1,cmd[2])
  end
  t.left=t.left-1
  local id,hop=t.id,t.moves[t.index].hop
  local duration,distance,period=timing(id)
  if hop then duration,distance,period=hop[5],1,16 end
  local dir=a.dir
  if hop then dir=hop[4]
  elseif id>=92 and id<=95 then dir=id%2==0 and "left" or "right"
  elseif id<60 or distance>0 then dir=dirs[id%4] end
  if id==71 or id==72 then s.locked=id==71 end
  if id==73 or id==74 then s.paused=id==73 end
  if id==69 or id==70 then a.hidden=id==69 end
  if not s.locked then a.dir=dir end
  if a.dir~=s.dir then s.dir,s.foot=a.dir,1 end
  local d=offsets[dir] or offsets.down
  t.x,t.z,t.dx,t.dz=a.x,a.z,hop and hop[1] or d[1]*distance,hop and hop[2] or d[2]*distance
  t.hop,t.from=hop,hop and t.ground and t.ground(a.x,a.z) or 0
  local partner=distance>0 and s.partner or nil
  t.partner=not s.mirror and partner or nil
  t.copy=nil
  if partner and s.mirror then
    -- The player may be locked, but the partner looks where it goes. It has
    -- no steps of its own for the fastest run (88 to 91).
    local same=id>=88 and id<=91 and id-72 or id
    t.copy=Movement.start(partner,{{same,1,hop=hop}},t.ground)
    partner.moving,partner.facing,partner.turned=true,nil,true
  elseif partner then
    t.px,t.pz=partner.x,partner.z
    partner.moving,partner.turned=true,nil
    partner.facing=t.px<t.x and "right" or t.px>t.x and "left"
      or t.pz<t.z and "down" or t.pz>t.z and "up" or dir
  end
  t.duration,t.period=duration,period
  t.jump=hop or id>=44 and id<60 or id>=92 and id<=95 or id==101
  t.sound=emotes[id] and not t.moves[t.index].silent and 1501 or t.jump and id~=101 and 1546 or nil
  if emotes[id] then a.emote=emotes[id] end
  a.frame=id==100 and 3 or 0
  return true
end

local function sample(t)
  local a,s,id,tick=t.actor,t.state,t.id,t.time
  if t.copy then t.copy.time=tick;sample(t.copy) end
  local f=progress(tick,t.duration)
  a.x,a.z=t.x+t.dx*f,t.z+t.dz*f
  if t.period and not s.paused then
    local foot=tick>=t.period and 3-s.foot or s.foot
    a.frame=Movement.pose(tick%t.period,t.period,foot)
  elseif id==100 and tick>=8 then
    a.dir,a.frame="down",0
  end
  if t.partner then
    t.partner.x,t.partner.z=t.px+(t.x-t.px)*f,t.pz+(t.z-t.pz)*f
    t.partner.frame=a.frame
  end
  if t.hop then
    -- The arc runs from floor to floor, whatever lies below it.
    a.jump=t.from+16*(t.hop[3]*f+math.sin(math.pi*f))-(t.ground and t.ground(a.x,a.z) or 0)
  elseif t.jump then
    local stride=id==101 and 2 or id>=92 and 15/t.duration or 16/t.duration
    local index=math.floor(tick*stride)
    a.jump=tick<1 and 0 or jumpHeight[math.min(15,index)]
  elseif id==67 or id==68 then
    a.jump=(id==67 and f or 1-f)*320
  end
end

local function finish(t,audio)
  local a,s=t.actor,t.state
  a.x,a.z=t.x+t.dx,t.z+t.dz
  -- Where floors lie above each other, a person stays on the one they came up to.
  if a.floor and t.ground and (t.dx~=0 or t.dz~=0) then a.floor=t.ground(a.x,a.z) end
  if t.copy then
    finish(t.copy)
    t.copy.actor.moving,t.copy.actor.frame=nil,nil
  end
  if t.partner then
    local partner=t.partner
    partner.x,partner.z=t.x,t.z
    partner.dir=partner.facing or partner.dir
    partner.moving,partner.facing,partner.frame=nil,nil,nil
  end
  if t.period and not s.paused and math.floor(t.duration/t.period)%2==1 then
    s.foot=3-s.foot
  end
  if emotes[t.id] then a.emote=nil end
  if t.id==100 then a.dir="down" end
  if t.jump and t.id~=101 and not a.hidden and audio then audio:effect(1606) end
  a.jump=t.id==67 and 320 or nil
end

-- ground(x,z) is the height of the floor under the actor.
function Movement.start(actor,moves,ground)
  if not actor or not moves[1] then return end
  local state=states[actor] or {dir=actor.dir,foot=1}
  states[actor]=state
  local track={actor=actor,state=state,moves=moves,index=0,left=0,time=0,ground=ground}
  begin(track)
  return track
end

function Movement.update(tracks,dt,audio)
  for i=#tracks,1,-1 do
    local t=tracks[i]
    t.time=t.time+dt*Movement.rate
    repeat
      if t.sound then
        if audio and not t.actor.hidden then audio:effect(t.sound) end
        t.sound=nil
      end
      if t.time+1e-8<t.duration then sample(t);break end
      t.time=math.max(0,t.time-t.duration)
      finish(t,audio)
      if not begin(t) then table.remove(tracks,i);break end
    until false
  end
  return #tracks==0
end
return Movement
