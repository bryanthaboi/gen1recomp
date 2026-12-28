-- Convert pen positions on the field screen into tiles using the live
-- G3dCamera. Re-plan one step at a time, so moving NPCs, terrain changes
-- and transitions are resolved by the real field controller.
local bit=require("bit")
local Walk={}
local direction={[0]=64,128,32,16}
local function normalize(x,y,z)
  local length=math.sqrt(x*x+y*y+z*z)
  if length<1e-6 then return 0,0,0 end
  return x/length,y/length,z/length
end

local function cross(x,y,z,a,b,c)
  return normalize(y*c-z*b,z*a-x*c,x*b-y*a)
end

local function basis(camera)
  local c=camera
  if c[9]~=0 or c[10]<=0 or c[11]<=0 or c[12]<=0 then return end
  local fx,fy,fz=normalize(c[6]-c[0],c[7]-c[1],c[8]-c[2])
  local rx,ry,rz=cross(fx,fy,fz,c[3],c[4],c[5])
  local ux,uy,uz=cross(rx,ry,rz,fx,fy,fz)
  return {fx,fy,fz,rx,ry,rz,ux,uy,uz,c[10]/c[11],c[12],c[0],c[1],c[2]}
end

local function tile(b,x,y,h)
  local dx=(x-128)*b[10]*b[11]/128
  local dy=(96-y)*b[10]/96
  local vy=b[2]+dx*b[5]+dy*b[8]
  if math.abs(vy)<1e-6 then return end
  local t=(h/16-b[13])/vy
  if t<=0 then return end
  return math.floor(b[12]+(b[1]+dx*b[4]+dy*b[7])*t),
    math.floor(b[14]+(b[3]+dx*b[6]+dy*b[9])*t)
end

local function worldProject(b,x,y,z)
  local a,c,d=x-b[12],y-b[13],z-b[14]
  local dist=a*b[1]+c*b[2]+d*b[3]
  if dist<=0 then return end
  local scale=96/(dist*b[10])
  return 128+(a*b[4]+c*b[5]+d*b[6])*128/(dist*b[10]*b[11]),
    96-(a*b[7]+c*b[8]+d*b[9])*scale,scale
end

local function project(b,x,z,h)
  return worldProject(b,x+0.5,h/16,z+0.5)
end

local curvedMap=0x40000000
local function curved(f) return bit.band(f.map,curvedMap)~=0 end

function Walk.project(frame,x,z,h)
  local b=basis(frame.camera)
  if b and not curved(frame) then return project(b,x,z,h or frame.height) end
end

function Walk.tap(game,x,y)
  local f=game.native.displayFrame or game.native.frame
  local b=basis(f.camera)
  if not b then return end
  local tx,tz
  if not curved(f) then
    tx,tz=tile(b,x,y,f.height)
    if tx and math.abs(tx-f.x)+math.abs(tz-f.z)>48 then tx,tz=nil,nil end
  end
  game.route={x=tx,z=tz,h=f.height,map=f.map,zone=f.zone,kind=0,inspect=true,
    sx=x,sy=y,basis=b,age=0,started=f.frame}
end

