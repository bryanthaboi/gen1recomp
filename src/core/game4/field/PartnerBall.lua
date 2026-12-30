-- The Ball of the Pokémon that walks behind the player. It turns white and
-- shrinks into the Ball, or comes out of it in a burst of light. After
-- pokeheartgold's field_follow_mon_ball.c and field_follow_mon.c.
-- game.comeOut is the way it looks then. game.release: it comes out of its Ball with the next step, not just into
-- view as after a door. game.tucked: it stays in until a script or another map
-- lets it out. world.ball is what can be seen of it.
local Follower = require("src.core.game4.field.Follower")
local Movement = require("src.core.game4.field.Movement")
local Props = require("src.core.game4.Props")
local Ball = {}
local archive = "a/1/0/3"
local BALL, BURST, OPENING = 0x81, 0x68, 0xA4
-- Updates to shrink, the Ball after that for either way in, the Ball before it
-- opens, and what a script waits for one to go in.
local shrink, shown, open, wait = 4, {recall=4,hop=16}, 3, 22
-- A very big one is also drawn towards the tile it looks at, by field units.
local pull = {up={0,-1},down={0,1},left={-10,0},right={10,0}}
local facing = {up=0,down=1,left=2,right=3}

local function burst(game)
  local clip = Ball.clip
  if not clip then
    clip = Props.load({member=function(_, _, id) return game.cart:member(archive, id) end}, OPENING)
    Ball.clip = clip
  end
  return clip.frames
end

function Ball.age(world, time)
  local ball = world.ball
  return ball and math.floor((time - ball.start) * Movement.rate + 1e-6)
end

-- kind: "recall" in white, "hop" after it jumped in, "release" and "burst",
-- which has no Ball. It plays by itself where the partner stands now.
function Ball.play(game, kind)
  local f, p = game.follower, game.player
  local length = shown[kind] and shrink + shown[kind] or (kind == "release" and open - 1 or 0) + burst(game)
  game.world.ball = {kind=kind, start=game.time, length=length, map=p.map, x=f.x, z=f.z, y=f.y,
    big=kind == "recall" and Follower.large(game) and pull[f.dir] or nil}
end

function Ball.update(game)
  local world = game.world
  local age = world and world.ball and Ball.age(world, game.time)
  if not age then return end
  -- Who is in stays out of sight until somebody takes it off the field.
  if shown[world.ball.kind] and age >= shrink and game.follower then game.follower.hidden = true end
  if age >= world.ball.length or age < 0 then world.ball = nil end
end

-- Changes how the partner is drawn meanwhile.
function Ball.pose(game, a)
  local ball = game.world.ball
  if not ball then return end
  local age = Ball.age(game.world, game.time)
  if ball.kind == "release" then a.hidden = a.hidden or age < open
  elseif shown[ball.kind] and age > 0 then
    if age >= shrink then a.hidden = true; return end
    a.scale, a.white = 1 / age, ball.kind == "recall" or nil
    if ball.big then
      a.x, a.z = a.x + ball.big[1] * age / (16 * shrink), a.z + ball.big[2] * age / (16 * shrink)
    end
  end
end

-- What Scene draws: the model, its clips, its frame and its place.
function Ball.model(world, map, time)
  local ball = world.ball
  if not ball or ball.map ~= map then return end
  local age = Ball.age(world, time)
  local what = {archive=archive, model=BALL, clips={}, tag="partner", tick=0,
    x=ball.x*16+8, y=ball.y, z=ball.z*16+14, tileX=ball.x, tileZ=ball.z}
  if shown[ball.kind] then return age >= shrink and what or nil
  elseif ball.kind == "release" and age < open then return what end
  what.model, what.clips = BURST, {OPENING}
  what.tick = math.max(0, age - (ball.kind == "release" and open - 1 or 0))
  return what
end

-- Away, and behind the player.
function Ball.stow(game)
  game.follower = nil
  Movement.follow(game.player, nil)
end

-- The way someone walks to a tile, or the way they look if they are there.
function Ball.toward(a, to)
  return a.x < to.x and "right" or a.x > to.x and "left" or a.z < to.z and "down" or a.z > to.z and "up" or a.dir
end

local function visible(game) return game.follower and game:followerVisible() end

-- FollowMon_StartRecall as a task for a script. Nobody sees one go in that is
-- not to be seen anyway.
function Ball.recall(game)
  local left = visible(game) and wait or 0
  if left > 0 then
    Movement.follow(game.player, nil)
    Ball.play(game, "recall")
  end
  return {update=function(_, dt)
    left = left - dt * Movement.rate
    if left > 1e-6 then return false end
    Ball.stow(game)
    return true
  end}
end

-- The Bicycle: next() gets the player on once the Pokémon is in.
function Ball.mount(game, next)
  if not visible(game) or game.motion then
    Ball.stow(game)
    return next()
  end
  local task = Ball.recall(game)
  game.motion = {elapsed=0, duration=1, position=function() return 0 end,
    update=function(self, _, dt)
      if not task:update(dt) then return end
      if game.motion == self then game.motion = nil end
      next()
    end}
