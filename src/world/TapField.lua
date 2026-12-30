-- Read-only step probes. Only the real movement attempt runs mod hooks.
local Collision = require("src.world.Collision")
local Warp = require("src.world.Warp")
local TapField = {}

function TapField.new(game, gen)
  local gold = gen == 2
  local world = gold and game.world or game.overworld
  if not world or not world.map or not world.player then return end
  local map, p = world.map, world.player
  local permissions = gold and require("src.world.gen2.Permissions")
  local field = {id=map.id, player=p}
  function field.currentId() return world.map and world.map.id end

  -- Both GB engines draw neighboring maps with offsets in world pixels.
  function field.neighbor(x,y)
    local dir, side
    if x < 0 then dir, side = "left", "west"
    elseif x >= map.widthCells then dir, side = "right", "east"
    elseif y < 0 then dir, side = "up", "north"
    else dir, side = "down", "south" end
    local conn = map:connection(side)
    if not conn then return end
    for _, nb in ipairs(world.neighbors) do
      local id = nb.id or nb.map.id
      if id == (conn.mapId or conn.map) then
        local dest = nb.map or world:connectionMap(id)
        local ox, oy = nb.ox/16, nb.oy/16
        if not dest or not dest:inBounds(x-ox,y-oy) then return end
        local function land(tx,ty,surf)
          tx, ty = tx-ox, ty-oy
          return dest:inBounds(tx,ty) and (dest:isWalkableCell(tx,ty)
            or surf and dest:isWaterCell(tx,ty))
        end
        return {id=id, dir=dir, x=x-ox, y=y-oy, land=land}
      end
    end
  end

  function field.ready()
    if world.map ~= map or world.player ~= p then return false end
    if gold then
      return game.phase == "play" and game.world == world and not game.stack:top()
        and not world.battleActive and not world:busy()
    end
    -- Red animates a ledge as a script. Keep the route through that script
    -- and its landing delay. The controller still owns both movement steps.
    return game.stack:top() == world and not world:inputBlocked(true)
  end

  function field.inside(x,y) return map:inBounds(x,y) end
  function field.floor(x,y) return map:isWalkableCell(x,y) end
  function field.grass(x,y) return map:isGrassCell(x,y) end
  function field.actor(x,y) return world:npcAtCell(x,y) end
  function field.counter(x,y) return map:isCounterCell(x,y) end
  function field.warp(x,y) return map:warpAtCell(x,y) end
  function field.interact() world:interact() end

  function field.usable(x,y,dir)
    if gold then return world:tapInteraction(x,y,dir) end
    if map:signAtCell(x,y) then return true end
    return (not dir or dir == "up") and world:bookshelfAt(x,y)
  end

  function field.exit(x,y)
    if gold then return permissions.carpetDirection(map:cellCollision(x,y)) end
    if map:isWarpTileCell(x,y) then return end
    for _, dir in ipairs({"down","up","left","right"}) do
      if Warp.extraCheck(map, game.data.field.warpCarpets, x,y,dir) then return dir end
    end
  end

  function field.forced(x,y)
    if gold then
      local c = map:cellCollision(x,y)
      return permissions.isIce(c) or permissions.currentDirection(c)
        or permissions.doorForcedDirection(c) or permissions.isWhirlpool(c)
    end
    local spinners = game.data.field.spinners
    for _, sp in ipairs(spinners and spinners[map.id] or {}) do
      if sp.x == x and sp.y == y then return true end
    end
    return map:warpPadOrHoleAt(x,y)
  end

  function field.surfing()
    if gold then return require("src.world.gen2.FieldMoves").isSurfing(world.playerState) end
    return p.surfing
  end

  function field.step(n,dir,x,y)
    if gold then
      local npc = world:npcAt(x,y)
      local permitted = map:stepPermitted(n.x,n.y,dir) and not (npc and npc.bigObject)
        and not Collision.occupied(world.entities,x,y,p)
      if n.surf then
        if not permitted then return false end
        local kind = permissions.surfable(map:cellCollision(x,y))
        return kind ~= nil, kind == "water"
      end
      if permitted and map:isWalkable(x,y) then return true end
      -- Gen 2 tries a jump only when a normal step has been refused.
      local lx, ly = world:ledgeLanding(n.x,n.y,dir)
      return lx ~= nil, false, nil, lx, ly
    end
    local lx, ly = Collision.ledgeLanding(map,game.data.field.ledges,n.x,n.y,dir)
    if lx then
      -- A boundary jump is checked against the requested neighbor by the planner.
      if map:inBounds(lx,ly) and (not map:isWalkableCell(lx,ly)
          or Collision.occupied(world.entities,lx,ly,p)) then return false end
      return true, n.surf, nil, lx, ly
    end
    if Collision.occupied(world.entities, x,y,p) then return false end
    if Collision.pairBlocked(map, {surfing=n.surf}, n.x,n.y,x,y) then return false end
    local water = n.surf and map:isWaterCell(x,y)
    return water or map:isWalkableCell(x,y), water
  end
  return field
end

return TapField
