-- Black's touch-to-walk uses the same step, warp and interaction handlers
-- as the directional buttons. All coordinates here are 256x192 DS pixels.
local Route = {}
local Forest=require("src.core.game5.field.Forest")
local RailCamera=require("src.core.game5.field.RailCamera")
local RailRoute=require("src.core.game5.field.RailRoute")
local StoneView=require("src.core.game5.field.StoneView")
local Elevation=require("src.core.game5.field.Elevation")
local Effects=require("src.core.game5.field.Effects")
local IceGym=require("src.core.game5.field.IceGym")
local RelicCastle=require("src.core.game5.field.RelicCastle")
local TowerView=require("src.core.game5.field.TowerView")
local Winter=require("src.core.game5.field.Winter")
local Rails=require("src.core.game5.field.Rails")
local LeagueFloor=require("src.core.game5.field.LeagueFloor")
local steps = {{"up",0,-1},{"down",0,1},{"left",-1,0},{"right",1,0}}
local floor = math.floor

local function camera(g)
  local p,m = g.player,g.motion
  if p.map=="zone:114" then
    local x,y,h=require("src.core.game5.field.IceGym").position(g.field,p,m)
    local cx,cy,k,s,c,inv=g.field:camera(p,x,y)
    return cx,cy,k,s,c,inv,h
  end
  local t = m and 1-m.elapsed/m.duration or 0
  local x,y = p.x+(m and t*m.x or 0),p.y+(m and t*m.y or 0)
  if LeagueFloor.uses(p) then
    local cx,cy,k,s,c,inv=g.field:camera(p,x,y)
    return cx,cy,k,s,c,inv,LeagueFloor.height(p,y)
  end
  if g.field.sand or RelicCastle.uses(p) then
    if g.field.sand then x,y=RelicCastle.position(g.field) end
    local cx,cy,k,s,c,inv=g.field:camera(p,x,y)
    return cx,cy,k,s,c,inv,RelicCastle.height(g.field,p,x,y)
  end
  if Winter.uses(p) then
    local cx,cy,k,s,c,inv=g.field:camera(p,x,y)
    return cx,cy,k,s,c,inv,Winter.focus(g.field,p,x,y)
  end
  local cx,cy,k,s,c,inv=g.field:camera(p,x,y)
  return cx,cy,k,s,c,inv
end

-- Keep the perspective divide identical to field/Scene's vertex shader,
-- including the offset of actors above the ground.
function Route.project(g,x,y,h,rail,upper)
  if RailCamera.uses(g.player) then
    local cam=RailCamera.frame(g.field,g.player,g.motion,nil,g.time)
    if rail==nil and g.player.map~="zone:121" and not Rails.isMixed(g.player.map) then rail=g.player.rail end
    if cam then return RailCamera.project(cam,rail,x,y,h,upper) end
    return
  end
  local cx,cy,k,s,c,inv,level = camera(g)
  local z = (y-cy)*16
  if upper==nil and x==g.player.x and y==g.player.y then upper=g.player.upper end
  if g.player.map=="zone:155" then
    h=(h or 0)+Forest.height(g.field,g.player,x,y,upper)-Forest.cameraHeight(g.field,g.player,g.motion)
  elseif g.player.map=="zone:97" then
    local lifts=require("src.core.game5.field.Lifts")
    h=(h or 0)+lifts.ground(g.field,g.player,x,y)-lifts.level(g.field,g.player,g.time)
  elseif g.player.map=="zone:108" then
    local height=require("src.core.game5.field.CannonView").height
    h=(h or 0)+height(g.field,g.player,x,y)-height(g.field,g.player,g.player.x,g.player.y)
  elseif Winter.uses(g.player) then
    h=(h or 0)+Winter.height(g.field,g.player,x,y,upper)-level
  elseif TowerView.uses(g.player) then
    h=(h or 0)+TowerView.height(g.field,g.player,x,y,upper)-TowerView.cameraHeight(g.field,g.player,g.motion)
  elseif g.field.sand or RelicCastle.uses(g.player) then
    h=(h or 0)+RelicCastle.height(g.field,g.player,x,y)-level
  elseif LeagueFloor.uses(g.player) then
    h=(h or 0)+LeagueFloor.height(g.player,y)-level
  elseif level then
    h=(h or 0)+require("src.core.game5.field.IceGym").height(g.field,x,y)-level
  elseif StoneView.uses(g.player) then
    h=(h or 0)+StoneView.height(g.field,g.player,x,y)
      -StoneView.height(g.field,g.player,g.player.x,g.player.y)
  elseif g.player.map=="zone:342" then
    h=(h or 0)+Effects.roof(g.field,g.player,x,y)-Effects.roof(g.field,g.player,g.player.x,g.player.y)
  elseif not g.field.wheelScene then
    h=(h or 0)+Forest.height(g.field,g.player,x,y,upper)-Forest.cameraHeight(g.field,g.player,g.motion)
  end
  h = h or 0
  local depth = 1-(h*s+z*c)*inv
  if depth<=0 then return end
  local size = k/depth
  return 128+(x-cx)*16*size,96+(z*s-h*c)*size,size