-- Castelia and Skyarrow use rail coordinates. On ordinary maps height
-- can also change mid-route. Project reachable tiles at their own height
-- before falling back to the ray through the player's horizontal plane.
local function surfaces(r,listing)
  local points={}
  local approaches=r.zone==108 and {} -- Mistralton Gym
  local best=math.huge
  for id,x,z,h,a,b,c in listing:gmatch("point (%-?%d+) (%-?%d+) (%-?%d+) (%-?%d+) (%-?%d+) (%-?%d+) (%-?%d+)") do
    local wx,wy,wz=tonumber(a)/65536,tonumber(b)/65536,tonumber(c)/65536
    local sx,sy,size=worldProject(r.basis,wx,wy,wz)
    if sx and size>0 then
      local dx,dy=(r.sx-sx)/size,(r.sy-sy)/size
      local score=dx*dx+dy*dy
      if id:sub(1,1)~="-" then
        if not points[id] or score<points[id].score then
          points[id]={sx,sy,size,wx,wy,wz,score=score,x=tonumber(x),z=tonumber(z)}
        end
      else
        if approaches and id=="-1" then approaches[x..","..z..","..h]=true end
        -- A spiral staircase can hide walkable floor beneath it. Prefer
        -- the nearer surface across layers and the closest tile center
        -- within a layer (scale is inversely proportional to eye depth).
        local front=r.front or 0
        if math.abs(dx)<=0.72 and math.abs(dy)<=0.72
            and (size>front*1.12 or size*1.12>=front and score<best) then
          best=score
          r.front=size
          r.x,r.z,r.h=tonumber(x),tonumber(z),tonumber(h)
          r.wx,r.wy,r.wz=wx,wy,wz
          r.targetMap=id=="-2" and bit.bxor(r.map,curvedMap) or r.map
        end
      end
    end
  end
  return points,approaches
end

-- The floor in the middle of a slide or jump isn't a place the player
-- can stand. Choose the cheapest crossing through the tapped tile and
-- let the cartridge move the player to its landing.
local function crossing(r,listing)
  local best=math.huge
  for kind,a,b,h,x,z,y,cost in listing:gmatch("\n([sl]%a+) (%-?%d+) (%-?%d+) (%-?%d+) (%-?%d+) (%-?%d+) (%-?%d+) (%d+)") do
    a,b,h,x,z,y,cost=tonumber(a),tonumber(b),tonumber(h),tonumber(x),tonumber(z),tonumber(y),tonumber(cost)
    if cost<best then
      local tx,tz=tile(r.basis,r.sx,r.sy,h)
      if tx and (a==x and tx==a and (tz-b)*(tz-z)<0
          or b==z and tz==b and (tx-a)*(tx-x)<0) then
        best=cost
        r.x,r.z,r.h=x,z,y
        r.ice,r.ledge=kind=="slide",kind=="ledge"
        r.targetMap=bit.band(r.map,bit.bnot(curvedMap))
        -- Show the marker at the tap even if the landing is offscreen.
        r.wx,r.wy,r.wz=tx+0.5,h/16,tz+0.5
      end
    end
  end
end

