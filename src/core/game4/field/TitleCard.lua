-- The picture of a cave, forest or tower that covers the upper screen on the
-- way in from outside (map_preview_graphic.c). It takes over the second half
-- of a warp, so it stands in for Threshold or Stairs as game.motion.
local Input = require("src.core.Input")
local Actors = require("src.core.game4.Actors")
local Art = require("src.core.game4.UiArt")
local Maps = require("src.core.game4.Maps")
local Movement = require("src.core.game4.field.Movement")
local Props = require("src.core.game4.Props")
local TitleCard = {}
TitleCard.__index = TitleCard

-- a/1/5/0 has a palette, tiles and a screen for each picture. A place has one
-- for the morning, the day and the night, some also for the evening, in that
-- order. The first picture of each place:
local pictures = {[123]=0, [176]=3, [110]=6, [323]=9, [491]=9, [99]=12, [114]=15, [117]=18, [96]=22,
  [7]=26, [111]=30, [121]=34, [119]=37, [120]=41, [125]=44, [126]=47, [124]=50, [179]=50, [147]=53,
  [106]=57, [108]=60, [107]=63, [146]=67, [122]=70, [145]=73}
local evenings = {[117]=true, [96]=true, [7]=true, [111]=true, [119]=true, [147]=true, [107]=true}

function TitleCard.picture(map, hour)
  local first, phase = pictures[map], Props.phase(hour)
  if not first then return end
  -- Without a picture for the evening it is still day.
  if phase > 2 and not evenings[map] then phase = phase - 1 end
  return first + phase - 1
end

-- Field ticks. The player comes down a ladder while the picture fades out.
local reveal, hold, blend, drop = 16, 60, 32, 16

-- from is the map being left. No card shows between two parts of a cave, nor
-- for a place without one. heading is the way the player was walking.
function TitleCard.new(game, from, dest, heading)
  local left = Maps[from]
  local picture = TitleCard.picture(dest.map, os.date("*t").hour)
  if not picture or left and left.kind == 3 then return end
  return setmetatable({cart=game.cart, picture=picture, dest=dest, heading=heading, entering=true,
    leftA=game.player and game.player.settings and game.player.settings[5]==1,
    falling=dest.stairs == 62, tick=0, opacity=1, card=true}, TitleCard)
end

function TitleCard:update(game, dt)
  self.tick = self.tick + dt * Movement.rate
  if not self.leaveAt then
    local shown = self.tick - reveal
    if shown >= hold then self.leaveAt = reveal + hold
    elseif shown >= 0 and (Input:wasPressed("a") or self.leftA and Input:wasPressed("l")) then self.leaveAt = self.tick end
  end
  self.opacity = math.max(0, 1 - math.floor(self.tick) / reveal)
  if self.leaveAt and self.tick >= self.leaveAt + blend then
    if self.image then self.image:release(); self.image = nil end
    game:finishWarp()
  end
end

-- The card has no walk of its own. Nobody moves unless they come down a ladder.
function TitleCard:position(hero, scene)
  local down = self.leaveAt and math.floor(self.tick - self.leaveAt) or 0
  if self.falling and down < drop then
    local player = scene.world.player
    hero.dir, hero.frame = "up", math.floor(self.tick) % 24
    hero.sprite = player.sprite == Actors.female and 249 or 248
    hero.y = scene:height(player.map, hero.x, hero.z, hero.floor) + 2 * (drop - down)
  end
  return 1
end

-- Draws in DS pixels, over the field and under the place name and the fade.
function TitleCard:draw()
  local g = love.graphics
  local at = 3 * self.picture
  self.image = self.image or Art.screen(self.cart, "a/1/5/0", at+1, at+2, at, {opaque=true})
  local gone = self.leaveAt and math.floor((self.tick - self.leaveAt) / 2) or 0
  g.setColor(1, 1, 1, 1 - math.max(0, math.min(16, gone)) / 16)
  g.draw(self.image, 0, 0)
  g.setColor(1, 1, 1, 1)
end

return TitleCard
