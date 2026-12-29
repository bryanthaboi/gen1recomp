-- Only project positions reached by directional steps. Two neighboring
-- points may have different rail numbers and unrelated distance indices.
local Camera=require("src.core.game5.field.RailCamera")
local RailRoute={}
local directions={"up","down","left","right"}

local function search(g,visit)
  local p,field=g.player,g.field
  -- A grid node has no rail, even when the search began on a street.
  local probe=setmetatable({},{__index=function(_,k) if k~="rail" and k~="upper" then return p[k] end end})
  local function key(rail,x,y,upper) return ((rail or (upper and -2 or -1))*65536+x)*65536+y end
  local start={rail=p.rail,x=p.x,y=p.y,upper=p.upper,dist=0}
  local queue,seen={start},{[key(p.rail,p.x,p.y,p.upper)]=true}
  if visit(start,"floor") then return end
  for i=1,4096 do
    local prev=queue[i]
    if not prev then return end
    probe.rail,probe.x,probe.y,probe.upper=prev.rail,prev.x,prev.y,prev.upper
    for _,dir in ipairs(directions) do
      local kind,x,y,rail,_,upper=field:step(probe,dir)
      if x and y and kind and kind~="wall" then
        local id=key(rail,x,y,upper)
        if not seen[id] then
          seen[id]=true
          local node={rail=rail,x=x,y=y,upper=upper,from=prev,dir=dir,dist=prev.dist+1}
          if visit(node,kind) then return end
          if kind=="floor" then queue[#queue+1]=node end
        end
      end
    end
  end
end

function RailRoute.pick(g,sx,sy)
  local cam=Camera.frame(g.field,g.player,g.motion,nil,g.time)
  if not cam then return end
  -- The foot of a cliff can project below the display. Aim at the
  -- first visible step, using the same validated drop as Down.
  if g.player.map=="zone:214" and not g.motion then
    local kind,x,y,rail,_,_,m=g.field:step(g.player,"down")
    if kind=="floor" and m and m.victory=="slide" then
      local u,v,k=Camera.lip(cam,m)
      if u and math.abs(sx-u)<=8*k and math.abs(sy-v)<=8*k then
        return {map=g.player.map,x=x,y=y,rail=rail,lip=m}
      end
    end
  end
  local best,score,actorHit,aligned
  local hidden=cam.gym and require("src.core.game5.field.DragonView").foregroundHidden(g.field,g.player)
  search(g,function(node,kind)
    if node.dist>48 then return true end
    local actor=kind~="floor" and kind~="sign" and type(kind)~="table"
    if hidden and actor and node.upper then return end
    local x,y,k=Camera.project(cam,node.rail,node.x,node.y,actor and 2 or 0,node.upper)
    if not x then return end
    local u,v=(sx-x)/k,(sy-y)/k
    if actor then
      if math.abs(u)>9 or v< -25 or v>5 then return end
      v=v+10
    elseif actorHit or math.abs(u)>12 or math.abs(v)>12 then return end
    local distance=u*u+v*v
    -- At a fork two outgoing rails can share the exact same first
    -- point. Prefer the one reached by walking toward the tap.
    local toward=false
    if cam.gym and node.dist==1 then
      local dx,dy=sx-128,sy-96
      local dir=math.abs(dx)>math.abs(dy) and (dx>0 and "right" or "left") or (dy>0 and "down" or "up")
      toward=node.dir==dir
    end
    if not score or actor and not actorHit or distance<score or distance==score and toward and not aligned then
      score,actorHit,aligned=distance,actor,toward
      best={map=g.player.map,x=node.x,y=node.y,rail=node.rail,upper=node.upper,
        use=actor or kind=="sign",warp=type(kind)=="table"}
    end
  end)
  return best
end

function RailRoute.plan(g,target)
  local found,start
  search(g,function(node)
    start=start or node
    if node.rail==target.rail and node.upper==target.upper and node.x==target.x and node.y==target.y then
      found=node
      return true
    end
  end)
  local face
  if found and (target.use or target.warp) then face,found=found.dir,found.from end
  local nodes={}
  local n=found or start
  while n do nodes[n.dist+1],n=n,n.from end
  return {nodes=nodes,index=1,goal=target,face=face,short=not found}
end

return RailRoute