end

function Route.unproject(g,x,y)
  if RailCamera.uses(g.player) then
    local hit=RailRoute.pick(g,x,y)
    if hit then return hit.x,hit.y,hit.rail,hit.upper end
    return
  end
  local cx,cy,k,s,c,inv,level = camera(g)
  local h = (y-96)/k
  local d = s+h*c*inv
  if d<=0 then return end
  local function at(height)
    local z = (h+height*(c-h*s*inv))/d
    return cx+(x-128)*(1-(z*c+height*s)*inv)/(16*k),cy+z/16
  end
  if g.player.map=="zone:155" then
    local focus=Forest.cameraHeight(g.field,g.player,g.motion)
    -- Test the upper surface first, including its six sloped cells.
    for i=5,1,-1 do
      local height=48*i/5
      local gx,gy=at(height-focus)
      if Forest.height(g.field,g.player,gx,gy,true)==height then return gx,gy end
    end
    return at(-focus)
  elseif LeagueFloor.uses(g.player) then
    return LeagueFloor.pick(g.player,level,at)
  elseif g.player.map=="zone:97" and g.player.liftHeight==-944 then
    -- The chamber has one continuous ramp. Treating its rows as flat
    -- decks makes adjacent hits overlap at the cartridge camera's pitch.
    local lifts=require("src.core.game5.field.Lifts")
    local level=lifts.level(g.field,g.player,g.time)
    local lo,hi=lifts.ground(g.field,g.player,15,11),lifts.ground(g.field,g.player,15,18)
    for _=1,16 do
      local mid=(lo+hi)/2
      local gx,gy=at(mid-level)
      local surface=lifts.ground(g.field,g.player,gx,gy)
      if surface==mid then return gx,gy end
      if surface<mid then hi=mid else lo=mid end
    end
    return at((lo+hi)/2-level)
  elseif g.player.map=="zone:108" then
    return require("src.core.game5.field.CannonView").pickFloor(g,at)
  elseif StoneView.uses(g.player) then
    local focus=StoneView.height(g.field,g.player,g.player.x,g.player.y)
    local gx,gy=at(16-focus)
    if StoneView.height(g.field,g.player,gx,gy)==16 then return gx,gy end
    return at(-focus)
  elseif g.player.map=="zone:342" then
    local focus=Effects.roof(g.field,g.player,g.player.x,g.player.y)
    for _,h in ipairs({112,99.2,86.4}) do
      local gx,gy=at(h-focus)
      if Effects.roof(g.field,g.player,gx,gy)==h then return gx,gy end
    end
    return at(80-focus)
  elseif Winter.uses(g.player) then
    return Winter.pick(g.field,g.player,level,at)
  elseif TowerView.uses(g.player) then
    return TowerView.pick(g.field,g.player,TowerView.cameraHeight(g.field,g.player,g.motion),at)
  elseif g.field.sand or RelicCastle.uses(g.player) then
    -- Intersect the touch ray with the continuous slope between
    -- the flat floor and the center one tile below it.
    local lo,hi=-16,0
    for _=1,16 do
      local mid=(lo+hi)/2
      local gx,gy=at(mid-level)
      local surface=RelicCastle.height(g.field,g.player,gx,gy)
      if surface==mid then return gx,gy end
      if surface<mid then hi=mid else lo=mid end
    end
    return at((lo+hi)/2-level)
  elseif level then
    local ice=require("src.core.game5.field.IceGym")
    for _,height in ipairs({112,108,100,96,88,72,56,48,40,24,8,0}) do
      local gx,gy=at(height-level)
      local tx,ty=floor(gx+0.5),floor(gy+0.5)
      if ice.height(g.field,tx,ty)==height and g.field:tile(g.player,tx,ty)~="wall" then return gx,gy end
    end
  elseif not g.field.wheelScene then
    return Elevation.pick(g.field,g.player,Forest.cameraHeight(g.field,g.player,g.motion),at)
  end
  return at(0)
