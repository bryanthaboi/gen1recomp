-- Finds the way over the platforms of Blackthorn Gym, for the route driver and
-- blackthorn_gym_test. It has its own copy of the rules, so that a game that
-- gets one wrong ends up somewhere else. People count as walls. It starts from
-- where everybody is now.
local MAP,magma=141,44
local compass={{"N",0,-1},{"S",0,1},{"W",-1,0},{"E",1,0}}
-- Where the floor gives way. The Gym starts over after a fall.
local traps={["5,9"]=true,["23,41"]=true,["3,62"]=true,["8,83"]=true}

-- Everything a platform sweeps over, as places beside its middle button before
-- it turned. sweep is what a turn passes through later on, and how far in,
-- in 64ths. Only the first one in the way counts.
local wide={right=3,left=-3,ahead=-2,behind=4,far=2,go=5,sweep={
  {-4,4,10},{-4,3,10},{-4,2,13},{-4,1,18},{-4,0,25},{-4,-1,38},{-4,-2,51},
  {-5,2,23},{-5,1,28},{-5,0,35},{-5,-1,45},{-5,-2,55}},edge={{3,2,42}}}
local long={right=2,left=-3,ahead=-2,behind=5,far=1,go=4,sweep={
  {-4,5,8},{-4,4,9},{-4,3,10},{-4,2,14},{-4,1,19},{-4,0,26},{-4,-1,37},{-4,-2,51},
  {-5,4,17},{-5,3,19},{-5,2,23},{-5,1,28},{-5,0,35},{-5,-1,46},{-5,-2,55},
  {-6,2,30},{-6,1,35},{-6,0,41},{-6,-1,49},{-6,-2,57}},edge={{3,-1,20},{3,0,30},{3,1,46}}}
local kinds={wide,long,wide}

local function turned(turn,x,z)
  if turn==0 then return x,z elseif turn==1 then return -z,x elseif turn==2 then return -x,-z end
  return z,-x
end

-- Returns the keys to the first place that goal(x,z,state) accepts, as "NNWE", or
-- nil, the last state, and how many it looked at. Few rides matter more than
-- a short walk.
return function(world,p,goal)
  local people={}
  for _,o in ipairs(world:objects(MAP)) do people[o.x..","..o.z]=true end
  local function kind(x,z)
    local tile=world:tile(MAP,x,z)
    return tile and tile<0x8000 and tile%256 or nil
  end
  local function solid(at,x,z)
    x,z=turned(at.turn,x,z)
    return kind(at.x+x,at.z+z)~=magma
  end
  local function first(at,list)
    for _,s in ipairs(list) do if solid(at,s[1],s[2]) then return s[3] end end
    return 64
  end
  local function turns(at,k)
    for x=-2,k.far do if solid(at,x,k.behind+1) or solid(at,x,k.ahead-1) then return end end
    for z=k.ahead,k.behind do if solid(at,k.left,z) then return end end
    for z=k.ahead,k.ahead+(k.go-2) do if solid(at,k.right,z) then return end end
    return first(at,k.sweep)==64 and first(at,k.edge)==64
  end
  local function slides(at,k,side)
    for n=0,k.go-1 do
      for z=k.ahead,k.behind do
        if solid(at,(side>0 and k.right or k.left)+n*side,z) then return end
      end
    end
    return true
  end
  local function on(s,x,z)
    for i,at in ipairs(s) do
      local a,b=turned((4-at.turn)%4,x-at.x,z-at.z)
      if math.abs(a)<=1 and b>=-1 and b<=4 then return i,b==0 and a or nil end
    end
  end
  local function press(s,x,z,i,side)
    local n={}
    for j,at in ipairs(s) do n[j]={x=at.x,z=at.z,turn=at.turn} end
    local at,k=n[i],kinds[i]
    if side==0 then
      if not turns(at,k) then return end
      at.turn=(at.turn+1)%4
    else
      if not slides(at,k,side) then return end
      local dx,dz=turned(at.turn,side*k.go,0)
      at.x,at.z,x,z=at.x+dx,at.z+dz,x+dx,z+dz
    end
    n.x,n.z=x,z
    return n
  end
  local function key(s)
    local list={s.x,s.z}
    for _,at in ipairs(s) do list[#list+1]=at.x..","..at.z..","..at.turn end
    return table.concat(list," ")
  end
  local start={x=p.x,z=p.z,way=""}
  for i,at in ipairs(p.blackthornGym) do start[i]={x=at.x,z=at.z,turn=at.turn} end
  -- A step takes the player along one floor. A ride leads to the next round.
  local round,seen,looked={start},{[key(start)]=true},0
  while round[1] do
    local later,cursor={},1
    while round[cursor] do
      local s=round[cursor]
      cursor,looked=cursor+1,looked+1
      if goal(s.x,s.z,s) then return s.way,s,looked end
      for _,d in ipairs(compass) do
        local x,z=s.x+d[2],s.z+d[3]
        local under=kind(x,z)
        local i,side=on(s,x,z)
        if under and (under~=magma or i) and not people[x..","..z] and not traps[x..","..z] then
          local n=side and press(s,x,z,i,side)
          local list=n and later or round
          n=n or {x=x,z=z,s[1],s[2],s[3]}
          n.way=s.way..d[1]
          local name=key(n)
          if not seen[name] then
            seen[name]=true
            list[#list+1]=n
          end
        end
      end
    end
    round=later
  end
  return nil,nil,looked
end
