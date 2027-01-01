-- Mod profiles, the dependency window and Find Mods, over the real stores.
--   luajit tests/engine/launcher_profiles_and_deps.lua

package.path = "./?.lua;./?/init.lua;" .. package.path
love = love or require("tests.love_stub")

local T = require("tests.harness")
local check, eq = T.check, T.eq

love.graphics.setLineJoin = love.graphics.setLineJoin or function() end
love.graphics.newShader = love.graphics.newShader or function() return {} end
love.graphics.polygon = love.graphics.polygon or function() end
love.graphics.getDimensions = function() return 1280, 900 end
love.graphics.getPixelDimensions = function() return 1280, 900 end
local clock = 100
love.timer.getTime = function() return clock end

local GameVersion = require("src.core.GameVersion")
local Kit = require("src.ui.kit.Kit")
local LauncherMods = require("src.mods.LauncherMods")
local Loader = require("src.mods.Loader")
local ManagerState = require("src.mods.ManagerState")
local ModIndex = require("src.mods.ModIndex")
local ModProfile = require("src.mods.ModProfile")
local ModUpdate = require("src.mods.ModUpdate")
local RomImporter = require("src.import.RomImporter")
local SaveData = require("src.core.SaveData")
local Transition = require("src.ui.kit.Transition")
local View = require("src.import.LauncherView")

local function mod(id, extra)
  love.filesystem.write("mods/" .. id .. "/manifest.json",
    ('{"id":"%s","name":"%s","version":"1.0.0","entry":"main.lua"%s}')
      :format(id, id:upper(), extra or ""))
  love.filesystem.write("mods/" .. id .. "/main.lua", "return function() end")
end

local function frame(imp)
  clock = clock + 1 / 60
  View.draw(imp)
end
local function launcher(tab)
  local imp = RomImporter.new(function() end, { launcher = true })
  Transition.reduceMotion = true
  imp.findSources, imp.findLoaded, imp._findFetch = {}, true, nil
  imp.baseRomDiscovery, imp.baseRomScan = false, nil
  imp.ready.red = true
  imp.tab = tab or "mods"
  return imp
end
local function press(imp, id)
  clock = clock + 1
  frame(imp); frame(imp)
  Kit.setFocus(id)
  Kit.activateFocused()
  frame(imp)
  View.update(imp, 1 / 60)
end

local function fresh() SaveData.saveOptions(SaveData.defaultOptions()) end
local function on(id, version)
  for _, r in ipairs(LauncherMods.list(version or "red")) do
    if r.id == id then return r.enabled end
  end
end
local function profile(name)
  for _, p in ipairs(SaveData.loadOptions().modProfiles or {}) do
    if p.name == name then return p end
  end
