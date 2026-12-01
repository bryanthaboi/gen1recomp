local M = {}

local TILE_BYTES = 32

-- pokefirered/src/tileset_anims.c:223
M.COUNTER_MAX = 640

M.KINDS = { "water", "sand", "flower" }

M.TILES = {
  water = { tile = 416, count = 48 },
  sand = { tile = 464, count = 18 },
  flower = { tile = 508, count = 4 },
}

M.SCHEDULE = {
  sand = { period = 8, phase = 0, frames = 8 },
  water = { period = 16, phase = 1, frames = 8 },
  flower = { period = 16, phase = 2, frames = 5 },
}

M.DEFAULT_FRAMES = {
  flower = {
    base = 0x3A73E0,
    stride = 0x80,
    count = 5,
    bytes = 4 * TILE_BYTES,
  },
  water = {
    base = 0x3A7674,
    stride = 0x600,
    count = 8,
    bytes = 48 * TILE_BYTES,
  },
  sand = {
    base = 0x3AA674,
    stride = 0x240,
    count = 8,
    bytes = 18 * TILE_BYTES,
  },
}

M.SECONDARY = {
  -- pokefirered/src/tileset_anims.c:240-255
  [0x080701D9] = { name = "celadon_fountain", tableOffset = 0x3ABDB4,
    dst = 744, tiles = 8, frames = 5, period = 12, max = 120 },
  -- pokefirered/src/tileset_anims.c:258-273
  [0x08070251] = { name = "silph_fountain", tableOffset = 0x3AC1E8,
    dst = 976, tiles = 8, frames = 4, period = 10, max = 160 },
  -- pokefirered/src/tileset_anims.c:276-291
  [0x080702B5] = { name = "ember_steam", tableOffset = 0x3AC5F8,
    dst = 896, tiles = 8, frames = 4, period = 16, max = 256 },
  -- pokefirered/src/tileset_anims.c:294-311
  [0x0807031D] = { name = "vermilion_beam", tableOffset = 0x3AC7C8,
    dst = 880, tiles = 7, frames = 2, period = 2, max = 240 },
  -- pokefirered/src/tileset_anims.c:314-331
  [0x08070381] = { name = "celadon_gym_flowers", tableOffset = 0x3AC950,
    dst = 739, tiles = 4, frames = 4, period = 16, max = 256 },
}

function M.ready(root, read, exists)
  local path = root .. "anim_index.lua"
  local raw = read and read(path)
  local chunk = type(raw) == "string" and load(raw, "@anim_index.lua", "t", {})
  local index = chunk and chunk()
  if type(index) ~= "table" or type(index.pairs) ~= "table" then return false, path end
  local seen = {}
  for pair, row in pairs(index.pairs) do
    if type(pair) ~= "string" or not pair:match("^[%w_]+$") or type(row) ~= "table"
        or type(row.name) ~= "string" or not row.name:match("^[%w_]+$")
        or (not row.file and not row.overFile) then return false, path end
    local dir = root .. pair .. "/"
    if not exists(dir .. "anim_manifest.lua") then return false, dir .. "anim_manifest.lua" end
    if row.file then
      local file = "anim_" .. row.name .. ".idx"
      if row.file ~= file then return false, path end
      if not exists(dir .. file) then return false, dir .. file end
    end
    if row.overFile then
      local file = "anim_" .. row.name .. "_over.idx"
      if row.overFile ~= file then return false, path end
      if not exists(dir .. file) then return false, dir .. file end
    end
    seen[row.name] = true
  end
  for _, bank in pairs(M.SECONDARY) do
    if not seen[bank.name] then return false, path end
  end
  return true
end

return M
