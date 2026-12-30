-- Isolated Pokémon League field & puzzle module (zones 136..138, 140..143, 146; #3244).
-- Keeps verified IRBO League mechanics separate from shared Field/Rails/Commands
-- files so owners can wire narrow hooks without duplicating data checks.
-- Data verified from supplied IRBO cartridge:
--   - zone:136 entrance (block 120, 64x64; warps -> 214:10, 137:0, 146:0)
--   - zone:137 courtyard mixed grid+rail (ARM9 +0x9a026 lookup 19 -> a/0/7/9[4,21]:
--     12 nodes, 11 straight lines, 4 attr=163 joints, 4 rail warps -> 140..143)
--   - zone:140..143 Elite Four rooms (ov56 0x021f4308 0x1a2..0x1a4 transports,
--     win flags 0x969..0x96c, return trigger var 0x400a=555 -> 0xbf 137 (31,48))
--   - zone:137 -> zone:138 central statue descent (ov10 0x0216c0e8..0x0216c44c +
--     ov50 statue prop (30,81) + 2 tiles south -> (30,83) dir="down", SFX 1953)
local Binary=require("src.import.gen5.Binary")
local floor=math.floor

local League={
  railIndex=4,
  missing="Missing or damaged rail data. Please re-import Black.",
  zones={
    entrance="zone:136",
    courtyard="zone:137",
    stairs="zone:138",
    champion="zone:144",
    center="zone:146",
    rooms={"zone:140","zone:141","zone:142","zone:143"},
  },
  ids={
    entrance=136,
    courtyard=137,
    stairs=138,
    champion=144,
    center=146,
    rooms={140,141,142,143},
  },
  winFlags={0x969,0x96a,0x96b,0x96c},
  returnVar=0x400a,
  returnValue=555,
  returnPoint={map="zone:137",zone=137,x=31,y=48,dir="up"},
  statueLanding={map="zone:138",zone=138,x=30,y=83,dir="down"},
  sfx={statue=1953},
}

-- Verified IRBO ov56 (0x021f4308, stride 12) + a/1/2/5 + a/0/5/7 room records.
-- Room 2 (zone:141) lands on (15,16) then Script 282 e2 moves up 1 + 3 tiles to (15,12).
-- Room 3 (zone:142) lands on (15,18) then Script 284 e2 walks player up 5 -> (15,13).
-- Room 4 (zone:143) lands on (14,16) then Script 286 e2 walks player right 1, up 4 -> (15,12).
League.rooms={
  [1]={
    id=1,map="zone:140",zone=140,flag=0x969,trainer=228,
    anchor=1,rail=1,joint={x=23,y=45},
    landX=15,landY=13,dir="up",afterX=15,afterY=13,
    returnPad={x=18,y=8},leader={id=0,x=15,y=8},
  },
  [2]={
    id=2,map="zone:141",zone=141,flag=0x96a,trainer=230,
    anchor=4,rail=3,joint={x=25,y=36},
    landX=15,landY=16,dir="up",afterX=15,afterY=12,
    returnPad={x=18,y=8},leader={id=0,x=15,y=8},
  },
  [3]={
    id=3,map="zone:142",zone=142,flag=0x96b,trainer=229,
    anchor=2,rail=8,joint={x=39,y=45},
    landX=15,landY=18,dir="up",afterX=15,afterY=13,
    returnPad={x=17,y=8},leader={id=0,x=15,y=10},
  },
  [4]={
    id=4,map="zone:143",zone=143,flag=0x96c,trainer=231,
    anchor=3,rail=6,joint={x=37,y=36},
    landX=14,landY=16,dir="up",afterX=15,afterY=12,
    returnPad={x=18,y=9},leader={id=0,x=15,y=6},
  },
}

local dirIndex={up=1,right=2,down=3,left=4}
local delta={{0,-1},{1,0},{0,1},{-1,0}}

local function vector(r,at)
  return r.s32(at)/65536,r.s32(at+4)/65536,r.s32(at+8)/65536
end

local function railTile(data,rail,x,y)
  local line=data.lines[rail]
  if not line or type(x)~="number" or type(y)~="number" or x%1~=0 or y%1~=0 then return end
  local half=floor(line.width/2)
  if x<0 or x>=line.length or y<-half or y>half then return end
  local off=line.offset+4*(x*line.width+(y+half))
  return data.cells.u16(off),data.cells.u16(off+2)
end

local function railPoint(data,rail,x,y)
  local line=data.lines[rail]
  if not line or x<0 or x>line.length then return end
  local a,b=data.nodes[line.start],data.nodes[line.finish]
  local t=x/line.length
  local wx=a.x+(b.x-a.x)*t
  local wy=a.y+(b.y-a.y)*t
  local wz=a.z+(b.z-a.z)*t
  if y and y~=0 then
    local side=delta[line.dir%4+1]
    wx,wz=wx+side[1]*y,wz+side[2]*y
  end
  return wx,wy,wz
end

local function railAdvance(data,rail,x,y,dir)
  local line=data.lines[rail]
  local travel=dirIndex[dir]
  if not line or not travel then return end
  local turn=(travel-line.dir)%4
  if turn==1 then return rail,x,y+1 end
  if turn==3 then return rail,x,y-1 end
  local forward=turn==0
  local nextX=x+(forward and 1 or -1)
  if nextX>=0 and nextX<line.length then return rail,nextX,y end
  local node=data.nodes[forward and line.finish or line.start]
  for _,link in ipairs(node.links) do
    if link.dir==travel then
      if math.abs(y)>link.width then return end
      local nextLine=data.lines[link.rail]
      return link.rail,forward and 0 or nextLine.length-1,y
    end
  end
end

local function atRailWarp(z,rail,x,y)
  for i=0,z.warpCount-1 do
    local w=z.warps[i]
    if w.rail==rail and x>=w.x and x<w.x+w.width and y>=w.y and y<w.y+w.height then
      return w,i
    end
  end
end

-- Decode zone:137 mixed courtyard rails from a/0/7/9[4,21] using the same
-- verified layout as RailData.lua.
local function decode(field)
  local z=assert(field:zone(League.zones.courtyard))
  assert(z.id==League.ids.courtyard and z.script==274 and z.init==275)
  local arc=field.cart:archive("a/0/7/9")
  assert(arc.count==34)
  local r=Binary.reader(arc.member(League.railIndex))
  local cells=Binary.reader(arc.member(League.railIndex+17))
  local n,m=12,11
  local nodesOff,linesOff,camerasOff,trOff=r.u32(8),r.u32(12),r.u32(16),r.u32(20)
  assert(r.u32(0)==0x54c52 and r.u32(4)==28 and nodesOff==32 and r.u32(28)==4096)
  assert(linesOff==nodesOff+n*112 and camerasOff==linesOff+m*72 and trOff==camerasOff+(n+m)*36)
  assert(r.u32(24)==r.size and r.size==trOff+m*36 and cells.u32(0)==m)
  local nodes,lines={},{}
  for i=0,n-1 do
    local p=nodesOff+i*112
    local x,y,zPos=vector(r,p+48)
    local links={}
    for k=0,12,4 do
      local rail=r.u32(p+k)
      if rail~=65535 then
        local dir,width=r.u32(p+k+16),r.u32(p+k+32)
        assert(rail<m and dir>=1 and dir<=4 and width==0)
        links[#links+1]={rail=rail,dir=dir,width=0}
      end
    end
    nodes[i]={x=x,y=y,z=zPos,links=links}
  end
  local q=4
  for i=0,m-1 do
    local p=linesOff+i*72
    local st,fi,dir,tr,len=r.u32(p),r.u32(p+4),r.u32(p+8),r.u32(p+12),r.u32(p+20)
    local w,l=cells.u16(q),cells.u16(q+2)
    assert(st<n and fi<n and st~=fi and dir>=1 and dir<=4 and w==1 and l>0 and l==len and tr<m)
    local kind=r.u32(trOff+tr*36)
    assert(kind==0,"unexpected non-straight league rail")
    lines[i]={start=st,finish=fi,dir=dir,width=w,length=l,offset=q+4,kind=kind}
    q=lines[i].offset+4*w*l
  end
  assert(q==cells.size)
  local data={nodes=nodes,lines=lines,count=m,cells=cells,joints={}}
  local jointCount=0
  for i=0,m-1 do
    for d=0,lines[i].length-1 do
      local attr,fl=railTile(data,i,d,0)
      if attr==163 and fl%2==0 then
        local wx,_,wz=railPoint(data,i,d,0)
        local gx,gz=floor(wx),floor(wz)
        local probe={map=League.zones.courtyard,x=gx,y=gz}
        assert(field:attribute(probe,gx,gz)==163,"unmatched league courtyard joint")
        data.joints[gz*65536+gx]={rail=i,x=d,y=0}
        jointCount=jointCount+1
      end
    end
  end
  assert(jointCount==4,"expected 4 courtyard rail joints")
  data.jointCount=jointCount
  return data
end

function League.load(field)
  if field.leagueRailData==nil then
    local ok,res=pcall(decode,field)
    field.leagueRailData=ok and res or false
  end
  if not field.leagueRailData then return nil,League.missing end
  return field.leagueRailData
end

function League.available(field)
  local data,err=League.load(field)
  if not data then return nil,err end
  return true
end

function League.world(field,p,x,y,rail)
  if not p or p.map~=League.zones.courtyard then return end
  local data=League.load(field)
  local r=rail~=nil and rail or p.rail
  if data and r~=nil then return railPoint(data,r,x or p.x,y or p.y) end
end

function League.attribute(field,p,x,y)
  if not p or p.map~=League.zones.courtyard then return end
  if p.rail~=nil then
    local data=League.load(field)
    if data then return (railTile(data,p.rail,x,y)) end
    return
  end
  return field:attribute(p,x,y)
end

-- Validate rail warp landing into zone:137 (anchors 1..4 when exiting E4 rooms).
function League.landing(field,p,target)
  local data,err=League.load(field)
  if not data then return nil,err end
  local z=field:zone(League.zones.courtyard)
  if not z or not target or target.rail==nil then return nil,"Invalid Black warp anchor" end
  local x,y=target.x+floor((target.width or 1)/2),target.y+floor((target.height or 1)/2)
  if not railTile(data,target.rail,x,y) then return nil,"Invalid Black warp anchor" end
  local rail
  rail,x,y=railAdvance(data,target.rail,x,y,target.dir)
  local _,fl=railTile(data,rail,x,y)
  if not fl or fl%2==1 or atRailWarp(z,rail,x,y) then
    return nil,"Blocked Black warp landing"
  end
  local probe=setmetatable({map=League.zones.courtyard,rail=rail,x=x,y=y},{__index=p})
  local obj=field:objectAt(probe,x,y,rail)
  if obj and (obj.kind~="sign" or obj.type==1) then return nil,"Occupied Black warp landing" end
  return {map=League.zones.courtyard,rail=rail,x=x,y=y,dir=target.dir}
end

function League.tile(field,p,x,y,rail)
  if not p or p.map~=League.zones.courtyard then return "wall" end
  local r=rail~=nil and rail or p.rail
  if r==nil then
    return field:tile(p,x,y)
  end
  if p.upper or type(r)~="number" or type(x)~="number" or type(y)~="number" then return "wall" end
  local data,err=League.load(field)
  if not data then return nil,err end
  local _,fl=railTile(data,r,x,y)
  if not fl then return "wall" end
  local obj=field:objectAt(p,x,y,r)
  if obj and obj.kind~="sign" then return obj.kind end
  local z=field:zone(League.zones.courtyard)
  local w=atRailWarp(z,r,x,y)
  if w then
    if p.rail==r and p.x==x and p.y==y then return "wall" end
    return field:warp(p,w.zone,w.anchor) or "wall"
  end
  if obj and (obj.type==1 or fl%2==1) then return "sign" end
  return fl%2==1 and "wall" or "floor"
end

function League.step(field,p,dir)
  if not p or p.map~=League.zones.courtyard then return "wall" end
  local d=delta[dirIndex[dir] or 0]
  if not d then return "wall" end
  local data,err=League.load(field)
  if not data then return "wall",nil,nil,nil,err end

  if p.rail~=nil then
    if League.tile(field,p,p.x,p.y,p.rail)~="floor" then return "wall" end
    local nr,nx,ny=railAdvance(data,p.rail,p.x,p.y,dir)
    if not nr then return "wall" end
    local kind=League.tile(field,p,nx,ny,nr)
    if kind=="wall" and railTile(data,p.rail,p.x,p.y)==163 then
      local _,fl=railTile(data,nr,nx,ny)
      if fl and fl%2==1 then
        local wx,_,wz=railPoint(data,p.rail,p.x,p.y)
        local gx,gy=floor(wx)+d[1],floor(wz)+d[2]
        local grid={map=p.map,x=floor(wx),y=floor(wz),stage=p.stage,
          flags=p.flags,vars=p.vars,services=p.services}
        return field:tile(grid,gx,gy),gx,gy,nil
      end
    end
    return kind,nx,ny,nr
  end

  local nx,ny=p.x+d[1],p.y+d[2]
  local kind,tileErr,upper=field:tile(p,nx,ny)
  if kind=="wall" and not tileErr and field:attribute(p,p.x,p.y)==163 then
    local j=data.joints[p.y*65536+p.x]
    if j then
      local nr,rx,ry=railAdvance(data,j.rail,j.x,j.y,dir)
      if nr then
        return League.tile(field,p,rx,ry,nr),rx,ry,nr
      end
    end
  end
  return kind,nx,ny,nil,tileErr,upper
end

function League.allDefeated(p)
  local flags=p and p.flags
  if type(flags)~="table" then return false end
  for i=1,#League.winFlags do
    if not flags[League.winFlags[i]] then return false end
  end
  return true
end

function League.roomFor(zoneOrId)
  for i=1,#League.rooms do
    local spec=League.rooms[i]
    if spec.zone==zoneOrId or spec.map==zoneOrId or spec.id==zoneOrId then
      return spec
    end
  end
end

-- Overlay 21 looks up props of the requested kind within two tiles
-- along X and three along Z. Members 284 and 286 both query (17,9)
-- even though their return pads occupy different adjacent tiles.
function League.prop(s,kind,x,y,state)
  local p=s.g.player
  assert(s.zone.script==s.member and p.map==s.g.field:mapName(s.zone.id),"wrong League prop map")
  if state~=nil then
    assert(s.member==274 and kind==8 and x==31 and y==50 and
      (s.entry==3 and state==0 or s.entry==4 and state==1),"invalid courtyard door")
    s.g.field.scriptProp={map=p.map,id=294,visible=state==1}
    return
  end
  local room=League.roomFor(p.map)
  assert(room and kind==7 and (s.entry==5 or s.entry==6) and p.flags[room.flag]
    and math.abs(room.returnPad.x-x)<=2 and math.abs(room.returnPad.y-y)<=3,"invalid League pad")
  s.g.field.scriptProp={map=p.map,id=114,started=s.g.time}
end

-- Door 294 plays once. The pad's texture cycles while the return
-- trigger is live. Reconstruct both idle states after Continue.
function League.propFrame(p,prop,id,frames,time)
  local live=prop and prop.id==id and prop.map==p.map
  if id==294 and p.map==League.zones.courtyard then
    if live then
      if prop.visible==false then return nil end
      if not prop.started then return 0 end
      return math.min(frames-1,math.max(0,floor((time-prop.started)*30)))
    end
    if p.flags and p.flags[0x165] then return nil end
    return frames-1
  end
  local room=League.roomFor(p.map)
  if id==114 and room and (live or p.flags and p.flags[room.flag]
      and p.vars and p.vars[League.returnVar]==League.returnValue) then
    return floor(math.max(0,time-(live and prop.started or 0))*30)%frames
  end
  return 0
end

local function effect(g,id)
  if g and g.audio and g.audio.effect then g.audio:effect(id) end
end

-- Install verified IRBO League script commands into the script command table:
--   0x1a2 (ov56): transport player across the E4 room gap to verified landing
--   0x1a3 (ov56): set room gimmick active state (rooms 1..4)
--   0x1a4 (ov56): initialize room gimmick state (rooms 1..4)
--   0x1bb (ov10): descend central courtyard statue to zone:138 (30,83) down
--                 strictly after all four win flags 0x969..0x96c are earned
function League.install(C)
  C[0x01a2]=function(s)
    local room=s:word()
    local spec=League.rooms[room]
    assert(spec and s.zone and s.zone.id==spec.zone,"invalid league room transport")
    local g=s.g
    local p=g.player
    assert(p and p.map==spec.map,"wrong map for league room transport")
    local prevX,prevY,prevDir,prevRail=p.x,p.y,p.dir,p.rail
    local ok,err=pcall(function()
      p.x,p.y,p.dir,p.rail=spec.landX,spec.landY,spec.dir,nil
      p.upper=nil
      if g.field then g.field.leagueRoom=room end
    end)
    if not ok then
      p.x,p.y,p.dir,p.rail=prevX,prevY,prevDir,prevRail
      error(err,0)
    end
  end

  C[0x01a3]=function(s)
    local room=s:word()
    local spec=League.rooms[room]
    assert(spec and s.zone and s.zone.id==spec.zone,"invalid league room state")
    if s.g and s.g.field then s.g.field.leagueRoom=room end
  end

  C[0x01a4]=function(s)
    local room=s:word()
    local spec=League.rooms[room]
    assert(spec and s.zone and s.zone.id==spec.zone,"invalid league room init")
    if s.g and s.g.field then s.g.field.leagueRoom=room end
  end

  C[0x01bb]=function(s)
    assert(s.zone and s.zone.id==League.ids.courtyard,"invalid league statue zone")
    local g=s.g
    local p=g.player
    assert(p and p.map==League.zones.courtyard,"not in league courtyard")
    assert(League.allDefeated(p),"league statue requires all four wins")
    local dest=League.statueLanding
    local probe={map=dest.map,x=dest.x,y=dest.y,dir=dest.dir,
      stage=p.stage,flags=p.flags,vars=p.vars,services=p.services}
    local kind=g.field:tile(probe,dest.x,dest.y)
    assert(kind=="floor" or kind=="grass","blocked league statue landing")
    local zone=assert(g.field:zone(dest.map),"missing league staircase")
    effect(g,League.sfx.statue)
    -- Older caches lack the optional descent track. Keep the same
    -- destination and script handoff whether or not it can be shown.
    local thread,main=coroutine.running()
    if thread and not main then
      local view=require("src.core.game5.field.LeagueStatueView")
      if view.available(g.field) then
        local Scenes=require("src.core.game5.Scenes")
        g.field.leagueStatue={start=g.time or 0,duration=view.descentDuration}
        local ok,err=pcall(Scenes.timed,g,"leagueStatue",view.descentDuration)
        g.field.leagueStatue=nil
        if not ok then error(err,0) end
      end
    end
    g:place(dest)
    s.target=zone
  end
end

function League.verify(field)
  local data,err=League.load(field)
  if not data then return nil,err end
  local z136=field:zone(League.zones.entrance)
  if not z136 or z136.warpCount~=3 then return nil,"unexpected zone 136 warps" end
  local b120=field:block(120)
  if not b120 or b120.width~=64 or b120.height~=64 then return nil,"expected 64x64 block 120" end
  local z146=field:zone(League.zones.center)
  if not z146 or z146.warpCount~=1 or not z146.actors[2] then return nil,"unexpected zone 146 center" end
  local z137=field:zone(League.zones.courtyard)
  if not z137 or z137.warpCount~=5 or #z137.signs<1 then return nil,"unexpected zone 137 layout" end
  local z138=field:zone(League.zones.stairs)
  if not z138 or z138.warpCount~=1 or z138.warps[0].zone~=League.ids.champion then
    return nil,"unexpected zone 138 stairs"
  end
  for i=1,4 do
    local spec=League.rooms[i]
    local zr=field:zone(spec.map)
    if not zr or zr.warpCount~=1 or zr.warps[0].zone~=League.ids.courtyard or zr.warps[0].anchor~=spec.anchor then
      return nil,"unexpected room "..spec.map
    end
    local actor=zr.actors[spec.leader.id]
    if not actor or actor.x~=spec.leader.x or actor.y~=spec.leader.y then
      return nil,"missing leader in "..spec.map
    end
  end
  return {
    entranceBlock=120,
    nodes=12,
    lines=data.count,
    joints=data.jointCount,
    rooms=4,
  }
end

return League
