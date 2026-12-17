package.path = "./?.lua;./?/init.lua;" .. package.path
love = require("tests.love_stub")
local version = os.getenv("POKEPORT_VERSION") or "emerald"
require("src.core.GameVersion").set(version)
require("src.import.gba.versions").select(version)
local Cache = require("tests.game3_cache")
local root = Cache.mount(version)
if not root then
  print("[skip] fly in bird cache integration: " .. tostring(Cache.reason))
  os.exit(0)
end
local Dataset = require("src.core.game3.dataset")
local rse = require("src.core.game3.profile").of(version).family == "rse"

local newImage = love.graphics.newImage
love.graphics.newImage = function(data)
  local img = newImage(data)
  if type(data) == "table" and data.w and data.h then img.w, img.h = data.w, data.h end
  return img
end

local newQuad = love.graphics.newQuad
love.graphics.newQuad = function(...)
  local q = newQuad(...)
  q.setViewport = function() end
  return q
end

local session = { version = version, gender = 0 }
package.loaded["src.core.game3.runtime"] = { getSession = function() return session end }
local P = {
  px = 160, py = 160, spriteXOffset = 0, spriteYOffset = 0, facing = "down",
  setVisible = function() end,
  startFieldMove = function() end,
}
package.loaded["src.core.game3.player"] = P
local Fx = require("src.core.game3.field_effects")
Fx._cache = Dataset.cache()
Fx._anims = {}

local failed = 0
local function check(ok, label)
  print((ok and "PASS " or "FAIL ") .. "fly_in_bird " .. version .. " " .. label)
  if not ok then failed = failed + 1 end
end

local sheet = Fx.loadSheet("fly_bird", 64, 64, 5)
check(sheet ~= nil, "the cache has a fly bird sheet")
if not sheet then os.exit(1) end

local drawn
love.graphics.draw = function(img) if img == sheet.image then drawn = true end end

local landed = false
local anim = Fx.startFlyIn(function() landed = true end)
local withBird, birdFrames, missing, riderOff = 0, 0, 0, 0
for _ = 1, 600 do
  Fx.step()
  if landed or anim.state == "end" then break end
  if anim.state == "with_bird" then
    withBird = withBird + 1
    local b = anim.bird
    if P.spriteXOffset ~= b.x + b.x2 - 120 then riderOff = riderOff + 1 end
  end
  if anim.bird and not anim.bird.invisible then
    birdFrames = birdFrames + 1
    drawn = false
    Fx.drawFlyBird(0, 0)
    if not drawn then missing = missing + 1 end
  end
end

-- pokeemerald/src/field_effect.c:3475
check(withBird == (rse and 17 or 33), ("the rider stays on the bird for the cart's frame count (%d)"):format(withBird))
check(riderOff == 0, "the rider sits on the bird while it swoops in")
check(birdFrames > 0 and missing == 0, ("the bird is drawn on every frame of the landing (%d of %d missing)"):format(missing, birdFrames))
check(anim.state == "end" or landed, "the landing reaches its end")

Fx._anims = {}
P.spriteXOffset, P.spriteYOffset, P.flyRide = 0, 0, false
local gone = false
local out = Fx.startFlyOut(function() gone = true end)
local offFrames, offMissing = 0, 0
for _ = 1, 600 do
  local finished = Fx.step()
  if gone or #Fx._anims == 0 or finished then break end
  if out.state == "wait_off" and out.bird and not out.bird.invisible then
    offFrames = offFrames + 1
    drawn = false
    Fx.drawFlyBird(0, 0)
    if not drawn then offMissing = offMissing + 1 end
  end
end
-- pokeemerald/src/field_effect.c:3267
check(offFrames > 0 and offMissing == 0, ("the bird is drawn while it carries the player off (%d of %d missing)"):format(offMissing, offFrames))

print(("game3_fly_in_bird_test: %s"):format(failed == 0 and "PASS" or ("FAIL " .. failed)))
os.exit(failed == 0 and 0 or 1)
