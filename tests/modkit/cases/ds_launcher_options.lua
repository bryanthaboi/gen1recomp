-- Real loader and launcher, separate in-memory mod and persistence roots.
package.path = "./?.lua;./?/init.lua;" .. package.path
local T = require("tests.modkit")
local Loader = require("src.mods.Loader")
local SaveData = require("src.core.SaveData")
local Settings = require("src.import.LauncherSettings")
local Json = require("src.link.Json")
local oldFs, oldPortable = love.filesystem, SaveData.portableFs
T.sdk.captureRuntime()
local manifest = "mods/probe/manifest.json"
local entry = "mods/probe/main.lua"
local files, disk = {}, {}
files[manifest] = [[{"id":"probe","name":"Settings Probe","version":"1.0","entry":"main.lua",
  "api":3,"games":["heartgold","soulsilver","black","white","red"]}]]
files[entry] = [[
  local m = ...
  local key = m.generation == 4 and "johto" or "unova"
  m.options:define({
    { key = key, label = key, type = "toggle", default = false },
    { key = "choice", type = "choice", choices = { {"A", 1}, {"B", 2} }, default = 1 },
    { key = "number", type = "number", min = 1, max = 5, step = 2, default = 2 },
    { key = "text", type = "text", maxLen = 8, default = "Hi" },
  })
  m.exports.flag = m.options:get(key)
]]
local storage = T.sdk.memfs(disk)
love.filesystem = T.sdk.memfs(files)
SaveData.portableFs = function() return storage end

local function boot(version, fails)
  local loader = Loader.new({ version = version })
  T.eq(loader:load({}), not fails, version .. " load result")
  Loader.endSession()
  return loader.exports.probe
end

local function settings(version)
  -- The launcher may inspect a manifest but must never read or load an entry.
  local fs = love.filesystem
  local read, load = fs.read, fs.load
  fs.read = function(path) assert(path ~= entry) return read(path) end
  fs.load = function() error("launcher attempted to load code") end
  local model = Settings.open(nil, version)
  fs.read, fs.load = read, load
  for _, section in ipairs(model.sections) do
    if section.title == "Settings Probe" then return section.rows, model end
  end
end

T.eq(settings("heartgold"), nil, "runtime-only options wait for first load")
T.eq(boot("heartgold").flag, false, "entry uses default")
local native = Json.decode(disk["mod_option_schemas.json"])
T.eq(native.schema_version, 1, "existing native contract")
T.eq(native.mods.probe[1].key, "johto", "native rows remain a flat list")
T.eq(settings("soulsilver"), nil, "SoulSilver never reads HeartGold's runtime schema")
T.eq(boot("soulsilver").flag, false, "SoulSilver entry uses default")
T.eq(settings("soulsilver")[1].label, "johto", "SoulSilver schema")
T.eq(settings("black"), nil, "no unscoped fallback on Black")
T.eq(settings("red"), nil, "standard launcher behavior unchanged")
local rows, model = settings("heartgold")
T.eq(rows[1].label, "johto", "HeartGold schema")
T.check(rows[1].step(1) and rows[2].step(1) and rows[3].step(1), "step the mutable rows")
rows[4].setText("OK")
T.check(model.save(), "launcher edits persist")
T.same(SaveData.loadOptions().modOptions.probe,
  { johto = true, choice = 2, number = 4, text = "OK" }, "shared settings preserve option types")
T.eq(boot("black").flag, false, "other game's key starts at default")
T.eq(settings("black")[1].label, "unova", "Black schema")
T.eq(settings("white"), nil, "White ignores Black's schema")
T.eq(boot("white").flag, false, "White runs its own mod entry")
T.eq(settings("white")[1].label, "unova", "White schema")
T.eq(settings("heartgold")[1].label, "johto", "HeartGold survives another game's boot")
T.eq(boot("heartgold").flag, true, "loader sees the edit on next boot")

local opts = SaveData.loadOptions()
SaveData.setModEnabled(opts, "probe", false, "heartgold")
assert(SaveData.saveOptions(opts))
T.eq(settings("heartgold"), nil, "disabled mod hidden")
T.eq(settings("black")[1].label, "unova", "enablement stays scoped")
SaveData.setSafeMode(opts, true)
assert(SaveData.saveOptions(opts))
T.eq(settings("black"), nil, "safe mode hides cached options")
SaveData.setSafeMode(opts, false)
assert(SaveData.saveOptions(opts))

local original = files[manifest]
files[manifest] = original:gsub("1%.0", "2.0")
T.eq(settings("black"), nil, "updated mod must boot again")
files[manifest] = original:gsub('"probe"', '"newid"')
T.eq(settings("black"), nil, "different id cannot reuse a schema")
files[manifest] = original:gsub('"black",', '')
T.eq(settings("black"), nil, "removed target cannot reuse a schema")
files[manifest] = original:gsub('}$', ',"options_schema":"rows.lua"}')
files["mods/probe/rows.lua"] = [[return {{key="legacy",type="toggle",default=true}}]]
T.eq(settings("black")[1].label, "legacy", "manifest schema takes precedence")
files[manifest] = original
local path = "mod_option_schemas_black.json"
local valid = disk[path]
disk[path] = disk["mod_option_schemas_heartgold.json"]
T.eq(settings("black"), nil, "wrong game ignored even under matching filename")
disk[path] = "invalid JSON"
T.eq(settings("black"), nil, "damaged cache ignored")
local broken = Json.decode(valid)
broken.mods.probe.rows[2].choices = true
disk[path] = Json.encode(broken)
T.eq(settings("black"), nil, "malformed choice data cannot reach the UI")
disk[path] = valid
files[entry] = files[entry] .. '\nerror("failed after defining options")'
boot("black", true)
T.eq(settings("black"), nil, "failed entry clears stale rows")

love.filesystem, SaveData.portableFs = oldFs, oldPortable
T.sdk.restoreRuntime()
T.finish("DS launcher options")
