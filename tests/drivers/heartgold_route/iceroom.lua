-- Finds the way through a room with blocks of ice, for the route driver and
-- ice_test. It has its own copy of the rules, so that a game that gets one
-- wrong ends up somewhere else. People count as walls. It starts from where
-- everybody is now.
local ice,block=32,406
local compass={N={0,-1},S={0,1},W={-1,0},E={1,0}}

-- Returns the keys to the first place that goal(x,z) accepts, as "NNWE", or
-- nil, and how many positions it looked at. shy never slides into a block
-- that could be pushed.
return function(world,p,goal,shy)
  local map=p.map
  local people,first={},{}
  for _,o in ipairs(world:objects(map)) do
    -- loose, frozen, or slid before: that one stays loose when it is hit.
    if o.sprite==block then first[#first+1]={o.x,o.z,o.dir=="up" and "frozen" or o.leg and "slid" or "new"}
    else people[o.x..","..o.z]=true end
  end
  local function kind(x,z)
    local tile=world:tile(map,x,z)
    return tile and tile<0x8000 and tile%256 or nil
  end
  local function shut(x,z) return not kind(x,z) or people[x..","..z] end
  local function at(s,x,z)
    for _,b in ipairs(s.blocks) do if b[1]==x and b[2]==z then return b end end
  end
  local function key(s)
    local list={s.x,s.z}
    for _,b in ipairs(s.blocks) do list[#list+1]=table.concat(b,",") end
    return table.concat(list," ")
  end
  local function push(s,b,d)
    while true do
      local x,z=b[1]+d[1],b[2]+d[2]
      local other=at(s,x,z)
      if other or people[x..","..z] then
        b[3]="frozen"
        if other and other[3]=="new" then other[3]="frozen" end
        return
      end
      if kind(x,z)~=ice then return end
      b[1],b[2],b[3]=x,z,"slid"
    end
  end
  local function press(from,letter)
    local d=compass[letter]
    local s={x=from.x+d[1],z=from.z+d[2],way=from.way..letter,blocks={}}
    if shut(s.x,s.z) or at(from,s.x,s.z) then return end
    for i,b in ipairs(from.blocks) do s.blocks[i]={b[1],b[2],b[3]} end
    while kind(s.x,s.z)==ice do
      local x,z=s.x+d[1],s.z+d[2]
      local b=at(s,x,z)
      if b then
        if b[3]~="frozen" then
          if shy then return end
          push(s,b,d)
        end
        break
      end
      if shut(x,z) then break end
      s.x,s.z=x,z
    end
    return s
  end
  local queue,seen,cursor={{x=p.x,z=p.z,blocks=first,way=""}},{},1
  seen[key(queue[1])]=true
  while queue[cursor] do
    local s=queue[cursor]
    cursor=cursor+1
    if goal(s.x,s.z) then return s.way,s end
    for _,letter in ipairs({"N","S","W","E"}) do
      local n=press(s,letter)
      if n and not seen[key(n)] then
        seen[key(n)]=true
        queue[#queue+1]=n
      end
    end
  end
  return nil,cursor
end
