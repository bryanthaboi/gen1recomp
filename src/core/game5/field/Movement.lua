-- Opening cues and cartridge StartMmdlAnime commands use the same tracks.
local Binary = require("src.import.gen5.Binary")
local Movement = {}
Movement.__index = Movement
-- The field moves actors and the camera on every second frame.
Movement.rate = 30
-- Including the terminator. Member 878 spins 32 times before two hops.
Movement.maxRecords=64
local scripts = {bedroom=782,home=780,bianca=784,lab=792,town=778,route=634}
local directions = {[0]="up","down","left","right"}
local offsets = {up={0,-1},down={0,1},left={-1,0},right={1,0}}
-- Overlay 21, action table +0x4e058, wait durations in frames.
local waits = {1,2,4,8,15,16,32}
-- Action 0x39 selects the first vertical curve at overlay 21 +0x55cd4.
local jumpDown = {4,6,8,10,11,12,12,12,11,10,9,8,6,4,0,0}
-- The short jump reads every second height. Hops in place use +0x4cd44.
local jumpShort = {8,11,12,11,9,6,0}
local hop,hopShort = {2,3,4,5,6,6,6,5,5,4,3,2,0,0,0},{3,5,6,5,4,2,0}
-- Action 0x9a lifts the player with a found item (+0x4cd1c).
local lifted = {0,0,0,0,0,4,4,3,1,0}
-- Actions 0xa7 to 0xaa slide one tile, in sixteenths (+0x4cb9c).
local slide = {1,1,2,1,1,2,1,1,2,1,1,2}
-- Command 7b uses the separate 16-sample arc at 0x217140c.
local jumpTo = {2,4,6,8,9,10,10,10,9,8,6,5,3,2,0,0}

