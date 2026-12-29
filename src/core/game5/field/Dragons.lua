-- Opelucid Gym (zone:121) combines a dual-plane map (blocks 529, 614, 615,
-- 616) with rail path 3 (a/0/7/9 members 3 and 20, 85 nodes, 82 lines).
-- IRBO ov37 +0x140 initializes the three dragons on entry (command 0x196);
-- ov46 handles switch hops (0x198), switch presses (0x197), arm toggles
-- (0x19a), head rotations (0x199), and dynamic rail blocking (+0x9b8).
local Binary=require("src.import.gen5.Binary")
local Scenes=require("src.core.game5.Scenes")
local floor,sqrt,sin,cos,atan2=math.floor,math.sqrt,math.sin,math.cos,math.atan2

local Dragons={
  map="zone:121",
  zoneId=121,
  railIndex=3,
  modelArchive="a/1/6/2",
  missing="Missing or damaged dragon puzzle data. Please re-import Black.",
  sfx={hop=1374,switch=1747,armStart=1788,armEnd=1789,headStart=1748,headEnd=1753},
}

local dirIndex={up=1,right=2,down=3,left=4}
local dirDelta={{0,-1},{1,0},{0,1},{-1,0}}
-- IRBO ov21 0x021a4606 / 0x021ab158..0x021ab17c: 0x72=R, 0x73=L, 0x74=U, 0x75=D.
local ledgeDir={[0x72]=2,[0x73]=4,[0x74]=1,[0x75]=3}
-- IRBO ov46 +0xa70: 8-frame vertical hop curve in 1/16-tile world units.
local hopCurve={8,16,8,0,-8,-16,-24,-32}
-- IRBO ov46 +0xb04: 4x4 transition animation table (raw values minus 5).
local transitions={
  [0]={[2]=2,[3]=0},
  [1]={[2]=6,[3]=4},
  [2]={[0]=3,[1]=7},
  [3]={[0]=1,[1]=5},
}
-- IRBO ov46 +0xd70: 3 dragons x 4 states x 6 rail line IDs.
-- For state~=1 entries 1..2 are active and 3..6 are blocked; state==1 blocks all 6.
local dragonLines={
  [0]={
    [0]={0x20,0x1d,0x1e,0x41,0x1f,0x49},
    [1]={0x20,0x1d,0x1e,0x41,0x1f,0x49},
    [2]={0x1f,0x49,0x1e,0x41,0x20,0x1d},
    [3]={0x1e,0x41,0x1f,0x49,0x20,0x1d},
  },
  [1]={
    [0]={0x0a,0x0d,0x0b,0x46,0x0c,0x47},
    [1]={0x0a,0x0d,0x0b,0x46,0x0c,0x47},
    [2]={0x0c,0x47,0x0a,0x0d,0x0b,0x46},
    [3]={0x0b,0x46,0x0a,0x0d,0x0c,0x47},
  },
  [2]={
    [0]={0x2e,0x2f,0x30,0x4a,0x31,0x43},
    [1]={0x2e,0x2f,0x30,0x4a,0x31,0x43},
    [2]={0x31,0x43,0x2e,0x2f,0x30,0x4a},
    [3]={0x30,0x4a,0x2e,0x2f,0x31,0x43},
  },
}
-- Script 242 entries 3..8 and zone 121 triggers 0..5.
local switches={
  {script=3,x=6,y=29,upper=false,dir=3,dx=1,dragon=0,side=1},
  {script=4,x=18,y=29,upper=false,dir=2,dx=-1,dragon=0,side=0},
  {script=5,x=36,y=22,upper=false,dir=3,dx=1,dragon=1,side=0},
  {script=6,x=48,y=22,upper=false,dir=2,dx=-1,dragon=1,side=1},
  {script=7,x=21,y=27,upper=true,dir=3,dx=1,dragon=2,side=0},
  {script=8,x=33,y=27,upper=true,dir=2,dx=-1,dragon=2,side=1},
}
local switchByKey={}
for _,sw in ipairs(switches) do
  switchByKey[(sw.upper and "U:" or "G:")..sw.x..","..sw.y]=sw
end

