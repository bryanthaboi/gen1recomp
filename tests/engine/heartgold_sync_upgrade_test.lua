-- #1547 / #1671: the first launcher sync after an upgrade, on devices that were
-- linked and played with a build that never refreshed a HeartGold save's time.
-- Such a save always looks unchanged to sync, so on the first start:
--   equal copies do nothing;
--   copies that differ are asked about, even if the cloud has not changed: what
--   is here may be an older backup, and nothing on the device can tell;
--   a waiting deletion does not remove a save that may hold progress.
--
-- Real SaveData, SyncState, SyncEngine and Game4:save. Two or three made-up
-- devices, each with its own disk in memory, and a small server in this file.
-- No ROM, network, account or real profile. Ordinary later saves are the
-- subject of heartgold_save_sync_test.lua.

package.path = "./?.lua;./?/init.lua;" .. package.path

local T = require("tests.harness")
local check, eq = T.check, T.eq
love = love or require("tests.love_stub")
love.thread = nil -- sync then does its work at once instead of in a thread

local Json = require("src.link.Json")
local Logger = require("src.core.Logger")
local GameVersion = require("src.core.GameVersion")
local SaveData = require("src.core.SaveData")
local SaveSerializer = require("src.core.SaveSerializer")
local SyncEngine = require("src.sync.SyncEngine")
local Game4 = require("src.core.Game4")
Logger.info, Logger.warn, Logger.error = function() end, function() end, function() end

local realTime, now = os.time, 1700000000
os.time = function(t) if t then return realTime(t) end return now end
local function wait(seconds) now = now + (seconds or 3600) end

-- Server ------------------------------------------------------------------
-- Revisions rise for the whole account. A save sent with an old revision is
-- answered 409, and a deletion leaves a dated marker until a new upload.

-- server.hook(method, path), if set, runs first and may return an error code.
local server
local function newServer() server = { saves = {}, deleted = {}, rev = 0, log = {} } end