-- A person may stand on the ray above the tapped floor. Walk up to the
-- correct side, then press A. Door and stair triggers use their own goals.
local function pick(r,listing)
  local points,approaches=surfaces(r,listing)
  if not r.wx then crossing(r,listing) end
  local floorFound=r.wx~=nil
  local best=math.huge
  for line in listing:gmatch("[^\n]+") do
    local id,kind,x,z,h=line:match("^object (%d+) (%d+) (%-?%d+) (%-?%d+) (%-?%d+) ")
    if id then
      x,z,h,kind=tonumber(x),tonumber(z),tonumber(h),tonumber(kind)
      local key,w,d,face,machine,push=line:match(" pick (%d+) (%d+) (%d+) ?(%-?%d*) ?(%d*) ?(%d*)$")
      if r.zone==114 and machine=="1" then
        r.ramps=r.ramps or {}
        r.ramps[x..","..z]=true
      end
      local p=points[id]
      local sx,sy,size
      if p then sx,sy,size,x,z=p[1],p[2],p[3],p.x,p.z
      elseif not curved(r) then
        -- A door mat or a bridge exit can cover multiple tiles. Pick
        -- the nearest part of the footprint instead of its corner.
        if key and (w~="1" or d~="1") then
          local tx,tz=tile(r.basis,r.sx,r.sy,h)
          if tx then
            x=math.max(x,math.min(tx,x+tonumber(w)-1))
            z=math.max(z,math.min(tz,z+tonumber(d)-1))
            -- A descending stair has a trigger across its near lip.
            -- A click in the opening behind it also means "go down".
            if kind==0 and not floorFound then
              if tx==x and (face=="0" and tz==z+1 or face=="1" and tz==z-1) then z=tz end
              if tz==z and (face=="2" and tx==x+1 or face=="3" and tx==x-1) then x=tx end
            end
          end
        end
        sx,sy,size=project(r.basis,x,z,h)
      end
      -- A seamless border marker is just a suggested crossing point.
      -- It must not swallow a tap on the ground behind the line.
      local border=kind==1 and key and bit.rshift(tonumber(key),28)==4 -- KEY_BORDER
      if sx and (kind<=4 or kind==6) and not (border and floorFound)
          and (not r.front or size*1.12>=r.front) then
        local dx,dy=(r.sx-sx)/size,(r.sy-sy)/size
        local door=kind<=1
        local height=kind==2 and 1.65 or kind==4 and 1.4 or door and 1.2 or 1
        -- A floor warp with no facing direction (e.g. the centre of
        -- a sand pit) has no upright sprite over the tile behind it.
        if floorFound and (door and face=="0" or kind==0 and face=="-1") then height=0.45 end
        local score=dx*dx+(dy+height*0.4)^2
        local hit=math.abs(dx)<=0.55 and dy>=-height and dy<=0.4
        if approaches and machine=="4" then
          -- The same cannon fires different ways from different sides.
          -- Hit the whole barrel, but only board from a reachable lip.
          local a=face=="2" and -1 or face=="3" and 1 or 0
          local b=face=="0" and -1 or face=="1" and 1 or 0
          local cx,cy,k=project(r.basis,x-a,z-b,h)
          hit=approaches[(x+a)..","..(z+b)..","..h] and cx
            and math.abs(r.sx-cx)<=k*1.75 and r.sy>=cy-k*3.2 and r.sy<=cy+k*0.8
        end
        -- A story guide can represent a person on a different floor at
        -- this lever's tile. The lever itself is what is visible here.
        if machine=="2" or kind==4 and r.person and r.x==x and r.z==z and r.h==h then
          score=score-0.5
        end
        if hit and score<best then
          best=score
          r.x,r.z,r.h=x,z,h
          r.wx,r.wy,r.wz=p and p[4],p and p[5],p and p[6]
          r.kind,r.id,r.use=2,tonumber(id),not door
          r.key=key and key~="0" and bit.tobit(tonumber(key)) or nil
          r.person=kind==2
          r.hop=machine=="3" or push=="1" -- ACC_MACHINE_HOP or an active Strength boulder
        end
      end
    end
  end
end

function Walk.destination(g)
  local r=g.route
  if not r or r.inspect or r.picking or not r.x then return end
  local f=g.native.displayFrame or g.native.frame
  if r.wx then
    local b=basis(f.camera)
    if b then return worldProject(b,r.wx,r.wy,r.wz) end
  else return Walk.project(f,r.x,r.z,r.h) end
end

function Walk.draw(g)
  local x,y,size=Walk.destination(g)
  if not x or size<1 then return end
  local zoom=g.native.displayZoom or g.field.zoom
  x,y=128+(x-128)*zoom,96+(y-96)*zoom
  local age=g.native.frame.frame-g.route.started
  local w=math.floor(math.min(28,size*zoom*(0.375+math.min(age,12)/64)))
  local h=math.floor(w*0.68)
  if w<2 or x< -w or y< -h or x>256+w or y>192+h then return end
  local lg=love.graphics
  local points={x-w+1,y-h,x+w-1,y-h,x+w,y+h,x-w,y+h}
  lg.push("all")
  lg.setLineStyle("rough")
  lg.setLineWidth(3)
  lg.setColor(0,0,0,0.5)
  lg.polygon("line",points)
  lg.setLineWidth(1)
  if g.route.kind~=0 then lg.setColor(1,0.85,0.25,0.95) else lg.setColor(1,1,1,0.9) end
  lg.polygon("line",points)
  lg.pop()
end