-- IRBO ov46 +0x508: compute orientation 0..3 from (side0, side1) toggles.
local function stateOf(s0,s1)
  if s0==0 then return s1==0 and 0 or 3 end
  return s1==0 and 2 or 1
end

-- IRBO ov37 +0x140 (command 0x196): initial dragon toggles on zone entry.
function Dragons.initial()
  return {
    [0]={state=3,side0=0,side1=1},
    [1]={state=1,side0=1,side1=1},
    [2]={state=2,side0=1,side1=0},
  }
end

function Dragons.valid(saved)
  if saved==nil then return true end
  if type(saved)~="table" then return false end
  for d=0,2 do
    local entry=saved[d]
    if type(entry)~="table" then return false end
    local s0,s1,st=entry.side0,entry.side1,entry.state
    if (s0~=0 and s0~=1) or (s1~=0 and s1~=1) then return false end
    if st~=0 and st~=1 and st~=2 and st~=3 then return false end
    if st~=stateOf(s0,s1) then return false end
  end
  for k in pairs(saved) do
    if k~=0 and k~=1 and k~=2 then return false end
  end
  return true
end

-- Single source of truth: persisted dragon state lives only in p.services.dragons.
-- Fallback reads return an immutable default without mutating p.
local defaultState=Dragons.initial()

local function readState(p)
  return (p and p.services and p.services.dragons) or defaultState
end

local function writeState(p)
  p.services=p.services or {visited={},claimed={},care={},objects={}}
  if not p.services.dragons then
    p.services.dragons=Dragons.initial()
  end
  return p.services.dragons
end

function Dragons.getState(p)
  return readState(p)
end

function Dragons.setState(p,saved)
  assert(Dragons.valid(saved),"invalid dragon state")
  local target=saved or Dragons.initial()
  local copy={}
  for d=0,2 do
    copy[d]={state=target[d].state,side0=target[d].side0,side1=target[d].side1}
  end
  p.services=p.services or {visited={},claimed={},care={},objects={}}
  p.services.dragons=copy
  return copy
end

function Dragons.reset(p,field)
  local fresh=Dragons.setState(p,Dragons.initial())
  if field then
    field.dragonMotion=nil
    field.dragonAnim=nil
  end
  return fresh
end

function Dragons.state(p,dragon)
  assert(dragon==0 or dragon==1 or dragon==2,"invalid dragon "..tostring(dragon))
  return readState(p)[dragon].state
end

function Dragons.blocked(p)
  local st=readState(p)
  local blk={}
  for d=0,2 do
    local s=st[d].state
    local row=dragonLines[d][s]
    for k=1,6 do
      if s==1 or k>2 then blk[row[k]]=true end
    end
  end
  return blk
end

function Dragons.transition(fromState,toState)
  return transitions[fromState] and transitions[fromState][toState]
end

local function vector(r,at)
  return r.s32(at)/65536,r.s32(at+4)/65536,r.s32(at+8)/65536
end

local function cellRaw(field,x,y,upper)
  if type(x)~="number" or type(y)~="number" or x%1~=0 or y%1~=0 or x<0 or y<0 or x>=64 or y>=64 then return end
  local index=field:cell({map=Dragons.map},floor(x/32),floor(y/32))
  local b=index and field:block(index)
  if not b or not b.grid then return end
  local base=upper and b.upper or b.grid
  if not base then return end
  local pos=(x%32+y%32*32)*8
  return b.r.u16(base+pos),b.r.u16(base+pos+2),b.r.u16(base+pos+4),b.r.u16(base+pos+6)
end

local function railTile(data,rail,d)
  local ln=data.lines[rail]
  if not ln or d%1~=0 or d<0 or d>=ln.length then return end
  local off=ln.offset+4*d
  return data.cells.u16(off),data.cells.u16(off+2)
end

