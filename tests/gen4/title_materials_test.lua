-- HEARTGOLD_ROM=/path/to/your.nds luajit tests/gen4/title_materials_test.lua
local Materials = require("src.core.game4.title.Materials")
local S = require("tests.harness").suite("HeartGold title materials")

local function word(n) return string.char(n % 256, math.floor(n / 256) % 256) end
local function long(n) return word(n) .. word(math.floor(n / 65536)) end
local function name(s) return s .. string.rep("\0", 16 - #s) end
local function dictionary(label, entry)
  return word(256) .. word(36 + #entry) .. word(8) .. word(16) .. string.rep("\0", 8)
    .. word(#entry) .. word(4 + #entry) .. entry .. name(label)
end
local function animation(file, block, tag, body)
  local data = dictionary("model", long(48)) .. "M\0" .. tag .. word(5) .. body
  return file .. word(0xfeff) .. word(1) .. long(28 + #data) .. word(16) .. word(1) .. long(20)
    .. block .. long(#data + 8) .. data
end

-- A small synthetic model combines all three track types on one material.
-- BTP changes texture on tick 3 and leaves the model palette alone from then on.
local function pattern(time, index)
  return animation("BTP0", "PAT0", "PT", string.char(2, 1) .. word(64) .. word(96)
    .. dictionary("sample", word(2) .. long(0) .. word(56))
    .. word(0) .. string.char(0, 0) .. word(time) .. string.char(index, 255)
    .. name("first") .. name("second") .. name("paletteName12345"))
end
local function constant(n) return long(0x20000005) .. long(n) end
local members = {
  [27] = animation("BTA0", "SRT0", "AT", word(0) .. dictionary("sample",
    constant(8192) .. constant(2048) .. constant(0x10000000)
    .. long(5) .. long(84) .. constant(1024))
    .. long(-512) .. long(-256) .. long(0) .. long(256) .. long(512)),
  [28] = animation("BMA0", "MAT0", "AM", word(0) .. dictionary("sample",
    long(0x2005001f) .. string.rep(long(0x20050000), 3) .. long(0x50040))
    .. string.char(0, 8, 16, 24, 31)),
  [29] = pattern(3, 1),
}
local cart = {member = function(_, path, id)
  assert(path == "a/0/4/6")
  return assert(members[id])
end}
local samples = Materials.new(cart, 25)
S.eq(samples.frames, 5, "duration comes from animation")
S.same(samples:sample(0, "sample"), {
  texture = "first", palette = "paletteName12345", color = {1, 0, 0}, alpha = 0,
  scaleU = 2, scaleV = 0.5, offsetU = 0.25, offsetV = 0.625,
}, "signed translation, Maya scale origin, diffuse and fixed-width palette name")
S.eq(samples:sample(2.99, "sample").texture, "first", "hold pattern until key")
S.eq(samples:sample(3, "sample").texture, "second", "switch at key")
S.eq(samples:sample(3, "sample").palette, nil, "palette sentinel")
S.eq(samples:sample(3, "sample").alpha, 24 / 31, "independent alpha track")
S.eq(samples:sample(4, "sample").offsetU, -0.25, "positive S moves texture coordinate left")
S.same(samples:sample(5, "sample"), samples:sample(0, "sample"), "loop")
S.same(samples:sample(3, "static"), {}, "no overrides for untouched material")
members[40] = pattern(5, 1)
S.raises(function() Materials.new(cart, 38) end, "key time", "key outside animation")
members[40] = pattern(3, 2)
S.raises(function() Materials.new(cart, 38) end, "pattern index", "missing texture")
members[40] = members[29]:sub(1, -2)
S.raises(function() Materials.new(cart, 38) end, "binary range", "truncated archive member")

local path = os.getenv("HEARTGOLD_ROM")
if path then
  local f = assert(io.open(path, "rb"))
  local rom = require("src.import.gen4.Cart").open(f:read("*a"))
  f:close()
  local sky, effects = Materials.new(rom, 25), Materials.new(rom, 38)
  S.same({sky.frames, effects.frames}, {361, 361}, "title loop lengths")
  S.eq(sky:sample(30, "cloud_tex").offsetV, 0.5, "fast cloud")
  S.eq(sky:sample(45, "cloud_tex02").offsetV, 0.5, "slow cloud")
  S.eq(sky:sample(180, "cloud02").offsetU, 0.5, "horizontal cloud scroll")
  S.eq(sky:sample(360, "cloud02").offsetU, 1, "preserve final frame")
  S.eq(sky:sample(361, "cloud02").offsetU, 0, "wrap after final frame")
  S.same(sky:sample(5, "ho_tail_pa1"), {
    texture = "hou_tail_e1.1", palette = "hou_tail_e1.1_pl",
    color = {25 / 31, 25 / 31, 25 / 31}, alpha = 16 / 31,
  }, "tail material color plus pattern")
  S.eq(sky:sample(6, "ho_tail_pa1").alpha, 1, "opaque tail")
  S.eq(sky:sample(12, "ho_tail_pa1").texture, "hou_tail_e1.2", "tail pattern switch")
  S.eq(sky:sample(4, "ho_tail_pb1").alpha, 0, "transparent tail")
  S.eq(effects:sample(4, "ho_tail_pb1").alpha, nil, "no cross-model override")
  S.eq(effects:sample(13, "lambert30").texture, "hou_kira.1.1", "short sparkle interval")
  S.eq(effects:sample(14, "lambert30").texture, "hou_kira.1.2", "uneven sparkle timing")
  local set = require("src.core.game4.Nitro").textures(rom:member("a/0/4/6", 38))
  for _, material in ipairs({"lambert30", "ho_tail_pa1", "ho_tail_pb1", "ho_tail_pd"}) do
    local last, keys, resolved = nil, 0, true
    for frame = 0, effects.frames - 1 do
      local value = effects:sample(frame, material)
      if not set.textures[value.texture] or not set.palettes[value.palette] then resolved = false end
      if last ~= value.texture then keys, last = keys + 1, value.texture end
    end
    S.check(resolved, material .. " resolves all texture and palette pairs")
    S.eq(keys, material == "lambert30" and 131 or 132, material .. " all pattern keys")
  end
end
S.finish()
