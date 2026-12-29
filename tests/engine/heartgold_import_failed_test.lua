-- A DS import that stops halfway leaves nothing behind and says why.
package.path = "./?.lua;./?/init.lua;" .. package.path
local T = require("tests.harness")
local files = {}
local function children(path)
  local found, list = {}, {}
  for name in pairs(files) do
    local child = name:sub(1, #path + 1) == path .. "/" and name:sub(#path + 2):match("^[^/]+")
    if child and not found[child] then found[child] = true; list[#list + 1] = child end
  end
  return list
end
love = {
  system = { getOS = function() return "Android" end },
  filesystem = {
    getInfo = function(path)
      if files[path] then return { type = "file" } end
      return #children(path) > 0 and { type = "directory" } or nil
    end,
    getDirectoryItems = children,
    remove = function(path) files[path] = nil; return true end,
    getSaveDirectory = function() return "/save" end,
    getSource = function() return "/game" end,
    isFused = function() return true end,
  },
}
local Importer = require("src.import.RomImporter")
local CacheFs = require("src.import.CacheFs")
local prefix = require("src.core.GameVersion").info("heartgold").cachePrefix
-- Files are deleted by their real path.
local SaveData = require("src.core.SaveData")
local function inside(real) return (real:gsub("^/save/", "")) end
SaveData.openNative = function(real) return files[inside(real)] and { close = function() end } end
SaveData.removeNative = function(real) files[inside(real)] = nil; return true end
local function failed(version, err)
  files = {
    [prefix .. "data/generated/nds/a"] = "half", [prefix .. "data/generated/nds/b/c"] = "half",
    ["saves/" .. version .. "/slot1.lua"] = "save", ["red/data/generated/x"] = "red",
    ["black/data/generated/nds/a"] = "Black",
  }
  CacheFs.prefix = prefix
  local importer = setmetatable({ importing = version, romName = {} }, { __index = Importer })
  importer:_importFailed(err, version)
  return importer
end

local one = failed("heartgold", "src/import/RomExtractorGen4.lua:20: Could not write data/generated/nds/a")
T.eq(one.workState, "error", "the import has failed")
T.check(one.detail:find("free storage space", 1, true), "it says that the device is full")
T.check(not files[prefix .. "data/generated/nds/a"] and not files[prefix .. "data/generated/nds/b/c"],
  "the files written so far are gone")
T.check(files["saves/heartgold/slot1.lua"] and files["red/data/generated/x"], "saves and other games stay")
T.eq(CacheFs.prefix, "", "the prefix is reset")
T.eq(failed("heartgold", "Expected 128 MiB").detail, "Expected 128 MiB", "other reasons are shown as they are")
prefix = require("src.core.GameVersion").cachePrefix("white")
local white = failed("white", "Could not write White data")
T.eq(white.errorVersion, "white", "White failure stays on its own tab")
T.check(not files[prefix .. "data/generated/nds/a"] and not files[prefix .. "data/generated/nds/b/c"],
  "White's partial import is removed")
T.check(files["saves/white/slot1.lua"] and files["black/data/generated/nds/a"] == "Black",
  "White's save and Black's cache stay untouched")
local red = failed("red", "a.lua:1: plain")
T.eq(red.detail, "a.lua:1: plain", "other games are left as they were")
T.check(files["red/data/generated/x"], "and so are their files")
T.finish("DS failed import")
