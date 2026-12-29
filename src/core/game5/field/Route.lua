-- Black's touch-to-walk uses the same step, warp and interaction handlers
-- as the directional buttons. All coordinates here are 256x192 DS pixels.
local Route = {}
local steps = {{"up",0,-1},{"down",0,1},{"left",-1,0},{"right",1,0}}
local floor = math.floor

local function camera(g)
  local p,m = g.player,g.motion
  local t = m and 1-m.elapsed/m.duration or 0
  local x,y = p.x+(m and t*m.x or 0),p.y+(m and t*m.y or 0)
  return g.field:camera(p,x,y)
end

-- Keep the perspective divide identical to field/Scene's vertex shader,
-- including the offset of actors above the ground.
function Route.project(g,x,y,h)
  local cx,cy,k,s,c,inv = camera(g)
  local z = (y-cy)*16
  h = h or 0
  local depth = 1-(h*s+z*c)*inv
  if depth<=0 then return end
  local size = k/depth
  return 128+(x-cx)*16*size,96+(z*s-h*c)*size,size
end

function Route.unproject(g,x,y)
  local cx,cy,k,s,c,inv = camera(g)
  local h = (y-96)/k
  local d = s+h*c*inv
  if d<=0 then return end
  local z = h/d
  return cx+(x-128)*(1-z*c*inv)/(16*k),cy+z/16
end

local function floorTile(kind)
  return kind=="floor" or kind=="grass"
end

local function goal(g,x,y,kind)
  local p = g.player
  -- Aim at the first cell of a visible neighboring zone. A path must
  -- stop there and dispatch the same transition as a directional step.
  if p.map=="town" and p.stage==4 and p.townMap and x>=786 and x<=791 and y<739 then
    y,kind = 739,nil
  elseif g.field.cell and g.field.ids then
    local _,owner = g.field:cell(p,floor(x/32),floor(y/32))
    if owner and g.field:mapName(owner)~=p.map then
      local dx,dy = x-p.x,y-p.y
      local n = math.max(math.abs(dx),math.abs(dy))
      for step=1,math.min(64,n) do
        local sx,sy = floor(p.x+step*dx/n+0.5),floor(p.y+step*dy/n+0.5)
        local _,nextOwner = g.field:cell(p,floor(sx/32),floor(sy/32))
        if nextOwner~=g.field.ids[p.map] then x,y,kind = sx,sy,nil break end
      end
    end
  end
  kind = kind or g.field:tile(p,x,y)
  local warp = type(kind)=="table"
  return {map=p.map,x=x,y=y,warp=warp,use=not warp and not floorTile(kind) and kind~="wall"}
end

function Route.pick(g,x,y)
  local p,field = g.player,g.field
  local hit
  for _,actor in ipairs(field:actors(p)) do
    local gift = actor.kind=="gift"
    local sx,sy,size = Route.project(g,actor.x,actor.y,2+actor.lift)
    if sx and not actor.hidden and (not gift or not p.starter) and (not hit or hit.y<actor.y) then
      local dx,dy = (x-sx)/size,(y-sy)/size
      if math.abs(dx)<=9 and dy>=(gift and -16 or -25) and dy<=5 then hit=actor end
    end
  end
  if hit then
    -- Counter staff are reached by interacting with the intervening tile.
    if hit.script==2100 or hit.model==77 or hit.script==2201 then
      local tx,ty=hit.x,hit.y
      if hit.model==77 then tx=tx-1 else ty=ty+1 end
      if field:attribute(p,tx,ty)==212 then return goal(g,tx,ty,"counter") end
    end
    return goal(g,hit.x,hit.y,hit.kind)
  end
  local gx,gy = Route.unproject(g,x,y)
  if not gx then return end
  local tx,ty = floor(gx+0.5),floor(gy+0.5)
  local kind = field:tile(p,tx,ty)
  if kind=="wall" then
    local attr=field.ids and field:attribute(p,tx,ty)
    if attr==214 or attr==212 or attr==68 or attr==63 then return goal(g,tx,ty,"action") end
    -- A door or sign can cover the tile immediately behind it.
    local front = field:tile(p,tx,ty+1)
    if type(front)=="table" or front=="sign" then return goal(g,tx,ty+1,front) end
  end
  return goal(g,tx,ty,kind)
end

-- Bound a tap to a local search even on large shared maps. Search one
-- ring at a time, breaking equal-length ties by grass exposure and turns.
-- Never treat a door or plot trigger as a shortcut to another destination.
function Route.plan(g,target)
  local p,field = g.player,g.field
  local start = {x=p.x,y=p.y,dir=p.dir,dist=0,cost=0}
  local queue,known = {start},{[p.y*65536+p.x]=start}
  local head,best,nearest,face = 1,start,math.huge
  while queue[head] and head<=4096 do
    local node = queue[head]
    head = head+1
    local dx,dy = target.x-node.x,target.y-node.y
    local away = dx*dx+dy*dy
    if away<nearest or away==nearest and node.dist==best.dist and node.cost<best.cost then
      nearest,best = away,node
    end
    if away==0 then break end
    if away==1 and (target.use or target.warp) then
      for _,d in ipairs(steps) do
        if d[2]==dx and d[3]==dy then face=d[1] break end
      end
      best = node
      break
    end
    for _,d in ipairs(steps) do
      local x,y = node.x+d[2],node.y+d[3]
      local key = y*65536+x
      local prev = known[key]
      if not prev or prev.dist==node.dist+1 then
        local kind = field:tile(p,x,y)
        if floorTile(kind) then
          local cost = node.cost+(node.dir==d[1] and 0 or 1)+(kind=="grass" and 3 or 0)
          if not prev then
            prev = {x=x,y=y,dist=node.dist+1,cost=math.huge}
            known[key],queue[#queue+1] = prev,prev
          end
          if cost<prev.cost then prev.cost,prev.dir,prev.from = cost,d[1],node end
        end
      end
    end
  end
  local path = {}
  local node = best
  while node do path[node.dist+1],node = node,node.from end
  return {nodes=path,index=1,goal=target,face=face,short=nearest~=0 and not face}
end

function Route.cancel(g)
  g.route,g.tapMark = nil,nil
end

function Route.tap(g,x,y)
  if g.mode~="field" then return end
  Route.cancel(g)
  g.pending = nil
  local target = Route.pick(g,x,y)
  if not target then return end
  local p = g.player
  if not g.motion and not target.use and not target.warp then
    local sx,sy,size = Route.project(g,p.x,p.y,2)
    if sx and math.abs(x-sx)<=8*size and y>=sy-14*size and y<=sy+8*size then
      return g:interact()
    end
  end
  local route = Route.plan(g,target)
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
  if g.mode~="field" or p.map~=route.goal.map then return Route.cancel(g) end
  local current,nextNode = route.nodes[route.index],route.nodes[route.index+1]
  if current.x~=p.x or current.y~=p.y then return Route.cancel(g) end
  if nextNode then
    if not floorTile(g.field:tile(p,nextNode.x,nextNode.y)) then return Route.cancel(g) end
    route.index = route.index+1
    g:walk(nextNode.dir)
  else
    g.route = nil
    if route.face then
      p.dir = route.face
      if route.goal.warp then g:walk(route.face) else g:interact() end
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
  for _,c in ipairs({{-r,-r},{r,-r},{r,r},{-r,r}}) do
    local x,y = Route.project(g,target.x+c[1],target.y+c[2])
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
