-- A launcher's next settings edit may be a partial write, with no preceding
-- loadOptions. It must recover the same slot registry as the next boot.
package.path = "./?.lua;./?/init.lua;" .. package.path
love = love or require("tests.love_stub")
local T = require("tests.harness")
local SaveData = require("src.core.SaveData")

local main = SaveData.OPTIONS_FILENAME
local tmp, bak = main .. ".tmp", main .. ".bak"
local function settings(version)
  return SaveData.encode({
    lastVersion = version,
    saveSlots = { heartgold = { active = "slot2", list = { "slot1", "slot2" }, names = { slot2 = "Trip" } } },
    playthroughIds = { heartgold = { slot2 = "existing" } },
    modOptions = { example = { size = 3 } },
  })
end
local saved, older = settings("heartgold"), settings("red")
local function fixture(files)
  local fs = { faults = {}, writes = 0 }
  function fs.getInfo(name) return files[name] ~= nil and { type = "file", size = #files[name] } or nil end
  function fs.read(name)
    if name == fs.denied then return nil, "read error" end
    if name == fs.partial then return files[name]:sub(1, 7) end
    return files[name]
  end
  function fs.write(name, data)
    fs.writes = fs.writes + 1
    local fault = fs.faults[name]
    if fault == "fail" then return false, "full" end
    files[name] = fault == "short" and data:sub(1, 7) or data
    return true
  end
  function fs.remove(name) files[name] = nil return true end
  return fs
end

do
  local files = { [main] = saved, [bak] = older }
  local fs = fixture(files)
  fs.partial = main
  T.eq(SaveData.loadOptions(fs).lastVersion, "red", "incomplete read permits display fallback")
  T.eq(SaveData.saveOptions({ reduceMotion = true }, fs), nil, "no edits on incomplete read")
  T.eq(fs.writes, 0, "short read never promotes older backup")
  fs.partial = nil
  T.eq(SaveData.loadOptions(fs).lastVersion, "heartgold", "complete newer file can be read again")
end

local function checkRegistry(fs)
  SaveData.invalidateOptionsCache()
  local opts = SaveData.loadOptions(fs)
  local slots = opts.saveSlots and opts.saveSlots.heartgold
  T.eq(slots and slots.active, "slot2", "active slot survives restart")
  T.eq(slots and slots.names and slots.names.slot2, "Trip", "slot label survives restart")
  local ids = opts.playthroughIds and opts.playthroughIds.heartgold
  T.eq(ids and ids.slot2, "existing", "playthrough identity survives restart")
  T.eq(opts.lastVersion, "heartgold", "newest readable preference survives")
  return opts
end

-- A direct write, even if it is the first call after power loss, must fold
-- from the staged file ahead of the backup and ignore a damaged main.
for _, files in ipairs({
  { [main] = "return {", [tmp] = saved, [bak] = older },
  { [tmp] = "return {", [bak] = saved },
}) do
  local fs = fixture(files)
  T.check(SaveData.saveOptions({ modOptions = { example = { color = "blue" } } }, fs), "partial retry succeeds")
  local opts = checkRegistry(fs)
  T.eq(opts.modOptions.example.size, 3, "prior nested preference preserved")
  T.eq(opts.modOptions.example.color, "blue", "new nested preference applied")
  T.eq(files[bak], files[main], "verified main mirrored to backup")
  T.eq(files[tmp], nil, "staging cleared after verification")
end

do
  local fs = fixture({ [main] = "", [bak] = saved })
  local session = SaveData.defaultOptions()
  session.lastVersion = "yellow"
  T.check(SaveData.saveSessionOptions(session, fs), "game session settings can be flushed")
  T.eq(SaveData.loadOptions(fs).lastVersion, "heartgold", "session respects recovered launcher choices")
end

-- A reported success with a truncated stage must stop before touching main.
do
  local files = { [main] = saved, [bak] = older }
  local fs = fixture(files)
  fs.faults[tmp] = "short"
  T.eq(SaveData.saveOptions({ reduceMotion = true }, fs), nil, "short staging rejected")
  T.eq(files[main], saved, "short staging never replaces main")
  T.eq(files[bak], older, "short staging never rotates backup")
end

-- A second failed write must not destroy the first write's only valid copy.
for _, fault in ipairs({ "short", "fail" }) do
  local files = { [main] = "return {", [tmp] = saved }
  local fs = fixture(files)
  fs.faults[bak] = fault
  T.eq(SaveData.saveOptions({ reduceMotion = true }, fs), nil, "cannot secure staged copy")
  T.eq(files[tmp], saved, "prior staged bytes remain intact")
  fs.faults = {}
  checkRegistry(fs)
end

-- Interrupted main rewrite after a cached read, then another failed stage.
do
  local files = { [main] = older, [bak] = older }
  local fs = fixture(files)
  T.eq(SaveData.loadOptions(fs).lastVersion, "red", "cache primed")
  fs.faults[main] = "short"
  T.eq(SaveData.saveOptions({ lastVersion = "heartgold" }, fs), nil, "broken main detected")
  T.eq(SaveData.loadOptions(fs).lastVersion, "heartgold", "cache follows staged recovery")
  fs.faults[tmp] = "short"
  T.eq(SaveData.saveOptions({ reduceMotion = true }, fs), nil, "second failure reported")
  fs.faults = {}
  checkRegistry(fs)
end

-- Read errors are temporary. A lower priority copy can be displayed but
-- must never get promoted over a higher priority one we could not inspect.
for _, denied in ipairs({ main, tmp, bak }) do
  local files = { [denied] = saved }
  if denied ~= bak then files[bak] = older end
  local fs = fixture(files)
  fs.denied = denied
  SaveData.loadOptions(fs)
  T.eq(SaveData.saveOptions({ reduceMotion = true }, fs), nil, "write refuses unreadable " .. denied)
  T.eq(fs.writes, 0, "no promotion or rewrite on read error")
  fs.denied = nil
  T.eq(SaveData.loadOptions(fs).lastVersion, "heartgold", "transient fallback was not cached")
  checkRegistry(fs)
end

do
  local files = { [main] = saved, [bak] = saved }
  local fs = fixture(files)
  fs.faults[bak] = "short"
  T.check(SaveData.saveOptions({ reduceMotion = true }, fs), "verified main remains usable")
  T.eq(files[tmp], files[main], "retain staged copy if backup did not land")
  files[main], fs.faults = nil, {}
  T.eq(checkRegistry(fs).reduceMotion, true, "latest setting survives loss of main")
end

-- If a failed mirror left the latest revision in main and tmp, a failed
-- retry must not consume the last spare copy before a hard teardown.
for _, fault in ipairs({ "short", "fail" }) do
  local files = { [main] = older, [bak] = older }
  local fs = fixture(files)
  fs.faults[bak] = fault
  T.check(SaveData.saveOptions({ lastVersion = "heartgold" }, fs), "new main verified")
  fs.faults = { [tmp] = "short" }
  T.eq(SaveData.saveOptions({ reduceMotion = true }, fs), nil, "later stage fails")
  fs.faults, files[main] = {}, nil
  checkRegistry(fs)
end

-- Recover from temporary storage failure while the launcher is open, but
-- don't turn a per-frame options lookup into a per-frame disk rewrite.
do
  local timer, now = love.timer, 500
  love.timer = { getTime = function() return now end }
  for _, source in ipairs({ tmp, bak }) do
    local files = { [source] = saved }
    local fs = fixture(files)
    fs.faults[main] = "short"
    local shown = SaveData.loadOptions(fs)
    T.eq(shown.lastVersion, "heartgold", "fallback displayed immediately")
    shown.lastVersion = "yellow"
    for _ = 1, 120 do SaveData.loadOptions(fs) end
    T.eq(fs.writes, 1, "frame polling does not write again")
    now = now + 29
    SaveData.loadOptions(fs)
    T.eq(fs.writes, 1, "no early repair attempt")
    now = now + 1
    T.eq(SaveData.loadOptions(fs).lastVersion, "heartgold", "another failed repair keeps fallback")
    T.eq(fs.writes, 2, "one repair attempt after the delay")
    fs.faults[main] = nil
    now = now + 60
    SaveData.loadOptions(fs)
    T.eq(files[main], saved, "restored main matches the original recovered bytes")
    now = now + 60
    SaveData.loadOptions(fs)
    T.eq(fs.writes, 3, "successful repair cancels further retries")
  end
  local files = { [bak] = older }
  local fs = fixture(files)
  fs.faults[main] = "fail"
  SaveData.loadOptions(fs)
  fs.faults[main], files[main] = nil, saved
  now = now + 60
  T.eq(SaveData.loadOptions(fs).lastVersion, "heartgold", "a newer main wins on retry")
  T.eq(fs.writes, 1, "a repaired file is never overwritten by the cached fallback")
  local blocked = fixture({ [bak] = older })
  blocked.faults[main] = "short"
  SaveData.loadOptions(blocked)
  blocked.denied, blocked.faults[main] = main, nil
  now = now + 60
  SaveData.loadOptions(blocked)
  T.eq(blocked.writes, 1, "retry never overwrites an unreadable main")
  blocked.denied = nil
  SaveData.loadOptions(blocked)
  T.eq(blocked.writes, 2, "readable storage recovers without cache invalidation")
  love.timer = timer
end

-- An old save can contain a complete settings table. It seeds a new install
-- once, but it cannot take precedence over a recoverable launcher registry.
do
  local GameVersion = require("src.core.GameVersion")
  local realFS, previous = love.filesystem, GameVersion.get()
  GameVersion.set("red")
  local embedded = SaveData.defaultOptions()
  embedded.lastVersion = "yellow"
  for _, name in ipairs({ tmp, bak }) do
    local fs = fixture({ [name] = saved })
    love.filesystem = fs
    SaveData.runMigrations({ options = embedded })
    T.eq(fs.writes, 0, "legacy settings never replace " .. name)
    checkRegistry(fs)
  end
  love.filesystem = fixture({})
  SaveData.runMigrations({ options = embedded })
  T.eq(SaveData.loadOptions().lastVersion, "yellow", "no standalone options, use old settings")
  love.filesystem = realFS
  GameVersion.set(previous)
end

T.finish("options_interrupted_writes")