local function railPoint(data,rail,d)
  local ln=data.lines[rail]
  if not ln or d<0 or d>ln.length then return end
  local a,b=data.nodes[ln.start],data.nodes[ln.finish]
  local t=d/ln.length
  if ln.kind==0 then
    return a.x+(b.x-a.x)*t,a.y+(b.y-a.y)*t,a.z+(b.z-a.z)*t
  end
  if ln.angle then
    local radius=ln.radiusA+(ln.radiusB-ln.radiusA)*t
    local scale=radius/sin(ln.angle)
    local u=sin((1-t)*ln.angle)*scale/ln.radiusA
    local v=sin(t*ln.angle)*scale/ln.radiusB
    return ln.cx+(a.x-ln.cx)*u+(b.x-ln.cx)*v,
      ln.cy+(a.y-ln.cy)*u+(b.y-ln.cy)*v,
      ln.cz+(a.z-ln.cz)*u+(b.z-ln.cz)*v
  end
  local ax,az=a.x-ln.cx,a.z-ln.cz
  local bx,bz=b.x-ln.cx,b.z-ln.cz
  local angle=atan2(ax*bz-az*bx,ax*bx+az*bz)*t
  local c,s=cos(angle),sin(angle)
  local start,finish=sqrt(ax*ax+az*az),sqrt(bx*bx+bz*bz)
  local scale=(start+(finish-start)*t)/start
  return ln.cx+(ax*c-az*s)*scale,a.y+(b.y-a.y)*t,ln.cz+(ax*s+az*c)*scale
end