end

local function floorTile(kind)
  return kind=="floor" or kind=="grass"
end

local function gridCell(field,p,x,y)
  if field.gridCell then return field:gridCell(p,x,y) end
  return field:cell(p,floor(x/32),floor(y/32))
end

local function goal(g,x,y,kind)
  local p = g.player
  -- Aim at the first cell of a visible neighboring zone. A path must
  -- stop there and dispatch the same transition as a directional step.
  if p.map=="town" and p.stage==4 and p.townMap and x>=786 and x<=791 and y<739 then
    y,kind = 739,nil
  elseif g.field.cell and g.field.ids then
    local _,owner = gridCell(g.field,p,x,y)
    if owner and g.field:mapName(owner)~=p.map then
      local dx,dy = x-p.x,y-p.y
      local n = math.max(math.abs(dx),math.abs(dy))
      for step=1,math.min(64,n) do
        local sx,sy = floor(p.x+step*dx/n+0.5),floor(p.y+step*dy/n+0.5)
        local _,nextOwner = gridCell(g.field,p,sx,sy)
        if nextOwner~=g.field.ids[p.map] then x,y,kind = sx,sy,nil break end
      end
    end
  end
  kind = kind or g.field:tile(p,x,y)
  -- A tap on the ice directly ahead aims at the stopping point,
  -- including when the first ice tile overlaps the player's sprite.
  if IceGym.uses(p) and p.map~="zone:114" and kind=="floor" and g.field:attribute(p,x,y)==24 then
    local dx,dy=x-p.x,y-p.y
    if (dx==0)~=(dy==0) then
      local dir=dx==0 and (dy<0 and "up" or "down") or (dx<0 and "left" or "right")
      local tx,ty=IceGym.preview(g.field,p,dir)
      if tx and math.abs(tx-p.x)+math.abs(ty-p.y)>=math.abs(dx)+math.abs(dy) then
        return {map=p.map,x=tx,y=ty,slide=true}
      end
    end
  end
  local warp = type(kind)=="table"
  return {map=p.map,x=x,y=y,warp=warp,use=not warp and not floorTile(kind) and kind~="wall"}
end