local function answer(req)
  local path, query = req.url:gsub("^http://sync%.test", ""):match("^([^?]*)%??(.*)$")
  local function param(name)
    local v = ("&" .. query):match("&" .. name .. "=([^&]*)")
    return v and v:gsub("%%(%x%x)", function(h) return string.char(tonumber(h, 16)) end)
  end
  local refused = server.hook and server.hook(req.method, path)
  if refused then return refused, { error = "try again later" } end
  if path == "/sync/state" then
    local saves = {}
    for key, row in pairs(server.saves) do saves[key] = { rev = row.rev, meta = row.meta } end
    return 200, { saves = saves, deleted = server.deleted }
  end
  if path ~= "/sync/save" then return 404, { error = "unknown" } end
  if req.method == "PUT" then
    local body = Json.decode(req.body)
    local key = body.version .. "/" .. body.meta.playthroughId
    server.log[#server.log + 1] = "PUT " .. key
    local old = server.saves[key]
    if old and body.baseRev ~= old.rev and not body.force then
      return 409, { error = "conflict", rev = old.rev, meta = old.meta }
    end
    server.rev = server.rev + 1
    server.saves[key] = { rev = server.rev, meta = body.meta, blob = body.blob }
    server.deleted[key] = nil
    return 200, { ok = true, rev = server.rev }
  end
  local key = param("version") .. "/" .. param("id")
  server.log[#server.log + 1] = req.method .. " " .. key
  if req.method == "DELETE" then
    server.saves[key], server.rev = nil, server.rev + 1
    server.deleted[key] = { rev = server.rev, deletedAt = now, device = "another device" }
    return 200, { ok = true }
  end
  local row = server.saves[key]
  if not row then return 404, { error = "no such save" } end
  return 200, { rev = row.rev, meta = row.meta, blob = row.blob }
end

-- The slot's own file, that and its backup, and every file of the slot.
local SLOT_FILE = "^saves/heartgold/slot1%.lua$"
local FILE_AND_BACKUP = "^saves/heartgold/slot1%.lua[.bak]*$"
local SLOT_FILES = "^saves/heartgold/slot1%.lua"

local transport = { replies = {} }
function transport:begin(req)
  if self.offline then return nil end
  local code, data = answer(req)
  self.replies[#self.replies + 1] = { status = "ok", code = code, body = Json.encode(data) }
  return #self.replies
end
function transport:poll(handle) return self.replies[handle] end
function transport:release() end

-- Devices -----------------------------------------------------------------

local function newDevice(name) return { name = name, files = {} } end

-- Makes this the running device, as a fresh process: nothing cached.
-- device.deny(path, n) refuses the n-th write. Paths that match
-- device.unreadable cannot be read for now, or only fail device.failures times.
local function boot(device)
  local files, writes = device.files, 0
  love.filesystem = {
    read = function(path)
      if device.unreadable and path:match(device.unreadable) and (device.failures or 1) > 0 then
        device.failures = device.failures and device.failures - 1
        return nil, "read error"
      end
      return files[path], files[path] and #files[path]
    end,
    write = function(path, body)
      writes = writes + 1
      device.writes = writes
      if device.deny and device.deny(path, writes) then return nil, "disk full" end
      files[path] = body
      return true
    end,
    remove = function(path)
      local had = files[path] ~= nil
      files[path] = nil
      return had
    end,
    createDirectory = function() return true end,
    getInfo = function(path)
      if files[path] then return { type = "file", size = #files[path] } end
      for name in pairs(files) do
        if name:sub(1, #path + 1) == path .. "/" then return { type = "directory" } end
      end
    end,
    getDirectoryItems = function(path)
      local list, seen = {}, {}
      for name in pairs(files) do
        local item = name:sub(1, #path + 1) == path .. "/" and name:sub(#path + 2):match("^[^/]+")
        if item and not seen[item] then seen[item] = true; list[#list + 1] = item end
      end
      table.sort(list)
      return list
    end,
    getSaveDirectory = function() return "/nowhere" end,
    getSource = function() return "/nowhere" end,
    isFused = function() return false end,
  }
  SaveData.invalidateOptionsCache()
  SaveData.resetSlotState()
  SyncEngine.forgetShared()
end

local function settle(engine) for _ = 1, 120 do engine:update(0.05) end end

-- What the launcher does when it opens: load what sync remembers from
-- options.lua and sync at once. steps stops it early, as if the app was killed.
local function start(device, steps)
  wait(60)
  boot(device)
  local engine = assert(SyncEngine.shared({ baseUrl = "http://sync.test", transport = transport }))
  device.engine = engine
  assert(engine.state.enabled and engine:linked(), device.name .. " is not linked")
  engine:syncNow()
  if steps then for _ = 1, steps do engine:update(0.05) end else settle(engine) end
  return engine
end

-- Answers every open question, or only the first few.
local function choose(device, choice, few)
  local engine = device.engine
  while #engine.conflicts > 0 and few ~= 0 do
    few = few and few - 1
    assert(engine:resolveConflict(engine.conflicts[1].key, choice))
    settle(engine)
  end
end

local function readSlot(version, slot)
  local source = SaveData.readSlotSource(version, slot)
  local save = source and SaveSerializer.decode(source)
  return type(save) == "table" and save or nil
end

-- The money in every readable slot, such as "222" or "222+555". Each test
-- save has its own amount, so this names the progress a device holds.
local function progress(device, version)
  boot(device)
  local list = {}
  for _, slot in ipairs(SaveData.listSlots(version or "heartgold")) do
    local save = slot.exists and readSlot(version or "heartgold", slot.id)
    if save then list[#list + 1] = save.money end
  end
  table.sort(list)
  return table.concat(list, "+")
end
local function cloud(version)
  local list = {}
  for key, row in pairs(server.saves) do
    if key:match("^[^/]+") == (version or "heartgold") then
      list[#list + 1] = SaveSerializer.decode(row.blob).money
    end
  end
  table.sort(list)
  return table.concat(list, "+")
end
local function holds(text, money) return ("+" .. text .. "+"):find("+" .. money .. "+", 1, true) ~= nil end

-- Saves -------------------------------------------------------------------

local function adventure(money)
  return {
    engine = "game4", version = "heartgold", schema = 1, name = "TESTER", trainerId = 7,
    map = 60, x = 1, z = 1, dir = "down", sprite = 0, wins = 0, money = money,
    party = { { species = 1, level = 5, moves = { 1 }, pid = 11 } }, box = {},
    inventory = {}, flags = {}, vars = {},
  }
end

-- The old build's Game4:save: SaveData.save, which leaves a time that is already there.
local function saveOld(player) assert(SaveData.save(player)) end
-- This build's own Game4:save, without a cartridge.
local function saveNew(player)
  local game = setmetatable({ player = player, world = { snapshot = function() return {} end },
    effect = function() end, notice = function() end }, { __index = Game4 })
  assert(Game4.save(game), "Game4:save failed")
end
local function play(device, money, save, slot)
  wait()
  boot(device)
  GameVersion.set("heartgold")
  slot = slot or "slot1"
  SaveData.setActiveSlot("heartgold", slot)
  local player = assert(readSlot("heartgold", slot), "nothing to continue")
  player.money = money
  save(player)
  eq(readSlot("heartgold", slot).money, money, device.name .. " saved " .. money)
end
local function newSlot(device, money)
  boot(device)
  GameVersion.set("heartgold")
  local slot = SaveData.createSlot("heartgold")
  SaveData.setActiveSlot("heartgold", slot)
  saveOld(adventure(money))
  return slot
end

local function playRed(device, money)
  wait()
  boot(device)
  GameVersion.set("red")
  local save = readSlot("red", "slot1")
  if not save then
    SaveData.setActiveSlot("red", SaveData.createSlot("red"))
    save = SaveData.newGame()
    save.version = "red"
  end
  save.money = money
  save.meta = SaveData.buildMeta({}, save.meta) -- as Game:writeSave
  assert(SaveData.save(save))
end

local function link(device)
  boot(device)
  local options = SaveData.loadOptions()
  options.saveSync = { enabled = true, account = "test-account", deviceToken = "token-" .. device.name,
    deviceId = device.name, deviceLabel = device.name, lastSyncAt = 0, revs = {}, stamps = {},
    pendingConflicts = {}, pendingDeletes = {} }
  SaveData.saveOptions(options)
end

-- Leaves what sync remembers as the old build wrote it: only its own fields,
-- and for each save the time the file still has.
local OLD_FIELDS = { "enabled", "account", "deviceToken", "deviceId", "deviceLabel", "displayName",
  "code1", "code2", "lastSyncAt", "boxRev", "boxFingerprint", "pendingConflicts", "pendingDeletes" }
local function asOldBuild(device)
  boot(device)
  local options = SaveData.loadOptions()
  local state, old = options.saveSync, { revs = {}, stamps = {} }
  for _, field in ipairs(OLD_FIELDS) do old[field] = state[field] end
  for _, entry in ipairs(SyncEngine.defaultSaves().list()) do
    local key = entry.version .. "/" .. entry.playthroughId
    if server.saves[key] then
      old.revs[key], old.stamps[key] = server.saves[key].rev, entry.meta.savedAt
    end
  end
  options = SaveData.loadOptions()
  options.saveSync = old
  SaveData.saveOptions(options)
end
-- Changes what sync remembers on a device, on its disk.
local function remember(device, change)
  boot(device)
  local options = SaveData.loadOptions()
  change(options.saveSync)
  SaveData.saveOptions(options)
end
local function remembered(device)
  boot(device)
  return SaveData.loadOptions().saveSync
end

-- A and B, linked and equal under the old build. 111 is in the cloud.
local function pair(slots)
  newServer()
  local a, b = newDevice("A"), newDevice("B")
  link(a)
  link(b)
  for i = 1, slots or 1 do newSlot(a, i == 1 and 111 or 110 + i) end
  playRed(a, 10)
  start(a)
  start(b)
  asOldBuild(a)
  asOldBuild(b)
  return a, b
end
local function keyOf(device, slot)
  boot(device)
  return SyncEngine.defaultSaves().keyForSlot("heartgold", slot or "slot1")
end
-- Deletes a slot as the launcher does. The deletion is sent by the next sync.
local function delete(device, slot)
  local key = keyOf(device, slot)
  boot(device)
  local engine = SyncEngine.shared({ baseUrl = "http://sync.test", transport = transport })
  assert(SaveData.deleteSlot("heartgold", slot or "slot1"))
  engine:noteSaveDeleted(key)
end
-- The same, deleted and already sent by the old build.
local function deleteOld(device, slot)
  local key = keyOf(device, slot)
  boot(device)
  assert(SaveData.deleteSlot("heartgold", slot or "slot1"))
  remember(device, function(state) state.revs[key], state.stamps[key] = nil, nil end)
  server.saves[key], server.rev = nil, server.rev + 1
  server.deleted[key] = { rev = server.rev, deletedAt = now, device = device.name }
end
-- The slot that holds this much money. Downloads arrive in any order.
local function slotWith(device, money)
  boot(device)
  for _, slot in ipairs(SaveData.listSlots("heartgold")) do
    local save = readSlot("heartgold", slot.id)
    if save and save.money == money then return slot.id end
  end
  error(device.name .. " has no save with " .. money)
end

-- Tests -------------------------------------------------------------------

do -- The setup itself.
  local a, b = pair()
  eq(progress(a) .. "/" .. progress(b) .. "/" .. cloud(), "111/111/111", "both devices and the cloud start equal")
  play(a, 222, saveOld)
  boot(a)
  eq(readSlot("heartgold", "slot1").meta.savedAt, SaveData.loadOptions().saveSync.stamps[keyOf(a)],
    "the old build's second save has the time sync remembers")
end

do -- Another device deleted its copy. This one had played on before the upgrade.
  local a, b = pair()
  play(a, 222, saveOld)
  wait()
  deleteOld(b)
  start(b)
  eq(progress(b) .. "/" .. cloud(), "/", "the deletion is waiting for A")
  start(a)
  eq(progress(a), "222", "a waiting deletion does not remove unsent progress")
  eq(cloud(), "222", "and that progress is sent")
  start(b)
  eq(progress(b), "222", "so the other device has it as well")
end

-- The same, but A has not played: the deletion may come back, once. Either the
-- old build sent it, or this one did, offline, before its own first sync.
for _, remove in ipairs({ deleteOld, delete }) do
  local a, b = pair()
  wait()
  remove(b)
  start(b)
  start(a)
  local kept = progress(a)
  check(kept == "111" or kept == "", "a copy without new progress is kept or removed whole")
  if kept == "111" then
    wait()
    delete(a)
    start(a)
    start(b)
    start(a)
    eq(progress(a) .. "/" .. progress(b) .. "/" .. cloud(), "//", "deleting it again is final")
  end
end

-- A deletion the old build noted but never sent. The player asked for it, so it
-- still goes out, and B still keeps what it has played since.
for _, played in ipairs({ false, true }) do
  local a, b = pair()
  local key = keyOf(a)
  if played then play(b, 555, saveOld) end
  wait()
  boot(a)
  assert(SaveData.deleteSlot("heartgold", "slot1"))
  remember(a, function(state)
    state.pendingDeletes[key] = { rev = state.revs[key], deletedAt = now }
    state.revs[key], state.stamps[key] = nil, nil
  end)
  start(a)
  eq(progress(a) .. "/" .. cloud(), "/", "a deletion left waiting by the old build is sent")
  start(b)
  start(a)
  if played then
    eq(progress(b) .. "/" .. cloud(), "555/555", "and does not remove what the other device played")
  else
    check(progress(b) == cloud(), "and the other device and the cloud agree")
  end
end

do -- Only this device played on. The cloud still has what it last sent.
  local a, b = pair()
  play(a, 222, saveOld)
  start(a)
  eq(progress(a) .. "/" .. cloud(), "222/111", "nothing is replaced before the answer")
  eq(#a.engine.conflicts, 1, "progress made here is asked about on the first start")
  choose(a, "local")
  eq(progress(a) .. "/" .. cloud(), "222/222", "and reaches the cloud before the next save")
  start(a)
  eq(#a.engine.conflicts, 0, "it is asked about once")
  start(b) -- its own time can't be trusted either, so it may ask, once
  check(progress(b) == "222" or #b.engine.conflicts == 1, "the other device receives it or asks")
  if #b.engine.conflicts > 0 then choose(b, "remote") end
  eq(progress(b) .. "/" .. cloud(), "222/222", "and then has it")
  play(a, 333, saveNew)
  start(a)
  start(b)
  eq(progress(b) .. "/" .. cloud() .. "/" .. #b.engine.conflicts, "333/333/0",
    "the next save arrives without a question")
end

-- 222 went up under the old build. A's own file is then lost or cut short, so
-- what A reads is its backup, 111. That is not later progress, although the
-- cloud has not changed: 222 may exist nowhere else.
for _, case in ipairs({
  { "file missing", function(files, path) files[path] = nil end },
  { "file cut short", function(files, path) files[path] = files[path]:sub(1, 40) end },
  { "file empty", function(files, path) files[path] = "" end },
  { "backup already put back as the file", function(files, path) files[path] = files[path .. ".bak"] end },
  { "only an old unfinished write left", function(files, path)
    files[path .. ".tmp"], files[path], files[path .. ".bak"] = files[path .. ".bak"], nil, nil
  end },
}) do
  for _, answer in ipairs({ "remote", "both", "local" }) do
    local a = pair()
    local key, path = keyOf(a), "saves/heartgold/slot1.lua"
    play(a, 222, saveOld)
    server.rev = server.rev + 1
    server.saves[key] = { rev = server.rev, meta = server.saves[key].meta, blob = a.files[path] }
    asOldBuild(a)
    case[2](a.files, path)
    local label = case[1] .. ", " .. answer
    eq(progress(a) .. "/" .. cloud(), "111/222", label .. ": A reads its backup")
    start(a)
    check(holds(cloud(), 222), label .. ": the backup does not replace the cloud's copy")
    eq(#a.engine.conflicts, 1, label .. ": the player is asked")
    if #a.engine.conflicts > 0 then choose(a, answer) end
    start(a)
    eq(progress(a) .. "/" .. cloud(), ({ remote = "222/222", both = "111+222/111+222", ["local"] = "111/111" })[answer],
      label .. ": the answer is followed")
  end
end

do -- The unfinished write is the newest there is: 333, saved as the app was killed.
  local a = pair()
  local path = "saves/heartgold/slot1.lua"
  play(a, 222, saveOld)
  play(a, 333, saveOld)
  a.files[path .. ".tmp"], a.files[path] = a.files[path], nil
  start(a)
  check(holds(progress(a) .. "+" .. cloud(), 333), "an unfinished newer save is kept")
  if #a.engine.conflicts > 0 then choose(a, "local") end
  start(a)
  eq(progress(a) .. "/" .. cloud(), "333/333", "and can be sent")
end

-- A's file with 222 cannot be read during the first start, only its backup, 111,
-- which is also what the cloud has, or had until B deleted it. Afterwards it is
-- back, and must not count as already synced.
for _, later in ipairs({ "nothing", "newer cloud copy", "deletion", "nothing, deleted before" }) do
  local a, b = pair()
  play(a, 222, saveOld)
  if later == "nothing, deleted before" then wait(); deleteOld(b) end
  a.unreadable = SLOT_FILE
  start(a)
  a.unreadable = nil
  check(a.files["saves/heartgold/slot1.lua"] and progress(a) == "222",
    "a file that could not be read at first is left alone (then " .. later .. ")")
  start(b)
  if later == "newer cloud copy" then play(b, 555, saveNew) end
  if later == "deletion" then wait(); delete(b) end
  start(b)
  start(a)
  eq(progress(a), "222", "and its progress stays once it can be read (then " .. later .. ")")
  if later == "newer cloud copy" then eq(cloud(), "555", "and so does the newer cloud copy") end
  if later ~= "deletion" then eq(#a.engine.conflicts, 1, "and the player is asked (then " .. later .. ")") end
  if #a.engine.conflicts > 0 then choose(a, "local") end
  eq(cloud(), "222", "and it reaches the cloud (then " .. later .. ")")
  start(a)
  eq(progress(a) .. "/" .. #a.engine.conflicts, "222/0", "and stays, settled (then " .. later .. ")")
end

-- The same once times can be trusted: 222 was synced by this build, and then only
-- the backup, 111, can be read for a while, or for good.
for _, gone in ipairs({ false, true }) do
  local a = pair()
  start(a)
  play(a, 222, saveNew)
  start(a)
  local path = "saves/heartgold/slot1.lua"
  if gone then a.files[path] = nil else a.unreadable = SLOT_FILE end
  local label = gone and "file lost after the upgrade" or "file not readable after the upgrade"
  start(a)
  a.unreadable = nil
  eq(cloud(), "222", label .. ": its backup does not replace the cloud's copy")
  start(a)
  if #a.engine.conflicts > 0 then choose(a, "remote") end
  eq(progress(a) .. "/" .. cloud(), "222/222", label .. ": 222 is here again")
end

-- And with 333 saved but not sent. Its backup, 222, is what was last synced, so
-- it looks unchanged, but what another device did must not cost A its 333.
for _, meanwhile in ipairs({ "deletion", "newer cloud copy" }) do
  local a, b = pair()
  start(a)
  play(a, 222, saveNew)
  start(a)
  start(b)
  if #b.engine.conflicts > 0 then choose(b, "remote") end
  play(a, 333, saveNew)
  if meanwhile == "deletion" then wait(); delete(b) else play(b, 555, saveNew) end
  start(b)
  eq(cloud(), meanwhile == "deletion" and "" or "555", "B is ahead (" .. meanwhile .. ")")
  a.unreadable = SLOT_FILE
  start(a)
  a.unreadable = nil
  eq(progress(a), "333", "progress that could not be read is not removed (" .. meanwhile .. ")")
  start(a)
  check(holds(progress(a), 333), "nor on the next start (" .. meanwhile .. ")")
end

do -- Back to the old build for a while, then this one again.
  local a, b = pair()
  start(a)
  start(b)
  play(a, 222, saveNew)
  start(a)
  asOldBuild(a)
  play(a, 333, saveOld)
  start(a)
  eq(progress(a) .. "/" .. #a.engine.conflicts, "333/1",
    "progress from a second spell on the old build is asked about too")
  choose(a, "local")
  eq(progress(a) .. "/" .. cloud(), "333/333", "progress from a second spell on the old build is sent too")
end

-- Both played on under the old build, and B's copy is in the cloud.
local function diverged()
  local a, b = pair()
  play(a, 222, saveOld)
  play(b, 555, saveOld)
  start(b)
  if #b.engine.conflicts > 0 then choose(b, "local") end
  play(b, 555, saveNew)
  start(b)
  eq(progress(b) .. "/" .. cloud(), "555/555", "B's progress is in the cloud")
  return a, b
end

do -- The player is asked, and may close the app without answering.
  local a = diverged()
  for round = 1, 3 do
    start(a)
    eq(progress(a), "222", "start " .. round .. ": nothing is replaced before the answer")
    eq(cloud(), "555", "start " .. round .. ": on either side")
    start(a)
    eq(#a.engine.conflicts, 1, "start " .. round .. ": the player is asked")
    if round == 2 then a.engine:cancel(); settle(a.engine) end
  end
end

-- The other device sends its copy after A has read the cloud's state, just
-- before A fetches the save to compare.
do
  local a, b = pair()
  local key = keyOf(a)
  play(a, 222, saveOld)
  play(b, 555, saveOld)
  local blob = b.files[("saves/heartgold/%s.lua"):format(slotWith(b, 555))]
  server.hook = function(method, path)
    if path == "/sync/save" and method == "GET" then
      server.hook, server.rev = nil, server.rev + 1
      server.saves[key] = { rev = server.rev, meta = server.saves[key].meta, blob = blob }
    end
  end
  start(a)
  check(server.hook == nil, "A fetches the save to compare")
  server.hook = nil
  eq(progress(a) .. "/" .. cloud() .. "/" .. #a.engine.conflicts, "222/555/1", "a late change is asked about")
  choose(a, "both")
  start(a)
  eq(progress(a) .. "/" .. cloud(), "222+555/222+555", "and both can be kept")
end

-- B plays on and uploads 666 while A's question about 555 is still open. The
-- answer was about 555, so 666 is asked about before anything takes its place.
for _, answer in ipairs({ "local", "both" }) do
  local a, b = diverged()
  start(a)
  local open = a.engine
  play(b, 666, saveNew)
  start(b)
  eq(cloud(), "666", "B uploads while A's question is open")
  boot(a)
  a.engine = open
  choose(a, answer, 1)
  check(holds(cloud() .. "+" .. progress(a), 666),
    "a late \"" .. answer .. "\" does not lose a copy nobody was asked about")
  check(holds(progress(a), 222), "and A keeps its own")
  start(a)
  if #a.engine.conflicts > 0 then choose(a, "both") end
  start(a)
  check(holds(progress(a), 222) and holds(progress(a), 666) and holds(cloud(), 222) and holds(cloud(), 666),
    "and both can still be kept (" .. progress(a) .. "/" .. cloud() .. ")")
end

do -- A answers "remote", then plays and saves 999 while 555 is on its way.
  local a = diverged()
  start(a)
  local path = "saves/heartgold/slot1.lua"
  local later = assert(SaveSerializer.decode(a.files[path]))
  later.money, later.meta.savedAt = 999, now
  server.hook = function(method, where)
    if where == "/sync/save" and method == "GET" then
      server.hook, a.files[path] = nil, SaveSerializer.encode(later)
    end
  end
  choose(a, "remote", 1)
  server.hook = nil
  eq(progress(a) .. "/" .. cloud(), "999/555", "a save made during the download is not replaced")
  start(a)
  eq(#a.engine.conflicts, 1, "but asked about")
end

do -- The server fails. Nothing is decided without the other copy.
  for _, case in ipairs({ { "GET", 500 }, { "GET", 404 } }) do
    local a = pair()
    play(a, 222, saveOld)
    local label = case[1] .. " " .. case[2]
    server.hook = function(method, path)
      if path == "/sync/save" and method == case[1] then return case[2] end
    end
    start(a)
    server.hook = nil
    eq(progress(a) .. "/" .. cloud(), "222/111", label .. ": both copies stay")
    start(a)
    if #a.engine.conflicts > 0 then choose(a, "local") end
    eq(progress(a) .. "/" .. cloud(), "222/222", label .. ": the next start sends it")
  end
end

do -- A question the old build left open is asked again, once.
  local a = diverged()
  local key = keyOf(a)
  remember(a, function(state)
    state.pendingConflicts = { { key = key, version = "heartgold", playthroughId = key:match("/(.+)$") } }
  end)
  start(a)
  eq(#a.engine.conflicts, 1, "a question left open is asked again")
  choose(a, "local")
  start(a)
  eq(#a.engine.conflicts .. "/" .. progress(a) .. "/" .. cloud(), "0/222/222", "and its answer settles it")
end

do -- Each answer does what it says.
  local a, b = diverged()
  start(a)
  if #a.engine.conflicts == 1 then choose(a, "both") end
  eq(progress(a), "222+555", "keep both: this device has both")
  start(a)
  eq(#a.engine.conflicts, 0, "keep both: not asked again")
  eq(cloud(), "222+555", "keep both: so has the cloud")
  start(b)
  eq(progress(b), "222+555", "keep both: and the other device")

  a, b = diverged()
  start(a)
  if #a.engine.conflicts == 1 then choose(a, "local") end
  eq(progress(a) .. "/" .. cloud(), "222/222", "keep this device's: sent")

  a, b = diverged()
  start(a)
  if #a.engine.conflicts == 1 then choose(a, "remote") end
  eq(progress(a) .. "/" .. cloud(), "555/555", "keep the other's: received")
  play(a, 666, saveNew)
  start(a)
  start(b)
  eq(#a.engine.conflicts + #b.engine.conflicts, 0, "later play asks nothing")
  eq(progress(b) .. "/" .. cloud(), "666/666", "later play reaches the other device")
end

do -- Nobody played. No question, and the check is made once.
  local a, b = pair()
  local stamp = server.rev
  start(a)
  start(b)
  eq(#a.engine.conflicts + #b.engine.conflicts, 0, "equal copies ask nothing")
  eq(progress(a) .. "/" .. progress(b) .. "/" .. cloud(), "111/111/111", "equal copies stay")
  eq(server.rev, stamp, "equal copies are not sent again")
  server.log = {}
  start(a)
  start(b)
  eq(table.concat(server.log, " "), "", "the next start sends and fetches no save")
  -- A deletion after the upgrade is an ordinary one.
  wait()
  delete(b)
  start(b)
  start(a)
  eq(progress(a), "", "a deletion after the upgrade reaches the other device")
  a, b = pair()
  start(a)
  start(b)
  wait()
  delete(b)
  start(b)
  play(a, 222, saveNew)
  start(a)
  eq(progress(a) .. "/" .. cloud(), "222/222", "unless it was played after the deletion")
end

do -- Several slots on A: 1 played on both, 2 equal, 3 deleted on B but played on A,
  -- 4 never sent. B has a new one that A lacks.
  local a, b = pair(3)
  play(a, 222, saveOld, "slot1")
  play(a, 333, saveOld, "slot3")
  play(b, 555, saveOld, slotWith(b, 111))
  start(b)
  if #b.engine.conflicts > 0 then choose(b, "local") end
  start(b)
  eq(progress(b), "112+113+555", "B before the deletion")
  wait()
  delete(b, slotWith(b, 113))
  newSlot(b, 777)
  start(b)
  eq(cloud(), "112+555+777", "the cloud before A's first start")
  newSlot(a, 444)
  boot(a)
  SaveData.createSlot("heartgold") -- and one with nothing in it
  start(a)
  eq(#a.engine.conflicts, 1, "only the slot that differs is asked about")
  if a.engine.conflicts[1] then eq(a.engine.conflicts[1].key, keyOf(a, "slot1"), "and it is the right one") end
  eq(progress(a), "112+222+333+444+777", "every slot is kept and the new one arrives")
  start(a)
  if #a.engine.conflicts > 0 then choose(a, "both") end
  eq(progress(a), "112+222+333+444+555+777", "keep both adds one slot")
  start(a)
  eq(#a.engine.conflicts, 0, "and settles it")
  eq(cloud(), "112+222+333+444+555+777", "with all six in the cloud")
end

do -- Red, with the same devices: what it remembers stays, and nothing is asked.
  local a, b = pair()
  remember(a, function(state)
    for i, name in ipairs({ "gold", "emerald", "cart:test" }) do
      state.revs[name .. "/elsewhere"], state.stamps[name .. "/elsewhere"] = 70 + i, 1600000000 + i
    end
  end)
  local before = remembered(a)
  local key
  for k in pairs(server.saves) do if k:match("^red/") then key = k end end
  server.log = {}
  start(a)
  check(not table.concat(server.log, " "):find("red/", 1, true), "Red: an equal copy is neither sent nor fetched")
  local after = remembered(a)
  for k, rev in pairs(before.revs) do
    if not k:match("^heartgold/") then
      eq(after.revs[k], rev, k:match("^[^/]+") .. ": the revision is kept")
      eq(after.stamps[k], before.stamps[k], k:match("^[^/]+") .. ": so is the time")
    end
  end
  eq(after.deviceToken .. after.account, before.deviceToken .. before.account, "the device stays linked")
  a, b = pair()
  playRed(b, 20)
  start(b)
  start(a)
  eq(progress(a, "red") .. "/" .. #a.engine.conflicts, "20/0", "Red: newer progress arrives without a question")
  a, b = pair()
  playRed(a, 30)
  playRed(b, 40)
  start(b)
  start(a)
  eq(progress(a, "red") .. "/" .. #a.engine.conflicts, "30/1", "Red: two changed copies are asked about")
  a, b = pair()
  for k, row in pairs(server.saves) do
    if k:match("^red/") then
      server.rev = server.rev + 1
      server.saves[k], server.deleted[k] = nil, { rev = server.rev, deletedAt = now + 1, device = "B" }
    end
  end
  start(a)
  eq(progress(a, "red"), "", "Red: a deletion is followed")
end

-- Interruptions -----------------------------------------------------------
-- A holds 222. In the cloud is B's 555, or the 111 A last sent, or nothing since
-- B deleted its copy. Whatever stops A's first start, 222 must stay readable on A until the player decides.

local function onlyHere()
  local a = pair()
  play(a, 222, saveOld)
  return a
end
local function deletedElsewhere()
  local a, b = pair()
  play(a, 222, saveOld)
  wait()
  deleteOld(b)
  start(b)
  return a, b
end
local function copyOf(value)
  if type(value) ~= "table" then return value end
  local out = {}
  for k, v in pairs(value) do out[k] = copyOf(v) end
  return out
end
-- Runs one attempt on a copy of the device and the server.
local function attempt(device, state, run)
  server = copyOf(state)
  local a = { name = device.name, files = copyOf(device.files) }
  run(a)
  a.deny, transport.offline = nil, nil
  return a
end

for _, case in ipairs({ { "both played", diverged }, { "only this one played", onlyHere },
    { "deleted elsewhere", deletedElsewhere } }) do
  local name = case[1]
  local device = case[2]()
  local state = copyOf(server)
  local lost, silent, tries = {}, {}, 0
  local function try(label, run)
    tries = tries + 1
    local a = attempt(device, state, run)
    if not holds(progress(a), 222) then lost[#lost + 1] = label .. " at once" end
    start(a)
    if not holds(progress(a), 222) then lost[#lost + 1] = label .. " on the next start" end
    local asked = #a.engine.conflicts
    if name ~= "deleted elsewhere" then
      if asked ~= 1 then silent[#silent + 1] = label end
    elseif asked ~= 0 or cloud() ~= "222" then
      silent[#silent + 1] = label .. " (" .. asked .. " questions, cloud " .. cloud() .. ")"
    end
  end
  for steps = 0, 8 do try("stopped after " .. steps .. " steps", function(a) start(a, steps) end) end
  try("no network", function(a) transport.offline = true; start(a) end)
  try("options cannot be written", function(a)
    a.deny = function(path) return path:find("options", 1, true) ~= nil end
    start(a)
  end)
  try("nothing can be written", function(a) a.deny = function() return true end; start(a) end)
  local probe = attempt(device, state, function(a) start(a) end)
  for n = 1, (probe.writes or 0) + 1 do
    try("write " .. n .. " refused", function(a) a.deny = function(_, i) return i == n end; start(a) end)
    try("disk full from write " .. n, function(a) a.deny = function(_, i) return i >= n end; start(a) end)
  end
  eq(table.concat(lost, ", "), "", name .. ": no interruption loses this device's progress (" .. tries .. " tries)")
  eq(table.concat(silent, ", "), "", name .. ": the next start still "
    .. (name == "deleted elsewhere" and "sends it without a question" or "asks"))
end

-- Neither the file nor its backup can be read, or there is no backup. That isn't
-- an empty slot for the cloud's copy to fill. The first few reads fail, so that
-- the file comes back before, during or after sync decides what to do, or all do.
for n = 0, 3 do
  local trusted, backup = n % 2 == 1, n > 1
  local device, b = pair()
  if trusted then start(device); start(b) end
  play(device, 222, trusted and saveNew or saveOld)
  play(b, 555, saveNew)
  start(b)
  if #b.engine.conflicts > 0 then choose(b, "local") end
  eq(cloud(), "555", "B is ahead of a slot that can't be read")
  local state, lost = copyOf(server), {}
  if not backup then device.files["saves/heartgold/slot1.lua.bak"] = nil end
  for failures = 0, 16 do
    if failures == 16 then failures = 1000 end
    local a = attempt(device, state, function(a)
      a.unreadable, a.failures = backup and FILE_AND_BACKUP or SLOT_FILE, failures
      start(a)
      a.unreadable, a.failures = nil, nil
    end)
    local first = progress(a)
    start(a)
    if not holds(first, 222) or not holds(progress(a), 222) or #a.engine.conflicts ~= 1 or cloud() ~= "555" then
      lost[#lost + 1] = ("%d (%s, then %s, cloud %s)"):format(failures, first, progress(a), cloud())
    end
  end
  eq(table.concat(lost, ", "), "", (trusted and "after the upgrade" or "first start") .. (backup and ", " or ", no ")
    .. "backup: failed reads never cost this device's progress or the question")
end

do -- Really nothing there: the cloud's copy comes in, into the same slot or a new one.
  for _, trusted in ipairs({ false, true }) do
    local label = trusted and " (after the upgrade)" or " (first start)"
    local a = pair()
    if trusted then start(a) end
    for path in pairs(copyOf(a.files)) do
      if path:match(SLOT_FILES) then a.files[path] = nil end
    end
    eq(progress(a), "", "the slot is listed, its files are gone" .. label)
    start(a)
    eq(progress(a) .. "/" .. cloud() .. "/" .. #a.engine.conflicts, "111/111/0", "an empty slot is filled" .. label)
    start(a)
    eq(progress(a) .. "/" .. #a.engine.conflicts, "111/0", "once" .. label)
  end
  pair()
  local new = newDevice("C")
  link(new)
  start(new)
  eq(progress(new) .. "/" .. progress(new, "red"), "111/10", "a new device receives every save")
end

do -- The answers, interrupted. What an answer keeps must be in A's list or in the cloud.
  local device = diverged()
  local state = copyOf(server)
  local lost, unfinished, tries = {}, {}, 0
  local function try(choice, label, spoil, steps)
    tries = tries + 1
    local a = attempt(device, state, function(a)
      start(a)
      if #a.engine.conflicts == 0 then return end
      spoil(a)
      a.engine:resolveConflict(a.engine.conflicts[1].key, choice)
      if steps then for _ = 1, steps do a.engine:update(0.05) end else settle(a.engine) end
    end)
    local function look(at)
      local here, there = progress(a), cloud()
      local mine = holds(here, 222) or holds(there, 222)
      local theirs = holds(here, 555) or holds(there, 555)
      if choice ~= "remote" and not mine or choice ~= "local" and not theirs then
        lost[#lost + 1] = choice .. ", " .. label .. at .. " (here " .. here .. ", cloud " .. there .. ")"
      end
      if here == "" then lost[#lost + 1] = choice .. ", " .. label .. at .. ": no readable save here" end
    end
    look("")
    start(a)
    look(", next start")
    if choice == "both" then
      if #a.engine.conflicts > 0 then choose(a, "both") end
      start(a)
      look(", second try")
      local here, there = progress(a), cloud()
      if not (holds(here, 222) and holds(here, 555) and holds(there, 222) and holds(there, 555)) then
        unfinished[#unfinished + 1] = label .. " (here " .. here .. ", cloud " .. there .. ")"
      end
    end
  end
  for _, choice in ipairs({ "both", "local", "remote" }) do
    for steps = 0, 8 do try(choice, "stopped after " .. steps .. " steps", function() end, steps) end
    try(choice, "no network", function() transport.offline = true end)
    try(choice, "options cannot be written", function(a)
      a.deny = function(path) return path:find("options", 1, true) ~= nil end
    end)
    for n = 1, 14 do
      try(choice, "write " .. n .. " refused", function(a)
        local first = a.writes or 0
        a.deny = function(_, i) return i == first + n end
      end)
      try(choice, "disk full from write " .. n, function(a)
        local first = a.writes or 0
        a.deny = function(_, i) return i >= first + n end
      end)
    end
  end
  eq(table.concat(lost, "; "), "",
    "no interrupted answer loses an adventure it promised to keep (" .. tries .. " tries)")
  eq(table.concat(unfinished, "; "), "", "after a second try, keep both has both here and in the cloud")
end

os.time = realTime
T.finish("HeartGold sync upgrade")
