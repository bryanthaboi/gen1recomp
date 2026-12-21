package.path = "./?.lua;./?/init.lua;" .. package.path

local failures = 0
local function check(ok, label)
  print((ok and "PASS " or "FAIL ") .. label)
  if not ok then failures = failures + 1 end
end

local noop = function() end
love = love or {}
love.graphics = love.graphics or {}
local lg = love.graphics
for _, name in ipairs({ "push", "pop", "setColor", "draw", "rectangle" }) do lg[name] = noop end
local translated = {}
function lg.translate(x, y) translated[#translated + 1] = { x, y } end
function lg.newQuad() return { setViewport = noop } end
function lg.newImage(data)
  return { setFilter = noop, getDimensions = function() return data.w, data.h end }
end
love.image = love.image or {}
function love.image.newImageData(w, h) return { w = w, h = h } end

local TREE = { file = "tree.rgba", width = 16, height = 64, frames = { { y = 0, w = 16, h = 32 } } }
local DISGUISE = { fw = 16, fh = 32 }
package.loaded["src.import.gba.extract_island1"] = { CACHE_ROOT = "x" }
package.loaded["src.core.game3.field_effects"] = {
  _cache = { read = function(_, path)
    if path:find("tree.rgba", 1, true) then return string.rep("\0", TREE.width * TREE.height * 4) end
  end },
  loadSheet = function()
    return { image = {}, fw = DISGUISE.fw, fh = DISGUISE.fh, quads = { [0] = {} } }
  end,
}

local berry = { localId = 1, px = 34 * 16, py = 6 * 16, visible = true, elevation = 3,
  berryTree = { visible = true, tree = TREE, anim = { frame = 0 } } }
local disguised = { localId = 2, px = 10 * 16, py = 20 * 16, visible = true, elevation = 3,
  disguise = { sheet = "tree_disguise", a = { frame = 0 } }, height = 32 }
package.loaded["src.core.game3.objects"] = {
  _order = { 1, 2 }, _byId = { berry, disguised },
  fadeAlpha = function() return 1 end,
}

local FxRse = require("src.core.game3.field_effects_rse")
local actors = {}
FxRse.collectActors(actors, nil, nil)
local berryActor, disguiseActor
for _, a in ipairs(actors) do
  if a.fxObject == berry then berryActor = a end
  if a.disguiseObject == disguised then disguiseActor = a end
end
check(berryActor ~= nil, "the 16x32 berry tree is collected")
check(disguiseActor ~= nil, "the tree disguise is collected")
if not (berryActor and disguiseActor) then os.exit(1) end
check(berryActor.y == berry.py - 16, "the berry image top-left stays a cell above the tree")
check(berryActor.anchorX == berry.px and berryActor.anchorY == berry.py,
  "the berry tree is anchored on its own cell")
check(disguiseActor.anchorX == disguised.px and disguiseActor.anchorY == disguised.py,
  "the disguise is anchored on its own cell")

berry.berryTree.visible = false
disguised.disguise = nil
local entry = { layer = "actor", x = 5, y = 5, sortBias = 0 }
FxRse._list = { entry }
local first = {}
FxRse.collectActors(first, nil, nil)
first[1].anchorX, first[1].anchorY = 1, 1
local reused = {}
FxRse.collectActors(reused, nil, nil)
check(#reused == 1 and reused[1] == first[1] and reused[1].anchorX == nil and reused[1].anchorY == nil,
  "a pooled actor never keeps a stale anchor")
FxRse._list = {}

local grounds = {}
package.loaded["src.render.Tilt"] = {
  level = 0, active = function() return true end, setLevel = noop,
  groundPoint = function(fx, fy) grounds[#grounds + 1] = { fx, fy } return fx, fy end,
}
package.loaded["src.core.game3.map"] = { world = {} }
package.loaded["src.core.game3.ghosts"] = { forDraw = function() return {} end }
package.loaded["src.core.game3.player"] = { isVisible = function() return false end }
package.loaded["src.core.game3.ow_sprites"] = {}
package.loaded["src.world.game3.Follower"] = {}
local FieldView = require("src.core.game3.field_view")

local function findUpvalue(fn, wanted, depth, seen)
  seen = seen or {}
  if seen[fn] then return nil end
  seen[fn] = true
  for i = 1, 255 do
    local name, value = debug.getupvalue(fn, i)
    if not name then break end
    if name == wanted then return value end
    if type(value) == "function" and depth > 0 then
      local found = findUpvalue(value, wanted, depth - 1, seen)
      if found then return found end
    end
  end
end
local drawSingleActor = findUpvalue(FieldView.draw, "drawSingleActor", 3)
check(type(drawSingleActor) == "function", "found drawSingleActor")
if not drawSingleActor then os.exit(1) end

FieldView._billboard = { vw = 256, vh = 192 }
local camX, camY = 30 * 16, 2 * 16
grounds = {}
drawSingleActor({}, {}, berryActor, camX, camY)
FieldView._billboard = nil
local g = grounds[1]
check(g ~= nil and g[2] + camY == berry.py + 16,
  "the berry billboard stands on the tree's own cell: foot " .. tostring(g and g[2] + camY))

print((failures == 0 and "PASS " or "FAIL ") .. "game3_berry_billboard_anchor_test")
os.exit(failures == 0 and 0 or 1)