end
local function names()
  local out = {}
  for _, p in ipairs(SaveData.loadOptions().modProfiles or {}) do out[#out + 1] = p.name end
  return table.concat(out, ",")
end

mod("aaa"); mod("bbb")

-- ------- switching profile keeps everything a profile does not own

do
  fresh()
  LauncherMods.saveProfile("P2")
  local imp = launcher("mods")
  imp._profilesPopup = true
  frame(imp); frame(imp)
  -- something else is saved while the panel holds its list of profiles
  SaveData.createSlot("red"); SaveData.createSlot("red")
  SaveData.setActiveSlot("red", "slot2")
  local slots = #SaveData.listSlots("red")
  local options = SaveData.loadOptions()
  options.fps = 120
  SaveData.saveOptions(options)
  LauncherMods.applyProfile("PROFILE 1")
  imp._profilesPopup = nil
  imp._singleProfileActions = { name = "P2" }
  frame(imp); frame(imp)
  press(imp, "profact-1")
  check(profile("P2 (Copy)") ~= nil, "Duplicate makes the copy")
  eq(#SaveData.listSlots("red"), slots, "save slots made meanwhile are kept")
  eq(SaveData.activeSlot("red"), "slot2", "with the one in use")
  eq(SaveData.loadOptions().fps, 120, "and so are settings changed meanwhile")
end

-- ------- a profile carries its mods' own settings

do
  fresh()
  local function level(v)
    local options = SaveData.loadOptions()
    if v then
      options.modOptions = { aaa = { level = v } }
      SaveData.saveOptions(options)
    end
    local own = (options.modOptions or {}).aaa
    return own and own.level
  end
  level(1)
  LauncherMods.getProfiles()
  LauncherMods.saveProfile("PROFILE 1")
  LauncherMods.saveProfile("P2")
  level(99)
  LauncherMods.applyProfile("PROFILE 1")
  eq(level(), 1, "switching back restores the first profile's settings")
  LauncherMods.setEnabled("bbb", false, "red")
  eq(profile("P2").options.aaa.level, 99, "the other one kept what was set under it")
  LauncherMods.applyProfile("P2")
  eq(level(), 99, "and gets it back")
end

-- ------- names

do
  fresh()
  for _, n in ipairs({ "PROFILE 1", "PROFILE 2", "PROFILE 3" }) do LauncherMods.saveProfile(n) end
  LauncherMods.deleteProfile("PROFILE 2")
  local free = LauncherMods.freeProfileName()
  check(profile(free) == nil, "the suggested name is unused: " .. tostring(free))
  local ok, why = LauncherMods.renameProfile("PROFILE 3", "PROFILE 1")
  check(ok == false and why == "taken", "a rename cannot take another profile's name")
  eq(names(), "PROFILE 1,PROFILE 3", "both profiles are still there")

  local imp = launcher("mods")
  imp._profileSavePrompt = { text = "PROFILE 1" }
  imp:keypressed("return")
  check(imp._profileSavePrompt and imp._profileSavePrompt.error,
    "saving under a taken name asks again")
  frame(imp)
  imp:keypressed("backspace")
  check(imp._profileSavePrompt.error == nil, "until the name changes")
end

-- ------- a copy of another profile is what it says

do
  fresh()
  LauncherMods.saveProfile("ON")
  LauncherMods.saveProfile("OFF")
  LauncherMods.setEnabled("aaa", false, "red")
  eq(on("aaa"), false, "OFF is live")
  LauncherMods.duplicateProfile("ON")
  local _, active = LauncherMods.getProfiles()
  eq(active, "ON (Copy)", "the copy becomes active")
  eq(on("aaa"), true, "and live")
  LauncherMods.setEnabled("bbb", false, "red")
  eq(on("aaa"), true, "so the next change does not undo it")
  check(ModProfile.wants(profile("ON (Copy)"), "aaa", "red"), "in the copy either")
end

-- ------- switching back undoes what the other profile switched off

do
  fresh()
  LauncherMods.saveProfile("ALL")
  LauncherMods.saveProfile("FEW")
  LauncherMods.setEnabled("aaa", false, "red")
  LauncherMods.setEnabled("bbb", false, "blue")
  LauncherMods.applyProfile("ALL")
  check(on("aaa") and on("bbb", "blue"),
    "a profile with every mod on turns back on what another one had off")
  mod("newer")
  LauncherMods.setAllEnabled({ "newer" }, false, "red")
  LauncherMods.applyProfile("FEW")
  check(on("aaa") == false and on("bbb", "blue") == false, "and the other one still has them off")
  eq(on("newer"), false, "a mod it has never seen is left as it is")

  -- a list somebody else made says nothing about games it does not name
  local shared = ModProfile.capture({ { id = "aaa", enabled = true } }, {},
    { red = { aaa = true } })
  shared.name = "SHARED"
  local options = { modsByVersion = { gold = { aaa = false } } }
  ModProfile.restoreVersions(ModProfile.decode(ModProfile.encode(shared)), options)
  eq(options.modsByVersion.gold.aaa, false, "an imported list does not blank Gold's answers")
  eq(options.modsByVersion.red.aaa, true, "and sets the game it does name")
  love.filesystem.remove("mods/newer/manifest.json")
  love.filesystem.remove("mods/newer/main.lua")
end

-- ------- the in-game manager reads the same profile

do
  fresh()
  GameVersion.set("red")
  -- the per-game answers a set of mods has had since the one-time migration
  local options = SaveData.loadOptions()
  options.modsByVersion = { red = { aaa = true, bbb = true } }
  SaveData.saveOptions(options)
  LauncherMods.saveProfile("PROFILE 1")
  LauncherMods.saveProfile("P2")
  check(profile("P2").enabled.aaa and profile("P2").enabled.bbb,
    "a profile saved here says which mods are on")
  -- what the launcher used to write: every mod off in the shared map
  options = SaveData.loadOptions()
  for _, p in ipairs(options.modProfiles) do
    if p.name == "P2" then p.enabled = { aaa = false, bbb = false } end
  end
  SaveData.saveOptions(options)

  local loader = Loader.new({})
  loader:load({})
  local game = { save = { options = SaveData.loadOptions() }, mods = loader,
    stack = { push = function() end, pop = function() end },
    writeOptions = function(self) SaveData.saveSessionOptions(self.save.options) end }
  game.modStatus = loader:status()
  eq(game.save.options.activeProfile, "P2", "P2 is active when the game starts")
  local manager = ManagerState.new(game)
  manager:enter()
  eq(game.save.options.activeProfile, "P2", "and opening MODS does not drop it")

  -- an ad-hoc set made in game belongs to no profile
  options = SaveData.loadOptions()
  options.activeProfile = nil
  SaveData.saveOptions(options)
  local before = profile("PROFILE 1").enabledByVersion.red.aaa
  local _, active = LauncherMods.getProfiles()
  eq(active, nil, "the launcher does not claim PROFILE 1 is active")
  LauncherMods.setEnabled("aaa", false, "red")
  eq(profile("PROFILE 1").enabledByVersion.red.aaa, before,
    "and a change does not overwrite it")
end

-- ------- the dependency window

mod("needy", ',"dependencies":["dep_a","dep_b"]')
mod("rival"); mod("mine", ',"conflicts":["rival"]')

local function dep(result, id)
  for _, d in ipairs(result and result.deps or {}) do if d.id == id then return d.status end end
end

do
  fresh()
  local bare = LauncherMods.checkDependencies({ id = "needy" })
  check(bare.hasIssues and dep(bare, "dep_a") == "missing" and dep(bare, "dep_b") == "missing",
    "an id alone is looked up on disk")
  mod("dep_a")
  local after = LauncherMods.checkDependencies({ id = "needy" })
  eq(dep(after, "dep_a"), "satisfied", "a dependency that arrives is ticked off")
  check(after.hasIssues and dep(after, "dep_b") == "missing", "and the other stays listed")

  eq(dep(LauncherMods.checkDependencies({ id = "mine" }), "rival"), "conflict",
    "a conflict with a mod that is on is reported")
  LauncherMods.setAllEnabled({ "rival" }, false, nil)
  check(not LauncherMods.checkDependencies({ id = "mine" }).hasIssues,
    "one that is off in every game is not")
  LauncherMods.setAllEnabled({ "rival" }, true, "blue")
  eq(dep(LauncherMods.checkDependencies({ id = "mine" }), "rival"), "conflict",
    "one game is enough")
  check(not LauncherMods.checkDependencies({ id = "mine" }, nil, "red").hasIssues,
    "unless the question is about another")
end

do
  fresh()
  LauncherMods.setEnabled("rival", true, "red")
  local imp = launcher("mods")
  imp._modDepResolver = LauncherMods.checkDependencies({ id = "mine" })
  local at
  for i, d in ipairs(imp._modDepResolver.deps) do if d.id == "rival" then at = i end end
  press(imp, "dep-dis-" .. at)
  eq(on("rival"), false, "Disable mod switches it off with All games showing")
end

-- ------- a download asked for from the window finishes without it

do
  fresh()
  local real = { ModUpdate.beginFetchReleases, ModUpdate.pumpFetchReleases,
    ModUpdate.beginDownloadZip, ModUpdate.pumpDownloadZip,
    LauncherMods.installDownloadedZip }
  local asked
  ModUpdate.beginFetchReleases = function() return {} end
  ModUpdate.pumpFetchReleases = function()
    return true, { { version = "3.0.0", zip = { url = "three" } },
      { version = "2.4.0", zip = { url = "two" } } }
  end
  ModUpdate.beginDownloadZip = function(url) asked = url return {} end
  ModUpdate.pumpDownloadZip = function() return true, "x.zip" end
  LauncherMods.installDownloadedZip = function(id) mod(id) return id, "2.4.0" end
  local imp = launcher("mods")
  local entry = { id = "dep_b", github = "o/dep_b", range = "^2.0", status = "missing" }
  imp._modDepResolver = { manifest = { id = "needy" }, deps = { entry }, hasIssues = true }
  imp:_startDepPull(entry)
  imp._modDepResolver = nil
  for _ = 1, 8 do imp:_pumpDepPulls() end
  eq(asked, "two", "the release that fits the mod's range is the one fetched")
  check(LauncherMods.installedVersions().dep_b ~= nil, "it installs with the window closed")
  check(imp.modNotice ~= nil and imp.modNotice.ok, "and says so")
  ModUpdate.beginFetchReleases, ModUpdate.pumpFetchReleases, ModUpdate.beginDownloadZip,
    ModUpdate.pumpDownloadZip, LauncherMods.installDownloadedZip =
    real[1], real[2], real[3], real[4], real[5]
end

-- ------- Find Mods knows what is installed whatever MODS is showing

do
  fresh()
  mod("gold_only", ',"games":["gold"]')
  local imp = launcher("mods")
  imp.modScope = "red"
  imp:_refreshMods()
  local listed = false
  for _, m in ipairs(imp.mods) do if m.id == "gold_only" then listed = true end end
  check(not listed, "a Gold mod is filtered out of Red's list")
  eq(imp:_findInstalledMap().gold_only, "1.0.0", "but Find still knows it is installed")
end

-- ------- a repo name may hold an underscore

do
  local a = ModIndex.resolveSource("https://github.com/foo/my_index")
  local b = ModIndex.resolveSource("foo/my_index")
  check(a and a.feed:find("my_index", 1, true), "an index repo with an underscore resolves")
  check(b and b.feed == (a and a.feed), "in its short form too")
end

T.finish("launcher profiles and dependencies")