function Route.pick(g,x,y)
  local p,field = g.player,g.field
  if RailCamera.uses(p) then return RailRoute.pick(g,x,y) end
  if p.map=="zone:97" or p.map=="zone:98" then
    local tx,ty=require("src.core.game5.field.LiftView").pick(g,x,y,Route.project)
    if tx then
      local panel=goal(g,tx,ty,"sign")
      panel.panel=true
      return panel
    end
  end
  local hit
  for _,actor in ipairs(field:actors(p)) do
    local gift = actor.kind=="gift"
    local stone=actor.kind=="stone"
    local h=stone and actor.level*16-StoneView.height(field,p,actor.x,actor.y) or 2+actor.lift
    local sx,sy,size = Route.project(g,actor.x,actor.y,h,nil,Elevation.standing(field,p,actor)~=nil or nil)
    if sx and not actor.hidden and not (p.map=="zone:114" and actor.model==0)
        and (not gift or not p.starter) and (not hit or hit.y<actor.y) then
      local dx,dy = (x-sx)/size,(y-sy)/size
      if math.abs(dx)<=9 and dy>=(gift and -16 or stone and -36 or -25) and dy<=5 then hit=actor end
    end
  end
  if hit then
    if hit.kind=="stone" then
      return {map=p.map,x=hit.x,y=hit.y,use=true,stone=hit.stone}
    end
    -- Counter staff are reached by interacting with the intervening tile.
    local tx,ty=hit.x,hit.y
    if hit.model==77 then tx=tx-1 else ty=ty+1 end
    if field.attribute and field:attribute(p,tx,ty)==212 then return goal(g,tx,ty,"counter") end
    return goal(g,hit.x,hit.y,hit.kind)
  end
  if p.map=="zone:108" then
    local cannon,dir=require("src.core.game5.field.CannonView").pick(g,x,y,Route.project)
    if cannon then return {map=p.map,x=cannon.x,y=cannon.y,cannon=cannon.id,preferred=dir} end
  end
  local gx,gy,upper = Route.unproject(g,x,y)
  if not gx then return end
  local tx,ty = floor(gx+0.5),floor(gy+0.5)
  if upper or TowerView.uses(p) then
    -- Probe the selected plane at the destination. An approach from
    -- elsewhere on the map cannot tell which surface was tapped.
    local probe=setmetatable({x=tx,y=ty,upper=upper or nil},{__index=function(_,key)
      if key~="upper" then return p[key] end
    end})
    local target=goal(g,tx,ty,field:tile(probe,tx,ty))
    target.upper=upper
    return target
  end
  local kind = field:tile(p,tx,ty)
  if kind=="wall" then
    local attr=field.ids and field:attribute(p,tx,ty)
    if attr==214 or attr==212 or attr==68 or attr==63 or attr==65
      or field.ids and field:water(p,tx,ty) then
      return goal(g,tx,ty,"action")
    end
    -- A sloped stair can project into the wall just below it. Only
    -- redirect taps within half a tile of the visible stair center.
    local stairs=field:tile(p,tx,ty-1)
    if type(stairs)=="table" then
      local sx,sy,size=Route.project(g,tx,ty-1)
      if sx and math.abs(x-sx)<=8*size and math.abs(y-sy)<=8*size then
        return goal(g,tx,ty-1,stairs)
      end
    end
    -- A door or sign can cover the tile immediately behind it.
    local front = field:tile(p,tx,ty+1)
    if type(front)=="table" or front=="sign" then return goal(g,tx,ty+1,front) end
  end
  return goal(g,tx,ty,kind)
end

