package.path = "./?.lua;./?/init.lua;" .. package.path

local T = require("tests.harness")
local check, eq = T.check, T.eq
love = love or require("tests.love_stub")

local GAME = "/Games/gen1recomp"
local MANIFEST = [[{"id":"loose_mod","name":"Loose Mod","version":"1.0.0","api":1,"entry":"main.lua","games":["firered"]}]]

local files = {
  ["stray_scan/mods/loose_mod/manifest.json"] = MANIFEST,
  ["stray_scan/mods/loose_mod/main.lua"] = "return {}",
  ["stray_scan/mods/loose_mod/lib/extra.lua"] = "return 1",
}

local fs = love.filesystem
local function entry(path)
  if files[path] then return { type = "file", size = #files[path] } end
  for name in pairs(files) do
    if name:sub(1, #path + 1) == path .. "/" then return { type = "directory" } end
  end
end
fs.read = function(path)
  local body = files[path]
  if not body then return nil, "missing" end
  return body, #body
end
fs.getInfo = function(path, kind)
  local info = entry(path)
  return info and (not kind or info.type == kind) and info or nil
end
fs.getDirectoryItems = function(path)
  local out, seen = {}, {}
  for name in pairs(files) do
    local rest = name:sub(1, #path + 1) == path .. "/" and name:sub(#path + 2)
    local head = rest and rest:match("^[^/]+")
    if head and not seen[head] then seen[head] = true; out[#out + 1] = head end
  end
  table.sort(out)
  return out
end
fs.write = function(path, body) files[path] = body return true end
fs.remove = function(path) files[path] = nil return true end
fs.createDirectory = function() return true end
fs.getSource = function() return "/elsewhere/game.love" end

local CacheFs = require("src.import.CacheFs")
local SaveData = require("src.core.SaveData")
SaveData.gameFolders = function() return { GAME } end
CacheFs.root = function() return nil end
CacheFs.withMounted = function(_, _, fn) return fn() end
CacheFs.write = function(path, body) files[path] = body return true end
CacheFs.remove = function(path) files[path] = nil return true end
CacheFs.createDirectory = function() return true end

local LauncherMods = require("src.mods.LauncherMods")
local ok, rows = pcall(LauncherMods.adoptStrays)
check(ok, "a mod folder beside the game does not crash the scan: " .. tostring(rows))
rows = ok and rows or {}
eq(#rows, 1, "the loose mod is adopted")
eq(rows[1] and rows[1].err, nil, "without a copy error")
eq(files["mods/loose_mod/main.lua"], "return {}", "its files reach the mods folder")
eq(files["mods/loose_mod/lib/extra.lua"], "return 1", "nested files too")
eq(files["mods/loose_mod/manifest.json"], MANIFEST, "and its manifest")

T.finish("stray mod adoption (#3216)")