-- A track may run alongside others until the next WaitAnimeTasks.
local function add(a,frames,dir,move,hide)
  local t = a.finish
  a.finish = t+frames
  a.track[#a.track+1] = {start=t,stop=a.finish,dir=dir,move=move,hide=hide,fixed=a.fixed}
  return a.track[#a.track]
end

local function walk(a,dir,count)
  for _=1,count do add(a,8,dir,true) end
end

-- a/0/4/8 gives Cheren and Bianca billboard tables 23 and 24. Their
-- action lists (sBlactAnimeTable, index 40) use absolute texture numbers.
local glasses = {{12,16},{13,8}}
local bow = {{3,10},{12,8},{13,25},{14,3},{3,10}}
-- Model 182 uses billboard table 27, animations 40 and 41. The
-- paired actions at overlay 21 +0x10f98 and +0x10fb0 play the same cue.
local appear = {{14,2},{13,2},{12,2}}
local vanish = {{12,2},{13,2},{14,2}}
-- Model 148, billboard table 19 action 1 at overlay 21 +0x4ee54.
local tear = {{0,4},{1,6},{2,6},{3,6}}
-- Model 103, billboard table 25 action 41.
local speak = {{3,4},{16,4},{17,4},{16,4},{18,4},{16,4},{17,4},{16,4},{3,4}}
-- Model 103, billboard table 25 action 42 (overlay 21 +0x4e954).
local raise = {{3,10},{21,5},{19,2},{20,10}}
-- Summit models 211 and 213 share the ascent and takeoff tracks.
local ascent={{0,7},{1,7},{2,7},{3,7},{1,7},{0,5},{13,5}}
for _=1,2 do
  for _,frame in ipairs({8,9,10,11,7}) do ascent[#ascent+1]={frame,5} end
end
-- Model 123, billboard table 21 actions 1 to 3 (overlay 21 +0x4f654).
local dance={{},{},{{16,8},{17,8},{18,8},{19,8}}}
for i=0,7 do dance[1][i+1],dance[2][i+1]={i,5},{8+i,5} end
local function gesture(a,frames)
  for _,pair in ipairs(frames) do
    add(a,pair[2]).textureIndex = pair[1]
  end
end

-- Overlay 21 +0x17cbe maps state 10 to billboard table 22, clip 2
-- (+0x4f594). The two-tick frames loop from index four during dialogue.
local cryFrames={8,9,13,14,13,14}
function Movement.cryFrame(npc,time)
  local i=math.max(0,math.floor((time-npc.cryStart)*30+1e-8))
  return cryFrames[1+(i<6 and i or 4+i%2)]
end

-- Overlay 21 +0x51b6c and +0x33878: picture and sound of each emote.
local emotes={[75]={50,0x678},[159]={51,0x730},[160]={52,0x731},[161]={53}}

-- The commands that play() accepts. A few also need their own actor.
local extra={}
for _,cmd in ipairs({0x29,69,70,71,72,73,74,75,100,101,159,160,161,164,165,166,0xab,0xac,0xad,0xae,
  0x9a,0xb1,0xb2,0xb3,0xb4,181,0xb6,0xb8,0xb9,0xbb,0xbc}) do extra[cmd]=true end
function Movement.supports(cmd)
  return cmd<40 or cmd>=44 and cmd<=59 or cmd>=167 and cmd<=170 or waits[cmd-59]~=nil or cmd>=76 and cmd<=79 or extra[cmd]==true
end

-- See ov021/scrcmd_fldmmdl.c and fldmmdl_acmd.c. The displacement is
-- relative to the END of the instruction, and can point backwards.
local function play(a,at)
  local r = a.script
  local summitDragon = a.texture==188 or a.texture==186
  assert(r.u16(at)==100,"Missing Black actor movement")
  local pos = at+8+r.s32(at+4)
  for _=1,Movement.maxRecords do
    local cmd,n = r.u16(pos),r.u16(pos+2)
    if cmd==254 then return end
    -- The escort to the Musical includes a 42-tile straight run, and the
    -- guitarist of member 106 keeps time for 140 beats.
    assert(n<=140,"Invalid Black movement count")
    for _=1,math.max(1,n) do
      local dir = directions[cmd%4]
      if cmd>=8 and cmd<20 then add(a,cmd<12 and 16 or cmd<16 and 8 or 4,dir,true)
      elseif cmd>=20 and cmd<=23 then add(a,4,dir,true)
      elseif cmd>=76 and cmd<=79 then add(a,6,dir,true)
      elseif cmd>=164 and cmd<=166 then
        local step=add(a,8,({"down","left","right"})[cmd-163],true)
        step.fixed=true
      elseif cmd>=4 and cmd<=7 then add(a,32,dir,true)
      elseif cmd>=24 and cmd<=27 then add(a,32,dir)
      elseif cmd>=28 and cmd<=35 then add(a,8,dir)
      elseif cmd>=36 and cmd<=39 then add(a,4,dir)
      elseif cmd==0x29 then add(a,2,"down")
      elseif cmd>=44 and cmd<=51 then
        local jump=add(a,cmd<48 and 16 or 8,dir,true)
        jump.distance,jump.arc=0,cmd<48 and hop or hopShort
      elseif cmd>=52 and cmd<=55 then add(a,8,dir,true).arc=jumpShort
      elseif cmd>=56 and cmd<=59 then
        local jump=add(a,#jumpDown,dir,true)
        jump.distance,jump.arc=2,jumpDown
      elseif cmd<4 then add(a,1,dir)
      elseif cmd>=167 and cmd<=170 then
        for _,n in ipairs(slide) do add(a,1,directions[cmd-167],true).distance=n/16 end
      elseif waits[cmd-59] then add(a,waits[cmd-59])
      elseif cmd==69 then add(a,1,nil,false,true)
      elseif cmd==70 then add(a,1,nil,false,false)
      elseif cmd==71 then a.fixed = true
      elseif cmd==72 then a.fixed = false
      elseif cmd==73 or cmd==74 then
        -- Overlay 21 +0x10c24/+0x10c38 set/clear the actor's 0x10
        -- state bit. Keep this on the live track, never on a map record.
        add(a,1).flag16=cmd==73
      elseif emotes[cmd] then
        -- FLDEFF_GYOE_StepAnimation hops for seven ticks and holds for 30.
        local mark = add(a,37)
        mark.icon = emotes[cmd][1]
        if emotes[cmd][2] then a.markTime,a.markSound = mark.start,emotes[cmd][2] end
      elseif cmd==100 then gesture(a,bow)
      elseif cmd==101 then add(a,8,nil,false,false)
      elseif cmd==0x9a then
        for i=1,20 do
          local step=add(a,1)
          step.lift,step.textureIndex=lifted[i] or 0,1
        end
      elseif cmd>=0xb1 and cmd<=0xb3 and a.texture==124 then gesture(a,dance[cmd-0xb0])
      elseif cmd==0xab and a.texture==145 then gesture(a,tear)
      elseif cmd==0xac and a.castle and a.id==4 and a.model==163 and (a.billboard==212 or a.billboard==214) then
        add(a,1).cry=true
      elseif cmd==0xae and summitDragon then
        -- After 95 ticks the actor rises two field units per tick.
        gesture(a,ascent)
        for i=1,8 do
          local step=add(a,1)
          step.lift,step.textureIndex=i*2,i<=5 and 8 or 9
        end
      elseif cmd==0xb4 and summitDragon then add(a,1).lift=0
      elseif cmd==0xad and summitDragon then
        local step=add(a,2,"left",true)
        step.textureIndex=12
      elseif cmd==181 then gesture(a,glasses)
      elseif cmd==0xb6 and a.texture==108 then gesture(a,speak)
      elseif cmd==0xbb and a.texture==108 then gesture(a,raise)
      elseif cmd==0xbc and a.model==162 and a.id==5 and a.castle then
        -- Overlay 21 +0x12050 and +0x12094. Billboard table 29
        -- loops frames 8,9,10,11,7 until the 95th tick.
        for i=0,18 do
          local step=add(a,5)
          step.offset,step.textureIndex=8,7+(i+1)%5
        end
      elseif (cmd==0xb8 or cmd==0xb9) and a.texture==162 then
        a.markTime,a.markSound=a.finish,0x7b7
        gesture(a,cmd==0xb8 and appear or vanish)
      else error(("Unimplemented Black movement 0x%04X at +0x%X"):format(cmd,pos)) end
    end
    pos = pos+4
  end
  error("Unterminated Black movement list")
end

local function sync(...)
  local endTime = 0
  for i=1,select("#",...) do
    local actor = select(i,...)
    endTime = math.max(endTime,actor.finish)
  end
  for i=1,select("#",...) do
    local actor = select(i,...)
    actor.finish = endTime
  end
end

local function place(a,x,y,dir)
  a.x,a.y,a.dir,a.hidden = x,y,dir,false
end

local cues = {}

function cues.waiting(a)
  a.bianca.hidden = true
  place(a.player,5,6,"right")
  place(a.cheren,6,6,"left")
end

function cues.turn(a)
  play(a.cheren,0x057)
end

function cues.glasses(a)
  play(a.cheren,0x06f)
end

local function pan(a,at,source)
  local r = source or a.player.script
  assert(r.u16(at)==323,"Missing Black camera movement")
  a.pan = {x=r.s32(at+10)/65536-0.5,y=r.s32(at+18)/65536-0.5,
    fromX=a.pan and a.pan.x,fromY=a.pan and a.pan.y,
    t=0,duration=r.u16(at+22)}
end

function cues.stairs(a)
  -- StartCameraMoveFromStream between Cheren's second line and Bianca.
  pan(a,0x07d)
end

function cues.arrival(a)
  place(a.bianca,9,2,"left")
  play(a.bianca,0x0a3)
  sync(a.bianca,a.player,a.cheren)
  play(a.player,0x0b3)
  play(a.cheren,0x0bb)
end

function cues.stepAside(a)
  play(a.cheren,0x0d3)
end

function cues.approach(a)
  local b,c = a.bianca,a.cheren
  if a.pan then a.pan.duration,a.pan.reverse = a.player.script.u16(0x0ed),true end
  play(b,0x0ef)
  sync(c,b)
  play(c,0x0f9)
end

function cues.look(a)
  local b,p = a.bianca,a.player
  play(b,0x11a)
  sync(b,p)
  play(p,0x124)
end

function cues.faceGift(a)
  local b,c,p = a.bianca,a.cheren,a.player
  play(c,0x14a)
  sync(c,p,b)
  play(p,0x154)
  play(b,0x15c)
  a.release = true
end

function cues.biancaChoice(a)
  play(a.bianca,0x300)
end

function cues.cherenChoice(a)
  play(a.cheren,0x318)
end

function cues.starterBattle(a)
  -- The camera cuts to these scripted positions after opening the gift.
  place(a.player,4,6,"right")
  place(a.cheren,5,4,"down")
  place(a.bianca,6,7,"left")
  play(a.bianca,0x3b3)
  a.commit = true
end

function cues.smoke(a)
  -- The bedroom script waits for prop 140's 81-frame smoke animation.
  add(a.player,81)
end

function cues.lookAround(a)
  play(a.bianca,0x4ae)
  play(a.bianca,0x4c6)
end

function cues.help(a)
  play(a.cheren,0x4e1)
  play(a.cheren,0x509)
end

function cues.switch(a)
  play(a.bianca,0x568)
  play(a.bianca,0x572)
  sync(a.bianca,a.player,a.cheren)
  play(a.player,0x57c)
  play(a.cheren,0x584)
end

function cues.challenge(a)
  play(a.cheren,0x5aa)
  play(a.player,0x5b4)
  a.commit = true
end

function cues.downstairs(a)
  place(a.cheren,6,6,"left")
  place(a.bianca,5,4,"down")
  play(a.cheren,0x692)
  play(a.bianca,0x6a8)
end

function cues.homeEntry(a)
  pan(a,0x062)
  play(a.player,0x07a)
end

function cues.homeStep(a)
  play(a.bianca,0x094)
end

function cues.homeNotice(a)
  play(a.cheren,0x0c8)
end

function cues.noticePlayer(a)
  play(a.bianca,0x0e0)
  play(a.bianca,0x0ea)
end

function cues.thankMom(a)
  play(a.bianca,0x102)
end

function cues.leaveHome(a)
  local b,c = a.bianca,a.cheren
  play(c,0x11a)
  add(b,12)
  play(b,0x126)
  add(b,1,nil,false,true)
  sync(b,c,a.mom)
  if a.pan then
    a.pan.start,a.pan.duration,a.pan.reverse = a.mom.finish,a.player.script.u16(0x140),true
    add(a.mom,a.pan.duration)
  end
  play(a.mom,0x14c)
  sync(a.mom,a.player)
  play(a.player,0x156)
end

function cues.lookDownstairs(a)
  play(a.mom,0x171)
end

function cues.facePlayer(a)
  play(a.mom,0x189)
end

function cues.notice(a)
  place(a.bianca,6,4,"right")
  play(a.player,0x061)
  sync(a.player,a.dad)
  play(a.dad,0x06d)
  a.commit = true
end

function cues.talkBianca(a)
  play(a.bianca,0x089)
  play(a.bianca,0x0b9)
  play(a.bianca,0x0c3)
end

function cues.leaveBianca(a)
  play(a.bianca,0x0db)
  add(a.bianca,1,nil,false,true)
  add(a.player,32)
  play(a.player,0x0eb)
  a.commit = true
end

-- Both Nuvema door models have two eight-frame joint clips at 30 Hz.
-- Leave collision coordinates at the last walkable tile until the warp.
local doorTicks = 8
function cues.enterDoor(a)
  local p = a.player
  a.doorTime,a.doorX,a.doorY = 0,p.x,p.y-1
  p.dir="up"
  add(p,doorTicks)
  walk(p,"up",1)
end

function cues.exitDoor(a)
  local p = a.player
  a.doorTime,a.doorClose,a.doorX,a.doorY = -doorTicks,8,p.x,p.y-1
  place(p,p.x,p.y-1,"down")
  walk(p,"down",1)
  add(p,doorTicks)
  a.release=true
end

function cues.enterLab(a)
  local p,c,b = a.player,a.cheren,a.bianca
  play(c,0x1df)
  sync(c,b)
  a.doorTime,a.doorX,a.doorY = c.finish,777,740
  add(c,doorTicks)
  sync(c,b)
  play(c,0x203)
  play(b,0x20b)
  sync(c,b,p)
  -- The lab can also be tapped from behind either of the two friends.
  if p.y==741 and p.x==778 then
    play(p,0x23c)
  else
    if p.x~=777 then walk(p,p.x<777 and "right" or "left",math.abs(p.x-777)) end
    if p.y==742 then play(p,0x22c)
    else walk(p,"up",p.y-740) end
  end
end

function cues.approachJuniper(a)
  place(a.player,4,11,"up")
  play(a.player,0x11b)
  play(a.cheren,0x123)
  play(a.bianca,0x12b)
  pan(a,0x139)
  a.pan.start = a.player.finish
  a.commit = true
end

function cues.labPace(a)
  play(a.juniper,0x187)
end

function cues.labQuestion(a)
  play(a.bianca,0x1ea)
end

function cues.labStep(a)
  play(a.bianca,0x210)
  sync(a.bianca,a.juniper)
  play(a.juniper,0x21a)
end

function cues.leaveLab(a)
  local p = a.player
  play(a.bianca,0x314)
  play(p,0x31c)
  play(a.juniper,0x324)
  play(a.juniper,0x334)
  add(a.juniper,1,nil,false,true)
  play(a.cheren,0x340)
  play(p,0x348)
  play(a.bianca,0x350)
  a.commit = true
end

function cues.meetMom(a)
  a.doorTime,a.doorClose,a.doorX,a.doorY = -doorTicks,18,777,740
  a.bianca.hidden = false
  play(a.bianca,0x325)
  play(a.player,0x32d)
  add(a.cheren,10,nil,false,false)
  play(a.cheren,0x345)
  a.player.finish = math.max(a.player.finish,a.doorClose+doorTicks)
  a.commit = true
end

function cues.maps(a)
  play(a.mom,0x381)
end

function cues.mapCheren(a)
  play(a.mom,0x3b9)
  sync(a.mom,a.cheren)
  play(a.cheren,0x3d1)
end

function cues.mapBianca(a)
  play(a.mom,0x3e9)
  sync(a.mom,a.bianca)
  play(a.bianca,0x401)
end

function cues.stepBack(a)
  play(a.mom,0x419)
end

function cues.mapReturn(a)
  play(a.mom,0x434)
end

function cues.momHome(a)
  play(a.mom,0x458)
  add(a.mom,1,nil,false,true)
end

function cues.leaveTown(a)
  local b,c,p = a.bianca,a.cheren,a.player
  play(p,0x4ab)
  play(c,0x4b3)
  play(b,0x4bb)
end

function cues.lineNotice(a)
  play(a.bianca,0x6d9)
end

function cues.lineUp(a)
  local p = a.player
  -- The six approaches to the town exit each have a separate stream.
  local paths = {0x70a,0x72b,0x74c,0x76d,0x78e,0x79c}
  if p.y>739 then walk(p,"up",p.y-739) end
  play(p,paths[p.x-785])
  sync(p,a.cheren,a.bianca)
  play(a.cheren,0x7a6)
  play(a.bianca,0x7be)
  play(p,0x7ca)
end

function cues.ready(a)
  play(a.cheren,0x7e5)
  play(a.player,0x7fd)
  play(a.bianca,0x805)
end

function cues.firstStep(a)
  play(a.player,0x81d)
  play(a.cheren,0x825)
  play(a.bianca,0x82d)
  play(a.player,0x841)
  play(a.cheren,0x849)
  play(a.bianca,0x851)
end

function cues.meetJuniper(a,field)
  -- The last part of the town script plays across the map boundary.
  play(a.player,0x889)
  play(a.cheren,0x891)
  play(a.bianca,0x899)
  pan(a,0x02c,Binary.reader(field.cart:member("a/0/5/7",scripts.route)))
  a.pan.start = a.player.finish
  a.commit = true
end

function cues.demoStart(a)
  pan(a,0x062)
  play(a.juniper,0x07a)
  play(a.cheren,0x082)
  play(a.bianca,0x08a)
  play(a.player,0x092)
  a.commit = true
end

function cues.demoEnd(a)
  pan(a,0x0c0)
  play(a.juniper,0x0d8)
end

function cues.juniperLeaves(a)
  play(a.juniper,0x123)
  add(a.juniper,1,nil,false,true)
  sync(a.juniper,a.cheren,a.bianca)
  play(a.cheren,0x13f)
  play(a.bianca,0x157)
end

function cues.routeNotice(a)
  play(a.bianca,0x16f)
end

function cues.routeLook(a)
  play(a.cheren,0x187)
  sync(a.bianca,a.cheren)
  play(a.bianca,0x19f)
  sync(a.bianca,a.cheren)
  play(a.cheren,0x1b7)
end

function cues.split(a)
  if a.pan then a.pan.duration,a.pan.reverse = a.player.script.u16(0x220),true end
  play(a.cheren,0x222)
  play(a.bianca,0x22a)
end

function Movement.new(field,p,name,old)
  local a = setmetatable({name=name,map=p.map,stage=p.stage,townMap=p.townMap,
    time=0,duration=0,list={}},Movement)
  local id = scripts[name=="meetJuniper" and "town" or p.map]
  local scripted = type(name)=="table"
  local script = scripted and name.script or Binary.reader(field.cart:member("a/0/5/7",id))
  local function clone(actor)
    return {id=actor.id,x=actor.x,y=actor.y,rail=actor.rail,dir=actor.dir,kind=actor.kind,texture=actor.texture,
      model=actor.model,look=actor.look,castle=p.map=="zone:278",cryStart=actor.cryStart,
      lift=actor.lift,hidden=actor.hidden,flag16=actor.flag16,
      union=actor.union,picture=actor.picture,alpha=actor.alpha,script=script,track={},finish=0,index=1}
  end
  for _,npc in ipairs(old and old.list or field:actors(p)) do
    local actor = clone(npc)
    a.list[#a.list+1] = actor
    a[npc.kind] = actor
  end
  -- Scripted tracks commit every completed step. A map initializer can
  -- leave an actor pose alive while the player walks to another event.
  a.player = clone(not scripted and old and old.player or p)
  if old and old.pan and old.pan.t>0 then
    a.pan = {x=old.pan.x,y=old.pan.y,t=old.pan.t}
  end
  if scripted then
    local byId={[255]=a.player}
    for _,actor in ipairs(a.list) do byId[actor.id]=actor end
    if name.spawn then
      local oldActor=byId[name.spawn.id]
      if oldActor and oldActor.hidden then
        place(oldActor,name.spawn.x,name.spawn.y,name.spawn.dir)
        oldActor.texture,oldActor.lift=name.spawn.texture,name.spawn.lift
        oldActor.rail=name.spawn.rail
      elseif not oldActor then
        local actor=clone(name.spawn)
        byId[actor.id],a.list[#a.list+1]=actor,actor
      end
    end
    if name.pan then pan(a,name.pan,script) end
    if name.reverse then
      assert(a.pan,"missing camera track")
      a.pan.duration,a.pan.reverse=name.reverse,true
    end
    if name.door then
      a.doorTime,a.doorX,a.doorY=0,name.door.x,name.door.y
      if name.door.close then a.doorTime,a.doorClose=-doorTicks,0 end
      a.player.finish=doorTicks
    end
    for _,command in ipairs(name.commands) do
      if not byId[command.id] and p.map=="zone:7" then
        -- The field draws each curtain as one wide model. Retain its
        -- scripted track for timing without also rendering an NPC.
        local gate=field:zone(p.map).actors[command.id]
        if gate and gate.model==185 then
          local track=clone(gate)
          track.hidden=true
          byId[command.id],a.list[#a.list+1]=track,track
        end
      end
      local actor=assert(byId[command.id],"missing actor "..command.id)
      if command.at then
        local first=#actor.track+1
        if actor.castle and actor.id==4 then actor.billboard=p.vars[0x4021] end
        play(actor,command.at)
        if actor.track[first] and actor.track[first].cry then
          actor.cryStart=name.started+actor.track[first].start/Movement.rate
        end
        -- Member 242 e11 walks the trainer along the curved path.
        -- The two steps change rail distance, leaving the lane fixed.
        if name.roadExit and actor==a.player then
          -- The last stride starts under cover, beyond the last
          -- projectable lane. Keep its eight ticks on the edge.
          local last=actor.track[8]
          assert(#actor.track==8 and last.move and last.dir=="up" and last.start==56,
            "unexpected exit track")
          last.delta={0,0}
        elseif p.map=="zone:121" and actor.id==9 and actor.rail==40 then
          local cursor={map=p.map,services=p.services,rail=actor.rail,x=actor.x,y=actor.y}
          for i=first,#actor.track do
            local step=actor.track[i]
            if step.move then
              local kind,x,y,rail=field:step(cursor,step.dir)
              assert(kind=="floor" and rail==cursor.rail and y==cursor.y
                and math.abs(x-cursor.x)==1,"invalid trainer rail movement")
              step.delta={x-cursor.x,0}
              cursor.x=x
            end
          end
        end
      elseif command.fall then
        place(actor,command.x,command.y,command.dir)
        actor.lift=command.fall
        add(actor,40).fall=command.fall
        a.fall=true
      elseif command.path then
        local flight=add(actor,#command.path)
        flight.path,flight.fromX,flight.fromY=command.path,command.x,command.y
      elseif command.jump then
        local jump=add(actor,#jumpTo)
        jump.arc,jump.toX,jump.toY=jumpTo,command.x,command.y
      elseif command.emote then
        add(actor,command.frames).icon=command.emote
        actor.markTime,actor.markSound=0,command.emote==50 and 0x678 or 0x730
      elseif command.wait then add(actor,command.wait)
      elseif command.turn then add(actor,command.frames or 1,command.dir)
      elseif command.walk then walk(actor,command.dir,command.walk)
      else
        place(actor,command.x,command.y,command.dir)
        actor.hidden=command.hidden==true
      end
    end
    a.commit=true
  else
    assert(cues[name],"Unknown Black movement cue "..name)(a,field)
  end
  local panEnd = a.pan and a.pan.duration and ((a.pan.start or 0)+a.pan.duration) or 0
  if scripted and name.shake then
    a.shake,a.target=name.shake,a.pan
  end
  a.markTime,a.markSound = a.player.markTime,a.player.markSound
  a.duration = math.max(a.player.finish,panEnd,a.shake and a.shake.duration or 0)
  for _,actor in ipairs(a.list) do
    a.duration = math.max(a.duration,actor.finish)
    if actor.markTime then a.markTime,a.markSound = actor.markTime,actor.markSound end
    for _,step in ipairs(actor.track) do
      if step.arc then a.jumpStart,a.jumpEnd=step.start,step.stop end
    end
  end
  return a
end

-- Join the running scene: another track, an actor or a camera move.
function Movement:find(id)
  if id==255 then return self.player end
  for _,actor in ipairs(self.list) do if actor.id==id then return actor end end
end

function Movement:queue(id,at)
  local actor=assert(self:find(id),"missing actor "..id)
  actor.finish=math.max(actor.finish,self.time)
  play(actor,at)
  self.duration=math.max(self.duration,actor.finish)
end

function Movement:enter(spawn)
  assert(not self:find(spawn.id),"actor is already here")
  self.list[#self.list+1]={id=spawn.id,x=spawn.x,y=spawn.y,dir=spawn.dir,kind=spawn.kind,texture=spawn.texture,
    model=spawn.model,lift=spawn.lift,script=self.player.script,track={},finish=self.time,index=1}
end

function Movement:look(at)
  pan(self,at)
  self.pan.start=self.time
  self.duration=math.max(self.duration,self.time+self.pan.duration)
end

function Movement:lookBack(ticks)
  assert(self.pan,"missing camera track")
  self.pan.duration,self.pan.reverse,self.pan.start=ticks,true,self.time
  self.duration=math.max(self.duration,self.time+ticks)
end

-- Commit each completed step, including steps skipped in a long tick.
-- Only render positions are fractional. Saves use logical grid coordinates.
local function advance(actor,time)
  actor.frame,actor.icon,actor.textureIndex,actor.step = 0,nil,nil,nil
  while actor.track[actor.index] do
    local step = actor.track[actor.index]
    if time<step.start then return end
    step.x,step.y = step.x or actor.x,step.y or actor.y
    local t = math.min(1,(time-step.start)/(step.stop-step.start))
    if step.offset then actor.lift=step.offset
    elseif step.fall then
      actor.lift=step.fall*(1-t*t)
    elseif step.path then
      local frame=step.path[math.min(#step.path,math.floor(time-step.start)+1)]
      actor.x,actor.y,actor.lift=step.fromX+frame.x,step.fromY+frame.y,frame.lift
      actor.dir=frame.dir or actor.dir
    elseif step.arc==jumpTo then
      local tick=math.min(15,math.floor(time-step.start))
      actor.x=step.x+(step.toX-step.x)*tick/15
      actor.y=step.y+(step.toY-step.y)*tick/15
      step.baseLift=step.baseLift or actor.lift or 0
      actor.lift=step.baseLift+jumpTo[tick+1]
      if t<1 then actor.step=step end
    elseif step.dir then
      if not step.fixed then actor.dir = step.dir end
      if step.move then
        local d = step.delta or offsets[step.dir]
        local travel=t*(step.distance or 1)
        actor.x,actor.y = step.x+travel*d[1],step.y+travel*d[2]
        if step.arc then
          step.baseLift=step.baseLift or actor.lift or 0
          local tick=math.floor(time-step.start)
          actor.lift=step.baseLift+(tick>0 and step.arc[tick] or 0)
        end
      end
      if t<0.5 and step.stop-step.start>1 then actor.frame=1+(step.x+step.y)%2 end
    end
    if t<1 then
      if step.move then
        local d = step.delta or offsets[step.dir]
        step.toX,step.toY = step.x+d[1]*(step.distance or 1),step.y+d[2]*(step.distance or 1)
        actor.step = step
      end
      actor.textureIndex=step.textureIndex
      if step.icon then
        local tick = math.min(7,math.floor(time-step.start)+1)
        actor.icon,actor.iconHeight = step.icon,22+tick*(7-tick)
      end
      return
    end
    if step.hide~=nil then actor.hidden=step.hide end
    if step.flag16~=nil then actor.flag16=step.flag16 end
    if step.lift~=nil then actor.lift=step.lift end
    actor.index = actor.index+1
  end
end

function Movement:update(p,dt)
  self.time = self.time+dt*Movement.rate
  if self.shake then
    local target=self.target or self.player
    local phase=math.floor(self.time)*2*math.pi/self.shake.period
    self.pan=self.target
    if self.time<self.shake.duration then
      local height=self.shake.x or self.shake.y
      if self.shake.decay then
        local count=math.floor(math.max(0,self.time-self.shake.delay)/self.shake.interval)
        height=math.max(1/16,height-count*self.shake.decay)
      end
      local delta=height*math.sin(phase)
      self.pan={x=target.x+(self.shake.x and delta or 0),y=target.y+(self.shake.y and delta or 0),t=1}
    end
  end
  if self.pan and self.pan.duration then
    local t = math.max(0,math.min(1,(self.time-(self.pan.start or 0))/self.pan.duration))
    self.pan.t = self.pan.reverse and 1-t or t
  end
  advance(self.player,self.time)
  for _,actor in ipairs(self.list) do advance(actor,self.time) end
  if self.time<self.duration then return false end
  if self.commit then p.x,p.y,p.dir = self.player.x,self.player.y,self.player.dir end
  return true
end

return Movement
