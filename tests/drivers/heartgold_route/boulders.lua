-- Finds the way over one floor of a cave where Strength has to move boulders,
-- for the route driver and victory_road_test. Everybody else stands still and
-- counts as a wall. It starts from where the boulders lie now.
local sprite=84
local delta={up={0,-1},down={0,1},left={-1,0},right={1,0}}
local keys={"up","down","left","right"}

-- Returns the shortest list of {dir,push} to the first place that goal(x,z)
-- accepts, or nil, and how many positions it looked at. push is the number of
-- the boulder that this key moves while the player stays behind it. avoid(x,z)
-- names tiles to stay off.
return function(world,p,goal,avoid)
  local map,ids,first=p.map,{},{}
  for _,o in ipairs(world:objects(map)) do
    if o.sprite==sprite then ids[#ids+1],first[#first+1]=o.id,{x=o.x,z=o.z,y=world:height(map,o.x,o.z,o.floor)} end
  end
  -- The same floor without its boulders, which move while the search goes on.
  local bare=setmetatable({allObjects=function(_,id)
    local left={}
    for _,o in ipairs(world:allObjects(id)) do if o.sprite~=sprite then left[#left+1]=o end end
    return left
  end},{__index=world})
  local function key(s)
    local list={s.x,s.z,s.y}
    for _,b in ipairs(s.boulders) do list[#list+1]=b.x..","..b.z end
    return table.concat(list," ")
  end
  -- A boulder in the way, on the same floor as whoever asks.
  local function at(boulders,x,z,y)
    for i,b in ipairs(boulders) do if b.x==x and b.z==z and math.abs(b.y-y)<16 then return i end end
  end
  local start={x=p.x,z=p.z,y=p.y or world:height(map,p.x,p.z),boulders=first}
  local queue,cursor,seen={start},1,{[key(start)]=true}
  while queue[cursor] do
    local s=queue[cursor]
    cursor=cursor+1
    if goal(s.x,s.z) then
      local way={}
      while s.dir do table.insert(way,1,{dir=s.dir,push=s.push});s=s.prev end
      return way,cursor
    end
    for _,dir in ipairs(keys) do
      local d=delta[dir]
      local i=at(s.boulders,s.x+d[1],s.z+d[2],s.y)
      local n
      if i then
        local b=s.boulders[i]
        local barred,floor=world.barred(bare,map,{x=b.x,z=b.z,floor=b.y},dir)
        if not barred and not at(s.boulders,b.x+d[1],b.z+d[2],floor) then
          n={x=s.x,z=s.z,y=s.y,push=ids[i],boulders={}}
          for j,other in ipairs(s.boulders) do n.boulders[j]=other end
          n.boulders[i]={x=b.x+d[1],z=b.z+d[2],y=floor}
        end
      else
        local to=world.step(bare,map,s.x,s.z,dir,p.starter,nil,{y=s.y})
        if to and to.map==map and not to.warp and not (avoid and avoid(to.x,to.z)) then
          n={x=to.x,z=to.z,y=to.y,boulders=s.boulders}
        end
      end
      if n then
        local k=key(n)
        if not seen[k] then
          seen[k],n.dir,n.prev=true,dir,s
          queue[#queue+1]=n
        end
      end
    end
  end
  return nil,cursor
end