function Walk.input(g,req,C)
  local r=g.route
  if not r then return 0 end
  local f=g.native.frame
  -- Outdoor routes share a grid. The stairs from Dragonspiral's upper
  -- bank to the lower path briefly cross back into Icirrus. Continue
  -- a ground tap across adjacent tiles, never a warp or an object ID
  -- belonging to another zone.
  if r.zone~=f.zone and f.zone>0 and r.map==0 and f.map==0 and r.kind<2
      and r.nextX==f.x and r.nextZ==f.z then
    r.zone=f.zone
  end
  if bit.band(bit.bxor(f.map,r.map),bit.bnot(curvedMap))~=0 or f.zone~=r.zone then
    g.route=nil
    return 0
  end
  if r.board then
    -- ov039 checks the held direction at a dock. A tap can come while
    -- the car is away. Wait for boarding, then exit at the *next* stop.
    -- A cannon uses the same approach but takes over once launched.
    if f.frame-r.board>1800 or bit.band(f.flags,C.BLACK_CANNON)~=0 then
      g.route=nil
      return 0
    end
    if bit.band(f.flags,C.BLACK_CART_MOVING)~=0 then r.departed=true return 0 end
    if bit.band(f.flags,C.BLACK_CART_PARKED)~=0 then
      return r.departed and direction[1] or 0
    end
    if r.departed then g.route=nil return 0 end
    if bit.band(f.flags,C.BLACK_FREE)==0 then return 0 end
    if f.x~=r.baseX or f.z~=r.baseZ then g.route=nil return 0 end
    return direction[r.dir]
  end
  if r.push then
    -- Castelia Gym's honey starts a field event. The normal movement
    -- flag clears mid-step and the player must keep holding the key.
    if f.frame-r.push.start>240 then g.route=nil return 0 end
    if bit.band(f.flags,C.BLACK_FREE)==0 then
      r.push.entered=true
      -- The wall briefly places the player on the far edge while
      -- it can still bounce them back. Release once clear of it, so
      -- the game's buffered direction does not add another step.
      if r.dir==0 and f.z<r.push.z or r.dir==1 and f.z>r.push.z then return 0 end
      return direction[r.dir]
    end
    if not r.push.entered and (f.x~=r.push.x or f.z~=r.push.z) then return direction[r.dir] end
    r.push,r.dir=nil,nil
  end
  if bit.band(f.flags,C.BLACK_FREE)==0 then
    -- Entering an Icirrus ramp changes coordinate systems in a short
    -- cutscene. Keep the tap past the first rail tile without holding
    -- any button over that transition or advancing trainer dialogue.
    if r.ramps and (curved(f) or r.ramps[f.x..","..f.z])
        and bit.band(f.flags,C.BLACK_EVENT)~=0 and (r.dir or r.entering) then
      r.entering=r.entering or f.frame
      r.dir,r.turn=nil,nil
      if f.frame-r.entering<90 then return 0 end
    end
    g.route=nil
    return 0
  end
  r.entering=nil
  -- Moving people can leave the destination between planning and
  -- turning. Stop chasing if the player has stopped making progress.
  if r.lastX~=f.x or r.lastZ~=f.z or r.lastH~=f.height then
    r.lastX,r.lastZ,r.lastH,r.stalled=f.x,f.z,f.height,0
    r.steps=(r.steps or 0)+1
  else r.stalled=r.stalled+1 end
  if r.stalled>120 or r.steps>512 then g.route=nil return 0 end
  if r.inspect then
    -- Sample B when the tap is made. A quick B+tap still means run
    -- after the path search, including over Relic Castle quicksand.
    r.run=req.buttons==2
    req.flags=bit.bor(req.flags,C.BLACK_INSPECT,C.BLACK_PICK)
    r.inspect,r.picking=nil,true
    return 0
  end
  if bit.band(f.flags,C.BLACK_MOVING)~=0 then
    if r.jumping then g.route=nil return 0 end
    -- On these ice rails only the launch direction is controllable.
    -- Aiming at another lane of the same rail must not send the player
    -- back across the ice when the game skips the requested tile.
    if r.zone==114 and r.kind==0 and r.targetMap==f.map and curved(f) and f.x>=2 then
      g.route=nil
      return 0
    end
    r.dir,r.age,r.turn=nil,0,nil
    return 0
  end
  if r.dir then
    r.age=r.age+1
    -- If a walker steps into the next tile after planning, holding the
    -- direction against them never starts a move. Release and recompute
    -- their location and the required facing instead of pushing at them.
    if r.person and r.age>16 then
      r.turn,r.dir=nil,nil
      return 0
    end
    if r.age>32 then g.route=nil return 0 end
    if r.turn and f.direction==r.dir then
      -- Recheck the target after a turn. In particular, a walking NPC
      -- might now be one step further away.
      r.turn,r.dir=nil,nil
      return 0
    end
    return direction[r.dir]+(r.run and not (r.turn or r.jumping) and 2 or 0)
  end
  if r.action then
    r.action=r.action-1
    if r.action<=0 then
      r.action=nil
      -- A walker or the player may still be finishing a turn. This
      -- affects terrain actions like Surf as well as conversations.
      -- Allow time for the event to start, then re-plan before retrying.
      if r.use and (r.tries or 0)<3 then
        r.tries=(r.tries or 0)+1
        r.retry=12
      else g.route=nil end
    end
    return 1
  end
  if r.retry and r.retry>0 then r.retry=r.retry-1 return 0 end
  req.flags=bit.bor(req.flags,C.BLACK_NAV)
  req.target_x,req.target_z,req.target_h=r.x,r.z,r.h
  -- The list index can change when a rustling patch appears or a
  -- passer-by enters a street. Prefer a stable object key if present.
  req.target_kind,req.target_id=r.key and 3 or r.kind,r.key or r.id or -1
  if r.kind==0 and r.targetMap and f.map~=r.targetMap then req.target_kind=4 end
  r.planning=true
  return 0
