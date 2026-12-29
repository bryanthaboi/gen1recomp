local Scenes=require("src.core.game5.Scenes")
local LeagueProps=require("src.core.game5.field.LeagueProps")
local Gates=require("src.core.game5.script.Gates")
local dirs={up=0,down=1,left=2,right=3}
local facing={[0]="up","down","left","right"}

-- Actor positions are local to this player. Keep them out of the cached
-- event records, including after a blocked script or a profile switch.
local function commit(s,placed)
  local p=s.g.player
  local pose=s.g.field:pose(p)
  if not pose then return end
  p.services=p.services or {visited={},claimed={},care={},objects={}}
  local maps=p.services.objects
  maps[p.map]=maps[p.map] or {}
  local zone=maps[p.map]
  for _,a in ipairs(pose.list) do
    local original=s.zone.actors[a.id]
    if original and a.id~=s.transientActor and (a.index>1 or a.id==placed) and not a.hidden then
      local record=zone[a.id] or {}
      -- Turning in place can finish at the unmodified rail position.
      -- Do not copy the signed lane into a redundant grid-only record.
      if original.rail and original.rail==a.rail and original.x==a.x
          and original.y==a.y and original.dir==a.dir then
        zone[a.id]=nil
      else
        record.x,record.y,record.dir,record.rail=a.x,a.y,a.dir,a.rail
        zone[a.id]=record
      end
    end
  end
end

local function animate(s)
  if (s.g.roadTrack or s.walkDelay) and require("src.core.game5.script.Road").finish(s) then return end
  if #s.moves==0 and not s.camera and not s.reverse and not s.shake then return end
  Scenes.field(s.g,{script=s.r,commands=s.moves,pan=s.camera,reverse=s.reverse,shake=s.shake,started=s.g.time})
  commit(s)
  s.moves,s.camera,s.reverse,s.shake={},nil,nil,nil
end

