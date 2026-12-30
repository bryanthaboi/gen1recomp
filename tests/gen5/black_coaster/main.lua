-- Focused muted LÖVE 11.5 visual check for Nimbasa Gym (zone 63) coaster
-- rendering: at rest, mid-ride, paired switch transition, trainer dismount,
-- actor visibility, restored controls and older-cache fallback.
local function verify()
  local file = assert(io.open(assert(os.getenv("BLACK_ROM")), "rb"))
  local cart = require("src.import.gen5.Cart").open(file:read("*a"))
  file:close()

  local Field = require("src.core.game5.Field")
  local Coaster = require("src.core.game5.field.Coaster")
  local CoasterView = require("src.core.game5.field.CoasterView")
  local Script = require("src.core.game5.script.Script")
  local Scenes = require("src.core.game5.Scenes")
  local Text = require("src.core.game5.Text")
  local Profile = require("src.core.game5.Profile")
  local Battle = require("src.core.game5.Battle")

  local field = Field.new(cart)
  local battle = Battle.new(cart)
  local z = assert(field:zone("zone:63"))
  assert(CoasterView.load(field), "a/1/0/7 must load from supplied IRBO")

  local color = love.graphics.newCanvas(256, 192)
  local depth = love.graphics.newCanvas(256, 192, {format = "depth24", readable = false})

  local function render(p, t, label)
    love.graphics.setCanvas({color, depthstencil = depth})
    love.graphics.clear(0, 0, 0, 1, 0, 1)
    field:draw(p, t)
    love.graphics.setCanvas()
    local data = color:newImageData()
    local low, high = 3, 0
    for v = 0, 191, 4 do
      for u = 0, 255, 4 do
        local r, g, b = data:getPixel(u, v)
        low, high = math.min(low, r + g + b), math.max(high, r + g + b)
      end
    end
    assert(high - low > 0.3, "Blank zone 63 scene: " .. label)
    local hash = love.data.hash("sha256", data:getString())
    data:release()
    return hash
  end

  local p = Profile.new()
  p.name, p.stage, p.starter, p.map, p.x, p.y, p.dir = "A", 5, 495, "zone:63", 14, 39, "up"
  p.party[1] = battle:mon(495, 35)
  p.seen["495"] = true

  local g = {
    time = 0, mode = "field", cart = cart, field = field, battle = battle,
    text = Text.new(cart), player = p, opponents = {},
    audio = {
      effect = function() end, stopEffect = function() end, effectPlaying = function() return false end,
      fanfare = function() end, fanfarePlaying = function() return false end,
    },
    say = function(self) self.mode = "dialogue"; coroutine.yield() end,
    music = function() end,
    notice = function() end,
    place = function(self, target)
      self.player.map, self.player.x, self.player.y, self.player.dir =
        target.map, target.x, target.y, target.dir or self.player.dir
    end,
    fight = function(self, _, opts)
      self.opponents[#self.opponents + 1] = opts.trainerId
      return "win"
    end,
  }
  function g:resume(answer)
    local ok, err = coroutine.resume(self.script, answer)
    assert(ok, err)
    if coroutine.status(self.script) == "dead" then self.script = nil; self.mode = "field" end
  end
  local function finish(fn, ...)
    local args = {...}
    local r1, r2
    g.script = coroutine.create(function() r1, r2 = fn(unpack(args)) end)
    g:resume()
    for _ = 1, 600 do
      if not g.script then break end
      if Scenes.active(g.mode) then
        g.time = g.time + 1 / 60
        render(p, g.time, "step-" .. g.mode)
        Scenes.update(g, 1 / 60, false)
      else
        g:resume()
      end
    end
    assert(not g.script, "event did not finish")
    return r1, r2
  end

  -- 1. Zone entry & at-rest render at Station 0 (14,39).
  local ok, err = finish(Script.enter, g, z)
  assert(ok, err)
  local rest0 = render(p, g.time, "rest-station0")
  assert(Coaster.saveAllowed(g) and not Coaster.active(g), "controls/save free at rest")

  -- 2. Mid-ride render on Track 0 (14,39 -> 22,39) and restored controls on arrival.
  local rideOk, rideDest
  local midHash
  g.script = coroutine.create(function() rideOk, rideDest = Coaster.board(g) end)
  g:resume()
  assert(Coaster.active(g) and not Coaster.saveAllowed(g), "locked during ride")
  for i = 1, 180 do
    if not g.script then break end
    g.time = g.time + 1 / 60
    local h = render(p, g.time, "ride-" .. i)
    if i == 15 then midHash = h end
    Scenes.update(g, 1 / 60, false)
  end
  assert(not g.script and rideOk and rideDest.id == 1, "ride 0->1 finished")
  local rest1 = render(p, g.time, "rest-station1")
  assert(midHash and midHash ~= rest0 and midHash ~= rest1, "mid-ride visually distinct from rest")
  assert(Coaster.saveAllowed(g) and not Coaster.active(g), "controls/save restored after ride")

  -- 3. Switch 0 visual transition at (29,33): pad & arch BTA0 flip, no premature unlock!
  p.x, p.y, p.dir = 29, 33, "up"
  local swBefore = render(p, g.time, "switch0-before")
  local trig = assert(field:triggerAt(p, 29, 33))
  local swOk, swErr
  g.script = coroutine.create(function() swOk, swErr = Script.run(g, z, trig.script, trig) end)
  g:resume()
  assert(field.coasterSwitch ~= nil and not Coaster.saveAllowed(g), "switch locked on start")
  local swMid
  for i = 1, 30 do
    if not g.script then break end
    g.time = g.time + 1 / 60
    local h = render(p, g.time, "switch0-tick-" .. i)
    if i == 6 then
      swMid = h
      assert(Coaster.switchState(p, 0) == 0, "no premature switch unlock at pad completion")
    end
    if Scenes.active(g.mode) then Scenes.update(g, 1 / 60, false) else g:resume() end
  end
  assert(not g.script and swOk, swErr or "switch 0 finished")
  assert(Coaster.switchState(p, 0) == 1, "switch 0 toggled after both channels")
  local swAfter = render(p, g.time, "switch0-after")
  assert(swBefore ~= swAfter, "switch 0 visually changed pad/arch")
  assert(Coaster.saveAllowed(g) and not Coaster.active(g), "controls restored after switch")

  -- 4. Trainer dismount (e15 + e7 + e8) at Station 3 (16,15): Actor 4 visible & jumping!
  p.services.coaster.switches[2] = 1
  p.x, p.y, p.dir = 16, 15, "up"
  local preTrainer = render(p, g.time, "pre-trainer67")
  local tOk, tKind
  local sawActor4Visible, jumpHash = false, nil
  g.script = coroutine.create(function() tOk, tKind = Coaster.board(g) end)
  g:resume()
  for i = 1, 600 do
    if not g.script then break end
    if Scenes.active(g.mode) then
      g.time = g.time + 1 / 60
      local h = render(p, g.time, "trainer-" .. i)
      local pose = field:pose(p)
      if pose and pose.list then
        for _, npc in ipairs(pose.list) do
          if npc.id == 4 and not npc.hidden and npc.lift and npc.lift > 0 then
            sawActor4Visible = true
            jumpHash = h
          end
        end
      end
      Scenes.update(g, 1 / 60, false)
    else
      g:resume()
    end
  end
  assert(not g.script and tOk and tKind == "trainer", "trainer 67 boarding encounter passed")
  assert(sawActor4Visible and jumpHash and jumpHash ~= preTrainer, "trainer 4 jump dismount rendered")
  assert(g.opponents[1] == 67 and p.flags[0x74], "trainer 67 fought and flag 0x74 set")
  assert(Coaster.saveAllowed(g) and not Coaster.active(g), "controls restored after trainer dismount")

  -- 5. Older-cache fallback (missing a/1/0/7) renders map cleanly with coasterAnimDone == nil.
  local oldCart = {
    archive = function(_, pth)
      if pth == "a/1/0/7" then error("missing a/1/0/7") end
      return cart:archive(pth)
    end,
    member = function(_, pth, idx)
      if pth == "a/1/0/7" then error("missing a/1/0/7") end
      return cart:member(pth, idx)
    end,
  }
  local oldField = Field.new(oldCart)
  love.graphics.setCanvas({color, depthstencil = depth})
  love.graphics.clear(0, 0, 0, 1, 0, 1)
  oldField:draw(p, 0)
  love.graphics.setCanvas()
  assert(oldField.coasterAnimDone == nil, "missing archive leaves coasterAnimDone nil")
  assert(not field.lastError and not oldField.lastError, field.lastError or oldField.lastError)
  assert(not package.loaded["src.core.game5.native.Client"])
end

function love.load()
  local ok, err = xpcall(verify, debug.traceback)
  love.graphics.setCanvas()
  print(ok and "PASS Black coaster views" or err)
  love.event.quit(ok and 0 or 1)
end