end

-- Task_FieldTransition and Task_WarpPanel: a Pokémon that can't come along
-- goes into its Ball first, once the player stands on the way out. m is the
-- motion of the warp. Its clock (tick) stands still until the Ball is gone, and
-- hold returns nothing meanwhile.
function Ball.leave(m, at)
  m.recall = {at=at, left=shrink + shown.recall + 2}
end
function Ball.hold(game, m, dt)
  local recall, f = m.recall, game.follower
  if not recall or not recall.on and m.tick + dt * Movement.rate < recall.at - 1e-6 then return dt end
  if not f then m.recall = nil; return dt end
  if not recall.on then
    dt = dt - (recall.at - m.tick) / Movement.rate
    recall.on, m.tick = true, recall.at
    if (m.approach or 0) > 0 then
      local p = game.player
      f.dir, f.x, f.z = Ball.toward(f, p), p.x, p.z
    end
    f.talking = true
    Ball.play(game, "recall")
  end
  recall.left = recall.left - dt * Movement.rate
  if recall.left > 1e-6 then return end
  m.recall = nil
  Ball.stow(game)
  return -math.min(0, recall.left) / Movement.rate
end

-- Task_FollowMonHopIntoBall: from beside the player it leaps onto the counter,
-- and there into its Ball. From behind the player it first walks around to the
-- west. The rise and the way north are per update, in field units.
local rise, north = {1,2,2,3,3,2,2,0}, {4,4,4,2,2,2,0,0}
function Ball.hop(game)
  local p, f = game.player, game.follower
  if not visible(game) then return {update=function() return true end} end
  local run = coroutine.wrap(function()
    local function updates(n) for _ = 1, n do coroutine.yield() end end
    Movement.follow(p, nil)
    f.turned, f.talking = true, true
    if f.x == p.x and f.z == p.z + 1 then
      local tracks = {Movement.start(f, {{14,1},{12,1}})}
      repeat coroutine.yield() until Movement.update(tracks, 1 / Movement.rate, game.audio)
    end
    local way = f.x > p.x and -2 or 2
    f.dir = "up"
    updates(2)
    local x, z, y = f.x, f.z, 0
    for i = 1, 8 do
      x, z, y = x + way / 16, z - north[i] / 16, y + rise[i]
      -- It looks from above, so the height is drawn as a jump.
      f.x, f.z, f.jump = x, z, y
      updates(1)
    end
    f.y = game.world:height(p.map, math.floor(p.x + 0.5), math.floor(p.z + 0.5), p.y) + y
    f.jump = nil
    Ball.play(game, "hop")
    updates(20)
    f.talking = nil
    Ball.stow(game)
    game.release = true
    return true
  end)
  local time, done, tick = 0, false, 1 / Movement.rate
  return {update=function(_, dt)
    time = time + dt
    while time + 1e-8 >= tick and not done do
      time = time - tick
      done = run() == true
    end
    return done
  end}
end

-- Task_FollowMonHideForFieldMove: the Pokémon that uses Surf or Rock Climb
-- walks up to the player and leaps ahead of them, where it goes away in a
-- light. each(n) lets so many updates pass, play(actor,moves) moves someone.
function Ball.leap(game, updates, play)
  local p, f = game.player, game.follower
  Movement.follow(p, nil)
  f.turned, f.talking, f.facing = true, true, nil
  updates(1)
  local way = f.x > p.x and "left" or f.x < p.x and "right" or f.z > p.z and "up" or f.z < p.z and "down"
  if way then play(f, {{8 + facing[way],1}}) end
  f.dir = p.dir
  updates(11)
  play(f, {{52 + facing[p.dir],1}})
  f.y = nil
  Ball.play(game, "burst")
  f.talking = nil
  Ball.stow(game)
  game.comeOut = "down"
end

-- With a step from its place the partner comes out, or just into view.
function Ball.step(game)
  local p = game.player
  if game.follower or not p.starter or p.travel or game.tucked or p.recalled or not p.party[1]
      or not Follower.allowed(game, p.map) then return end
  game.follower = {x=p.x, z=p.z, y=p.y, dir=game.comeOut or p.dir, fresh=true}
  if game.release then Ball.play(game, "release") end
  game.release, game.comeOut = nil, nil
end

-- The same picture all in white.
function Ball.blank(pose)
  if not pose.blank then
    local pixels = love.image.newImageData(pose.width, pose.height, "rgba8", (pose.rgba:gsub("...(.)", "\255\255\255%1")))
    local image = love.graphics.newImage(pixels)
    image:setFilter("nearest", "nearest")
    pixels:release()
    pose.blank = {image=image, width=pose.width, height=pose.height}
  end
  return pose.blank
end

return Ball