local function decode(field)
  local z=assert(field:zone(Dragons.map))
  assert(z.id==Dragons.zoneId and z.script==242 and z.init==243)
  local arc=field.cart:archive("a/0/7/9")
  assert(arc.count==34)
  local r=Binary.reader(arc.member(Dragons.railIndex))
  local cells=Binary.reader(arc.member(Dragons.railIndex+17))
  local n,m=85,82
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
        links[#links+1]={rail=rail,dir=dir}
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
    local at=trOff+tr*36
    local kind=r.u32(at)
    assert(kind==0 or kind==1 or kind==2)
    local ln={start=st,finish=fi,dir=dir,width=w,length=l,offset=q+4,kind=kind}
    if kind~=0 then
      ln.cx,ln.cy,ln.cz=vector(r,at+4)
      local a,b=nodes[st],nodes[fi]
      if kind==2 then
        local ax,ay,az=a.x-ln.cx,a.y-ln.cy,a.z-ln.cz
        local bx,by,bz=b.x-ln.cx,b.y-ln.cy,b.z-ln.cz
        local cx,cy,cz=ay*bz-az*by,az*bx-ax*bz,ax*by-ay*bx
        local cross=sqrt(cx*cx+cy*cy+cz*cz)
        assert(cross>0)
        ln.angle=atan2(cross,ax*bx+ay*by+az*bz)
        ln.radiusA=sqrt(ax*ax+ay*ay+az*az)
        ln.radiusB=sqrt(bx*bx+by*by+bz*bz)
      end
    end
    lines[i]=ln
    q=ln.offset+4*w*l
  end
  assert(q==cells.size)
  local data={nodes=nodes,lines=lines,count=m,cells=cells,joints={[false]={},[true]={}},jointLayer={}}
  -- Map every rail attr==163 joint to its verified grid or upper plane.
  for i=0,m-1 do
    for d=0,lines[i].length-1 do
      local attr,fl=railTile(data,i,d)
      if attr==163 and fl%2==0 then
        local wx,_,wz=railPoint(data,i,d)
        local gx,gz=floor(wx),floor(wz)
        local _,_,ga=cellRaw(field,gx,gz,false)
        local _,_,ua=cellRaw(field,gx,gz,true)
        assert(ga==163 or ua==163,"Unmatched rail joint")
        local up=(ua==163 and ga~=163)
        data.joints[up][gz*64+gx]={rail=i,d=d}
        data.jointLayer[i*100+d]=up
      end
    end
  end
  -- Record each actor's collision plane and flat height.
  local actorPlanes={}
  for _,a in ipairs(z.list) do
    local _,gh,_,gf=cellRaw(field,a.x,a.y,false)
    local _,uh,_,uf=cellRaw(field,a.x,a.y,true)
    local up=(gf and gf%2==1 and uf and uf%2==0) and true or false
    actorPlanes[a.id]={upper=up,height=up and uh or gh}
  end
  data.actorPlanes=actorPlanes
  return data
end

function Dragons.load(field)
  if field.dragonData==nil then
    local ok,res=pcall(decode,field)
    field.dragonData=ok and res or false
  end
  if not field.dragonData then return nil,Dragons.missing end
  return field.dragonData
end

function Dragons.available(field)
  local data,err=Dragons.load(field)
  if not data then return nil,err end
  local okView,viewErr=require("src.core.game5.field.DragonView").load(field)
  if not okView then return nil,viewErr or Dragons.missing end
  return true
end

-- IRBO ov46 +0xa18: foreground upper-dragon elements fade/hide when player
-- is at ground height (<=4 tiles) in x>=16, z>=30.
function Dragons.foregroundHidden(x,yHeight,z)
  return yHeight<=4 and x>=16 and z>=30
end

function Dragons.actorPlane(field,actorId)
  local data=Dragons.load(field)
  return data and data.actorPlanes[actorId]
end

function Dragons.attribute(field,p,x,y)
  local data=Dragons.load(field)
  if not data or p.map~=Dragons.map then return end
  if p.rail~=nil then
    if y~=0 then return end
    return railTile(data,p.rail,x)
  end
  local _,_,a,fl=cellRaw(field,x,y,p.upper==true)
  return a,fl
end

local function actorAt(field,p,x,y,upper,height)
  local data=Dragons.load(field)
  local z=field:zone(Dragons.map)
  if not data or not z then return end
  for _,a in ipairs(field:actors(p)) do
    if not a.hidden and a.id~=9 and a.x==x and a.y==y then
      local info=data.actorPlanes[a.id]
      if info and info.upper==upper and (height==nil or info.height==height) then
        return a
      end
    end
  end
end

local function signAt(field,x,y,upper)
  if upper then return end
  local z=field:zone(Dragons.map)
  if not z then return end
  for _,s in ipairs(z.signs) do
    if s.x==x and s.y==y then return s end
  end
end

function Dragons.objectAt(field,p,x,y)
  if p.map~=Dragons.map or p.rail~=nil then return end
  local up=p.upper==true
  local _,h=cellRaw(field,p.x,p.y,up)
  local a=actorAt(field,p,x,y,up,h)
  if a then return a end
  return signAt(field,x,y,up)
end

local function warpAt(field,x,y,upper)
  if upper then return end
  local z=field:zone(Dragons.map)
  if not z then return end
  for i=0,z.warpCount-1 do
    local w=z.warps[i]
    if x>=w.x and x<w.x+w.width and y>=w.y and y<w.y+w.height then return w end
  end
end

-- Height continuity verified across zone 121 blocks 529, 614, 615, 616:
-- flat tiles match exact hi16; east-west stairs bridge horizontally and never
-- connect laterally to Drayden's elevated platform (hi16==1257).
local function canWalkGrid(field,x,y,up,nx,ny,up2)
  local l1,h1,_,f1=cellRaw(field,x,y,up)
  local l2,h2,_,f2=cellRaw(field,nx,ny,up2)
  if not f1 or not f2 or f1%2~=0 or f2%2~=0 then return false end
  if l1==0 and l2==0 then return h1==h2 end
  if x==nx then return l1~=0 and l2~=0 and h1==h2 end
  if h1==1257 or h2==1257 then return false end
  return true
end

local function tryNodeLink(data,nid,dir,blk)
  for _,lk in ipairs(data.nodes[nid].links) do
    if lk.dir==dir and not blk[lk.rail] then
      local nln=data.lines[lk.rail]
      return lk.rail,(nln.start==nid) and 0 or (nln.length-1)
    end
  end
end

local function railAdvance(data,rail,d,dir,blk)
  local ln=data.lines[rail]
  if not ln then return end
  local turn=(dir-ln.dir)%4
  if turn==0 or turn==2 then
    local fwd=(turn==0)
    local nd=d+(fwd and 1 or -1)
    if nd>=0 and nd<ln.length then
      if blk[rail] then return end
      return rail,nd
    end
    return tryNodeLink(data,fwd and ln.finish or ln.start,dir,blk)
  end
  if d==0 then
    local nr,nd=tryNodeLink(data,ln.start,dir,blk)
    if nr then return nr,nd end
  end
  if d==ln.length-1 then
    local nr,nd=tryNodeLink(data,ln.finish,dir,blk)
    if nr then return nr,nd end
  end
end

function Dragons.tile(field,p,x,y,rail)
  local data,err=Dragons.load(field)
  if not data then return "wall",err end
  if p.map~=Dragons.map then return "wall" end
  local r=rail~=nil and rail or p.rail
  if r~=nil then
    if p.upper or y~=0 then return "wall" end
    if Dragons.blocked(p)[r] then return "wall" end
    local _,fl=railTile(data,r,x)
    if not fl or fl%2==1 then return "wall" end
    return "floor"
  end
  local up=p.upper==true
  local _,h,_,fl=cellRaw(field,x,y,up)
  if not fl or fl%2==1 then return "wall" end
  local a=actorAt(field,p,x,y,up,h)
  if a then return a.kind end
  local w=warpAt(field,x,y,up)
  if w then
    if not up and p.x==x and p.y==y then return "floor" end
    local target=field:warp(p,w.zone,w.anchor)
    return target or "wall"
  end
  if signAt(field,x,y,up) then return "sign" end
  return "floor",nil,up or nil
end

function Dragons.step(field,p,dir)
  local data,err=Dragons.load(field)
  if not data then return "wall",nil,nil,nil,err end
  local dIdx=dirIndex[dir]
  if p.map~=Dragons.map or not dIdx then return "wall" end
  local dx,dy=dirDelta[dIdx][1],dirDelta[dIdx][2]
  local blk=Dragons.blocked(p)

  if p.rail~=nil then
    if blk[p.rail] then return "wall" end
    local curAttr,curFl=railTile(data,p.rail,p.x)
    if not curFl or curFl%2==1 then return "wall" end
    local nr,nd=railAdvance(data,p.rail,p.x,dIdx,blk)
    if nr then
      local a,fl=railTile(data,nr,nd)
      if fl and fl%2==0 then return "floor",nd,0,nr,nil,nil end
      if a and ledgeDir[a]==dIdx then
        local nr2,nd2=railAdvance(data,nr,nd,dIdx,blk)
        if nr2 then
          local _,fl2=railTile(data,nr2,nd2)
          if fl2 and fl2%2==0 then return "floor",nd2,0,nr2,nil,nil,true end
        end
      end
    end
    if curAttr==163 then
      local wx,_,wz=railPoint(data,p.rail,p.x)
      local gx,gz=floor(wx),floor(wz)
      local nx,nz=gx+dx,gz+dy
      local up=data.jointLayer[p.rail*100+p.x]
      if canWalkGrid(field,gx,gz,up,nx,nz,up) then
        local _,nh=cellRaw(field,nx,nz,up)
        local obj=actorAt(field,p,nx,nz,up,nh)
        if obj then return obj.kind,nx,nz,nil,nil,up or nil end
        local w=warpAt(field,nx,nz,up)
        if w then
          local target=field:warp(p,w.zone,w.anchor)
          return target or "wall",nx,nz,nil,nil,up or nil
        end
        return "floor",nx,nz,nil,nil,up or nil
      end
    end
    return "wall"
  end

  local up=p.upper==true
  local nx,ny=p.x+dx,p.y+dy
  local _,h1,ca,cf=cellRaw(field,p.x,p.y,up)
  if not cf or cf%2==1 then return "wall" end

  -- Check direct step on current plane, or plane switch across the S056 stairs.
  for _,up2 in ipairs({up,not up}) do
    if up2==up or (p.y>=7 and p.y<=8 and p.x>=24 and p.x<=31 and nx>=24 and nx<=31) then
      if canWalkGrid(field,p.x,p.y,up,nx,ny,up2) then
        local _,nh=cellRaw(field,nx,ny,up2)
        local obj=actorAt(field,p,nx,ny,up2,nh)
        if obj then return obj.kind,nx,ny,nil,nil,up2 or nil end
        local w=warpAt(field,nx,ny,up2)
        if w then
          local target=field:warp(p,w.zone,w.anchor)
          return target or "wall",nx,ny,nil,nil,up2 or nil
        end
        if signAt(field,nx,ny,up2) then return "sign",nx,ny,nil,nil,up2 or nil end
        return "floor",nx,ny,nil,nil,up2 or nil
      end
    end
  end

  -- Grid or upper ledge jump (0x72=R, 0x73=L, 0x74=U, 0x75=D).
  local _,_,na=cellRaw(field,nx,ny,up)
  if na and ledgeDir[na]==dIdx then
    local lx,ly=nx+dx,ny+dy
    local _,lh,_,lfl=cellRaw(field,lx,ly,up)
    if lfl and lfl%2==0 and lh==h1 and not actorAt(field,p,lx,ly,up,lh) then
      return "floor",lx,ly,nil,nil,up or nil,true
    end
  end

  -- Board rail from attr==163 joint on current plane.
  if ca==163 then
    local j=data.joints[up][p.y*64+p.x]
    if j and not blk[j.rail] then
      local nr,nd=railAdvance(data,j.rail,j.d,dIdx,blk)
      if nr then
        local _,rfl=railTile(data,nr,nd)
        if rfl and rfl%2==0 then return "floor",nd,0,nr,nil,nil end
      end
    end
  end

  return "wall"
end

function Dragons.world(field,p,x,y,rail)
  local data=Dragons.load(field)
  local r=rail~=nil and rail or p.rail
  if data and r~=nil then return railPoint(data,r,x) end
end

-- Verified IRBO surface heights from DragonView.props + Model:skin():
-- kind=0 flat records map 4->-16 (lower pads), 14->16 (lower triggers, +32 hop),
-- 406->80 (upper pads), 101->96 (upper deck), 586->112 (upper triggers, +32 hop),
-- 1257->192 (leader platform). Horizontal slopes (kind 4 or 24) return tile midpoints.
local slopeHeight={
  [false]={
    [4]={[118]=8,[119]=8,[7]=-8,[76]=-8},
    [24]={[69]=8,[2]=8,[47]=-8,[71]=-8},
  },
  [true]={
    [4]={[2]=104,[71]=88},
    [24]={[115]=104,[1258]=88},
  },
}

function Dragons.height(field,p,x,y,upper)
  if p.map~=Dragons.map then return 0 end
  local data=Dragons.load(field)
  if p.rail~=nil and data then
    local _,wy=railPoint(data,p.rail,x or p.x)
    return (wy or 0)*16
  end
  local up=upper==true
  local kind,h=cellRaw(field,floor((x or p.x)+0.5),floor((y or p.y)+0.5),up)
  if kind==0 then
    if h==1257 then return 192
    elseif h==586 then return 112
    elseif h==406 then return 80
    elseif h==101 then return 96
    elseif h==14 then return 16
    elseif h==4 then return -16 end
    return 0
  end
  local byKind=slopeHeight[up][kind]
  return byKind and byKind[h] or 0
end

function Dragons.switchAt(p)
  if p.map~=Dragons.map or p.rail~=nil then return end
  return switchByKey[(p.upper and "U:" or "G:")..p.x..","..p.y]
end

function Dragons.motion(field,time)
  local m=field and field.dragonMotion
  if not m then return end
  local t=math.max(0,math.min(1,(time-m.start)/m.duration))
  local frame=math.min(#hopCurve,floor(t*#hopCurve)+1)
  return {
    x=m.fromX+(m.toX-m.fromX)*t,
    y=m.y,
    heightOffset=hopCurve[frame],
    dir=m.dir,
    t=t,
  }
end

local function effect(g,id)
  if g and g.audio and g.audio.effect then g.audio:effect(id) end
end

-- Install verified IRBO commands 0x196..0x19a into the Gym script table.
function Dragons.install(C)
  -- 0x196 (ov10 -> ov37 +0x140): initialize/reset dragon states on zone entry.
  C[0x196]=function(s)
    assert(s.zone.id==Dragons.zoneId,"unsupported dragon init")
    assert(Dragons.available(s.g.field),Dragons.missing)
    Dragons.reset(s.g.player,s.g.field)
  end

  -- 0x198 (ov21 -> ov46 +0x49c): 8-frame hop from switch trigger onto switch pad.
  C[0x198]=function(s)
    local rawDir=s:word()
    local g=s.g
    local p=g.player
    assert(s.zone.id==Dragons.zoneId and (rawDir==2 or rawDir==3),"invalid dragon hop")
    assert(Dragons.available(g.field),Dragons.missing)
    local sw=Dragons.switchAt(p)
    assert(sw and sw.dir==rawDir,"not at matching dragon switch trigger")
    local toX=p.x+sw.dx
    local _,_,_,fl=cellRaw(g.field,toX,p.y,p.upper==true)
    assert(fl and fl%2==0,"blocked dragon hop landing")
    effect(g,Dragons.sfx.hop)
    g.field.dragonMotion={
      fromX=p.x,toX=toX,y=p.y,dir=rawDir==2 and "left" or "right",
      start=g.time or 0,duration=8/30,
    }
    local ok,err=pcall(Scenes.timed,g,"wipe",8/30)
    g.field.dragonMotion=nil
    if not ok then error(err,0) end
    p.x=toX
    effect(g,Dragons.sfx.switch)
  end

  -- 0x197 (ov21 -> ov46 +0x3c8): press dragon arm switch (2 immediate words).
  C[0x197]=function(s)
    local dragon,side=s:word(),s:word()
    local g=s.g
    assert(s.zone.id==Dragons.zoneId and dragon<=2 and side<=1,"invalid dragon switch")
    assert(Dragons.available(g.field),Dragons.missing)
    effect(g,Dragons.sfx.switch)
    g.field.dragonAnim={kind="switch",dragon=dragon,side=side,start=g.time or 0,duration=27/30}
    local ok,err=pcall(Scenes.timed,g,"wipe",27/30)
    g.field.dragonAnim=nil
    if not ok then error(err,0) end
  end

  -- 0x19a (ov21 -> ov46 +0x410): toggle dragon arm side (2 value operands).
  C[0x19a]=function(s)
    local dragon,side=s:value(),s:value()
    local g=s.g
    assert(s.zone.id==Dragons.zoneId and dragon<=2 and side<=1,"invalid dragon arm")
    assert(Dragons.available(g.field),Dragons.missing)
    local st=writeState(g.player)[dragon]
    local key=side==0 and "side0" or "side1"
    local nextVal=st[key]==0 and 1 or 0
    effect(g,Dragons.sfx.armStart)
    g.field.dragonAnim={kind="arm",dragon=dragon,side=side,value=nextVal,start=g.time or 0,duration=41/30}
    local ok,err=pcall(Scenes.timed,g,"wipe",41/30)
    g.field.dragonAnim=nil
    if not ok then error(err,0) end
    st[key]=nextVal
    effect(g,Dragons.sfx.armEnd)
  end

  -- 0x199 (ov21 -> ov46 +0x458): rotate dragon head & apply blocked rail lines.
  C[0x199]=function(s)
    local dragon=s:value()
    local g=s.g
    assert(s.zone.id==Dragons.zoneId and dragon<=2,"invalid dragon head")
    assert(Dragons.available(g.field),Dragons.missing)
    local st=writeState(g.player)[dragon]
    local nextState=stateOf(st.side0,st.side1)
    local clip=assert(Dragons.transition(st.state,nextState),"invalid dragon transition")
    effect(g,Dragons.sfx.headStart)
    g.field.dragonAnim={kind="head",dragon=dragon,from=st.state,to=nextState,clip=clip,start=g.time or 0,duration=81/30}
    local ok,err=pcall(Scenes.timed,g,"wipe",81/30)
    g.field.dragonAnim=nil
    if not ok then error(err,0) end
    st.state=nextState
    effect(g,Dragons.sfx.headEnd)
  end
end

function Dragons.verify(field)
  local data,err=Dragons.load(field)
  if not data then return nil,err end
  local z=field:zone(Dragons.map)
  if not z or z.warpCount~=3 then return nil,"unexpected zone 121 warps" end
  local found=0
  for _,tr in ipairs(z.triggers) do
    for _,sw in ipairs(switches) do
      if tr.script==sw.script and tr.x==sw.x and tr.y==sw.y then found=found+1 end
    end
  end
  if found~=#switches then return nil,"missing dragon switch triggers" end
  local joints=0
  for _ in pairs(data.jointLayer) do joints=joints+1 end
  if joints~=21 then return nil,"unexpected rail joint count "..joints end
  local drayden=z.actors[4]
  if not drayden or drayden.x~=27 or drayden.y~=2 then return nil,"missing leader actor 4" end
  return {nodes=85,lines=data.count,switches=found,joints=joints}
end

return Dragons
