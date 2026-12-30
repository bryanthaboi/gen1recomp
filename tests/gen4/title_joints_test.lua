-- HEARTGOLD_ROM=/path/to/your.nds luajit tests/gen4/title_joints_test.lua
local Joints = require("src.core.game4.title.Joints")
local T = require("tests.harness").suite("HeartGold title joints")
local function word(n) return string.char(n%256, math.floor(n/256)%256) end
local function long(n) return word(n) .. word(math.floor(n/65536)) end
local function fx(n) return long(math.floor(n*4096)) end
local function scale(n) return fx(n) .. fx(1/n) end

-- A single clip with one node. Its tag starts at byte 24 of the animation.
local function fixture(tag, data, pivot, packed, frames, flags)
  pivot, packed = pivot or "", packed or ""
  local p = 28 + #data
  local anim = "J\0AC" .. word(frames or 1) .. word(1) .. long(flags or 0)
    .. long(p) .. long(p+#pivot) .. word(24) .. word(0) .. long(tag) .. data .. pivot .. packed
  local dict = word(256) .. word(40) .. word(8) .. word(16) .. string.rep("\0", 8)
    .. word(4) .. word(8) .. long(48) .. string.rep("\0", 16)
  return "BCA0" .. word(0xfeff) .. word(1) .. long(68+#anim) .. word(16) .. word(1)
    .. long(20) .. "JNT0" .. long(48+#anim) .. dict .. anim
end

local data = fx(-2) .. fx(3) .. fx(4) .. long(0x8000) .. scale(2) .. scale(3) .. scale(4)
local pivot = fixture(0x3938, data, word(0x28) .. word(0) .. word(4096))
local pose, sx, sy, sz = Joints.new(pivot):sample(0,0)
T.same(pose, {0,-3,0,-2, 2,0,0,3, 0,0,4,4}, "transpose DS rotation and scale local axes")
T.same({sx,sy,sz}, {2,3,4}, "local scales for Maya segment compensation")
local packed = word(0) .. word(-32768) .. word(0) .. word(0) .. word(1)
local rot = Joints.new(fixture(0x302, long(0), nil, packed))
T.same(rot:sample(0,0), {0,0,1,0, -1,0,0,0, 0,-1,0,0}, "signed sixth component and cross product")

local bind = {0,-3,0,7, 2,0,0,8, 0,0,4,9}
T.same(Joints.new(fixture(0x484, "")):sample(0,0,bind), bind, "model transform")
T.same(Joints.new(fixture(0x284, "")):sample(0,0,bind),
  {0,-1,0,7, 1,0,0,8, 0,0,1,9}, "model rotation independent of scale")
T.same(Joints.new(fixture(1, "")):sample(0,0,bind),
  {1,0,0,0, 0,1,0,0, 0,0,1,0}, "explicit identity overrides model")

local sparse = long(0xa0040000) .. long(44) .. fx(2) .. fx(-3)
  .. word(-4096) .. word(2048) .. word(5120)
local trans = Joints.new(fixture(0x270, sparse, nil, nil, 6, 3))
T.eq(trans:sample(1,0)[4], -0.625, "interpolate compressed signed translation")
T.eq(trans:sample(4.5,0)[4], 0.875, "individual tail keys")
T.eq(trans:sample(5.5,0)[4], 0.125, "fractional loop interpolation")
T.raises(function() Joints.new(pivot:sub(1,-2)) end, "Invalid BCA0", "reject truncation")
T.raises(function() Joints.new(fixture(0x302, long(0x8000), word(10)..long(0))) end,
  "rotation pivot", "reject invalid pivot")

local path = os.getenv("HEARTGOLD_ROM")
if path and path ~= "" then
  local file = assert(io.open(path, "rb"))
  local cart = require("src.import.gen4.Cart").open(file:read("*a"))
  file:close()
  for _, member in ipairs({26,39}) do
    local clip = Joints.new(cart:member("a/0/4/6",member))
    local main = member == 26
    T.eq(clip.frames, 361, "full title loop")
    T.eq(clip.count, main and 28 or 32, "model joint count")
    T.eq(clip:sample(0,0)[1], main and 0.5 or 5, "root scale")
    local animated, maxError = 0, 0
    for i = 0, clip.count-1 do
      local first = clip:sample(0,i)
      T.same(clip:sample(0.75,i), first, "whole-frame timing")
      T.same(clip:sample(clip.frames,i), first, "wrap the animation")
      local moving = false
      for tick = 0, clip.frames-1 do
        local m,x,y,z = clip:sample(tick,i)
        local det = m[1]*(m[6]*m[11]-m[7]*m[10]) - m[2]*(m[5]*m[11]-m[7]*m[9])
          + m[3]*(m[5]*m[10]-m[6]*m[9])
        maxError = math.max(maxError,math.abs(det/(x*y*z)-1))
        for k = 1, 12 do
          if math.abs(m[k]-first[k]) > 0.01 then moving = true end
        end
      end
      if moving then animated = animated + 1 end
    end
    T.eq(animated, main and 13 or 31, "individually animated joints")
    T.check(maxError < 0.001, "proper rotations across the entire clip")
  end
end
T.finish()
