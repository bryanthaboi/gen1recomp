-- Shared Gen 1-3 field input. Only supply a direction when the engine is
-- ready for one. The normal player step owns turns, triggers and encounters.
local View = require("src.render.TapView")
local Walk = {}
local dirs = {"up", "down", "left", "right"}
local delta = require("src.world.Collision").DELTA
local buttons = {"up","down","left","right","a","b","start","select","l","r"}
local limit = 1200

local function pick(field, x, y)
  local p = field.player
  local goal = {x=x, y=y}
  if x == p.cellX and y == p.cellY and not p.moving then
    goal.here = true
    return goal
  end
  if field.inside(x, y) then
    goal.actor = field.actor(x, y)
    if goal.actor or field.usable(x, y) then
      goal.use = true
      return goal
    end
    if field.warp(x, y) then
      goal.warp, goal.exit = true, field.exit(x, y)
      goal.door = field.door and field.door(x, y)
      return goal
    end
    if field.floor(x, y) then return goal end
  end
  -- A door's upper half and the space beyond an exit mat are valid taps.
  if field.inside(x, y+1) and field.warp(x, y+1) and not field.exit(x, y+1) then
    return pick(field, x, y+1)
  end
  for i = 1, 3 do
    for _, dir in ipairs(dirs) do
      local d = delta[dir]
      local tx, ty = x-i*d[1], y-i*d[2]
      if field.inside(tx, ty) and field.warp(tx, ty) and field.exit(tx, ty) == dir then
        return {x=tx, y=ty, warp=true, exit=dir}
      end
    end
  end
  if not field.inside(x,y) then goal.cross = field.neighbor(x,y) end
  return goal
end

local function reaches(field, goal, n)
  for _, dir in ipairs(dirs) do
    local d = delta[dir]
    local x, y = n.x+d[1], n.y+d[2]
    if goal.actor and field.inside(x,y) and field.counter(x,y) then
      x, y = x+d[1], y+d[2]
    end
    if x == goal.x and y == goal.y then
      if goal.door then
        if dir == "up" then return dir end
      elseif goal.actor or field.usable(x, y, dir, n) then
        return dir
      end
    end
  end
end

local function step(field, goal, n, dir)
  local d = delta[dir]
  local x, y = n.x+d[1], n.y+d[2]
  if not field.inside(x,y) then return end
  local ok, surf, elevation, lx, ly = field.step(n, dir, x, y)
  if not ok then return end
  if lx then
    x, y = lx, ly
    if not field.inside(x,y) then
      local cross = goal.cross
      if cross and cross.dir == dir and cross.land(x,y,surf) then
        return x, y, surf, elevation, true, true
      end
      return
    end
  end
  -- Check the landing, not the tile the player jumps over.
  if (x ~= goal.x or y ~= goal.y) and (field.warp(x,y) or field.forced(x,y)) then return end
  if goal.door and x == goal.x and y == goal.y then return end
  return x, y, surf, elevation, lx ~= nil
end

local function stillValid(field, goal, node)
  local nextNode = node.next
  local x, y = step(field, goal, node, nextNode.dir)
  return x == nextNode.x and y == nextNode.y
end

