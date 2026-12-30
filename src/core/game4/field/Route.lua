-- Tap to walk. A tap on the field finds the tile under it, plans a way there
-- with the same steps the buttons take, and walks it. Tapping a person, an
-- item, a sign or furniture walks up to it and uses it, tapping a door or the
-- mat of an exit goes through. Where there is no way, the player goes as near
-- as possible. Any button, scene, battle or call ends the walk. It stops before
-- ground that would carry the player off.
local Travel = require("src.core.game4.field.Travel")
local Route = {}

local dirs = {"up","down","left","right"}
local delta = {up={0,-1},down={0,1},left={-1,0},right={1,0}}
-- What a step costs. Of equally short ways the straightest wins, and one
-- around tall grass. A ledge can't be climbed again, so it is a last resort.
local stepCost, turnCost, grassCost, ledgeCost = 100, 1, 3, 400
-- A tile that sets off a scene is worth a detour of this much.
local sceneCost = 600
-- Scripts of tiles that throw the player out, by map. Such a tile is only
-- walked onto if it is the one that was tapped.
local traps = {[80]={[3]=true}} -- the holes in Ecruteak Gym
-- How many tiles a search looks at, and how often a walk may plan again.
local searchLimit, retries = 1200, 12
local grass = {[2]=true,[3]=true}
-- Ice and spinners carry the player on after the step.
local slides = {[32]=true,[64]=true,[65]=true,[66]=true,[67]=true}
-- Trees, water and cliffs only ask when tapped from beside them. They fill much of
-- the screen, and a tap there usually just means "over there".
local quiet = {[10014]=true,[10003]=true,[10004]=true,[10005]=true,[10016]=true}

local function position(at)
  return {map=at.map,x=at.x,z=at.z,y=at.y,liftUp=at.liftUp,travel=at.travel}
end

-- Where the player stands, or will after the step being taken.
local function origin(game)
  local p,m=game.player,game.motion
  if not m then return position(p) end
  if m.update or not m.dest or m.dest.warp then return end
  local at=position(m.dest)
  if not m.dest.land then at.travel=p.travel end
  return at
end

local function same(a,b) return a.map==b.map and a.x==b.x and a.z==b.z end

-- What pressing A would use from this place, facing dir. A hidden item isn't
-- given away.
local function use(game,at,dir)
  local view=setmetatable({map=at.map,x=at.x,z=at.z,y=at.y,dir=dir},{__index=game.player})
  local kind,id,target=game.events:ahead(view)
  if kind and kind~="hidden_item" and not quiet[id] then return kind,id,target end
end

-- Whether it is the thing at the goal that would be used.
local function reaches(game,goal,at)
  local world=game.world
  for _,dir in ipairs(dirs) do
    local d=delta[dir]
    local x,z=at.x+d[1],at.z+d[2]
    local hit=x==goal.x and z==goal.z
    if not hit and goal.actor and x+d[1]==goal.x and z+d[2]==goal.z then
      hit=(world:tile(at.map,x,z) or 0)%256==128 -- across a counter
    end
    if hit then
      local kind,_,target=use(game,at,dir)
      if kind and (not goal.actor or target==goal.actor) then return dir end
    end
  end
end

-- What the step triggers of a map that are live now add to a step, by tile.
-- math.huge marks a trap.
local function triggers(game,map)
  local cost,trap={},traps[map] or {}
  local data=map~=135 and game.events:mapData(map)
  for _,ev in ipairs(data and data.tiles or {}) do
    if (game.player.vars and game.player.vars[tostring(ev.var)] or 0)==ev.value then
      for z=ev.z,ev.z2-1 do
        for x=ev.x,ev.x2-1 do cost[z*65536+x]=trap[ev.id] and math.huge or sceneCost end
      end
    end
  end
  return cost
end

local function push(heap,node)
  local i=#heap+1
  while i>1 do
    local up=math.floor(i/2)
    if heap[up].rank<=node.rank then break end
    heap[i],i=heap[up],up
  end
  heap[i]=node
end
local function pop(heap)
  local top,last=heap[1],table.remove(heap)
  local n,i=#heap,1
  if n==0 then return top end
  while true do
    local child=i*2
    if child>n then break end
    if child<n and heap[child+1].rank<heap[child].rank then child=child+1 end
    if heap[child].rank>=last.rank then break end
    heap[i],i=heap[child],child
  end
  heap[i]=last
  return top
end

local function key(n)
  return ((n.z*65536+n.x)*256+math.floor((n.y or 0)/16)%128)*4
    +(n.liftUp and 2 or 0)+(n.travel=="surf" and 1 or 0)
