-- Animation and lookup for League room mechanisms and the Poké Transfer Lab.
-- Verified directly from IRBO a/0/0/8[554..556], a/2/3/0[51..53] (core cached),
-- a/0/5/7[282,284,286], and ov21 0x021b2c08..0x021b2ea0:
--   zone:141 (bank 51): id=103 (7.5,15.5) 13f BCA0+BMA0+BTP0+BTA0;
--                       id=120 (23.5,15.5) 601f BTP0;
--                       id=121 (15.5,7.5) 2 clips x 13f BTP0
--   zone:142 (bank 52): id=125 (15.5,7.5) 21f BTA0;
--                       id=128 (7.5,15.5) clip0 81f BCA0 / clip1 21f BCA0;
--                       id=117 (23.5,15.5) 691f BCA0+BTP0
--   zone:143 (bank 53): id=122 (23.5,15.5) 41f BCA0
--   zone:381 (bank 21): id=134 (10,4) two BTP0 clips, kind 9 / bank kind 12.
local Binary=require("src.import.gen5.Binary")
local Joints=require("src.core.game4.title.Joints")
local Materials=require("src.core.game4.title.Materials")
local Scenes=require("src.core.game5.Scenes")
local floor=math.floor

local LeagueProps={
  rate=30,
  kind=8,
  bankKind=11,
  zones={[141]=true,[142]=true,[143]=true,[381]=true},
  propIds={[103]=true,[117]=true,[120]=true,[121]=true,[122]=true,[125]=true,[128]=true,[134]=true},
}

local function decodeClip(bytes)
  local mag=bytes:sub(1,4)
  if mag=="BCA0" then
    local j=Joints.new(bytes)
    return {type="BCA0",frames=j.frames,anim=j}
  elseif mag=="BTA0" then
    local m=Materials.textureAnimation(bytes)
    return {type="BTA0",frames=m.frames,anim=m}
  elseif mag=="BMA0" then
    local m=Materials.colorAnimation(bytes)
    return {type="BMA0",frames=m.frames,anim=m}
  elseif mag=="BTP0" then
    local m=Materials.texturePattern(bytes)
    return {type="BTP0",frames=m.frames,anim=m}
  end
end

