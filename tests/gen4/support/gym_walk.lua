-- Finds and plays a way through Azalea Gym. States are the walkable area the
-- player is in, the four carriers and the two switches. The plan is searched
-- on the ROM's own webs, then played with real steps, rides and levers.
local steps={{0,-1,"up"},{0,1,"down"},{-1,0,"left"},{1,0,"right"}}
local Walk={}

local function model(r)
  local routes=r.cart:azaleaRoutes()
  local triggers,levers={},{}
  for _,t in ipairs(r.ev.data.tiles) do triggers[t.x..","..t.z]=t.id-3 end
  for _,b in ipairs(r.ev.data.background) do
    if b.id==15 or b.id==16 then levers[b.x..","..b.z]=b.id-15 end
  end
  return routes,triggers,levers
end

-- Every tile that can be walked to without starting a ride.
local function area(r,triggers,x,z)
  local seen,queue={[x..","..z]=true},{{x,z}}
  for _,at in ipairs(queue) do
    for _,d in ipairs(steps) do
      local nx,nz=at[1]+d[1],at[2]+d[2]
      local id=nx..","..nz
      if not seen[id] and not triggers[id] and r.w:canStand(180,nx,nz) then
        seen[id]=true
        queue[#queue+1]={nx,nz}
      end
    end
  end
  return queue
end

-- goal is a test on a tile the player can stand on. Without a goal the
-- search returns every state that can be reached.
local function search(r,goal)
  local routes,triggers,levers=model(r)
  local g=r.p.azaleaGym
  local function key(s) return s.root..":"..table.concat(s.spiders,",")..":"..s.switches end
  local areas={}
  local function state(x,z,spiders,switches,prev,move)
    local id=x..","..z
    if not areas[id] then
      local list=area(r,triggers,x,z)
      table.sort(list,function(a,b) return a[2]<b[2] or a[2]==b[2] and a[1]<b[1] end)
      list.root=list[1][1]..","..list[1][2]
      areas[id]=list
    end
    return {tiles=areas[id],root=areas[id].root,spiders=spiders,switches=switches,prev=prev,move=move}
  end
  local first=state(r.p.x,r.p.z,{unpack(g.spiders)},g.switches)
  local queue,seen={first},{[key(first)]=true}
  local function push(s) if not seen[key(s)] then seen[key(s)]=true;queue[#queue+1]=s end end
  for _,s in ipairs(queue) do
    for _,at in ipairs(s.tiles) do
      if goal and goal(at[1],at[2]) then
        local plan={}
        local node=s
        while node.prev do table.insert(plan,1,node.move);node=node.prev end
        return plan,at
      end
    end
    for _,at in ipairs(s.tiles) do
      for _,d in ipairs(steps) do
        local id=(at[1]+d[1])..","..(at[2]+d[2])
        local stop,lever=triggers[id],levers[id]
        local move={x=at[1],z=at[2],dir=d[3],lever=lever}
        if lever and d[3]=="up" then
          local bit=lever+1
          local on=math.floor(s.switches/bit)%2==1
          push(state(at[1],at[2],s.spiders,s.switches+(on and -bit or bit),s,move))
        elseif stop then
          local index
          for i=1,4 do if s.spiders[i]==stop then index=i end end
          local web=index and routes.rides[stop] and routes.rides[stop][s.switches]
          if web then
            local from,to=routes.stations[stop],routes.stations[web.to]
            local spiders={unpack(s.spiders)}
            spiders[index]=web.to
            push(state(to.x,to.z+(to.z<from.z and -1 or 2),spiders,s.switches,s,move))
          end
        end
      end
    end
  end
  return not goal and queue or nil
end
Walk.plan=search
function Walk.states(r)
  local list=search(r)
  for _,s in ipairs(list) do s.x,s.z=s.tiles[1][1],s.tiles[1][2] end
  return list
end

function Walk.go(r,goal,each)
  local plan,at=Walk.plan(r,goal)
  assert(plan,"No way through the gym")
  for _,m in ipairs(plan) do
    r:walk(180,m.x,m.z)
    if m.lever then r:talk(m.dir) else r:press(m.dir) end
    if each then each(m) end
  end
  r:walk(180,at[1],at[2])
  return #plan
end

return Walk