end

-- The places to walk through, from the first one, each with the direction
-- that leads to it. face is the way to turn at the end to use the goal.
-- short means that the goal itself can't be reached.
function Route.plan(game,from,goal)
  local world,p=game.world,game.player
  local open,known,live={},{},{}
  local start=position(from)
  start.cost,start.dir=0,p.dir
  local function rank(n)
    local away=math.abs(n.x-goal.x)+math.abs(n.z-goal.z)
    return n.cost+stepCost*math.max(0,away-(goal.use and 2 or 0))
  end
  start.rank=rank(start)
  known[key(start)]=start
  push(open,start)
  local best,bestAway,final,face
  for _=1,searchLimit do
    local n=#open>0 and pop(open)
    if not n then break end
    if not n.done then
      n.done=true
      if goal.use then face=reaches(game,goal,n)
      elseif not goal.warp and n.x==goal.x and n.z==goal.z then final=n end
      if face then final=n end
      if final then break end
      local away=(n.x-goal.x)^2+(n.z-goal.z)^2
      -- A tap on something out of reach never jumps down a ledge.
      if not n.hop and (not best or away<bestAway or away==bestAway and n.cost<best.cost) then
        best,bestAway=n,away
      end
      -- The lift of Violet Gym moves off with whoever steps on it.
      for _,dir in ipairs(n.lift and {} or dirs) do
        local s=world:step(n.map,n.x,n.z,dir,p.starter,n.liftUp,{y=n.y,travel=n.travel})
        if s and s.warp then
          if goal.warp and s.fromX==goal.x and s.fromZ==goal.z then
            final={dir=dir,from=n,warp=true}
            break
          end
        elseif s and not s.ruled and not slides[(world:tile(s.map,s.x,s.z) or 0)%256] then
          local cost=n.cost+(s.jump and ledgeCost or stepCost)+(n.dir~=dir and turnCost or 0)
          if grass[(world:tile(s.map,s.x,s.z) or 0)%256] then cost=cost+grassCost end
          live[s.map]=live[s.map] or triggers(game,s.map)
          if s.x~=goal.x or s.z~=goal.z then cost=cost+(live[s.map][s.z*65536+s.x] or 0) end
          local node={map=s.map,x=s.x,z=s.z,y=s.y,liftUp=s.liftUp,lift=s.lift,hop=n.hop or s.jump,
            travel=not s.land and n.travel or nil,cost=cost,dir=dir,from=n}
          local id=key(node)
          if cost<math.huge and (not known[id] or cost<known[id].cost) then
            if known[id] then known[id].done=true end
            known[id],node.rank=node,rank(node)
            push(open,node)
          end
        end
      end
      if final then break end
    end
  end
  local nodes,at={},final or best
  while at do table.insert(nodes,1,at); at=at.from end
  return {nodes=nodes,index=1,face=face,short=not final,goal=goal}
end

local function talkable(game,map,obj)
  local at={map=map,x=obj.x,z=obj.z+1}
  at.y=game.world:height(map,obj.x,obj.z,obj.floor)
  local kind,_,target=use(game,at,"up")
  return kind=="npc" and target==obj
end

-- The person, item or partner drawn under a tap. Sprites stand up from
-- their tile, so the one in front is the one that was meant.
local function actorAt(game,map,x,y)
  local scene,world,found=game.scene,game.world,nil
  local function test(obj,height,left,right,up,partner)
    local sx,sy,size=scene:project(obj.x*16+8,height,obj.z*16+8)
    if not sx then return end
    local dx,dy=(x-sx)/size,(y-sy)/size
    if dx>=left and dx<=right and dy>=up and dy<=7 and (not found or obj.z>found.obj.z) then
      found={obj=obj,partner=partner}
    end
  end
  for _,obj in ipairs(world:objects(map)) do
    if talkable(game,map,obj) then
      test(obj,world:height(map,obj.x,obj.z,obj.floor),-9,9,obj.item and -9 or -24)
    end
  end
  local f=game.follower
  if f and game:followerVisible() and not game.motion then
    test(f,f.y or world:height(map,f.x,f.z),-9,9,-20,true)
  end
  return found
end