-- Process routes by walking cost. Like HG, charge four steps for a one-way
-- jump, and never take one just to get closer to an unreachable target.
local function plan(route)
  local field, goal = route.field, route.goal
  local p = field.player
  local start = {x=p.cellX, y=p.cellY, dir=p.facing, cost=0, depth=0,
    surf=field.surfing(), elevation=p.currentElevation}
  local queues, known = {[0]={start}}, {[start.y*65536+start.x]=start}
  local depth, index, last = 0, 1, 0
  local best, distance, face = start, math.huge
  local cross, edge, edgeDistance = goal.cross, nil, math.huge
  for _ = 1, limit do
    while depth <= last and not (queues[depth] and queues[depth][index]) do
      depth, index = depth+1, 1
    end
    if depth > last then break end
    local n = queues[depth][index]
    index = index + 1
    if n.depth == depth then
      local away = (n.x-goal.x)^2 + (n.y-goal.y)^2
      if goal.use or goal.door then
        face = reaches(field, goal, n)
        if face then best = n; break end
      elseif away == 0 then
        best, face = n, goal.exit
        break
      end
      if not n.hopped and away < distance then best, distance = n, away end
      if cross and away < edgeDistance then
        local d = delta[cross.dir]
        local x, y = n.x+d[1], n.y+d[2]
        if not field.inside(x,y) and cross.land(x,y,n.surf) then
          edge, edgeDistance = n, away
        end
      end
      for _, dir in ipairs(dirs) do
        local x, y, surf, elevation, jump, boundary = step(field, goal, n, dir)
        if boundary then
          local dist = (x-goal.x)^2 + (y-goal.y)^2
          if dist < edgeDistance then edge, edgeDistance = n, dist end
        elseif x then
          local key = y*65536+x
          local old = known[key]
          local nextDepth = depth + (jump and 4 or 1)
          local cost = n.cost + (n.dir == dir and 0 or 1) + (field.grass(x,y) and 3 or 0)
          if not old or nextDepth < old.depth or nextDepth == old.depth and cost < old.cost then
            local node = old or {x=x, y=y}
            if node.depth ~= nextDepth then
              local queue = queues[nextDepth] or {}
              queue[#queue+1], queues[nextDepth] = node, queue
              last = math.max(last,nextDepth)
            end
            known[key], node.depth, node.hopped = node, nextDepth, n.hopped or jump
            node.prev, node.dir, node.cost = n, dir, cost
            node.surf, node.elevation = surf, elevation
          end
        end
      end
    end
  end
  if edge then best, face = edge, cross.dir end
  route.face, route.node = face, start
  while best.prev do
    best.prev.next = best
    best = best.prev
  end
end

-- Virtual controls already had first refusal. Preserve the mod pointer's
-- full lifecycle even when its press consumes the tap.
function Walk.press(game, gen, source, id, x, y, dx, dy, pressure, button)
  if require("src.mods.Runtime").wantsHook("input.pointer") then
    game.modPointers = game.modPointers or {}
    local p = game.modPointers[id]
    if button and p then
      p.held, p.x, p.y = (p.held or 1) + 1, x, y
    else
      game.modPointers[id] = {source=source, x=x, y=y, pressure=pressure,
        button=button, held=button and 1}
    end
    if game:pointerEvent("pressed", source, id, x, y, dx, dy, pressure, button) then return end
  end
  if not button or button == 1 then Walk.tap(game, gen, x, y) end
end

local function start(game, gen, mapId, tx, ty)
  game.tapWalk = nil
  local field
  if gen == 3 then field = require("src.core.game3.tap_field").new(game)
  else field = require("src.world.TapField").new(game, gen) end
  if not field or field.id ~= mapId or not field.ready() then return end
  local goal = pick(field, tx, ty)
  game.tapWalk = {gen=gen, field=field, map=mapId, goal=goal, retries=0, idle=0}
end

local function enabled(game)
  local options = game.options or (game.save and game.save.options)
  return not options or options.tapToMove ~= false
end

function Walk.tap(game, gen, x, y)
  if not enabled(game) then return end
  local v = game.tapView
  if not v then return end
  local tx, ty = View.pick(v, x, y)
  if tx then start(game, gen, v.map, tx, ty) end
end

-- Focus can arrive just after the mouse press that activated the window.
-- A background run uses an off-screen window that may lose focus at any
-- point. Reset held buttons and pointers in both cases, but keep the tap.
function Walk.keepOnFocus(gained)
  return gained or os.getenv("POKEPORT_BACKGROUND") == "1"
end

-- Check even on frames when another state owns input, so a walk cannot
-- resume after a menu, battle, dialogue or map change.
function Walk.update(game)
  local route = game.tapWalk
  if not route then return end
  if not enabled(game) then game.tapWalk = nil; return end
  -- Only carry the destination over the specific continuous boundary
  -- we just stepped across. A warp or script still ends the walk.
  local cross = route.crossing
  if cross and route.field.currentId() == cross.id then
    start(game, route.gen, cross.id, cross.x, cross.y)
    route = game.tapWalk
    if not route then return end
  end
  if not route.field.ready() then game.tapWalk = nil; return end
  for _, key in ipairs(buttons) do
    if game.input:isDown(key) or game.input:wasPressed(key) then
      game.tapWalk = nil
      return
    end
  end
end

function Walk.direction(game)
  local route = game.tapWalk
  if not route then return end
  local field, goal = route.field, route.goal
  local p = field.player
  if not field.ready() then game.tapWalk = nil; return end
  if p.moving then return end
  if goal.here then
    game.tapWalk = nil
    field.interact()
    return
  end
  local node = route.node
  if node and node.next and node.next.x == p.cellX and node.next.y == p.cellY then
    node, route.idle = node.next, 0
    route.node = node
  end
  -- Allow the ordinary turn-in-place delay, but stop if a mod or another
  -- movement rule keeps refusing the same direction.
  route.idle = route.idle + 1
  if route.idle > 60 then game.tapWalk = nil; return end
  if goal.actor then
    local actor = goal.actor
    if actor.moving then return end
    if field.actor(actor.cellX, actor.cellY) ~= actor then game.tapWalk = nil; return end
    if actor.cellX ~= goal.x or actor.cellY ~= goal.y then
      goal.x, goal.y, node = actor.cellX, actor.cellY, nil
    end
  end
  if not node or node.x ~= p.cellX or node.y ~= p.cellY
      or (node.next and not stillValid(field, goal, node)) then
    route.retries = route.retries + 1
    if route.retries > 12 then game.tapWalk = nil; return end
    plan(route)
    node = route.node
  end
  if node.next then return node.next.dir end
  local face = route.face
  if face and goal.cross then
    route.crossing = goal.cross
    return face
  end
  if face and goal.warp then return face end
  game.tapWalk = nil
  if not face and node.depth == 0 and not goal.use and not goal.warp then
    -- A second tap from beside an obstacle tries the usual A action.
    for _, dir in ipairs(dirs) do
      local d = delta[dir]
      if p.cellX+d[1] == goal.x and p.cellY+d[2] == goal.y then face = dir end
    end
  end
  if face then
    p.facing = face
    field.interact()
  end
end

return Walk
