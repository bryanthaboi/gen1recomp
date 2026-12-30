-- Isolated muted LÖVE visual check for Pokémon League courtyard statue
-- (#4471): verifies locked, completed, and moving (0x01bb descent) views in
-- zone:137 plus preserved collision and controls.
local function verify()
  local file = assert(io.open(assert(os.getenv("BLACK_ROM")), "rb"))
  local cart = require("src.import.gen5.Cart").open(file:read("*a"))
  file:close()

  local Field = require("src.core.game5.Field")
  local League = require("src.core.game5.field.League")
  local LeagueStatueView = require("src.core.game5.field.LeagueStatueView")
  local Scenes = require("src.core.game5.Scenes")
  local field = Field.new(cart)
  assert(LeagueStatueView.available(field), "missing a/1/5/7 for visual test")

  local color = love.graphics.newCanvas(256, 192)
  local depth = love.graphics.newCanvas(256, 192, {format = "depth24", readable = false})

  local function capture(p, t, hideActors, label)
    field.hideActors = hideActors
    love.graphics.setCanvas({color, depthstencil = depth})
    love.graphics.clear(0, 0, 0, 1, 0, 1)
    field:draw(p, t)
    love.graphics.setCanvas()
    local img = color:newImageData()
    if label and os.getenv("BLACK_FRAMES") then
      local out = assert(io.open(os.getenv("BLACK_FRAMES") .. "/" .. label .. ".png", "wb"))
      out:write(img:encode("png"):getString())
      out:close()
    end
    return img
  end

  local function diffPixels(a, b, x0, y0, x1, y1, thresh)
    local count = 0
    local eps = thresh or 0.05
    for v = y0, y1 do
      for u = x0, x1 do
        local r1, g1, b1 = a:getPixel(u, v)
        local r2, g2, b2 = b:getPixel(u, v)
        if math.abs(r1 - r2) + math.abs(g1 - g2) + math.abs(b1 - b2) > eps then
          count = count + 1
        end
      end
    end
    return count
  end

  local allFlags = {[0x969] = true, [0x96a] = true, [0x96b] = true, [0x96c] = true}
  local basePos = {map = "zone:137", x = 31, y = 45, stage = 5, dir = "up", season = 4, vars = {}}

  -- Preserve collision around the 3x3 statue footprint and interaction tile.
  local pCheck = {map = "zone:137", x = 31, y = 45, stage = 5, dir = "up", flags = {}, vars = {}}
  assert(field:tile(pCheck, 31, 45) == "floor", "player tile (31,45) must stay floor")
  assert(field:tile(pCheck, 31, 44) == "sign", "statue plaque (31,44) must stay sign")
  assert(field:tile(pCheck, 30, 43) == "wall" and field:tile(pCheck, 32, 43) == "wall",
    "statue flanks must stay wall")

  -- 1. Locked view (0 Elite Four wins): statue present in shaft, player visible.
  local pLocked = {map = basePos.map, x = basePos.x, y = basePos.y, stage = 5, dir = "up",
    season = 4, flags = {}, vars = {}}
  field.leagueStatue = nil
  local lockedLand = capture(pLocked, 0, true)
  local lockedFrame = capture(pLocked, 0, false, "locked")
  local lockedHeroPx = diffPixels(lockedLand, lockedFrame, 108, 56, 148, 124, 0.05)

  -- Confirm statue geometry actually rendered into the central shaft (compare vs disabled cache).
  local savedRes = field.leagueStatueResources
  field.leagueStatueResources = false
  local emptyShaft = capture(pLocked, 0, true)
  field.leagueStatueResources = savedRes
  local statuePx = diffPixels(emptyShaft, lockedLand, 48, 8, 208, 152, 0.05)

  -- 2. Completed view (all 4 Elite Four wins): lit emblems + glowing statue/shaft beam.
  local pDone = {map = basePos.map, x = basePos.x, y = basePos.y, stage = 5, dir = "up",
    season = 4, flags = allFlags, vars = {}}
  local doneLand = capture(pDone, 0.5, true)
  local doneFrame = capture(pDone, 0.5, false, "completed")
  local doneHeroPx = diffPixels(doneLand, doneFrame, 108, 56, 148, 124, 0.05)
  local litDiffPx = diffPixels(lockedLand, doneLand, 24, 0, 232, 168, 0.04)

  -- 3. Moving view (mid-0x01bb descent): statue and player lowered into the shaft.
  local midT = LeagueStatueView.descentDuration * 0.5
  field.leagueStatue = {start = 0, duration = LeagueStatueView.descentDuration}
  local movingLand = capture(pDone, midT, true)
  local movingFrame = capture(pDone, midT, false, "moving")
  field.leagueStatue = nil
  local moveLandDiffPx = diffPixels(doneLand, movingLand, 48, 8, 208, 176, 0.05)
  local moveHeroDiffPx = diffPixels(doneFrame, movingFrame, 96, 56, 160, 184, 0.05)

  -- Verify 0x01bb progression and restored controls after descent.
  local C = {}
  League.install(C)
  local pRun = {map = "zone:137", x = 31, y = 45, dir = "up", stage = 5, flags = allFlags, vars = {}}
  local g = {
    time = 0,
    mode = "field",
    player = pRun,
    field = field,
    audio = {effect = function() end},
    place = function(_, dest)
      pRun.map, pRun.x, pRun.y, pRun.dir = dest.map, dest.x, dest.y, dest.dir
    end,
  }
  local co = coroutine.create(function()
    local s = {g = g, zone = field:zone("zone:137")}
    C[0x01bb](s)
    return s.target
  end)
  g.resume = function()
    local ok, target = coroutine.resume(co)
    assert(ok, target)
    g.target = target
  end
  g.resume()
  assert(coroutine.status(co) == "suspended" and g.mode == "leagueStatue",
    "0x01bb must run timed leagueStatue descent when a/1/5/7 present")
  assert(Scenes.active(g.mode) == true, "controls must be locked during 0x01bb descent")
  Scenes.update(g, 0, true)
  assert(coroutine.status(co) == "suspended", "skip must not cancel 0x01bb descent")
  g.time = LeagueStatueView.descentDuration + 0.05
  Scenes.update(g, LeagueStatueView.descentDuration + 0.05, false)
  g.mode = "field"
  assert(coroutine.status(co) == "dead" and field.leagueStatue == nil,
    "0x01bb must complete and clear leagueStatue state")
  assert(pRun.map == "zone:138" and pRun.x == 30 and pRun.y == 83 and pRun.dir == "down",
    "0x01bb must land in zone:138 (30,83) down")
  assert(g.target and g.target.id == 138, "0x01bb must update script target to 138")
  assert(not Scenes.active(g.mode), "controls restored after descent")

  for _, img in ipairs({lockedLand, lockedFrame, emptyShaft, doneLand, doneFrame, movingLand, movingFrame}) do
    img:release()
  end

  print(string.format(
    "statuePx=%d lockedHeroPx=%d doneHeroPx=%d litDiffPx=%d moveLandDiffPx=%d moveHeroDiffPx=%d",
    statuePx, lockedHeroPx, doneHeroPx, litDiffPx, moveLandDiffPx, moveHeroDiffPx))
  assert(not field.lastError, field.lastError)
  assert(statuePx >= 1200, "statue not visible in central shaft (" .. statuePx .. ")")
  assert(lockedHeroPx >= 35, "player occluded in locked view (" .. lockedHeroPx .. ")")
  assert(doneHeroPx >= 35, "player occluded in completed view (" .. doneHeroPx .. ")")
  assert(litDiffPx >= 400, "completed glow/emblems not visibly distinct from locked (" .. litDiffPx .. ")")
  assert(moveLandDiffPx >= 800, "moving statue not visibly lowered (" .. moveLandDiffPx .. ")")
  assert(moveHeroDiffPx >= 800, "moving frame not distinct from rest (" .. moveHeroDiffPx .. ")")
end

function love.load()
  local ok, err = xpcall(verify, debug.traceback)
  love.graphics.setCanvas()
  print(ok and "Black League statue scene passed" or err)
  love.event.quit(ok and 0 or 1)
end