-- What stands on a tile: something to use, or a way out.
local function goalAt(game,map,x,z)
  local world=game.world
  local cell=world:cell(map,x,z)
  if not cell then return end
  local goal={map=cell.map,x=x,z=z}
  for _,ev in ipairs(game.events:mapData(cell.map).background) do
    if ev.x==x and ev.z==z and ev.kind~=2 and ev.id<8800 then goal.use=true; return goal end
  end
  if game.events.furniture[(world:tile(map,x,z) or 0)%256] then goal.use=true; return goal end
  if world:leadsOut(cell.map,x,z) then goal.warp=true; return goal end
end

-- The ground drawn at a pixel: its tile and height. A walkway hides what lies
-- behind it, so look along the line of sight, from the nearest point on.
local reach,stride=192,2
local function groundAt(scene,map,x,y)
  local ground=scene.view.ground
  for h=ground+reach,ground-reach,-stride do
    local gx,gz=scene:unproject(x,y,h)
    if gx then
      gx,gz=gx/16,gz/16
      if scene.world:cell(map,math.floor(gx),math.floor(gz))
          and math.abs(scene:height(map,gx-0.5,gz-0.5,h)-h)<=stride then
        return math.floor(gx),math.floor(gz),h
      end
    end
  end
  -- Nothing fits where the ground rises like a wall. Close in on it instead.
  local height,tx,tz=ground,nil,nil
  for _=1,4 do
    local gx,gz=scene:unproject(x,y,height)
    if not gx then return end
    local nx,nz=math.floor(gx/16),math.floor(gz/16)
    if nx==tx and nz==tz then break end
    tx,tz=nx,nz
    if not scene.world:cell(map,tx,tz) then return end
    height=scene:height(map,tx,tz,ground)
  end
  return tx,tz,height
end

-- Stairs at the side of a room are drawn on the wall that their mat leads
-- into, up to two tiles wide and a tile higher than the mat.
local function stairsAt(game,map,x,z)
  for up=0,1 do
    for away=1,2 do
      for side,dir in pairs({[-1]="left",[1]="right"}) do
        local mx=x-side*away
        local out,leads=game.world:leadsOut(map,mx,z+up)
        if out and leads==dir then return goalAt(game,map,mx,z+up) end
      end
    end
  end
end

-- A ramp can run off the map or over unused tiles below the floor.
-- Measure the tap at floor height, up to three tiles past the exit.
-- Side ramps span three rows. Keep north/south taps in the doorway's column.
local function exitBeyond(game,x,y)
  local map,scene=game.player.map,game.scene
  local exits=game.world:roomExits(map)
  if not exits or not exits[1] then return end
  local gx,gz=scene:unproject(x,y,scene.view.ground)
  if not gx then return end
  local tx,tz=math.floor(gx/16),math.floor(gz/16)
  for _,exit in ipairs(exits) do
    local d=delta[exit.dir]
    local dx,dz=tx-exit.x,tz-exit.z
    local along=dx*d[1]+dz*d[2]
    local aligned=d[1]==0 and dx==0 or d[2]==0 and math.abs(dz)<=1
    if aligned and along>=1 and along<=3 then
      return {map=map,x=exit.x,z=exit.z,warp=true}
    end
  end
end

function Route.pick(game,x,y)
  local scene,world,p=game.scene,game.world,game.player
  local view=scene.view
  if not view then return end
  local tx,tz,height=groundAt(scene,p.map,x,y)
  local actor=actorAt(game,p.map,x,y)
  -- Someone behind the ground under the tap is hidden by it.
  if actor and tz and not actor.partner and actor.obj.z<tz then actor=nil end
  if actor and actor.partner then return {partner=true,map=p.map,x=actor.obj.x,z=actor.obj.z} end
  if actor then return {map=p.map,x=actor.obj.x,z=actor.obj.z,actor=actor.obj,use=true} end
  if not tx then return exitBeyond(game,x,y) end
  local goal=goalAt(game,p.map,tx,tz)
  if goal then goal.y=height; return goal end
  -- The upper half of a sign or a door covers the tile behind it.
  local attr=world:tile(p.map,tx,tz)
  if not attr or attr>=0x8000 then
    goal=goalAt(game,p.map,tx,tz+1) or stairsAt(game,p.map,tx,tz)
    if goal then return goal end
  end
  if not attr or attr==0 or attr>=0x8000 then
    goal=exitBeyond(game,x,y)
    if goal then return goal end
  end
  return {map=world:cell(p.map,tx,tz).map,x=tx,z=tz,y=height}
end

local function toward(from,goal)
  local dx,dz=goal.x-from.x,goal.z-from.z
  if math.abs(dx)>math.abs(dz) then return dx>0 and "right" or "left" end
  return dz>0 and "down" or "up"
end

