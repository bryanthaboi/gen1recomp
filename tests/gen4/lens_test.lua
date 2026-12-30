-- Set HEARTGOLD_ROM or SOULSILVER_ROM to check the colors of a real model.
local Johto = require("tests.gen4.support.johto")
local Lens = require("src.core.game4.field.Lens")
local Cameras = require("src.core.game4.maps.Cameras")
local T = require("tests.harness").suite(Johto.label .. " camera and vertex colors")

local function near(a, b, name) T.check(math.abs(a - b) < 1e-4, name .. ": " .. a) end

-- src/camera.c:272: 4096 / 96 parts make one pixel, and the height is cut to 43.
local wide, tall = Lens.scale(Cameras[4])
near(wide, 1, "a unit of a room is one pixel wide")
near(tall, 129 / 128, "and a little higher")
local outside, even = Lens.scale(Cameras[0])
near(outside, 1.013192, "the standard camera")
T.eq(even, 1, "it has one scale")

-- src/camera.c:20
local sin, cos, inv = Lens.placed({angle=0xDD62, inv=1/666.922119})
near(sin / cos, math.sin(553 * math.pi / 2048) / math.cos(554 * math.pi / 2048), "the angle is cut on both sides")
near(sin * sin + cos * cos, 1, "a direction")
near(1 / inv, 666.414544, "the distance is that of the cut angles")

local cart, data = Johto.open()
if cart then
  local Binary = require("src.import.gen5.Binary")
  local Nitro = require("src.core.game4.Nitro")
  local Shading = require("src.core.game4.field.Shading")
  local area = Binary.reader(cart:member("a/0/4/2", 28))
  local set = Nitro.textures(cart:member("a/0/4/4", area.u16(2)))
  local bytes = cart:member("a/0/6/5", 246)
  local r = Binary.reader(bytes)
  local at = 20 + r.u16(18) + r.u32(0) + r.u32(4)
  local shade
  Nitro.model(r.sub(at, r.u32(8)), set, function(mat, _, _, vertices)
    if mat.alpha < 0.5 and not mat.texture then shade = vertices[1] end
  end, {normals=true, untextured=true, based=true, material=Shading.material})
  T.same({shade[6], shade[7], shade[8]}, {0, 0, 0}, "the shade in Violet Gym takes the color of its material")
end
T.finish()