local function parseDescriptor(r,at)
  local kindU16=r.u16(at+2)
  local packed=r.u16(at+18)
  local trackCount=packed%256
  local clipCount=floor(packed/256)
  local slots={}
  for slot=0,3 do
    local rel=r.u32(at+20+slot*4)
    if rel~=0xffffffff and at+16+rel+12<=r.size then
      local cAt=at+16+rel
      local cLen=r.u32(cAt+8)
      if cAt+cLen<=r.size then
        slots[slot]=decodeClip(r.sub(cAt,cLen))
      end
    end
  end
  local clips={}
  if clipCount>0 and trackCount>0 then
    for c=0,clipCount-1 do
      local tracks={}
      local frames=nil
      for t=0,trackCount-1 do
        local entry=slots[c*trackCount+t]
        if entry then
          tracks[#tracks+1]=entry
          frames=frames or entry.frames
        end
      end
      if #tracks>0 then
        clips[c]={frames=frames,tracks=tracks}
      end
    end
  end
  return {
    id=r.u16(at),
    kindU16=kindU16,
    clipCount=clipCount,
    trackCount=trackCount,
    clips=clips,
  }
end

local function loadRoomProps(field,zoneId)
  if not LeagueProps.zones[zoneId] then return nil end
  field.leaguePropCache=field.leaguePropCache or {}
  if field.leaguePropCache[zoneId]~=nil then
    return field.leaguePropCache[zoneId] or nil
  end
  local z=field:zone("zone:"..zoneId)
  if not z or not z.indoor then
    field.leaguePropCache[zoneId]=false
    return nil
  end
  local bankId=z.area-field.indoorBase
  local okBank,bankBytes=pcall(field.cart.member,field.cart,"a/2/3/0",bankId)
  if not okBank or not bankBytes then
    field.leaguePropCache[zoneId]=false
    return nil
  end
  local br=Binary.reader(bankBytes)
  local count=br.u16(2)/2
  local descById={}
  for i=0,count-1 do
    local at=br.u32(4+i*4)
    descById[br.u16(at)]=at
  end
  local blockId=field:cell({map="zone:"..zoneId},0,0)
  local b=blockId and field:block(blockId)
  if not b or not b.props then
    field.leaguePropCache[zoneId]=false
    return nil
  end
  local list={}
  local n=b.r.u32(b.props)
  for i=1,n do
    local p=b.props+4+(i-1)*16
    local id=b.r.u8(p+14)*256+b.r.u8(p+15)
    local at=descById[id]
    if at then
      local desc=parseDescriptor(br,at)
      if desc.kindU16==(zoneId==381 and 12 or LeagueProps.bankKind) then
        desc.x=15.5+b.r.s32(p)/65536
        desc.y=15.5-b.r.s32(p+8)/65536
        desc.elev=b.r.s32(p+4)/4096
        desc.bank=bankId
        desc.zone=zoneId
        list[#list+1]=desc
      end
    end
  end
  field.leaguePropCache[zoneId]=list
  return list
end

-- Exact ov21 0x0218c9c4 bounding lookup (+-2 X, +-3 Y) matching kind==8 (bank kind_u16==11).
function LeagueProps.lookup(field,zoneId,kind,x,y)
  if not LeagueProps.uses(zoneId,kind) then return nil end
  local list=loadRoomProps(field,zoneId)
  if not list then return nil end
  local best,bestDist
  for _,prop in ipairs(list) do
    local dx,dy=math.abs(prop.x-x),math.abs(prop.y-y)
    if dx<=2 and dy<=3 then
      local d=dx*dx+dy*dy
      if not bestDist or d<bestDist then
        best,bestDist=prop,d
      end
    end
  end
  return best
end

function LeagueProps.uses(zoneId,kind)
  if zoneId==381 then return kind==9 end
  return LeagueProps.zones[zoneId]==true and kind==LeagueProps.kind
end

local function activeMap(g)
  g.field.leagueProps=g.field.leagueProps or {}
  return g.field.leagueProps
end

-- 0x0127: allocate a handle for the mechanism at (x,y).
function LeagueProps.acquire(s,dest,kind,x,y)
  local g=s.g
  local prop=assert(LeagueProps.lookup(g.field,s.zone.id,kind,x,y),
    "unsupported league room mechanism")
  s.leagueHandles=s.leagueHandles or {next=100,byId={}}
  local handle=s.leagueHandles.next
  s.leagueHandles.next=handle+1
  s.leagueHandles.byId[handle]=prop
  s:write(dest,handle)
  return handle,prop
end

function LeagueProps.hasHandle(s,handle)
  return s~=nil and s.leagueHandles~=nil and s.leagueHandles.byId[handle]~=nil
end

-- 0x0129 plays once. 0x0124 starts a looping clip on the same handle.
function LeagueProps.play(s,handle,clip,loop)
  local prop=assert(s.leagueHandles and s.leagueHandles.byId[handle],"unknown league prop handle")
  local entry=assert(prop.clips[clip],"invalid league prop clip "..tostring(clip))
  local g=s.g
  activeMap(g)[prop.id]={
    map=g.player.map,
    id=prop.id,
    mode=loop and "loop" or "once",
    clip=clip,
    frames=entry.frames,
    started=g.time or 0,
    frame=0,
    paused=false,
    done=false,
  }
  return entry.frames
end

-- 0x012c (ov21 0x021b2e3c -> mode 3): pause/hold active handle at its current frame.
function LeagueProps.hold(s,handle)
  local prop=assert(s.leagueHandles and s.leagueHandles.byId[handle],"unknown league prop handle")
  local g=s.g
  local state=g.field.leagueProps and g.field.leagueProps[prop.id]
  if not state then
    local entry=assert(prop.clips[0],"missing default league prop clip")
    state={
      map=g.player.map,id=prop.id,mode="hold",clip=0,
      frames=entry.frames,started=g.time or 0,frame=0,paused=true,done=false,
    }
    activeMap(g)[prop.id]=state
    return 0
  end
  local cur=LeagueProps.frame(g.field,g.player,prop.id,state.frames,g.time or 0)
  state.mode="hold"
  state.frame=cur
  state.paused=true
  return cur
end

-- 0x012a (ov21 0x021b2e60): block until play-once clip finishes at 30 Hz.
function LeagueProps.wait(s,handle)
  local prop=assert(s.leagueHandles and s.leagueHandles.byId[handle],"unknown league prop handle")
  local g=s.g
  local state=assert(g.field.leagueProps and g.field.leagueProps[prop.id],"missing active league prop")
  if state.paused or state.done or state.mode~="once" then return end
  local left=state.frames/LeagueProps.rate-((g.time or 0)-state.started)
  if left>0 then
    local ok,err=pcall(Scenes.timed,g,"wipe",left)
    if not ok then
      LeagueProps.clear(g)
      error(err,0)
    end
  end
  state.frame=state.frames-1
  state.mode="hold"
  state.done=true
end

-- 0x0128 (ov21 0x021b2d98): release script handle while keeping prop's resting pose.
function LeagueProps.releaseHandle(s,handle)
  assert(s.leagueHandles and s.leagueHandles.byId[handle],"unknown league prop handle")
  s.leagueHandles.byId[handle]=nil
end

-- 0x012e (ov21 0x021b2c5c -> mode 2): start continuous 30 Hz loop of clip slot 0.
function LeagueProps.loop(s,kind,x,y)
  local g=s.g
  local prop=assert(LeagueProps.lookup(g.field,s.zone.id,kind,x,y),
    "unsupported league room loop prop")
  local entry=assert(prop.clips[0],"missing loop clip 0")
  activeMap(g)[prop.id]={
    map=g.player.map,
    id=prop.id,
    mode="loop",
    clip=0,
    frames=entry.frames,
    started=g.time or 0,
    frame=0,
    paused=false,
    done=false,
  }
  return prop.id,entry.frames
end

-- 0x012b (ov21 0x021b2c08 -> mode 1 then 3): snap clip slot 0 to end frame & hold.
function LeagueProps.snapEnd(s,kind,x,y)
  local g=s.g
  local prop=assert(LeagueProps.lookup(g.field,s.zone.id,kind,x,y),
    "unsupported league room snap prop")
  local entry=assert(prop.clips[0],"missing snap clip 0")
  activeMap(g)[prop.id]={
    map=g.player.map,
    id=prop.id,
    mode="hold",
    clip=0,
    frames=entry.frames,
    started=g.time or 0,
    frame=entry.frames-1,
    paused=true,
    done=true,
  }
  return prop.id,entry.frames-1
end

function LeagueProps.clear(g)
  if g and g.field then g.field.leagueProps=nil end
end

-- Scene/Effects helper: build clip bundle for Scene.lua propBank (matching Effects.clips).
-- Only sets scripted=index when a Scene-animatable motion track (BCA0/BTA0) exists;
-- BTP0-only props (120, 121) expose pattern & leagueClips without risking nil parts.anim.
function LeagueProps.clips(r,clipsAt,index,indoor)
  if not indoor or not LeagueProps.propIds[index] then return end
  local desc=parseDescriptor(r,clipsAt-16)
  local first=desc.clips[0]
  if not first then return end
  local out={leagueClips=desc.clips}
  for _,tr in ipairs(first.tracks) do
    if tr.type=="BCA0" and not out.motion then out.motion=tr.anim
    elseif tr.type=="BTA0" and not out.motion then out.motion=tr.anim
    elseif tr.type=="BMA0" then out.color=tr.anim
    elseif tr.type=="BTP0" then out.pattern=tr.anim end
  end
  if out.motion then out.scripted=index end
  return out
end

-- The first clip of any prop, and what the meshes need to play it.
function LeagueProps.first(r,clipsAt)
  local clip=parseDescriptor(r,clipsAt-16).clips[0]
  if not clip then return end
  local out={clip=clip}
  for _,tr in ipairs(clip.tracks) do
    if tr.type=="BMA0" then out.color=tr.anim
    elseif tr.type=="BTP0" then out.pattern=tr.anim
    else out.motion=out.motion or tr.anim end
  end
  return out
end

-- Scene/Effects helper: query active (frame, clipIndex) for a League room prop.
function LeagueProps.frame(field,p,id,frames,time)
  local map=field and field.leagueProps
  local state=map and map[id]
  if not state or not p or state.map~=p.map then return 0,0 end
  local total=frames or state.frames or 1
  if state.mode=="hold" or state.paused then
    return math.max(0,math.min(total-1,state.frame or 0)),state.clip or 0
  end
  local ticks=floor(LeagueProps.rate*math.max(0,(time or 0)-(state.started or 0)))
  if state.mode=="loop" then
    return ticks%total,state.clip or 0
  end
  return math.min(total-1,ticks),state.clip or 0
end

return LeagueProps
