-- The legs of the HeartGold route driver: finds the way to a place with the
-- steps the game itself allows, and takes it by key presses. On foot first.
-- If that doesn't lead there, with the field moves the party can really use.
local Maps=require("src.core.game4.Maps")
local Profile=require("src.core.game4.Profile")
local delta={up={0,-1},down={0,1},left={-1,0},right={1,0}}
local keys={"up","down","left","right"}
local compass={N="up",S="down",W="left",E="right"}
local ice,stop=32,77
local spinners={[64]="right",[65]="left",[66]="up",[67]="down"}
-- Move, Badge and what it opens: an object's script, or tiles to cross.
local fieldMoves={
  {move=15,badge=1,script=10000},   -- Cut
  {move=249,badge=0,script=10001},  -- Rock Smash
  {move=57,badge=3,surf=true},      -- Surf
  {move=250,badge=6,tiles={[17]="any"},travel="surf"},              -- Whirlpool
  -- Waterfall. Down is a step like any other, which World:step knows.
  {move=127,badge=7,tiles={[19]="up"},travel="surf"},
  {move=431,badge=15,tiles={[75]="vertical",[76]="horizontal"}},    -- Rock Climb
}
-- How many maps more than the shortest way a search may use, at first and at
-- most. A longer way round has to be walked by naming a place on it.
local spare,most=4,16

