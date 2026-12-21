package.path = "./?.lua;./?/init.lua;" .. package.path

local failures = 0
local function check(ok, label)
  print((ok and "PASS " or "FAIL ") .. label)
  if not ok then failures = failures + 1 end
end

love = require("tests.love_stub")

local BT = require("src.core.game3.battle_transition")
local A = require("src.core.game3.battle_transition_rse_a")
local H = BT.H
local DW, DH = H.DW, H.DH

local function upvalue(fn, wanted)
  for i = 1, 255 do
    local name, value = debug.getupvalue(fn, i)
    if not name then return nil end
    if name == wanted then return value end
  end
end
local viewFor = upvalue(BT.drawWorld, "viewFor")
check(type(viewFor) == "function", "found viewFor")
if not viewFor then os.exit(1) end

local draws
local G = {
  setColor = function() end,
  draw = function(_, q, x, y, _, sx)
    draws[#draws + 1] = { vx = q.vx, vy = q.vy, vw = q.vw, x = x, y = y, sx = sx or 1 }
  end,
  newQuad = function()
    return { setViewport = function(self, x, y, w) self.vx, self.vy, self.vw = x, y, w end }
  end,
}
local img = { getDimensions = function() return 256, 512 end }

local savedChrome = H.getChrome
H.getChrome = function()
  return {
    assetImage = function() return img end,
    assetPalette = function() return "pal" end,
  }
end

local ID = setmetatable({}, { __index = function(_, k) return k end })
local RSE = {}
A.register(RSE, ID, H)

local function sample(def, key, vofs, R)
  draws = {}
  def.post({ bg0Key = key, bg0Pal = "pal", bg0Vofs = vofs }, R, G)
  local map, overlap = {}, false
  for _, d in ipairs(draws) do
    for i = 0, d.vw - 1 do
      local sx = d.vx + i
      local x = d.sx < 0 and (d.x - 1 - i) or (d.x + i)
      local k = d.y * 4096 + x
      if map[k] then overlap = true end
      map[k] = { sx, d.vy }
    end
  end
  return map, overlap
end

local function at(map, x, y)
  local s = map[y * 4096 + x]
  return s and s[1], s and s[2]
end

local VIEWS = {
  { "1600x720", viewFor(80, 10, 400, 180) },
  { "1024x768", viewFor(8, 16, 256, 192) },
  { "portrait", viewFor(-30, 120, 180, 400) },
}

local CASES = {
  { "Kyogre", RSE.KYOGRE, "kyogre", 0, false },
  { "Groudon", RSE.GROUDON, "groudon", 0, true },
  { "Rayquaza", RSE.RAYQUAZA, "rayquaza", 0, true },
  { "Rayquaza tri-ring", RSE.RAYQUAZA, "rayquaza", 256, true },
}

for _, c in ipairs(CASES) do
  local name, def, key, vofs, mirrorV = c[1], c[2], c[3], c[4], c[5]
  for _, v in ipairs(VIEWS) do
    local tag, R = v[1], v[2]
    local map, overlap = sample(def, key, vofs, R)
    local full, inside, same, mirH, mirV = true, true, true, true, true
    for y = R.Y0, R.Y1 - 1 do
      for x = R.X0, R.X1 - 1 do
        local sx, sy = at(map, x, y)
        if not sx then
          full = false
        else
          if sx < 0 or sx >= DW or sy < vofs or sy >= vofs + DH then inside = false end
          if x >= 0 and x < DW and y >= 0 and y < DH and (sx ~= x or sy ~= vofs + y) then same = false end
          local px = x % (2 * DW)
          if px >= DW then px = 2 * DW - 1 - px end
          if sx ~= px then mirH = false end
          local py = y % (2 * DH)
          if mirrorV then
            if py >= DH then py = 2 * DH - 1 - py end
          else
            py = y % DH
          end
          if sy ~= vofs + py then mirV = false end
        end
      end
    end
    check(full and not overlap, name .. " " .. tag .. ": the backdrop covers every pixel of the view once")
    check(inside, name .. " " .. tag .. ": the backdrop samples only the visible 240x160 window")
    check(same, name .. " " .. tag .. ": the GBA screen draws the tilemap unchanged")
    check(mirH, name .. " " .. tag .. ": past the left and right edges the backdrop mirrors")
    check(mirV, name .. " " .. tag .. (mirrorV and ": past the top and bottom edges the backdrop mirrors"
      or ": rows past the screen continue the art's vertical repeat"))
  end
end

local R = VIEWS[1][2]
local map = sample(RSE.GROUDON, "groudon", 0, R)
check(at(map, DW, 50) == DW - 1 and at(map, -1, 50) == 0,
  "the first column past each edge repeats the edge column, so no line breaks at the seam")
map = sample(RSE.RAYQUAZA, "rayquaza", 256, VIEWS[3][2])
local _, top = at(map, 100, -1)
local _, bottom = at(map, 100, DH)
check(top == 256 and bottom == 256 + DH - 1, "the tri-ring page mirrors at its top and bottom rows")

H.getChrome = savedChrome
print((failures == 0 and "PASS " or "FAIL ") .. "game3_rse_backdrop_mirror_test")
os.exit(failures == 0 and 0 or 1)