-- x and y are pixels of the 512 by 384 picture.
function Route.tap(game,x,y)
  local p,from=game.player,origin(game)
  if not from then return end
  game.route,game.buffer=nil,nil
  local goal=Route.pick(game,x,y)
  if not goal then return end
  game.tapMark={goal=goal,time=game.time,use=goal.use or goal.warp or goal.partner}
  local here=not game.motion
  if goal.partner then
    if here and math.abs(goal.x-p.x)+math.abs(goal.z-p.z)==1 then
      p.dir=toward(p,goal)
      return game:talk()
    end
    goal.partner=nil
  end
  -- The player's own tile, or the body above it, is the A button.
  local sx,sy,size=game.scene:project(p.x*16+8,game.scene.view.ground,p.z*16+8)
  if here and not goal.use and not goal.warp and sx
      and math.abs(x-sx)<=8*size and y-sy<=8*size and sy-y<=14*size then
    return game:talk()
  end
  local route=Route.plan(game,from,goal)
  if here and route.short and #route.nodes==1 then
    -- Already as near as it gets: go where the arrow of a mat points, turn
    -- and try what is there, or slide off.
    local out,leads=game.world:leadsOut(p.map,p.x,p.z)
    if out and leads and toward(p,goal)==leads then return game:walk(leads) end
    if math.abs(goal.x-p.x)+math.abs(goal.z-p.z)==1
        and slides[(game.world:tile(goal.map,goal.x,goal.z) or 0)%256] then
      return game:walk(toward(p,goal))
    end
    if math.abs(goal.x-p.x)+math.abs(goal.z-p.z)<=2 then
      p.dir=toward(p,goal)
      -- Over the edge of a waterfall, which no route does by itself.
      local over=game.world:step(p.map,p.x,p.z,p.dir,p.starter,p.liftUp,{y=p.y,travel=p.travel})
      if over and over.play then return game:walk(p.dir) end
      game:talk()
    end
    return
  end
  game.route=route
end

local function finish(game,route)
  game.route=nil
  Travel.stop(game)
  if route.face then
    game.player.dir=route.face
    game:talk()
  end
end

-- Takes the next step of the walk. Runs whenever the player stands ready.
function Route.follow(game)
  local route,p=game.route,game.player
  if not route or game.time<(game.turnGrace or 0) then return end
  local nodes=route.nodes
  if nodes[route.index+1] and not nodes[route.index+1].warp and same(p,nodes[route.index+1]) then
    route.index=route.index+1
  end
  local goal=route.goal
  local actor=goal.actor
  local moved=actor and (actor.x~=goal.x or actor.z~=goal.z)
  local nextNode=nodes[route.index+1]
  local clear=same(p,nodes[route.index]) and not moved
  if clear and nextNode then
    clear=game.world:step(p.map,p.x,p.z,nextNode.dir,p.starter,p.liftUp,{y=p.y,travel=p.travel})~=nil
  end
  if not clear then
    -- Someone is in the way or has moved on. Find another way.
    local tries=(route.tries or 0)+1
    if moved then goal.x,goal.z=actor.x,actor.z end
    if tries>retries then return finish(game,{}) end
    route=Route.plan(game,position(p),goal)
    route.tries,game.route=tries,route
    nextNode=route.nodes[2]
  end
  if not nextNode then return finish(game,route) end
  game:walk(nextNode.dir)
end

-- A frame on the tile that was tapped: gold for something to use.
function Route.draw(game)
  local mark=game.tapMark
  if not mark then return end
  local age=game.time-mark.time
  if not game.route and age>0.4 or not game:roaming() then game.tapMark=nil; return end
  local goal,scene=mark.goal,game.scene
  local height=scene:height(goal.map,goal.x,goal.z,goal.y or scene.view.ground)
  local inset=1+3*math.max(0,1-age/0.2)
  local points={}
  for _,c in ipairs({{0,0},{1,0},{1,1},{0,1}}) do
    local x,y=scene:project(goal.x*16+(c[1]==0 and inset-2 or 18-inset),height,
      goal.z*16+(c[2]==0 and inset-2 or 18-inset))
    if not x then return end
    points[#points+1],points[#points+2]=x,y
  end
  local g=love.graphics
  g.push("all")
  g.setLineStyle("rough")
  g.setLineWidth(6)
  g.setColor(0,0,0,0.45)
  g.polygon("line",points)
  g.setLineWidth(2)
  if mark.use then g.setColor(1,0.85,0.25,0.95) else g.setColor(1,1,1,0.9) end
  g.polygon("line",points)
  g.pop()
end

return Route