return function(C)
  C[0x65]=animate
  C[0x247]=function(s)
    local id,x,y,dir=s:value(),s:value(),s:value(),s:value()
    assert(s.member==330 and s.entry==1 and id==2 and x==14 and y==24 and dir==0,
      "unsupported falling actor")
    Scenes.field(s.g,{script=s.r,commands={{id=id,fall=250,x=x,y=y,dir=facing[dir]}}})
    commit(s,id)
  end
  C[0x7b]=function(s)
    local id,x,height,y=s:value(),s:value(),s:value(),s:value()
    assert(s.zone.id==198 and s.entry==2 and id==1 and x==142 and height==0 and y==206,
      "unsupported actor jump")
    Scenes.field(s.g,{script=s.r,commands={{id=id,jump=true,x=x,y=y}}})
    commit(s,id)
  end
  C[0x69]=function(s)
    local x,y,dir,id,model,height=s:value(),s:value(),s:word(),s:value(),s:value(),s:word()
    local texture=s.g.field.models[model]
    assert(texture and height<=15 and facing[dir],"unsupported temporary actor")
    Scenes.field(s.g,{script=s.r,commands={},spawn={id=id,x=x,y=y,dir=facing[dir],
      texture=texture,lift=height,kind="actor"}})
    s.spawned=s.spawned or {}
    s.spawned[id]=true
  end
  local function place(s,id,x,height,y,dir)
    assert(facing[dir] and height<=15,"unsupported actor placement")
    if id~=255 and not (s.spawned and s.spawned[id]) then
      local actor=assert(s.zone.actors[id],"unknown actor")
      local p=s.g.player
      if actor.flag~=0 and p.flags[actor.flag] then
        p.services=p.services or {visited={},claimed={},care={},objects={}}
        local maps=p.services.objects
        maps[p.map]=maps[p.map] or {}
        maps[p.map][id]={x=x,y=y,dir=facing[dir]}
        return
      end
    end
    Scenes.field(s.g,{script=s.r,commands={{id=id,x=x,y=y,dir=facing[dir]}}})
    commit(s,id)
  end
  C[0x6d]=function(s)
    place(s,s:value(),s:value(),s:value(),s:value(),s:word())
  end
  -- Overlay 21 +0x38484 counts columns from the edge of the path.
  C[0x7c]=function(s)
    local rail,x,column=s:value(),s:value(),s:value()
    local p=s.g.player
    local data=s.g.field:railData(p.map)
    local line=assert(data and data.lines[rail],"missing rail "..rail)
    assert(x==0 or line.startWidth==line.endWidth,"unsupported rail position")
    s.g.field:clearAnimation()
    p.rail,p.x,p.y=rail,x,column-line.startWidth
  end
  C[0x1eb]=function(s)
    local id,x,height,y=s:value(),s:value(),s:value(),s:value()
    assert(s.zone.warps[id],"missing warp "..id)
    local p=s.g.player
    p.services=p.services or {visited={},claimed={},care={},objects={}}
    p.services.warps=p.services.warps or {}
    local warps=p.services.warps
    warps[p.map]=warps[p.map] or {}
    warps[p.map][id]={x=x,y=y,height=height}
  end
  C[0x1ec]=function(s)
    local id,dir=s:value(),s:word()
    place(s,id,s:value(),s:value(),s:value(),dir)
  end
  C[0x6b]=function(s)
    local id=s:value()
    for _,a in ipairs(s.g.field:actors(s.g.player)) do
      if a.id==id then
        Scenes.field(s.g,{script=s.r,commands={},spawn=a})
        return
      end
    end
    error("missing spawn actor "..id)
  end
  C[0x6e]=function(s) s:write(s:word(),dirs[s.g.player.dir]) end
  C[0x78]=function(s) s:write(s:word(),s.g.player.cycling and 1 or 0) end
  C[0x75]=function(s)
    local mode=s:word()
    assert(mode==1,"unsupported movement mode "..mode)
    s.g.player.cycling=nil
  end
  C[0xd0]=function(s)
    local date=require("src.core.game5.Clock").date(s.g.player)
    s:write(s:word(),date.month)
    s:write(s:word(),date.day)
  end
  C[0xd4]=function(s)
    -- Overlay 10 +0x5a8c reads the birthday from the DS firmware. A
    -- profile has none, so month and day stay zero.
    s:write(s:word(),0)
    s:write(s:word(),0)
  end
  C[0xcd]=function(s)
    -- ARM9 0x020113f0 selects a 24-byte row by season.
    local d=require("src.core.game5.Clock").date(s.g.player)
    local season=s.g.season or s.g.player.season or (d.month-1)%4+1
    local limits=({{5,10,17,20},{4,9,19,21},{6,10,17,20},{7,11,17,19}})[season]
    local period=0
    for _,hour in ipairs(limits) do if d.hour>=hour then period=period+1 end end
    s:write(s:word(),(period+4)%5)
  end
  C[0xcf]=function(s)
    s:write(s:word(),require("src.core.game5.Clock").date(s.g.player).wday-1)
  end
  C[0xd1]=function(s)
    local date=require("src.core.game5.Clock").date(s.g.player)
    s:write(s:word(),date.hour)
    s:write(s:word(),date.min)
  end
  C[0xd2]=function(s)
    local p=s.g.player
    local season=s.g.season or p.season or (require("src.core.game5.Clock").date(p).month-1)%4+1
    s:write(s:word(),season-1)
  end
  C[0x12d]=function(s)
    local kind,x,y,state=s:word(),s:value(),s:value(),s:word()
    if s.member==274 then
      return require("src.core.game5.field.League").prop(s,kind,x,y,state)
    end
    assert(kind==8 and state==0 and (s.zone.id==38 or s.zone.id==40),
      "unsupported dock model")
    s.g.field.dock={map=s.g.player.map,x=x,y=y,kind=kind,state=state}
  end
  C[0x12e]=function(s)
    assert(s.zone.id>=140 and s.zone.id<=143,"unsupported lobby prop")
    local kind,x,y=s:word(),s:value(),s:value()
    if LeagueProps.uses(s.zone.id,kind) then return LeagueProps.loop(s,kind,x,y) end
    return require("src.core.game5.field.League").prop(s,kind,x,y)
  end
  C[0x12b]=function(s)
    local kind,x,y=s:word(),s:value(),s:value()
    -- Effects.propFrame restores the final frame from this gate's flag.
    if Gates.index(s) then return Gates.prop(s,kind,x,y) end
    assert(LeagueProps.uses(s.zone.id,kind),"unsupported prop pose")
    return LeagueProps.snapEnd(s,kind,x,y)
  end
  C[0x12c]=function(s)
    local handle=s:value()
    assert(LeagueProps.hasHandle(s,handle),"unknown animated prop")
    return LeagueProps.hold(s,handle)
  end
  C[0x127]=function(s)
    local dest,kind,x,y=s:word(),s:word(),s:value(),s:value()
    if LeagueProps.uses(s.zone.id,kind) then return LeagueProps.acquire(s,dest,kind,x,y) end
    local bell=s.zone.id==342 and kind==8 and x==16 and y==7
    local league=s.member==274 and s.entry==4 and kind==8 and x==31 and y==50
    assert(kind==1 or kind==8 and s.zone.id==17 or bell or league,"unsupported object animation")
    s.door={x=x,y=y,kind=kind}
    if bell then s.door.id,s.door.frames=290,246 end
    if league then s.door.id,s.door.frames=294,13 end
    if Gates.index(s) then s.door.id,s.door.frames=Gates.prop(s,kind,x,y),54 end
    s:write(dest,1)
  end
  C[0x129]=function(s)
    local handle,mode=s:value(),s:word()
    if LeagueProps.hasHandle(s,handle) then return LeagueProps.play(s,handle,mode) end
    assert(handle==1 and s.door and mode<=1,"unsupported door motion")
    if s.door.frames then
      assert(mode==0,"unsupported prop animation")
      local g=s.g
      g.field.scriptProp={map=g.player.map,id=s.door.id,frames=s.door.frames,started=g.time}
      return
    end
    if s.door.kind==8 then
      Scenes.timed(s.g,"wipe",8/60)
      return
    end
    s.g.audio:effect(mode==0 and 1669 or 1670)
    s.door.close=mode==1
    Scenes.field(s.g,{script=s.r,commands={},door=s.door})
  end
  C[0x12a]=function(s)
    local handle=s:value()
    if LeagueProps.hasHandle(s,handle) then return LeagueProps.wait(s,handle) end
    assert(handle==1 and s.door,"unknown door")
    if s.door.frames then
      local prop=assert(s.g.field.scriptProp,"missing prop animation")
      local left=prop.frames/30-(s.g.time-prop.started)
      if left>0 then Scenes.timed(s.g,"wipe",left) end
    end
  end
  C[0x128]=function(s)
    local handle=s:value()
    if LeagueProps.hasHandle(s,handle) then return LeagueProps.releaseHandle(s,handle) end
    assert(handle==1 and s.door,"unknown door")
    if s.door.frames then s.g.field.scriptProp=nil end
    s.door=nil
  end
  C[0x134]=require("src.core.game5.script.Streets").command
  -- The complete street scenes bracket several cuts with 13d/13e.
  -- Keep the camera and actors together for that scope. Input remains
  -- with the host event until the script unlocks it.
  C[0x13d]=function(s)
    assert(s.locked and not s.scene,"unexpected field scene")
    s.scene=true
  end
  C[0x13e]=function(s)
    assert(s.scene,"unmatched field scene")
    animate(s)
    s.g.field:clearAnimation()
    s.scene=nil
  end
  C[0x13f]=function(s) s.cameraSaved=true end
  C[0x141]=function(s) s.cameraAttached=false end
  C[0x143]=function(s)
    s.camera=s.at
    s.r.bounds(s.pc,22)
    s.pc=s.pc+22
  end
  C[0x144]=function(s) s.reverse=s:word() end
  C[0x147]=C[0x144]
  C[0x145]=animate
  C[0x146]=Gates.camera
  C[0x148]=function(s)
    -- Member 388 shakes the camera while the last actor track finishes.
    -- Overlay 21 +0x4ae7c uses a periodic offset, then restores the target.
    local x,y,period,cycles=s:value(),s:value(),s:value(),s:value()
    local dx,dy,delay,interval=s:value(),s:value(),s:value(),s:value()
    if s.member==556 and s.entry==3 and x==4 and y==0 and period==4 and cycles==5
        and dx==1 and dy==0 and delay==1 and interval==3 then
      s.shake={period=period,duration=cycles*period,x=x/16,decay=dx/16,
        delay=delay*period,interval=interval}
      return animate(s)
    end
    if (s.member==414 and y==3 or s.member==424 and y==4) and x==0
        and period==4 and cycles==12 and dx==0 and dy==1 and delay==1 and interval==3 then
      s.shake={period=period,duration=cycles*period,y=y/16,decay=dy/16,
        delay=delay*period,interval=interval}
      return animate(s)
    end
    assert(s.member==388 and s.entry==1 and x==0 and y==1 and period==3 and cycles==6
      and dx==0 and dy==0 and delay==0 and interval==0 and s.r.u16(s.pc)==0x65,
      "unsupported camera shake")
    s.shake={period=period,duration=cycles*period,y=y/16}
  end
  C[0x142]=function(s) s.cameraAttached=true end
  C[0xda]=function(s)
    local option,value,scope=s:value(),s:value(),s:value()
    local p=s.g.player
    -- Option 4 selects the tower matrix (overlay 10 +0x1be68).
    -- Both scopes write the variable. The only supplied writer runs
    -- inside the Gym, before the tower matrix is loaded.
    if option==4 then s:write(0x4035,value~=0 and 0x316 or 0)
    elseif option==1 then s:write(0x4032,value~=0 and 0x224 or 0)
    elseif option==3 then s:write(0x4034,value~=0 and 0x1209 or 0)
    elseif option==5 then s:write(0x4036,value~=0 and 0x1227 or 0) end
    p.fieldSettings=p.fieldSettings or {}
    p.fieldSettings[option]={value=value,scope=scope}
  end
  -- The IRBO scripts compare the edition code against 21 on map load.
  C[0xe0]=function(s) s:write(s:word(),0x15) end
  C[0xe1]=function(s) s:write(s:word(),s.g.player.gender=="girl" and 1 or 0) end
  C[0xe3]=function(s) s.g.player.runningShoes=true end
  C[0xe7]=function(s)
    local page=s:value()
    local p=s.g.player
    p.unlockedPages=p.unlockedPages or {}
    p.unlockedPages[page]=true
  end
  -- The local session has no live wireless transport. The script owns
  -- the unavailable-connection branch and still grants the offline gear.
  C[0x13b]=function(s) s:write(s:word(),s.g.wirelessAvailable and 1 or 0) end
  C[0x19b]=function(s) s.g.player.cgearActive=s:word()==1 end
  C[0x19e]=function(s)
    local state=s:word()
    assert(state<=1,"unsupported C-Gear mode")
    if state==1 then s.g.player.cgear=true end
  end
  C[0x140]=function(s)
    if Gates.index(s) then s.g.field.gateCamera=nil end
    local pose=s.g.field:pose(s.g.player)
    if pose then pose.pan=nil end
    s.cameraSaved=nil
  end
  C[0x1ee]=function(s)
    local kind,dest=s:word(),s:word()
    local p=s.g.player
    local id
    for _,obj in ipairs(s.zone.list) do
      if obj.script==10397 then id=obj.id break end
    end
    if kind==0 then s:write(dest,p.pendingGifts and #p.pendingGifts or 0)
    elseif kind==5 then s:write(dest,assert(id,"missing delivery actor"))
    elseif kind==6 then s:write(dest,id and not p.flags[0x291] and 1 or 0)
    else error("unsupported delivery command "..kind) end
  end
  C[0x246]=function(s)
    -- Center 41 asks whether the player has used the globe.
    s:write(s:word(),s.g.player.geonet and 1 or 0)
  end
  C[0x248]=function(s)
    local song,ticks=s:value(),s:word()
    s.g:music(song)
    s.g.audio:fadeMusic(127,ticks,true)
  end
  C[0x24b]=function(s)
    local ticks=s:word()
    s.g:music(s.zone.music)
    s.g.audio:fadeMusic(127,ticks,true)
  end
  C[0x25f]=function(s)
    if s.target then s.g.field:clearAnimation() end
  end
end