end

function Walk.after(g,C)
  local r=g.route
  if not r then return end
  local f=g.native.frame
  if r.picking then
    pick(r,g.native:inspect())
    r.picking=nil
    if not r.x then g.route=nil end
  elseif r.planning then
    r.planning=nil
    if bit.band(f.flags,C.BLACK_MOVING)~=0 then return end
    if f.path_length>0 then
      if not direction[f.next_dir] then g.route=nil return end
      r.dir,r.age,r.turn=f.next_dir,0,nil
      r.nextX,r.nextZ=nil,nil
      if f.next_kind==1 then -- ACC_STEP_OK
        r.nextX,r.nextZ=f.next_x,f.next_z
      end
      if f.next_kind==6 then -- ACC_STEP_PUSH
        r.push={x=f.next_x,z=f.next_z,start=f.frame}
      end
    elseif f.path_length==0 then
      if f.face>=0 and r.hop then
        -- Arrows and Strength boulders use a direction instead of A.
        -- Hold through the turn until a jump or one push starts.
        r.dir,r.age,r.jumping=f.face,0,true
      elseif f.face>=0 and f.face~=f.direction then
        r.dir,r.turn,r.age=f.face,true,0
      elseif f.face>=0 and r.use and bit.band(f.flags,C.BLACK_GOAL_BOARD)~=0 then
        r.board,r.dir,r.baseX,r.baseZ=f.frame,f.face,f.x,f.z
      elseif r.use and bit.band(f.flags,C.BLACK_GOAL_STEP)==0 then r.action=4
      else g.route=nil end
    elseif r.person then
      -- While someone is turning, both their previous and new tiles
      -- can be unavailable. The shared stall limit bounds these retries.
      r.retry=6
    elseif r.kind==0 and not r.ice and not r.ledge and (not r.targetMap or f.map==r.targetMap) then
      -- A piece of furniture or scripted object occupies the tile.
      r.kind,r.use=1,true
    else g.route=nil end
  end
end

return Walk