-- Bound a tap to a local search even on large shared maps. Search one
-- ring at a time, breaking equal-length ties by grass exposure and turns.
-- Never treat a door or plot trigger as a shortcut to another destination.
function Route.plan(g,target,running)
  local p,field = g.player,g.field
  if RailCamera.uses(p) then return RailRoute.plan(g,target) end
  local cannons=target.cannon and require("src.core.game5.field.Cannons")
  local ice=IceGym.uses(p)
  local sand=RelicCastle.uses(p)
  local pit=sand and not target.use and not target.warp
    and RelicCastle.falls(field,p,target.x,target.y,running)
    and RelicCastle.pitAt(field,p,target.x,target.y)
  local stop,length,remaining
  local start = {x=p.x,y=p.y,dir=p.dir,dist=0,cost=0,upper=p.upper}
  local function index(x,y,upper) return y*65536+x+(upper and 4294967296 or 0) end
  local queue,known = {start},{[index(p.x,p.y,p.upper)]=start}
  local probe=setmetatable({},{__index=function(_,key) if key~="upper" then return p[key] end end})
  local head,best,nearest,face = 1,start,math.huge
  while queue[head] and head<=4096 do
    local node = queue[head]
    head = head+1
    if face and node.dist>best.dist then break end
    if stop and node.dist>=length then break end
    local dx,dy = target.x-node.x,target.y-node.y
    local away = dx*dx+dy*dy
    local samePlane=TowerView.matchesPlane(target,node)
    if samePlane and not face and (away<nearest or away==nearest and node.dist==best.dist and node.cost<best.cost) then
      nearest,best = away,node
    end
    if away==0 and samePlane then break end
    -- Reach the actual loading tile, even for a two-way cannon. Launch
    -- through the normal directional walk so landing checks still apply.
    if cannons and away==4 then
      local dir=dx==0 and (dy<0 and "up" or "down") or (dx<0 and "left" or "right")
      local shot=cannons.entry(p,node.x,node.y,dir)
      if shot and shot.cannon==target.cannon and (not face or dir==target.preferred) then
        best,face=node,dir
        if dir==target.preferred then break end
      end
    end
    -- Switches face the front of the lift. Approach from that deck,
    -- never through the rail or from a neighboring platform.
    if away==1 and samePlane and (target.use or target.warp) and (not target.panel or dy==-1) then
      for _,d in ipairs(steps) do
        if d[2]==dx and d[3]==dy then face=d[1] break end
      end
      best = node
      break
    end
    probe.x,probe.y,probe.upper=node.x,node.y,node.upper
    for _,d in ipairs(steps) do
      local x,y = node.x+d[2],node.y+d[3]
      local kind,upper
      if ice then
        x,y,upper=IceGym.preview(field,probe,d[1])
        if x then kind="floor" end
      else
        local tile,_,deck=field:tile(probe,x,y)
        kind,upper=tile,deck
        if kind=="wall" and field.ledge then kind,x,y=field:ledge(probe,x,y) end
      end
      if sand and floorTile(kind) and RelicCastle.falls(field,probe,x,y,running) then
        -- A fall is a terminal step. Aim at the closest approach to
        -- the requested pit, never through it or into a touching pit.
        if pit and RelicCastle.pitAt(field,probe,x,y)==pit then
          local left=math.abs(target.x-x)+math.abs(target.y-y)
          local total=node.dist+1+left
          if not stop or total<length or total==length and left<remaining then
            stop={x=x,y=y,dist=node.dist+1,dir=d[1],from=node}
            length,remaining=total,left
          end
        end
      elseif floorTile(kind) then
        local key = index(x,y,upper)
        local prev = known[key]
        if not prev or prev.dist==node.dist+1 then
          local cost = node.cost+(node.dir==d[1] and 0 or 1)+(kind=="grass" and 3 or 0)
          if not prev then
            prev = {x=x,y=y,dist=node.dist+1,cost=math.huge,upper=upper}
            known[key],queue[#queue+1] = prev,prev
          end
          if cost<prev.cost then prev.cost,prev.dir,prev.from = cost,d[1],node end
        end
      end
    end
  end
  local path = {}
  if stop then best,nearest=stop,remaining end
  local node = best
  while node do path[node.dist+1],node = node,node.from end
  local route={nodes=path,index=1,goal=target,face=face,short=nearest~=0 and not face,liftHeight=p.liftHeight}
  if sand then route.running,route.fall=running==true,stop end
  return route
end

function Route.cancel(g)
  g.route,g.tapMark = nil,nil
end

function Route.tap(g,x,y,running)
  if g.mode~="field" then return end
  Route.cancel(g)
  g.pending = nil
  local target = Route.pick(g,x,y)
  if not target then return end
  local p = g.player
  -- The button immediately north of the player overlaps the sprite.
  -- Stepping onto it is the only way to activate its floor trigger.
  local trigger=p.map=="zone:114" and (target.x~=p.x or target.y~=p.y)
    and g.field:triggerAt(p,target.x,target.y)
  if RelicCastle.uses(p) and (target.x~=p.x or target.y~=p.y) then
    trigger=RelicCastle.pitAt(g.field,p,target.x,target.y)
  end
  if not g.motion and not target.use and not target.warp and not target.cannon and not trigger and not target.slide then
    local sx,sy,size = Route.project(g,p.x,p.y,2,p.rail,p.upper)
    if sx and math.abs(x-sx)<=8*size and y>=sy-14*size and y<=sy+8*size then
      return g:interact()
    end
  end
  local route = Route.plan(g,target,running)
  if TowerView.uses(p) and route.short then return end
  if (target.cannon or target.stone) and not route.face then return end
  local last = route.nodes[#route.nodes]
  if route.short and #route.nodes==1 and not g.motion then
    local dx,dy = target.x-p.x,target.y-p.y
    if math.abs(dx)+math.abs(dy)<=2 then
      p.dir = math.abs(dx)>math.abs(dy) and (dx>0 and "right" or "left") or (dy>0 and "down" or "up")
      return g:interact()
    end
  end
  g.route = route
  g.tapMark = {goal=route.short and last or target,time=g.time,use=target.use or target.warp}
end

function Route.update(g,dt)
  local route,p = g.route,g.player
  if not route or g.motion then return end
  if g.mode~="field" or p.map~=route.goal.map or route.liftHeight~=p.liftHeight then return Route.cancel(g) end
  if route.goal.stone then
    local obj=g.field:objectAt(p,route.goal.x,route.goal.y)
    if not obj or obj.stone~=route.goal.stone then return Route.cancel(g) end
  end
  local current,nextNode = route.nodes[route.index],route.nodes[route.index+1]
  if current.x~=p.x or current.y~=p.y or current.upper~=p.upper or current.rail~=p.rail then
    return Route.cancel(g)
  end
  if nextNode then
    local dx,dy=nextNode.x-p.x,nextNode.y-p.y
    if RelicCastle.uses(p) and RelicCastle.falls(g.field,p,nextNode.x,nextNode.y,route.running)
        ~=(route.fall==nextNode) then return Route.cancel(g) end
    if RailCamera.uses(p) then
      local kind,x,y,rail,_,upper=g.field:step(p,nextNode.dir)
      if kind~="floor" or x~=nextNode.x or y~=nextNode.y or rail~=nextNode.rail
          or upper~=nextNode.upper then return Route.cancel(g) end
    elseif IceGym.uses(p) then
      local x,y,upper=IceGym.preview(g.field,p,nextNode.dir)
      if x~=nextNode.x or y~=nextNode.y or upper~=nextNode.upper then return Route.cancel(g) end
    elseif math.abs(dx)==2 or math.abs(dy)==2 then
      local kind,lx,ly=g.field:ledge(p,p.x+dx/2,p.y+dy/2)
      if not kind or lx~=nextNode.x or ly~=nextNode.y then return Route.cancel(g) end
    else
      local kind,_,upper=g.field:tile(p,nextNode.x,nextNode.y)
      if not floorTile(kind) or upper~=nextNode.upper then return Route.cancel(g) end
    end
    route.index = route.index+1
    g:walk(nextNode.dir)
  else
    g.route = nil
    if route.face then
      p.dir = route.face
      if route.goal.warp or route.goal.cannon or route.goal.stone then g:walk(route.face) else g:interact() end
    end
  end
end

function Route.draw(g)
  local mark = g.tapMark
  if not mark then return end
  local age,target = g.time-mark.time,mark.goal
  if (not g.route and age>0.4) or g.mode~="field" then g.tapMark=nil return end
  local r = (9-3*math.max(0,1-age/0.2))/16
  local points = {}
  local sx,sy,size
  if target.lip then
    local cam=RailCamera.frame(g.field,g.player,g.motion)
    if not cam or g.motion then return end
    sx,sy,size=RailCamera.lip(cam,target.lip)
    if not sx then return end
  elseif target.rail or target.upper or g.player.map=="zone:121" or TowerView.uses(g.player) then
    sx,sy,size=Route.project(g,target.x,target.y,0,target.rail,target.upper)
    if not sx then return end
  end
  for _,c in ipairs({{-r,-r},{r,-r},{r,r},{-r,r}}) do
    local x,y
    if sx then x,y=sx+16*size*c[1],sy+16*size*c[2]
    else x,y=Route.project(g,target.x+c[1],target.y+c[2],0,nil,target.upper) end
    if not x then return end
    points[#points+1],points[#points+2] = x,y
  end
  local lg = love.graphics
  lg.push("all")
  lg.setLineStyle("rough")
  lg.setLineWidth(3)
  lg.setColor(0,0,0,0.45)
  lg.polygon("line",points)
  lg.setLineWidth(1)
  if mark.use then lg.setColor(1,0.85,0.25,0.95) else lg.setColor(1,1,1,0.9) end
  lg.polygon("line",points)
  lg.pop()
end

return Route
