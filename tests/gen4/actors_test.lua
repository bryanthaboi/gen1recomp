-- HEARTGOLD_ROM=/path/to/your.nds luajit tests/gen4/actors_test.lua
local Actors = require("src.core.game4.Actors")
local S = require("tests.harness").suite("HeartGold field actors")

-- A small 16x16 TEX0 with palette indices 1 and 2 in a single byte.
local function word(n) return string.char(n % 256, math.floor(n / 256)) end
local function long(n) return word(n) .. word(0) end
local function zero(n) return string.rep("\0", n) end
local data = "BTX0" .. zero(4) .. long(292) .. word(16) .. word(1) .. long(20)
  .. "TEX0" .. long(272) .. zero(4) .. word(16) .. word(60) .. zero(4) .. long(128)
  .. zero(24) .. word(2) .. zero(2) .. long(96) .. long(256)
  .. string.char(0, 1) .. word(36) .. zero(2) .. word(8)
  .. word(8) .. word(12) .. word(0) .. word(0x2c90) .. zero(20)
  .. string.char(0, 1) .. word(32) .. word(0) .. word(8)
  .. word(4) .. word(8) .. zero(20)
  .. string.char(0x21) .. zero(127)
  .. word(0x7fff) .. word(31) .. word(31 * 32) .. zero(10)

local a = Actors.new({member = function(_, path, index)
  assert(path == "a/0/8/1" and index == 94)
  return data
end})
local pose = a:frame(87, "down", 0)
S.eq(pose.width, 16, "texture width")
S.eq(pose.height, 16, "texture height")
S.check(pose.rgba == string.char(255,0,0,255, 0,255,0,255)
  .. string.rep(string.char(255,255,255,0), 254),
  "low nibble first, palette zero transparent")
S.eq(a:frame(87, "up", 1), pose, "stationary frames cached")
S.eq(a:frame(8192, "left", 0), nil, "camera is invisible")
S.eq(Actors.follower(152), 581, "first starter")
S.eq(Actors.follower(155), 585, "second starter")
S.eq(Actors.follower(158), 588, "third starter")
S.eq(Actors.follower(493), 976, "last ordinary form")
S.eq(Actors.follower(494), nil, "out-of-range species")
S.raises(function()
  Actors.new({member = function() return data:sub(1, -2) end}):frame(87, "down", 0)
end, "Invalid field texture", "truncation rejected")

local rom = os.getenv("HEARTGOLD_ROM")
if rom then
  local f = assert(io.open(rom, "rb"))
  local cart = require("src.import.gen4.Cart").open(f:read("*a"))
  f:close()
  local actors = Actors.new(cart)
  local function checkFrames(id, expected)
    local distinct, count = {}, 0
    for _, dir in ipairs({"up", "down", "left", "right"}) do
      for step = 0, 2 do
        local p = assert(actors:frame(id, dir, step))
        assert(#p.rgba == 4 * p.width * p.height)
        if not distinct[p.rgba] then
          distinct[p.rgba] = true
          count = count + 1
        end
      end
    end
    S.eq(count, expected, "distinct poses for sprite " .. id)
  end
  for _, id in ipairs({Actors.male, Actors.female, 99, 325, 365}) do checkFrames(id, 12) end
  -- Compare the resolved pixels with named source textures. Counting the
  -- poses alone cannot catch reversed feet or swapped directions.
  local Nitro = require("src.core.game4.Nitro")
  local function checkWalk(sprite, member, name)
    local set = Nitro.textures(cart:member("a/0/8/1",member))
    local function named(index)
      return Nitro.pixels(set, assert(set.textures[name.."."..index]), set.paletteByIndex[0])
    end
    for i, dir in ipairs({"up", "down", "left", "right"}) do
      local base = (i-1)*4
      local idle = actors:frame(sprite, dir, 0).rgba
      S.check(idle == named(base+1) and idle == named(base+3), name.." standing "..dir)
      S.check(actors:frame(sprite,dir,1).rgba == named(base+2), name.." first step "..dir)
      S.check(actors:frame(sprite,dir,2).rgba == named(base+4), name.." second step "..dir)
      if sprite==Actors.male or sprite==Actors.female then
        for step=0,3 do
          S.check(actors:frame(sprite,dir,0,step*4).rgba==named(base+17+step),name.." running "..dir)
        end
      end
      if sprite == 335 then
        S.check(actors:frame(sprite,dir,3).rgba == named(17), "nurse bow from "..dir)
      end
    end
  end
  checkWalk(Actors.male,69,"hero")
  checkWalk(Actors.female,70,"heroine")
  checkWalk(365,159,"gsmama")
  checkWalk(335,133,"pcwoman1")
  checkWalk(227,178,"fire") -- Firebreathers and the Poké Maniac in Union Cave
  checkWalk(377,184,"mania")
  S.check(actors:frame(335,"down",3).rgba ~= actors:frame(335,"down",0).rgba,
    "nurse bows instead of standing")
  for _, species in ipairs({152, 155, 158}) do checkFrames(Actors.follower(species), 8) end
  for species = 1, 493 do
    assert(actors:frame(Actors.follower(species), "down", 0))
  end
  local world = require("src.core.game4.World").new(cart)
  for map in pairs(world.names) do
    for _, obj in ipairs(world:allObjects(map)) do
      -- 101 to 116 are chosen by the story (Actors.sprite).
      if (obj.sprite < 101 or obj.sprite > 116) and not Actors.models[obj.sprite] then
        assert(actors:frame(obj.sprite, obj.dir, 0), "missing sprite " .. obj.sprite)
      end
    end
  end
end
S.finish()
