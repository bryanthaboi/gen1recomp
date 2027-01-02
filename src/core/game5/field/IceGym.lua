-- Zone 114 combines ordinary ice, scripted turntables and isolated rail
-- runs. Only the two ends of a run are places on the walkable grid.
local RailData=require("src.core.game5.field.RailData")
local Scenes=require("src.core.game5.Scenes")
local IceGym={missing="Missing or damaged Gym switch data. Please re-import Black."}
local map="zone:114"
local storage="zone:192"
local floor=math.floor
local dirs={"up","right","down","left"}
local delta={up={0,-1},right={1,0},down={0,1},left={-1,0}}
-- Overlay 45 +0x4a0. Command 195 selects a switch and its required state.
local conditions={[0]={0,0},{0,1},{1,0},{1,1},{2,0},{2,0},{2,1},{2,1}}
local function key(x,y,dir) return (y*64+x)..dir end

-- Follow the links in path 2, retaining the lateral lane on the three-wide
-- crossings. Attribute 163 marks the boundary at both ends. The WB grid
-- also marks both ends of a reversible crossing, but only the entrance of
-- the long slide back to the door.
local function decode(field)
  local data=assert(RailData.ice(field.cart))
  local starts,paths={},{}
  for i=0,data.count-1 do
    local line=data.lines[i]
    starts[line.start]=i
  end
  local function index(first,lane)
    local line=data.lines[first]
    local path={}
    local seen={}
    local i=first
    while i do
      assert(not seen[i])
      seen[i]=true
      local segment=data.lines[i]
      for d=0,segment.length-1 do
        local attr,flags=RailData.tile(data,i,d,lane)
        if #path>0 or attr==163 then
          assert(flags%2==0 and (attr==24 or attr>=163 and attr<=168))
          local x,h,y=RailData.point(data,i,d,lane)
          local pt={x=x-0.5,y=y-0.5,h=h*16,rail=i,d=d,lane=lane}
          path[#path+1]=pt
          if attr==163 and #path>1 then
            local a=path[1]
            local dir=dirs[line.dir]
            local back=dirs[(line.dir+1)%4+1]
            local p={map=map}
            local grid=field:attribute(p,a.x,a.y)==163
            paths[key(a.x,a.y,dir)]={path=path,scripted=not grid}
            if grid and field:attribute(p,pt.x,pt.y)==163 then
              paths[key(pt.x,pt.y,back)]={path=path,reverse=true,scripted=false}
            end
            return
          end
        end
      end
      i=starts[segment.finish]
    end
    assert(#path==0,"Incomplete ice path")
  end
  for i=0,data.count-1 do
    local line=data.lines[i]
    if #data.nodes[line.start].links==1 then
      for lane=-line.startWidth,line.startWidth do index(i,lane) end
    end
  end
  return {paths=paths,data=data}
end

function IceGym.available(field)
  if field.icePaths then return true end
  local ok,paths=pcall(decode,field)
  if not ok or not require("src.core.game5.field.IceGymView").load(field) then return nil,IceGym.missing end
  field.icePaths=paths
  return true
end

local function ride(field,p,dir,scripted)
  if not IceGym.available(field) then return nil,IceGym.missing end
  local run=field.icePaths.paths[key(p.x,p.y,dir)]
  if not run or run.scripted~=scripted then return end
  local path=run.path
  local target=path[run.reverse and 1 or #path]
  if field:tile(p,target.x,target.y)~="floor" then return end
  return {kind="floor",from={x=p.x,y=p.y},x=0,y=0,elapsed=0,
    duration=(#path-1)*4/30,ice=run,target=target}
end

function IceGym.step(field,p,dir,x,y)
  if p.map==map and field:attribute(p,p.x,p.y)==163 then
    local motion,err=ride(field,p,dir,false)
    if motion then return "floor",motion.target.x,motion.target.y,nil,nil,nil,motion end
    if err then return "wall",x,y,nil,err end
  end
  return "wall",x,y
end

function IceGym.activate(g,index)
  local p=g.player
  local pair=assert(conditions[index],"Invalid ice ramp")
  assert(p.map==map and not g.motion,"Unexpected ice ramp")
  if (p.vars[0x4001+pair[1]] or 0)~=pair[2] then return false end
  local motion,err=ride(g.field,p,p.dir,true)
  assert(motion,err or "Blocked ice ramp")
  g.motion=motion
  return true
end

-- The turntable's animation finishes before script 228 moves its two
-- collision actors and writes the new switch variable. Those ordinary
-- script records are also the entire persistent puzzle state.
local function animate(s,button)
  local g,id=s.g,s:value()
  local field=g.field
  assert(g.player.map==map and id>=0 and id<3,"Invalid Gym switch")
  assert(IceGym.available(field))
  local state=s:read(0x4001+id)
  assert(state==0 or state==1,"Invalid Gym switch state")
  -- ov45 +0x478 and +0x508. Buttons reference members 8 then 7.
  local clip=button and 8-state or (id==1 and 3 or 5)+state
  local frames=field.iceResources[clip].frames
  local finish=g.time+frames/30
  if not button then g.audio:effect(0x6d0) end
  field.iceTurn={index=id,clip=clip,started=g.time,frames=frames}
  repeat Scenes.timed(g,"wipe",finish-g.time) until g.time+1e-8>=finish
  field.iceTurn=nil
  if not button then g.audio:effect(0x6f0) end
end

function IceGym.install(C)
  C[0x193]=function(s) animate(s,true) end
  C[0x194]=function(s) animate(s,false) end
end

function IceGym.uses(p)
  return p.map==map or p.map==storage or
    (p.season==4 and (p.map=="zone:113" or p.map=="zone:345"))
end

local function at(p,x,y,upper)
  return setmetatable({x=x,y=y,upper=upper},{__index=function(_,name)
    if name~="upper" then return p[name] end
  end})
end

local function nextFloor(field,p,x,y,dir,upper)
  local d=delta[dir]
  local probe=at(p,x,y,upper)
  x,y=x+d[1],y+d[2]
  local kind,_,deck=field:tile(probe,x,y)
  if kind=="floor" then return x,y,deck end
end

-- A slide continues only while standing on ice. Resolve each new step
-- through Field so that a moved actor, closed gate or wall stops it.
function IceGym.advance(g,motion)
  local p,field=g.player,g.field
  if not IceGym.uses(p) then return false end
  if motion.ice then
    local t=motion.target
    -- If occupancy changed during transit, consume this tick at the
    -- original position without dispatching the entry trigger again.
    if field:tile(p,t.x,t.y)~="floor" then return true end
    local path=motion.ice.path
    local prev=path[motion.ice.reverse and 2 or #path-1]
    p.x,p.y=t.x,t.y
    p.dir=t.x==prev.x and (t.y>prev.y and "down" or "up") or (t.x>prev.x and "right" or "left")
    return false
  end
  if field:attribute(p,p.x,p.y)~=24 then return false end
  local x,y,upper=nextFloor(field,p,p.x,p.y,p.dir,p.upper)
  if not x then return false end
  g.motion={x=p.x-x,y=p.y-y,elapsed=0,duration=4/30,kind="floor",from=motion.from}
  p.x,p.y,p.upper=x,y,upper
  return true
end

-- Touch planning stops at script entries, just like a directional step.
function IceGym.preview(field,p,dir)
  if not IceGym.uses(p) then return end
  local x,y,upper=nextFloor(field,p,p.x,p.y,dir,p.upper)
  if not x then
    if p.map==map and field:attribute(p,p.x,p.y)==163 then
      local m=ride(field,p,dir,false)
      if m then return m.target.x,m.target.y end
    end
    return
  end
  while field:attribute(at(p,x,y,upper),x,y)==24 do
    local nx,ny,deck=nextFloor(field,p,x,y,dir,upper)
    if not nx then break end
    x,y,upper=nx,ny,deck
  end
  return x,y,upper
end

-- WB surface indices in blocks 527, 606 and 607. The stairs interpolate
-- between adjacent deck heights at the middle of each tile.
function IceGym.height(field,x,y)
  x,y=floor(x+0.5),floor(y+0.5)
  local block=field:block((field:cell({map=map},floor(x/32),floor(y/32))))
  if not block or not block.grid then return 0 end
  local at=block.grid+(x%32+y%32*32)*8
  local slope,level=block.r.u16(at),block.r.u16(at+2)
  if slope==4 and level==103 then return (x-25.5)*16 end
  if slope==24 and level==0 then return (47.5-x)*16 end
  if slope==8 and level==2 then return (49.5-y)*16 end
  if slope==40 and level==266 then return 96+(20.5-y)*8 end
  return ({[101]=96,[463]=48,[586]=112})[level] or 0
end

function IceGym.position(field,p,motion)
  local h=IceGym.height(field,p.x,p.y)
  if not motion then return p.x,p.y,h end
  local t=math.min(1,motion.elapsed/motion.duration)
  if motion.ice then
    local path=motion.ice.path
    local d=(motion.ice.reverse and 1-t or t)*(#path-1)
    local a=path[floor(d)+1]
    local x,height,z=RailData.point(field.icePaths.data,a.rail,a.d+d-floor(d),a.lane)
    return x-0.5,z-0.5,height*16
  end
  local x,y=motion.x,motion.y
  local start=IceGym.height(field,p.x+x,p.y+y)
  return p.x+x*(1-t),p.y+y*(1-t),start+(h-start)*t
end

return IceGym