return function(game,P)
  local tap=P.tap
  local function where() local p=P.player;return ("%d/%d/%d"):format(p.map,p.x,p.z) end

  -- The map graph --------------------------------------------------------
  local graph
  local function link(a,b)
    graph[a],graph[b]=graph[a] or {},graph[b] or {}
    graph[a][b],graph[b][a]=true,true
  end
  -- Warps lead between maps, and outdoor maps touch in their matrix.
  local function connect()
    local world=game.world
    graph={}
    local seen={}
    for id in pairs(world.names) do
      world:allObjects(id)
      for _,w in ipairs(world.events[id].warps) do
        if world.names[w.map] then link(id,w.map) end
      end
      world:renderCell(id,0,0) -- reads the matrix
      local m=world.matrices[Maps.all[id].matrix]
      if m and m.ids and not seen[m] then
        seen[m]=true
        local function at(cx,cz)
          local cell=cx<m.width and cz<m.height and world:cell(id,cx*32,cz*32)
          return cell and cell.map
        end
        for cz=0,m.height-1 do
          for cx=0,m.width-1 do
            local here=at(cx,cz)
            for _,there in ipairs({here and at(cx+1,cz) or false,here and at(cx,cz+1) or false}) do
              if there and there~=here then link(here,there) end
            end
          end
        end
      end
    end
  end
  local function distances(from)
    local steps,queue,cursor={[from]=0},{from},1
    while queue[cursor] do
      local m=queue[cursor]
      cursor=cursor+1
      for n in pairs(graph[m] or {}) do
        if not steps[n] then steps[n]=steps[m]+1;queue[#queue+1]=n end
      end
    end
    return steps
  end
  -- The maps that lie more or less on the way: at first, and at most.
  local function between(a,b)
    if not graph then connect() end
    -- A lift goes back to where it was entered.
    local back,lift=P.player.dynamicWarp,false
    for _,w in ipairs(game.world.events[P.player.map].warps) do lift=lift or w.map==4095 end
    if lift and type(back)=="table" and game.world.names[back.map] then link(P.player.map,back.map) end
    local there,here=distances(a),distances(b)
    if not there[b] then return end
    local near,far={},{}
    for m,n in pairs(there) do
      local more=here[m] and n+here[m]-there[b]
      if more and more<=spare then near[m]=true end
      if more and more<=most then far[m]=true end
    end
    return near,far
  end

  -- Steps ----------------------------------------------------------------
  local function kind(map,x,z) return (game.world:tile(map,x,z) or 0)%256 end
  -- Slides only happen once the game has rules for the ground.
  local function rules(name)
    local ok,tile=pcall(require,"src.core.game4.field.tiles."..name)
    return ok and type(tile)=="table" and tile.arrive~=nil
  end
  local slippery,spinning=rules("Ice"),rules("Spin")
  -- Where a step ends when the ground carries the player on. The key is
  -- pressed once for all of it.
  local function slide(n,dir)
    for _=1,200 do
      if n.warp or n.map==135 then return n end
      local k=kind(n.map,n.x,n.z)
      if spinning and spinners[k] then dir=spinners[k];n.spun=true
      elseif spinning and n.spun and k~=stop then dir=n.dir
      elseif not (slippery and k==ice) then return n end
      local m=game.world:step(n.map,n.x,n.z,dir,P.player.starter,n.liftUp,n)
      if not m then return n end
      m.travel,m.spun=n.travel,n.spun and k~=stop
      n=m
    end
    return n
  end
  local function travels(s,n)
    if n.warp or n.land then return s.travel=="bike" and s.travel or nil end
    return s.travel
  end
  -- One key press from s: where it ends, or nil.
  local function press(world,s,dir)
    local n=world:step(s.map,s.x,s.z,dir,P.player.starter,s.liftUp,s)
    if not n then return end
    n.travel=travels(s,n)
    return slide(n,dir)
  end
  -- What the party can do in the field: a move somebody knows, and its Badge.
  local function abilities()
    local p,list=P.player,{}
    for _,m in ipairs(fieldMoves) do
      if Profile.hasBadge(p,m.badge) and P.knower(m.move) then list[#list+1]=m end
    end
    return list
  end
  function P.knower(move)
    for i,mon in ipairs(P.player.party) do
      if not mon.egg then
        for _,id in ipairs(mon.moves) do if id==move then return i end end
      end
    end
  end
  -- The same world without the trees and rocks that a move clears away.
  local function cleared(moves)
    local scripts,any={},false
    for _,m in ipairs(moves) do if m.script then scripts[m.script],any=true,true end end
    if not any then return end
    return setmetatable({allObjects=function(_,map)
      local left={}
      for _,o in ipairs(game.world:allObjects(map)) do
        if not scripts[o.script] then left[#left+1]=o end
      end
      return left
    end},{__index=game.world})
  end
  local function across(s,dir,m)
    local d,world=delta[dir],game.world
    local x,z=s.x+d[1],s.z+d[2]
    local way=m.tiles[kind(s.map,x,z)]
    if not way or (m.travel or false)~=(s.travel or false) then return end
    if way=="up" then if dir~="up" then return end
    elseif way~="any" and (way=="vertical")~=(d[1]==0) then return end
    while m.tiles[kind(s.map,x,z)] do x,z=x+d[1],z+d[2] end
    -- At Tohjo the water above the falls is over a path.
    local y=world:height(s.map,x,z,way=="up" and 0x10000 or s.y)
    if world:canStand(s.map,x,z,nil,{travel=s.travel,y=y}) then
      return {map=s.map,x=x,z=z,y=y,dir=dir,travel=s.travel}
    end
  end
  -- A step that needs a field move first, and how it is taken: "clear" the
  -- thing in the way and walk on, or "ride" where the move carries the player.
  local function force(s,dir,moves,open)
    for _,m in ipairs(moves) do
      if m.surf and not s.travel then
        local n=game.world:canSurf(s.map,s.x,s.z,dir,s.y)
        if n then n.travel="surf";return n,"ride" end
      elseif m.tiles then
        local n=across(s,dir,m)
        if n then return n,"ride" end
      end
    end
    local n=open and not s.travel and press(open,s,dir)
    if n then return n,"clear" end
  end

  -- Searching ------------------------------------------------------------
  local function key(s)
    local upper=s.map==135 and (s.liftUp or s.z<=18) and "/upper" or ""
    -- The same tile can be reached over and under the bridge.
    return s.map.."/"..s.x.."/"..s.z.."/"..(s.y or 0)..upper..(s.travel=="surf" and "/surf" or "")
  end
  -- Breadth first over legal steps, stopping at the goal. Coordinate events
  -- that are waiting on this map are walked round when that is possible, so
  -- a phase meets a scene where it means to.
  local function search(goal,maps,avoid,moves)
    local p=P.player
    local start={map=p.map,x=p.x,z=p.z,y=p.y,liftUp=p.liftUp,travel=p.travel}
    local queue,from,cursor={start},{[key(start)]={}},1
    local open=moves and cleared(moves)
    while queue[cursor] do
      local s=queue[cursor]
      cursor=cursor+1
      if goal(s) then
        local path,node={},from[key(s)]
        while node.dir do table.insert(path,1,node);node=node.prev end
        return path
      end
      for _,dir in ipairs(keys) do
        local n,act=press(game.world,s,dir),nil
        if not n and moves then n,act=force(s,dir,moves,open) end
        -- The guards at both ends of Cycling Road turn back whoever walks.
        if n and n.map==25 and n.travel~="bike" then n=nil end
        -- A lift that is entered on the way only leads back to where that
        -- was, not to where the last ride began.
        if n and n.back then n.within=true
        elseif n and s.within then
          if n.map~=s.map then n=nil else n.within=true end
        end
        if n and maps[n.map] and not from[key(n)] and not (avoid and avoid(n) and not goal(n)) then
          from[key(n)]={dir=dir,act=act,to=n,prev=from[key(s)]}
          queue[#queue+1]=n
        end
      end
    end
  end
  function P.waiting(s)
    local p=P.player
    if s.map~=p.map or p.map==135 then return false end
    for _,ev in ipairs(game.events.data.tiles) do
      if s.x>=ev.x and s.x<ev.x2 and s.z>=ev.z and s.z<ev.z2
          and (p.vars[tostring(ev.var)] or 0)==ev.value then return true end
    end
  end
  -- A list of {dir,act,to}: a key, how it is pressed, and where it ends. Only
  -- on foot (or however the player gets about now) if afoot is set.
  function P.path(map,x,z,y,afoot)
    local function goal(s) return s.map==map and s.x==x and s.z==z and (not y or s.y==y) end
    local near,far=between(P.player.map,map)
    if not near then return end
    local moves=not afoot and abilities() or {}
    for _,with in ipairs(#moves>0 and {false,moves} or {false}) do
      local path=search(goal,near,P.waiting,with)
      if path then return path end
      -- Without any restraint, to see whether looking further can help.
      local wild=search(goal,far,nil,with)
      if wild then return search(goal,far,P.waiting,with) or search(goal,near,nil,with) or wild end
    end
  end
  function P.reachable(map,x,z) return P.path(map,x,z,nil,true)~=nil end

  -- Moving ---------------------------------------------------------------
  -- A direction tapped from a standstill first turns the player in place.
  function P.press(dir)
    local previous=game.turnGrace
    tap(dir);P.settle()
    if game.turnGrace and game.turnGrace~=previous then tap(dir);P.settle() end
  end
  -- One legal step by key. Returns false if a scene or a warp moved the
  -- player somewhere else, and "blocked" too if somebody just stood in the way.
  function P.step(dir)
    local p=P.player
    local dest=press(game.world,p,dir)
    if not dest then return false,"blocked" end
    local map,x,z=p.map,p.x,p.z
    P.scene=nil
    P.press(dir)
    P.steps=(P.steps or 0)+1
    if dest.map==p.map and dest.x==p.x and dest.z==p.z then return true end
    return false,not P.scene and p.map==map and p.x==x and p.z==z and "blocked" or nil
  end
  function P.at(map,x,z,y)
    local p=P.player
    return p.map==map and p.x==x and p.z==z and (not y or p.y==y)
  end
  -- Takes a path, or a plain list of directions.
  function P.follow(path)
    for _,step in ipairs(path) do
      if type(step)=="string" then
        local ok,why=P.step(step)
        if not ok then return false,why end
      else
        if step.act then
          print("field move at",where(),step.dir,step.act)
          P.talk(step.dir)
        end
        if step.act~="ride" then
          local ok,why=P.step(step.dir)
          if not ok then return false,why end
        end
        if not P.at(step.to.map,step.to.x,step.to.z) then return false end
      end
    end
    return true
  end
  -- A known solution, as in "NNNWE". For rooms with things to push, which no
  -- search looks at.
  function P.keys(way)
    for letter in way:gmatch("%a") do P.press(assert(compass[letter],"No direction "..letter)) end
  end
  function P.talk(dir)
    local p=P.player
    local map,x,z=p.map,p.x,p.z
    tap(dir);P.settle()
    assert(P.at(map,x,z),"Expected to face an object at "..where())
    tap("z");P.settle()
  end
  -- Who walks about from this place, if anybody does.
  local function stroller(map,x,z)
    for _,o in ipairs(game.world:objects(map)) do
      local home,kind=o.home,o.movement
      if home and home.x==x and home.z==z and (kind>=3 and kind<=5 or kind>=20 and kind<=44) then return o.id end
    end
  end
  -- A trainer who turns may have looked the other way.
  function P.beat(map,id)
    for _,o in ipairs(game.world:allObjects(map)) do
      if o.trainer==id and not P.player.trainers[tostring(id)] then return P.meet(map,o.id) end
    end
  end
  -- Goes after somebody and speaks to them wherever they are now.
  function P.meet(map,id)
    local p=P.player
    for _=1,60 do
      local o=game.world:object(map,id)
      local best,face
      for _,dir in ipairs(keys) do
        local x,z=o.x-delta[dir][1],o.z-delta[dir][2]
        local path=P.at(map,x,z) and {} or P.path(map,x,z)
        if path and (not best or #path<#best) then best,face=path,dir end
      end
      if best and P.follow(best) and p.map==map then
        o=game.world:object(map,id)
        local function ahead() return o.x==p.x+delta[face][1] and o.z==p.z+delta[face][2] end
        if ahead() and p.dir~=face then tap(face);P.settle() end
        if ahead() and p.dir==face then
          tap("z")
          for _=1,4 do if not game.events.thread then P.tick() end end
          if game.events.thread or game.dialog then P.settle();return end
        end
      end
      for _=1,20 do P.tick() end
    end
    error(("Never met person %d of map %d from %s"):format(id,map,where()))
  end
  -- Cutscenes reposition the player and trainers. Recalculate the path
  -- after a displacement instead of walking through a moving object.
  function P.walk(map,x,z,dir,y)
    P.tend()
    local person=dir and stroller(map,x+delta[dir][1],z+delta[dir][2])
    if person then return P.meet(map,person) end
    for _=1,24 do
      if P.at(map,x,z,y) then break end
      local path=P.path(map,x,z,y)
      if path then P.follow(path)
      -- Somebody may be standing there for the moment.
      elseif P.tick then for _=1,40 do P.tick() end
      else break end
    end
    assert(P.at(map,x,z,y),("Off route at %s, wanted %d/%d/%d"):format(where(),map,x,z))
    local p=P.player
    print("arrived",map,x,z,p.level,p.hp,p.money)
    if y then print("floor",p.y) end
    if dir then P.talk(dir) end
  end
  -- Walks onto a tile that starts a scene. The scene may leave the player
  -- anywhere, so only having set off is checked.
  function P.trigger(map,x,z)
    P.tend()
    for _=1,24 do
      if P.at(map,x,z) then break end
      local path=assert(P.path(map,x,z),("No way from %s to %d/%d/%d"):format(where(),map,x,z))
      local _,why=P.follow(path)
      if why~="blocked" then break end
    end
    print("scene",map,x,z,"left at "..where())
  end
  -- A wild battle on purpose, on a tile of grass or cave floor.
  function P.wild(map,x,z,catch)
    local path
    P.walk(map,x,z)
    local p=P.player
    local wins=p.wins
    if catch then P.catching=true end
    P.wildMap=nil
    game.world.random=function() return 1 end
    for _=1,40 do
      if P.wildMap then break end
      for _,dir in ipairs(keys) do
        local n=game.world:step(p.map,p.x,p.z,dir,p.starter,p.liftUp,p)
        local kind=n and not n.warp and game.world:tile(n.map,n.x,n.z)%256
        if n and n.map==map and (kind==2 or kind==8) and not P.waiting(n) then path=dir;break end
      end
      assert(path,"No wild ground beside "..where())
      wins=p.wins
      P.step(path)
    end
    game.world.random=P.quiet
    assert(P.wildMap==map,"Expected a wild battle on map "..map)
    if catch then
      assert(not P.catching and p.caught[tostring(catch)] and p.party[#p.party].species==catch,
        "Expected to catch species "..catch)
    else
      assert(p.wins==wins+1,"Expected a wild victory on map "..map)
    end
    -- A turning trainer can spot us on the first field update after the
    -- battle fades out. Finish that challenge before reaching for the Bag.
    P.tick()
    P.settle()
  end
end
