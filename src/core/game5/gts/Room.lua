local Animation = require("src.import.gen5.Animation")
local Art = require("src.core.game4.UiArt")
local Avatars = require("src.online.union.Avatars")
local GameVersion = require("src.core.GameVersion")
local Room = {}
local FACING = { [0] = "down", "left", "up", "right" }
local WALK = { [4] = { "down", false }, { "down", true }, { "up", false }, { "up", true } }

function Room:steps(anim) return self.kit:length("room", anim) end

local function pose(self, person, facing, walk, flip)
  local host = { version = GameVersion.get() }
  local entry = Avatars.resolve(person, host)
  self.poses = self.poses or {}
  local frame, mirrored = Avatars.pose(entry, facing, walk and 1 or 0, flip)
  local key = entry.key .. "/" .. frame .. tostring(mirrored)
  if self.poses[key] == nil then
    local image = Avatars.poseImage(entry, frame, mirrored)
    self.poses[key] = image and { image, entry.anchor and entry.anchor.y or image:getHeight() } or false
  end
  return self.poses[key]
end

local function person(name, gender, version)
  return { game = version, name = name, gender = gender, trainerId = 0, style = "player" }
end

local function stand(shown, x, foot)
  if not shown then return end
  love.graphics.setColor(1, 1, 1)
  love.graphics.draw(shown[1], x - math.floor(shown[1]:getWidth() / 2), foot - shown[2])
end

function Room:visitor(x, y, tick)
  self.motions = self.motions or assert(Animation.nanr(Art.member(self.cart, self.archive, self.sets.room[3])))
  local frame = Animation.frame(self.motions, self.room.anim, tick)
  if not frame then return end
  local cell = frame.index % 12
  local walk = WALK[cell]
  local p = self.player
  stand(pose(self, person(p.name, p.gender == "girl" and 1 or 0, GameVersion.get()), walk and walk[1] or FACING[cell % 4],
    walk ~= nil, walk and walk[2]), x + frame.translate_x, y + frame.translate_y + 16)
end

function Room:people()
  for i, trainer in ipairs(self.room.people) do
    local at = self.places[i]
    stand(pose(self, person(trainer.name, trainer.gender, trainer.version), "down"), at[1], at[2] + 8)
  end
end

return Room
