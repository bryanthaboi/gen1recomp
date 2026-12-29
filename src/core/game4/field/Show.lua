-- A sequence that takes over the field for a while: Fly, Dig, Teleport, Sweet
-- Scent and the banner of a Pokémon using its move. The body is a coroutine
-- that runs once per field update. It is game.motion while it plays, so nobody
-- walks, opens the menu or saves in the middle of it.
local Forms = require("src.core.game4.Forms")
local Movement = require("src.core.game4.field.Movement")
local Maps = require("src.core.game4.Maps")
local Roster = require("src.core.game4.battle.Roster")
local Sound = require("src.core.game4.field.Sound")
local Show = {}
Show.__index = Show
local tick = 1 / Movement.rate
local facing = {up=0,down=1,left=2,right=3}

-- Starts body(show). The task it returns is for a script that waits.
function Show.start(game, body)
  local self = setmetatable({game=game, card=true, time=0, zoom=0, pictures={}}, Show)
  self.run = coroutine.wrap(function()
    coroutine.yield()
    body(self)
    self.done = true
  end)
  self.run()
  game.motion = self
  return {update=function(_, dt)
    if not self.done then self:update(game, dt) end
    return self.done
  end}
end

-- One field update of what goes on beside the body.
local function advance(self)
  local z = self.camera
  if z then
    z.left = z.left - 1
    self.zoom = z.left <= 0 and z.target or self.zoom + z.step
    if z.left <= 0 then self.camera = nil end
  end
  -- Hud draws the fade, over both screens. Events doesn't run meanwhile.
  local shade = self.shade
  if shade then
    shade.time = shade.time + tick
    if shade.time >= shade.length and not shade.out then self.game.shade = nil end
  end
  for _, picture in ipairs(self.pictures) do
    picture.age = picture.age + 1
    if picture.update then picture:update() end
  end
end

function Show:update(game, dt)
  self.time = self.time + dt
  while self.time + 1e-8 >= tick and not self.done do
    self.time = self.time - tick
    advance(self)
    self.run()
  end
  if self.done and game.motion == self then
    game.motion = nil
    if self.after then self.after() end
  end
end

function Show:wait(ticks)
  for _ = 1, ticks do coroutine.yield() end
end

-- actors and their movement commands, all at the same time. each() runs after
-- every update, and breaks them off by answering true.
function Show:play(actors, moves, each)
  local tracks = {}
  for _, actor in ipairs(actors) do
    if actor == self.game.follower then actor.turned = true end
    tracks[#tracks+1] = Movement.start(actor, moves)
  end
  repeat
    coroutine.yield()
    local done = Movement.update(tracks, tick, self.game.audio)
    if each and each() then return end
  until done
end

-- The camera moves away by so many units, or closer if it is negative.
function Show:move(distance, ticks)
  self.camera = {target=distance, left=ticks, step=(distance - self.zoom) / ticks}
end

-- To or from a white or black screen, in six updates.
function Show:fadeOut(white)
  self.shade = {white=white, out=true, time=tick/8, length=6*tick}
  self.game.shade = self.shade
end
function Show:fadeIn(white)
  self.shade = {white=white, time=tick/8, length=6*tick}
  self.game.shade = self.shade
end
function Show:faded() return not self.shade or self.shade.time >= self.shade.length end

function Show:leave(map)
  local audio = self.game.audio
  if audio and audio.leave then audio:leave(map) end
end

function Show.hasType(cart, species, kind)
  local data = cart:member("a/0/0/2", species)
  return data:byte(7) == kind or data:byte(8) == kind
end

-- The partner that would use the move from the party slot itself, which means
-- it leads and is out. Not while riding.
function Show.partner(game, slot)
  local p = game.player
  return not p.travel and Roster.first(p) == slot and game:followerVisible() and game.follower or nil
end

function Show:cry(species) Sound.cry(self.game, species) end
function Show:waitCry()
  local audio = self.game.audio
  while audio.cryPlaying and audio:cryPlaying() do coroutine.yield() end
end

-- To another place on foot, behind a screen that has already faded out. The
-- show goes on there. Answers false if a mod has begun another adventure.
function Show:warp(dest)
  local game, p = self.game, self.game.player
  self:leave(dest.map)
  -- src/field_warp_tasks.c:537
  while self.shade and self.shade.out and game.audio.fading and game.audio:fading() do coroutine.yield() end
  p.travel, p.song, p.flags["2407"] = nil, nil, nil
  p.map, p.x, p.z, p.y, p.dir = dest.map, dest.x, dest.z, nil, dest.dir or "down"
  self.pictures, self.camera, self.zoom, self.hidden = {}, nil, 0, nil
  game:place()
  if game.player ~= p then
    if game.shade == self.shade then game.shade = nil end
    return false
  end
  game.motion = self
  return true
end

-- The partner hops, twice if it has the type, which also cheers it up. Diglett
-- and Dugtrio stay in the ground.
function Show:hop(partner, mon, kind)
  local likes = Show.hasType(self.game.cart, Forms.index(mon.species, mon.form), kind)
  if likes then mon.mood = math.min(127, (mon.mood or 0) + 1) end
  if mon.species ~= 50 and mon.species ~= 51 then
    local dir = partner.facing or partner.dir or self.game.player.dir
    partner.dir, partner.facing = dir, nil
    for _ = 1, likes and 2 or 1 do
      self:play({partner}, {{73,1},{48 + facing[dir],1},{62,1},{74,1}})
    end
  end
end

-- Back into its Ball. It comes out again with the first step.
function Show:recall()
  local task = require("src.core.game4.field.PartnerBall").recall(self.game)
  while not task:update(tick) do coroutine.yield() end
end

-- Or ahead of the player, for the move it uses itself.
function Show:leap()
  require("src.core.game4.field.PartnerBall").leap(self.game, function(ticks) self:wait(ticks) end,
    function(actor, moves) self:play({actor}, moves) end)
end

function Show:position(hero, scene)
  if self.zoom ~= 0 then
    local inv = Maps.cameras[self.game.world:camera(self.game.player.map)].inv
    -- The indoor camera has no distance. Its picture grows with it all the same.
    local far = inv > 0 and 1 / inv or 667
    scene.zoom = scene.zoom * far / (far + self.zoom)
  end
  if self.hidden then hero.hidden = true end
  return 0
end

-- In DS pixels, over the field and under a message.
function Show:draw()
  local g = love.graphics
  for _, picture in ipairs(self.pictures) do
    g.setColor(1, 1, 1)
    picture:draw(self)
  end
  local tint = self.tint
  if tint then
    g.setColor(tint[1], tint[2], tint[3], tint[4])
    g.rectangle("fill", 0, 0, 256, 192)
  end
  g.setColor(1, 1, 1)
end

return Show
