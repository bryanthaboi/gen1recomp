local Collision = require("src.core.game3.collision")
local Field = require("src.core.game3.field")
local Forced = require("src.core.game3.forced_movement")
local Objects = require("src.core.game3.objects")
local Player = require("src.core.game3.player")
local Runtime = require("src.core.game3.runtime")
local Interaction = require("src.core.game3.scripting.interaction_scripts")
local Std = require("src.core.game3.scripting.collision_std")
local TapField = {}

function TapField.new(game)
  local field = {id=Collision._mapId, player=Player, inside=Collision.inBounds,
    actor=Objects.at, warp=Collision.warpAt, floor=Collision.isWalkable, grass=Collision.isGrass}

  function field.ready()
    local space = package.loaded["src.core.game3.scripting.space"]
    local events = package.loaded["src.core.game3.step_events"]
    return game.phase == "field" and Runtime.isActive() and Field.running
      and field.id == Collision._mapId and Player.isVisible()
      and not (Player.action or Player.boulderPush or Field._holdInput)
      and not Forced.forced and not Forced.fieldControlsLocked() and not Field.forcedMovementPending()
      -- A seamless crossing schedules ON_FRAME during its first step.
      -- The actual script, if any, still takes control before the landing.
      and not (space and space._pendingOnFrame and not Player.moving)
      and not (events and events.busy())
      and not Runtime.uiBusy() and not require("src.ui.game3.help_system").isOpen()
  end

  function field.currentId() return Collision._mapId end

  function field.neighbor(x,y)
    local map = require("src.core.game3.map")
    local connections = require("src.core.game3.connections")
    local w,h = connections.sizeOf(Collision._mapDef)
    local nb, nx, ny = connections.atPos(map.neighborList,x,y,w,h)
    local layout = nb and nb.def.midLayout
    if not layout or nx < 0 or ny < 0 or nx >= layout.width or ny >= layout.height then return end
    local dir = ({north="up",south="down",east="right",west="left"})[nb.dir]
    local function land(tx,ty,surf)
      local lx, ly = connections.localPos(nb,tx,ty,w,h)
      if not lx then return false end
      local coll = layout:collAt(lx,ly)
      if Collision.isWaterOn(nb.def,lx,ly,coll) then return surf end
      return Collision.walkableCollision(coll)
    end
    return {id=nb.map, dir=dir, x=nx, y=ny, land=land}
  end

  function field.interact() Field.interact(game) end
  function field.counter(x,y) return Std.isCounter(Collision.cell(x,y)) end
  function field.surfing() return Player.surfing or Player.underwater end
  function field.forced(x,y) return Forced.isForcedMovementTile(Collision.behavior(x,y)) end
  function field.door(x,y) return Collision.isDoorWarp(game,x,y) ~= nil end

  function field.exit(x,y)
    local behavior = Collision.behavior(x,y)
    return Collision.arrowWarpDir(behavior) or Collision.stairWarpDir(behavior)
      or (Collision.isExitWarp(game,x,y) and "down")
  end

  function field.usable(x,y,dir,n)
    local behavior = Collision.behavior(x,y)
    return Field.tapBackground(game,x,y,dir,n and n.elevation)
      or Interaction.scriptFor(behavior, dir or "up")
  end

  function field.step(n,dir,x,y)
    local lx, ly = Collision.ledgeLanding(game,n.x,n.y,dir)
    if lx then x, y = lx, ly end
    if not Collision.canEnter(game,x,y,{fromX=n.x, fromY=n.y, dir=dir,
        surfing=n.surf, elevation=n.elevation}) then return false end
    local surf = n.surf and (Player.underwater or not Collision.isSurfDismount(x,y,n.elevation))
    local elevation = Collision.nextElevation(Collision._mapDef,n.elevation,x,y,n.x,n.y)
    return true, surf, elevation, lx, ly
  end
  return field
end

return TapField
