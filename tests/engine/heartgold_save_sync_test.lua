-- Offline regression test for #1547 / #1584:
-- Exercises real Game4:save, Game4:openSlot (Continue), Profile, SaveData and
-- SyncEngine with a deterministic clock, isolated in-memory device disks, a
-- fake sync server and synthetic fixtures (zero ROM, zero network, zero host
-- profile touches). Covers newly created and repeated HeartGold saves
-- (pre-upgrade first-launch migration is tested separately under #1663).
--
-- Scenarios:
--   S1: Save #1 (nil playthroughId until sync) -> Sync -> Continue -> Save #2
--       -> Sync -> Save #3 -> Sync; verifies ascending savedAt, .bak keeping
--       older savedAt, stable playthroughId, rev 1->2->3, and Device B download
--       + Continue.
--   S2: Real remote deletion (SaveData.deleteSlot + noteSaveDeleted) on Device B
--       + newer local HeartGold save after Continue on Device A preserves both
--       slot1.lua and slot1.lua.bak and re-uploads newer progress.
--   S3: Both-played conflict — (3A) two real devices both Continue and save
--       after rev 1 -> flags eng.phase == "conflict", leaves local slot1
--       untouched, and resolves with "both" (keeping local + downloading slot2);
--       (3B) remote already at rev 2 + newer local save -> flags conflict and
--       never silently overwrites local progress.
--   S4: Unchanged save control — repeated sync without a new save does 0 PUTs.
--   S5: Older-engine metadata preservation (playthroughId, sessionStart,
--       cartId, cartHash, sealBroken, mods, modCount) + resilience to malformed
--       meta (meta.mods = true / 123 / "bad", nil/empty meta, bad savedAt/session).
--   S6: Failed save (disk full) preserves disk bytes & triggers 0 sync PUTs,
--       then retry succeeds & uploads; refused-slot Profile.saveApart preserves
--       refused slot1 bytes and refreshes savedAt/engine on 1st & 2nd saves.
--   S7: Red control (multi-save upload, unchanged no-op, both-played conflict,
--       remote-delete preservation).
--   S8: Delayed planned replacement (#1775) — holding in-flight replace GET or
--       state check across in-process play + Game4:save preserves local progress
--       and raises a conflict instead of silently clobbering, while an unchanged
--       delayed download applies rev 2 cleanly.
--   S9: Separate Johto editions, mismatched files and legacy save metadata.

package.path = "./?.lua;./?/init.lua;" .. package.path
_G.love = require("tests.love_stub")
_G.love.thread = nil -- run SyncEngine synchronously against fake transport

local T = require("tests.harness")
local check, eq = T.check, T.eq

local Json = require("src.link.Json")
local Version = require("src.core.Version")
local GameVersion = require("src.core.GameVersion")
local SaveData = require("src.core.SaveData")
local SaveSerializer = require("src.core.SaveSerializer")
local SyncState = require("src.sync.SyncState")
local SyncEngine = require("src.sync.SyncEngine")
local Profile = require("src.core.game4.Profile")

local realPortableFs = SaveData.portableFs

-- Stub only ROM/art/audio leaf modules required by src/core/Game4.lua;
-- real Game4, Profile, SaveData and SyncEngine all run unmodified.
local function nop() end
local function obj() return {} end
local function no() return false end
local savedLoaded = {}
local function stub(modName, val)
  if savedLoaded[modName] == nil then
    savedLoaded[modName] = package.loaded[modName] or false
  end
  package.loaded[modName] = val
end
local function makeStubWorld()
  return {
    snapshot = function(_, map) return { map = map } end,
    canStand = function(_, map) return map ~= 39 end,
    setPlayer = nop,
    resetObjects = nop,
    restore = nop,
  }
end
require("src.import.gen4.Cart").cached = function(version) return {version = version} end
stub("src.core.game4.Preferences", { apply = nop, reset = nop, scale = function() return 1 end, zoom = nop })
stub("src.core.game4.World", { new = makeStubWorld })
stub("src.core.game4.Scene", { new = function() return { lifting = no, update = nop, draw = nop } end })
stub("src.core.game4.Dialogue", { new = function() return { message = function() return "TEXT" end } end })
stub("src.core.game4.Hud", { new = function() return { font = { wrap = function(_, t) return { t } end }, draw = nop } end })
stub("src.core.game4.Font", { new = function() return { width = function() return 10 end, draw = nop, wrap = function(_, t) return { t } end } end })
stub("src.core.game4.Audio", { new = function() return { play = nop, stop = nop, pause = nop, update = nop, cry = nop, titleFade = nop, applyOptions = nop } end })
for _, n in ipairs({
  "FieldMenu", "Starter", "battle.Battle", "battle.Wild", "battle.Roster",
  "Inventory", "field.Events", "field.Follower", "field.Movement", "field.Stairs",
  "field.Threshold", "field.Rope", "field.Egg", "field.DayCare", "Identity",
  "field.Phone", "field.Sound",
}) do
  stub("src.core.game4." .. n, setmetatable({ new = obj, prepare = nop, effect = nop, ambient = nop, update = nop }, { __index = function() return nop end }))
end

local Game4 = require("src.core.Game4")

-- Deterministic fake clock so savedAt moves predictably without sleeping
local realTime = os.time
local fakeNow = 1700000000
os.time = function(t)
  if t then return realTime(t) end
  return fakeNow
end

local function makeMemFs(files)
  files = files or {}
  local fs
  fs = {
    files = files,
    denyWrite = false,
    write = function(path, body)
      if fs.denyWrite then return false, "disk full" end
      files[path] = body
      return true
    end,
    read = function(path) return files[path] end,
    remove = function(path) files[path] = nil; return true end,
    createDirectory = function() return true end,
    getInfo = function(path)
      if files[path] ~= nil then return { type = "file", size = #files[path] } end
      local prefix = path .. "/"
      for k in pairs(files) do
        if k:sub(1, #prefix) == prefix then return { type = "directory" } end
      end
      return nil
    end,
    getDirectoryItems = function(path)
      local seen, out = {}, {}
      local prefix = path .. "/"
      for k in pairs(files) do
        if k:sub(1, #prefix) == prefix then
          local child = k:sub(#prefix + 1):match("^[^/]+")
          if child and not seen[child] then seen[child] = true; out[#out + 1] = child end
        end
      end
      table.sort(out)
      return out
    end,
  }
  return fs, files
end

local function linkedState(deviceId)
  local st = SyncState.defaults()
  st.account = "aa11bb22cc33dd44"
  st.deviceToken = "tok-" .. (deviceId or "A")
  st.deviceId = deviceId or "dev-A"
  st.enabled = true
  return st
end

local function makeDevice(deviceId)
  local fs, files = makeMemFs()
  return { id = deviceId, fs = fs, files = files, state = linkedState(deviceId),
    holdState = false, holdGet = false }
end

local function useDevice(dev, version)
  _G.love.filesystem = dev.fs
  SaveData.portableFs = function() return dev.fs end
  assert(SaveData.persistenceFs() == dev.fs, "heartgold_save_sync_test must stay strictly in memory")
  SaveData.resetSlotState()
  SaveData.invalidateOptionsCache()
  if version then GameVersion.set(version) end
  return dev.fs, dev.files
end

local function newServer()
  return { saves = {}, deleted = {}, puts = 0, gets = 0, deletes = 0 }
end

local function urlParam(url, name)
  local raw = url:match("[?&]" .. name .. "=([^&]+)")
  if not raw then return nil end
  return (raw:gsub("%%(%x%x)", function(h) return string.char(tonumber(h, 16)) end))
end

local function fakeTransport(server, dev)
  local deviceId = type(dev) == "table" and dev.id or dev
  local handles = {}
  return {
    begin = function(_, req)
      local path = req.url:match("^[^?]*"):gsub("^http://sync%.test", "")
      local code, body, kind = 200, {}, "other"
      if path == "/sync/state" and req.method == "GET" then
        kind = "state"
        local s = {}
        for k, v in pairs(server.saves) do s[k] = { rev = v.rev, meta = v.meta } end
        body = { saves = s, deleted = server.deleted }
      elseif path == "/sync/save" and req.method == "PUT" then
        local payload = Json.decode(req.body)
        local id = payload.playthroughId or (payload.meta and payload.meta.playthroughId)
        local key = payload.version .. "/" .. id
        local prev = server.saves[key]
        if prev and not payload.force and payload.baseRev ~= prev.rev then
          code, body = 409, { error = "conflict", rev = prev.rev, meta = prev.meta }
        else
          server.puts = server.puts + 1
          server.deleted[key] = nil
          server.saves[key] = {
            rev = (prev and prev.rev or 0) + 1,
            meta = payload.meta,
            blob = payload.blob,
          }
          body = { ok = true, rev = server.saves[key].rev }
        end
      elseif path == "/sync/save" and req.method == "GET" then
        kind = "get"
        server.gets = server.gets + 1
        local v = urlParam(req.url, "version")
        local id = urlParam(req.url, "id") or urlParam(req.url, "playthroughId")
        local entry = v and id and server.saves[v .. "/" .. id] or nil
        if entry then
          body = { blob = entry.blob, meta = entry.meta, rev = entry.rev }
        else
          code, body = 404, { error = "not found" }
        end
      elseif path == "/sync/save" and req.method == "DELETE" then
        server.deletes = server.deletes + 1
        local v = urlParam(req.url, "version")
        local id = urlParam(req.url, "id") or urlParam(req.url, "playthroughId")
        local rev = tonumber(urlParam(req.url, "rev")) or 0
        local key = v and id and (v .. "/" .. id) or nil
        local prev = key and server.saves[key] or nil
        if key then
          local delRev = prev and prev.rev or rev
          server.saves[key] = nil
          server.deleted[key] = { rev = delRev, deletedAt = fakeNow, device = deviceId or "dev-other" }
        end
        body = { ok = true }
      else
        code, body = 404, { error = "unknown route " .. tostring(req.method) .. " " .. tostring(path) }
      end
      handles[#handles + 1] = { kind = kind, reply = { status = "ok", code = code, body = Json.encode(body) } }
      return #handles
    end,
    poll = function(_, h)
      local rec = handles[h]
      if type(dev) == "table" then
        if rec.kind == "state" and dev.holdState then return { status = "pending" } end
        if rec.kind == "get" and dev.holdGet then return { status = "pending" } end
      end
      return rec.reply
    end,
    release = nop,
  }
end

local function makeEngine(server, dev)
  SaveData.invalidateOptionsCache()
  return SyncEngine.new({
    baseUrl = "http://sync.test",
    transport = fakeTransport(server, dev),
    state = dev.state,
    saves = SyncEngine.defaultSaves(),
    persist = false,
    now = function() return fakeNow end,
  })
end

local function drainSync(eng, steps)
  for _ = 1, (steps or 80) do eng:update(0.05) end
  return eng
end

local function runSync(server, dev)
  local eng = makeEngine(server, dev)
  assert(eng:syncNow(), "SyncEngine:syncNow should start")
  return drainSync(eng)
end

local function cloudFor(server, version)
  for k, entry in pairs(server.saves) do
    if k:sub(1, #version + 1) == version .. "/" then
      return SaveSerializer.decode(entry.blob), entry.rev, entry.meta, k
    end
  end
  return nil
end

local function makeGame4Instance(player)
  local g = Game4.new()
  g.cart = {version = g.version}
  g.world = makeStubWorld()
  g.player = player
  return g
end

-- Real HeartGold Continue path via Game4:openSlot() (uses real Profile.open)
local function continueGame4(slotId)
  SaveData.resetSlotState()
  SaveData.invalidateOptionsCache()
  if slotId then assert(SaveData.setActiveSlot("heartgold", slotId)) end
  local g = makeGame4Instance(nil)
  local loaded = assert(g:openSlot(), "Game4:openSlot should open existing HeartGold save")
  g.player = loaded
  return g
end

local function freshHgPlayer(name, money)
  local p = Profile.new(0, name or "ETHAN")
  Profile.prepare(p)
  p.money = money or 3000
  p.playtime = 120
  p.canSave = true
  return p
end

-- ============================================================================
-- SCENARIO 1: HeartGold Save #1 -> Sync -> Continue -> Save #2 -> Sync ->
--   Save #3 -> Sync -> Device B downloads & Continues latest progress
-- ============================================================================
do
  fakeNow = 1700000100
  local server = newServer()
  local devA, devB = makeDevice("dev-A"), makeDevice("dev-B")
  useDevice(devA, "heartgold")
  local slot = assert(SaveData.createSlot("heartgold"))
  assert(SaveData.setActiveSlot("heartgold", slot))

  local g1 = makeGame4Instance(freshHgPlayer("ETHAN", 3000))
  eq(g1:save(), true, "S1 HG save #1 succeeds")
  local disk1 = SaveSerializer.decode(assert(devA.files["saves/heartgold/slot1.lua"]))
  eq(disk1.meta.savedAt, 1700000100, "S1 HG save #1 stamped savedAt=1700000100")
  eq(disk1.meta.engine, Version.engine, "S1 HG save #1 stamped current engine")
  eq(disk1.meta.playthroughId, nil, "S1 HG never-synced save starts with nil playthroughId")

  local eng1 = runSync(server, devA)
  eq(eng1.phase, "idle", "S1 HG sync #1 settled idle")
  eq(server.puts, 1, "S1 HG sync #1 uploaded rev 1")
  local c1, rev1, meta1, key1 = cloudFor(server, "heartgold")
  eq(rev1, 1, "S1 HG cloud at rev 1")
  eq(c1.money, 3000, "S1 HG cloud rev 1 money=3000")
  local pid1 = meta1.playthroughId
  check(type(pid1) == "string" and #pid1 == 32, "S1 HG sync #1 minted 32-hex playthroughId")

  -- 1 hour later: Continue from disk via Game4:openSlot(), earn 2 badges, save #2
  fakeNow = 1700003700
  local g2 = continueGame4()
  eq(g2.player.money, 3000, "S1 HG Continue loaded money=3000")
  g2.player.money = 55000
  Profile.giveBadge(g2.player, 0)
  Profile.giveBadge(g2.player, 1)
  g2.player.playtime = 3720
  eq(g2:save(), true, "S1 HG save #2 after Continue succeeds")

  local disk2 = SaveSerializer.decode(assert(devA.files["saves/heartgold/slot1.lua"]))
  local bak2 = SaveSerializer.decode(assert(devA.files["saves/heartgold/slot1.lua.bak"]))
  eq(disk2.money, 55000, "S1 HG save #2 persisted money=55000 locally")
  eq(disk2.meta.savedAt, 1700003700, "S1 HG save #2 refreshed meta.savedAt=1700003700")
  check(disk2.meta.savedAt > disk1.meta.savedAt, "S1 HG save #2 savedAt strictly newer than save #1")
  eq(bak2.meta.savedAt, 1700000100, "S1 HG save #2 .bak kept older savedAt=1700000100")
  eq(disk2.meta.playthroughId, pid1, "S1 HG save #2 kept identical playthroughId")
  eq(disk2.meta.engine, Version.engine, "S1 HG save #2 kept current engine")

  local eng2 = runSync(server, devA)
  eq(eng2.phase, "idle", "S1 HG sync #2 settled idle")
  eq(server.puts, 2, "S1 HG sync #2 uploaded rev 2 (did not skip as unchanged)")
  local c2, rev2, meta2, key2 = cloudFor(server, "heartgold")
  eq(key2, key1, "S1 HG save #2 updated same sync key")
  eq(rev2, 2, "S1 HG cloud advanced to rev 2")
  eq(c2.money, 55000, "S1 HG cloud rev 2 money=55000")
  eq(c2.badges, 2, "S1 HG cloud rev 2 badges=2")
  eq(meta2.savedAt, 1700003700, "S1 HG cloud rev 2 savedAt=1700003700")

  -- 30 minutes later in same continued session: save #3
  fakeNow = 1700005500
  g2.player.money = 99999
  Profile.giveBadge(g2.player, 2)
  eq(g2:save(), true, "S1 HG save #3 succeeds")
  local disk3 = SaveSerializer.decode(assert(devA.files["saves/heartgold/slot1.lua"]))
  local bak3 = SaveSerializer.decode(assert(devA.files["saves/heartgold/slot1.lua.bak"]))
  eq(disk3.meta.savedAt, 1700005500, "S1 HG save #3 refreshed meta.savedAt=1700005500")
  eq(bak3.meta.savedAt, 1700003700, "S1 HG save #3 .bak kept save #2 savedAt=1700003700")
  eq(disk3.meta.playthroughId, pid1, "S1 HG save #3 kept identical playthroughId")

  local eng3 = runSync(server, devA)
  eq(eng3.phase, "idle", "S1 HG sync #3 settled idle")
  eq(server.puts, 3, "S1 HG sync #3 uploaded rev 3")
  local c3, rev3, meta3, key3 = cloudFor(server, "heartgold")
  eq(key3, key1, "S1 HG save #3 updated same sync key")
  eq(rev3, 3, "S1 HG cloud advanced to rev 3")
  eq(c3.money, 99999, "S1 HG cloud rev 3 money=99999")
  eq(c3.badges, 3, "S1 HG cloud rev 3 badges=3")
  eq(meta3.savedAt, 1700005500, "S1 HG cloud rev 3 savedAt=1700005500")

  -- Device B links to same account, downloads rev 3, and Continues via Game4:openSlot()
  useDevice(devB, "heartgold")
  local engB = runSync(server, devB)
  eq(engB.phase, "idle", "S1 Device B sync settled idle")
  local dlBlob = devB.files["saves/heartgold/slot1.lua"]
  check(dlBlob ~= nil, "S1 Device B downloaded HeartGold save into slot1")
  local dlSave = dlBlob and SaveSerializer.decode(dlBlob)
  eq(dlSave and dlSave.money, 99999, "S1 Device B received latest money=99999 (not stale 3000)")
  eq(dlSave and dlSave.badges, 3, "S1 Device B received latest badges=3")
  eq(dlSave and dlSave.meta and dlSave.meta.playthroughId, pid1, "S1 Device B blob kept playthroughId")
  eq(SaveData.loadOptions().playthroughIds.heartgold.slot1, pid1, "S1 Device B options mapped same playthroughId")
  local gB = continueGame4()
  eq(gB.refused, nil, "S1 Device B Continue accepted downloaded save")
  eq(gB.player.money, 99999, "S1 Device B Continue loaded money=99999")
  eq(gB.player.badges, 3, "S1 Device B Continue loaded badges=3")
end

-- ============================================================================
-- SCENARIO 2: Real remote deletion on Device B + newer local HeartGold save
--   after Continue on Device A MUST preserve slot1.lua & .bak and re-upload
-- ============================================================================
do
  fakeNow = 1700010000
  local server = newServer()
  local devA, devB = makeDevice("dev-A"), makeDevice("dev-B")
  useDevice(devA, "heartgold")
  local slot = assert(SaveData.createSlot("heartgold"))
  assert(SaveData.setActiveSlot("heartgold", slot))

  local g = makeGame4Instance(freshHgPlayer("LYRA", 4000))
  eq(g:save(), true, "S2 HG initial save succeeds")
  runSync(server, devA)
  local _, _, _, key = cloudFor(server, "heartgold")
  eq(server.puts, 1, "S2 HG initial save uploaded")

  -- Device B downloads rev 1, then deletes its copy via real SaveData + SyncEngine
  useDevice(devB, "heartgold")
  runSync(server, devB)
  check(devB.files["saves/heartgold/slot1.lua"] ~= nil, "S2 Device B downloaded rev 1 before deleting")
  fakeNow = 1700010600
  local engB = makeEngine(server, devB)
  assert(SaveData.deleteSlot("heartgold", "slot1"), "S2 Device B deleted local slot1")
  eq(engB:noteSaveDeleted(key), true, "S2 Device B queued remote deletion")
  assert(engB:syncNow(), "S2 Device B sync delete started")
  drainSync(engB)
  eq(server.deletes, 1, "S2 server recorded remote deletion")
  check(server.saves[key] == nil and server.deleted[key] ~= nil, "S2 server holds tombstone for key")

  -- Device A Continues, plays on, and saves 1 hour AFTER the remote deletion (creates .bak too)
  useDevice(devA, "heartgold")
  fakeNow = 1700014200
  local gCont = continueGame4()
  gCont.player.money = 88888
  Profile.giveBadge(gCont.player, 0)
  Profile.giveBadge(gCont.player, 1)
  eq(gCont:save(), true, "S2 HG newer local save after Continue & remote delete succeeds")
  check(devA.files["saves/heartgold/slot1.lua"] ~= nil and devA.files["saves/heartgold/slot1.lua.bak"] ~= nil,
    "S2 HG both slot1.lua and slot1.lua.bak exist before sync")

  local eng = runSync(server, devA)
  eq(eng.phase, "idle", "S2 HG sync after remote delete settled idle")
  check(devA.files["saves/heartgold/slot1.lua"] ~= nil, "S2 HG slot1.lua preserved (NOT silently deleted)")
  check(devA.files["saves/heartgold/slot1.lua.bak"] ~= nil, "S2 HG slot1.lua.bak preserved (NOT silently deleted)")
  eq(server.puts, 2, "S2 HG newer local save re-uploaded to cloud")
  local cNow = cloudFor(server, "heartgold")
  eq(cNow and cNow.money, 88888, "S2 HG cloud restored with newer money=88888")
  eq(cNow and cNow.badges, 2, "S2 HG cloud restored with newer badges=2")
end

-- ============================================================================
-- SCENARIO 3: Both-played conflicts — (3A) two real devices both Continue and
--   save after rev 1, and (3B) remote already at rev 2 + newer local save
-- ============================================================================
do
  -- 3A: Two real devices both Continue and save after rev 1
  fakeNow = 1700020000
  local server = newServer()
  local devA, devB = makeDevice("dev-A"), makeDevice("dev-B")
  useDevice(devA, "heartgold")
  local slot = assert(SaveData.createSlot("heartgold"))
  assert(SaveData.setActiveSlot("heartgold", slot))

  local gA = makeGame4Instance(freshHgPlayer("GOLD", 1000))
  eq(gA:save(), true, "S3A HG Device A initial save")
  runSync(server, devA)
  local _, rev1, _, key = cloudFor(server, "heartgold")
  eq(rev1, 1, "S3A HG rev 1 uploaded")

  -- Device B downloads rev 1, Continues, plays on (+10 min), saves and uploads rev 2
  useDevice(devB, "heartgold")
  runSync(server, devB)
  fakeNow = 1700020600
  local gB = continueGame4()
  gB.player.money = 5555
  Profile.giveBadge(gB.player, 0)
  eq(gB:save(), true, "S3A HG Device B save after Continue")
  local engB = runSync(server, devB)
  eq(engB.phase, "idle", "S3A HG Device B upload settled idle")
  local cB, rev2 = cloudFor(server, "heartgold")
  eq(rev2, 2, "S3A HG Device B uploaded rev 2")
  eq(cB and cB.money, 5555, "S3A HG cloud rev 2 holds Device B money=5555")

  -- Device A independently Continues and saves newer progress at +1 hour (money=77777)
  useDevice(devA, "heartgold")
  fakeNow = 1700023600
  local gContA = continueGame4()
  gContA.player.money = 77777
  Profile.giveBadge(gContA.player, 0)
  Profile.giveBadge(gContA.player, 1)
  eq(gContA:save(), true, "S3A HG Device A local save after remote rev 2")

  local engA = runSync(server, devA)
  eq(engA.phase, "conflict", "S3A HG both-played sync asks with phase=='conflict'")
  eq(#engA.conflicts, 1, "S3A HG both-played recorded 1 conflict")
  local c = engA.conflicts[1]
  eq(c and c.key, key, "S3A HG conflict names the HeartGold sync key")
  eq(c and c.localMeta and c.localMeta.savedAt, 1700023600, "S3A HG conflict local savedAt=1700023600")
  eq(c and c.remoteMeta and c.remoteMeta.savedAt, 1700020600, "S3A HG conflict remote savedAt=1700020600")

  local afterDisk = SaveSerializer.decode(assert(devA.files["saves/heartgold/slot1.lua"]))
  eq(afterDisk.money, 77777, "S3A HG newer local money=77777 NOT silently clobbered by remote 5555")
  eq(afterDisk.meta.savedAt, 1700023600, "S3A HG local meta.savedAt preserved at 1700023600")

  -- Choosing "both" keeps Device A in slot1, saves Device B in slot2, and uploads rev 3
  if c then
    local resolved = engA:resolveConflict(key, "both")
    eq(resolved, true, "S3A HG resolveConflict('both') accepted")
    drainSync(engA)
    eq(engA.phase, "idle", "S3A HG conflict resolution settled idle")
    local s1 = SaveSerializer.decode(assert(devA.files["saves/heartgold/slot1.lua"]))
    local s2 = devA.files["saves/heartgold/slot2.lua"] and SaveSerializer.decode(devA.files["saves/heartgold/slot2.lua"])
    eq(s1.money, 77777, "S3A HG 'both' kept Device A money=77777 in slot1")
    eq(s2 and s2.money, 5555, "S3A HG 'both' kept Device B money=5555 in slot2")
    local openS1 = continueGame4("slot1")
    local openS2 = continueGame4("slot2")
    eq(openS1.player.money, 77777, "S3A HG 'both' slot1 opens via Continue with money=77777")
    eq(openS2.player.money, 5555, "S3A HG 'both' slot2 opens via Continue with money=5555")
    local c3, rev3 = cloudFor(server, "heartgold")
    eq(rev3, 3, "S3A HG 'both' uploaded rev 3")
    eq(c3 and c3.money, 77777, "S3A HG cloud rev 3 holds Device A money=77777")
  end

  -- 3B: Remote already holds rev 2 while Device C Continues and saves newer local progress
  fakeNow = 1700024000
  local server2 = newServer()
  local devC = makeDevice("dev-C")
  useDevice(devC, "heartgold")
  local slotC = assert(SaveData.createSlot("heartgold"))
  assert(SaveData.setActiveSlot("heartgold", slotC))
  local gC = makeGame4Instance(freshHgPlayer("SILVER", 1000))
  eq(gC:save(), true, "S3B HG initial save")
  runSync(server2, devC)
  local _, revC1, metaC1, keyC = cloudFor(server2, "heartgold")

  -- Another device uploads rev 2 at +10 min (money=4444)
  fakeNow = 1700024600
  local remP = freshHgPlayer("SILVER", 4444)
  remP.meta = SaveData.buildMeta({}, metaC1)
  server2.saves[keyC] = { rev = revC1 + 1, meta = remP.meta, blob = SaveSerializer.encode(remP) }

  -- Device C Continues and saves newer progress at +1 hour (money=88888)
  fakeNow = 1700027600
  local gC2 = continueGame4()
  gC2.player.money = 88888
  eq(gC2:save(), true, "S3B HG local save after remote rev 2")
  local engC = runSync(server2, devC)
  eq(engC.phase, "conflict", "S3B HG flags conflict instead of silently downloading rev 2")
  eq(#engC.conflicts, 1, "S3B HG recorded 1 conflict")
  local diskC = SaveSerializer.decode(assert(devC.files["saves/heartgold/slot1.lua"]))
  eq(diskC.money, 88888, "S3B HG newer local money=88888 NOT silently clobbered by remote 4444")
end

-- ============================================================================
-- SCENARIO 4: Unchanged save control — repeated sync without a new save does 0 PUTs
-- ============================================================================
do
  fakeNow = 1700025000
  local server = newServer()
  local dev = makeDevice("dev-Q")
  useDevice(dev, "heartgold")
  local slot = assert(SaveData.createSlot("heartgold"))
  assert(SaveData.setActiveSlot("heartgold", slot))

  local g = makeGame4Instance(freshHgPlayer("QUIET", 2500))
  eq(g:save(), true, "S4 HG save succeeds")
  runSync(server, dev)
  eq(server.puts, 1, "S4 HG first sync uploads rev 1")

  -- Advance wall clock by 2 hours with NO new Game4:save()
  fakeNow = 1700032200
  local engNoop = runSync(server, dev)
  eq(engNoop.phase, "idle", "S4 HG unchanged sync settles idle")
  eq(server.puts, 1, "S4 HG unchanged save does 0 extra uploads")
  local _, revAfter = cloudFor(server, "heartgold")
  eq(revAfter, 1, "S4 HG cloud remains at rev 1")
end

-- ============================================================================
-- SCENARIO 5: Metadata preservation & malformed meta.mods resilience
-- ============================================================================
do
  -- 5A: Older-engine save carrying identity, seal and mod metadata
  fakeNow = 1700040000
  local server = newServer()
  local dev = makeDevice("dev-OLD")
  useDevice(dev, "heartgold")
  local slot = assert(SaveData.createSlot("heartgold"))
  assert(SaveData.setActiveSlot("heartgold", slot))

  local oldPid = ("cd"):rep(16)
  local oldSave = freshHgPlayer("OLD", 2000)
  oldSave.meta = {
    format = Version.saveFormat,
    engine = "0.0.1-legacy",
    savedAt = 1699000000,
    sessionStart = 1698999000,
    playthroughId = oldPid,
    cartId = "hg-cart-1",
    cartHash = "deadbeef",
    sealBroken = true,
    mods = { { id = "example_mod", version = "1.0.0", api = 2 } },
    modCount = 1,
  }
  assert(SaveData.save(oldSave))

  runSync(server, dev)
  eq(server.puts, 1, "S5A old-save initial upload rev 1")

  fakeNow = 1700043600
  local g = continueGame4()
  g.player.money = 6000
  eq(g:save(), true, "S5A HG save after Continue from older-engine save succeeds")
  local updated = SaveSerializer.decode(assert(dev.files["saves/heartgold/slot1.lua"]))
  local bak = SaveSerializer.decode(assert(dev.files["saves/heartgold/slot1.lua.bak"]))
  eq(updated.meta.savedAt, 1700043600, "S5A savedAt refreshed from 1699000000 to 1700043600")
  eq(bak.meta.savedAt, 1699000000, "S5A .bak kept prior savedAt=1699000000")
  eq(updated.meta.engine, Version.engine, "S5A engine refreshed from 0.0.1-legacy to current")
  eq(updated.meta.playthroughId, oldPid, "S5A playthroughId preserved")
  eq(updated.meta.sessionStart, 1698999000, "S5A sessionStart preserved")
  eq(updated.meta.cartId, "hg-cart-1", "S5A cartId preserved")
  eq(updated.meta.cartHash, "deadbeef", "S5A cartHash preserved")
  eq(updated.meta.sealBroken, true, "S5A sealBroken preserved")
  eq(updated.meta.modCount, 1, "S5A existing modCount preserved")
  eq(updated.meta.mods[1] and updated.meta.mods[1].id, "example_mod", "S5A existing mods list preserved")

  runSync(server, dev)
  eq(server.puts, 2, "S5A old-save second save uploaded rev 2")
  local c2, rev2, meta2 = cloudFor(server, "heartgold")
  eq(rev2, 2, "S5A cloud advanced to rev 2")
  eq(c2 and c2.money, 6000, "S5A cloud rev 2 has money=6000")
  eq(meta2 and meta2.modCount, 1, "S5A cloud rev 2 preserved modCount=1")
  eq(c2 and c2.meta and c2.meta.cartId, "hg-cart-1", "S5A cloud rev 2 blob preserved cartId")
  eq(c2 and c2.meta and c2.meta.cartHash, "deadbeef", "S5A cloud rev 2 blob preserved cartHash")
  eq(c2 and c2.meta and c2.meta.sealBroken, true, "S5A cloud rev 2 blob preserved sealBroken")

  -- 5B: Malformed meta.mods (true, number, string), nil/empty meta, bad timestamps
  local malformedCases = {
    { label = "nil_meta", meta = false, expectPid = nil },
    { label = "empty_meta", meta = {}, expectPid = nil },
    { label = "mods_bool", meta = { mods = true, playthroughId = "pid-bool" }, expectPid = "pid-bool" },
    { label = "mods_num", meta = { mods = 123, playthroughId = "pid-num" }, expectPid = "pid-num" },
    { label = "mods_str", meta = { mods = "bad", playthroughId = "pid-str" }, expectPid = "pid-str" },
    { label = "bad_savedAt", meta = { savedAt = "bad", playthroughId = "pid-time" }, expectPid = "pid-time" },
    { label = "bad_session", meta = { sessionStart = {}, playthroughId = "pid-sess" }, expectPid = "pid-sess" },
  }
  for idx, tc in ipairs(malformedCases) do
    local d = makeDevice("dev-M" .. idx)
    useDevice(d, "heartgold")
    local sl = assert(SaveData.createSlot("heartgold"))
    assert(SaveData.setActiveSlot("heartgold", sl))
    local p = freshHgPlayer("MAL", 1000 + idx)
    p.meta = tc.meta or nil
    assert(SaveData.writeSlot("heartgold", sl, p))

    fakeNow = 1700045000 + idx * 1000
    local gm = continueGame4()
    local ran1, ok1 = pcall(gm.save, gm)
    check(ran1 and ok1 == true, "S5B " .. tc.label .. " save #1 succeeds without crash (" .. tostring(ok1) .. ")")
    local m1 = SaveSerializer.decode(assert(d.files["saves/heartgold/slot1.lua"])).meta
    check(type(m1) == "table" and type(m1.mods) == "table", "S5B " .. tc.label .. " save #1 has table meta.mods")
    eq(m1 and m1.savedAt, fakeNow, "S5B " .. tc.label .. " save #1 stamped savedAt")

    fakeNow = fakeNow + 600
    local ran2, ok2 = pcall(gm.save, gm)
    check(ran2 and ok2 == true, "S5B " .. tc.label .. " save #2 succeeds without crash (" .. tostring(ok2) .. ")")
    local m2 = SaveSerializer.decode(assert(d.files["saves/heartgold/slot1.lua"])).meta
    eq(m2 and m2.savedAt, fakeNow, "S5B " .. tc.label .. " save #2 refreshed savedAt")
    check(type(m1 and m1.savedAt) == "number" and type(m2 and m2.savedAt) == "number" and m2.savedAt > m1.savedAt,
      "S5B " .. tc.label .. " savedAt strictly advances")
    eq(m2 and m2.playthroughId, tc.expectPid, "S5B " .. tc.label .. " kept expected playthroughId")
    local reopened = continueGame4()
    eq(reopened.refused, nil, "S5B " .. tc.label .. " re-opens cleanly via Continue")
  end
end

-- ============================================================================
-- SCENARIO 6: Failed save (disk full) + retry, and refused-slot saveApart
-- ============================================================================
do
  -- 6A: Failed save preserves disk bytes, triggers 0 sync PUTs, then retry succeeds & uploads
  fakeNow = 1700050000
  local server = newServer()
  local dev = makeDevice("dev-RETRY")
  useDevice(dev, "heartgold")
  local slot = assert(SaveData.createSlot("heartgold"))
  assert(SaveData.setActiveSlot("heartgold", slot))

  local g = makeGame4Instance(freshHgPlayer("RETRY", 1500))
  eq(g:save(), true, "S6A initial save succeeds")
  runSync(server, dev)
  eq(server.puts, 1, "S6A initial save uploaded")

  fakeNow = 1700053600
  local beforeMain = dev.files["saves/heartgold/slot1.lua"]
  local beforeBak = dev.files["saves/heartgold/slot1.lua.bak"]
  dev.fs.denyWrite = true
  g.player.money = 12345
  eq(g:save(), false, "S6A disk-full Game4:save() returns false")
  dev.fs.denyWrite = false
  eq(dev.files["saves/heartgold/slot1.lua"], beforeMain, "S6A disk-full left slot1.lua byte-identical")
  eq(dev.files["saves/heartgold/slot1.lua.bak"], beforeBak, "S6A disk-full left slot1.lua.bak byte-identical")

  -- Syncing right after a failed save must NOT upload unsaved progress
  runSync(server, dev)
  eq(server.puts, 1, "S6A sync after failed save does 0 extra uploads")

  -- Retry save once disk space returns -> succeeds & uploads
  fakeNow = 1700053660
  eq(g:save(), true, "S6A retry Game4:save() succeeds once disk writable")
  local retried = SaveSerializer.decode(assert(dev.files["saves/heartgold/slot1.lua"]))
  eq(retried.money, 12345, "S6A retried save persisted money=12345")
  eq(retried.meta.savedAt, 1700053660, "S6A retried save stamped savedAt=1700053660")
  runSync(server, dev)
  eq(server.puts, 2, "S6A sync after retried save uploads rev 2")
  local cRetry = cloudFor(server, "heartgold")
  eq(cRetry and cRetry.money, 12345, "S6A cloud rev 2 holds retried money=12345")

  -- 6B: Refused slot (map 39) -> real Game4:openSlot sets refused="place" ->
  --   New Game takes Profile.saveApart, preserves refused slot1, refreshes meta on 1st & 2nd saves
  local serverB = newServer()
  local devC = makeDevice("dev-APART")
  useDevice(devC, "heartgold")
  local refusedSlot = assert(SaveData.createSlot("heartgold"))
  assert(SaveData.setActiveSlot("heartgold", refusedSlot))
  local refusedPlayer = freshHgPlayer("BLOCKED", 700)
  refusedPlayer.map = 39 -- closed map -> world:canStand returns false -> refused="place"
  refusedPlayer.meta = { format = Version.saveFormat, engine = "0.0.1-old", savedAt = 1600000000, mods = {}, modCount = 0 }
  assert(SaveData.writeSlot("heartgold", refusedSlot, refusedPlayer))
  local refusedBytes = devC.files["saves/heartgold/slot1.lua"]

  fakeNow = 1700060000
  local gApart = makeGame4Instance(nil)
  eq(gApart:openSlot(), nil, "S6B real Game4:openSlot refuses closed-map slot1")
  eq(gApart.refused, "place", "S6B Game4:openSlot sets refused=='place'")

  -- Start New Game beside refused slot; carry stale old meta to prove saveApart refreshes it
  local pApart = freshHgPlayer("APART", 500)
  pApart.meta = { format = Version.saveFormat, engine = "0.0.1-old", savedAt = 1600000000, mods = {}, modCount = 0 }
  gApart.player = pApart
  eq(gApart:save(), true, "S6B refused saveApart first save succeeds")
  eq(gApart.refused, nil, "S6B refused cleared after saveApart")
  eq(devC.files["saves/heartgold/slot1.lua"], refusedBytes, "S6B refused slot1 left byte-identical")
  local apartDisk1 = SaveSerializer.decode(assert(devC.files["saves/heartgold/slot2.lua"]))
  eq(apartDisk1.meta.savedAt, 1700060000, "S6B saveApart stamped refreshed savedAt=1700060000")
  eq(apartDisk1.meta.engine, Version.engine, "S6B saveApart stamped current engine")

  runSync(serverB, devC)
  eq(serverB.puts, 2, "S6B sync uploaded both refused slot1 and new saveApart slot2")
  local apartPid = SaveData.loadOptions().playthroughIds.heartgold.slot2
  check(type(apartPid) == "string" and #apartPid == 32, "S6B saveApart slot2 minted playthroughId")

  fakeNow = 1700063600
  gApart.player.money = 9000
  eq(gApart:save(), true, "S6B second save in new slot2 succeeds")
  local apartDisk2 = SaveSerializer.decode(assert(devC.files["saves/heartgold/slot2.lua"]))
  local apartBak2 = SaveSerializer.decode(assert(devC.files["saves/heartgold/slot2.lua.bak"]))
  eq(apartDisk2.meta.savedAt, 1700063600, "S6B second save in slot2 refreshed savedAt=1700063600")
  eq(apartBak2.meta.savedAt, 1700060000, "S6B slot2 .bak kept first save savedAt=1700060000")
  eq(apartDisk2.meta.playthroughId, apartPid, "S6B second save in slot2 kept playthroughId")
  eq(devC.files["saves/heartgold/slot1.lua"], refusedBytes, "S6B refused slot1 still byte-identical")
  runSync(serverB, devC)
  eq(serverB.puts, 3, "S6B second save in slot2 uploaded rev 2")
  local apartEntry = serverB.saves["heartgold/" .. apartPid]
  eq(apartEntry and apartEntry.rev, 2, "S6B cloud slot2 advanced to rev 2")
  local apartCloud = apartEntry and SaveSerializer.decode(apartEntry.blob)
  eq(apartCloud and apartCloud.money, 9000, "S6B cloud slot2 rev 2 holds money=9000")
end

-- ============================================================================
-- SCENARIO 7: Red control (multi-save upload, unchanged no-op, both-played
--   conflict, remote-delete preservation)
-- ============================================================================
do
  fakeNow = 1700070000
  local server = newServer()
  local devA, devB = makeDevice("dev-RA"), makeDevice("dev-RB")
  useDevice(devA, "red")
  local slot = assert(SaveData.createSlot("red"))
  assert(SaveData.setActiveSlot("red", slot))

  local r = SaveData.newGame()
  r.version = "red"
  r.player.name = "RED"
  r.money = 100
  r.meta = SaveData.buildMeta({}, r.meta)
  assert(SaveData.save(r))
  runSync(server, devA)
  local _, rev1, _, key = cloudFor(server, "red")
  eq(server.puts, 1, "S7 Red control: initial upload rev 1")

  -- Unchanged sync on Red -> 0 extra PUTs
  fakeNow = 1700071000
  runSync(server, devA)
  eq(server.puts, 1, "S7 Red control: unchanged save does 0 extra uploads")

  -- Device B downloads rev 1, plays on and uploads rev 2
  useDevice(devB, "red")
  runSync(server, devB)
  SaveData.resetSlotState()
  SaveData.invalidateOptionsCache()
  fakeNow = 1700072000
  local rB = assert(SaveData.load("red"))
  rB.money = 150
  rB.meta = SaveData.buildMeta({}, rB.meta)
  assert(SaveData.save(rB))
  runSync(server, devB)
  eq(server.puts, 2, "S7 Red control: Device B uploaded rev 2")

  -- Device A also saves independently -> both-played conflict detected
  useDevice(devA, "red")
  fakeNow = 1700073600
  r.money = 200
  r.meta = SaveData.buildMeta({}, r.meta)
  assert(SaveData.save(r))
  local engConflict = runSync(server, devA)
  eq(engConflict.phase, "conflict", "S7 Red control: both-played flags conflict")
  eq(#engConflict.conflicts, 1, "S7 Red control: 1 conflict recorded")
  eq(engConflict:resolveConflict(key, "local"), true, "S7 Red control: resolveConflict('local') accepted")
  drainSync(engConflict)
  eq(engConflict.phase, "idle", "S7 Red control: conflict resolved idle")
  eq(server.puts, 3, "S7 Red control: local resolution uploaded rev 3")
  local c3, rev3 = cloudFor(server, "red")
  eq(rev3, 3, "S7 Red control: cloud at rev 3")
  eq(c3 and c3.money, 200, "S7 Red control: cloud rev 3 money=200")

  -- Remote delete + newer local save on Red -> keeps files & re-uploads
  useDevice(devB, "red")
  runSync(server, devB)
  fakeNow = 1700074200
  local engDel = makeEngine(server, devB)
  assert(SaveData.deleteSlot("red", "slot1"))
  eq(engDel:noteSaveDeleted(key), true, "S7 Red control: remote delete queued")
  assert(engDel:syncNow())
  drainSync(engDel)

  useDevice(devA, "red")
  fakeNow = 1700077800
  r.money = 300
  r.meta = SaveData.buildMeta({}, r.meta)
  assert(SaveData.save(r))
  runSync(server, devA)
  check(devA.files["saves/red/slot1.lua"] ~= nil and devA.files["saves/red/slot1.lua.bak"] ~= nil,
    "S7 Red control: newer local save + .bak kept after remote delete")
  eq(server.puts, 4, "S7 Red control: newer local save re-uploaded after remote delete")
end

-- ============================================================================
-- SCENARIO 8: Delayed planned replacement (#1775) — holding an in-flight
--   replace download across in-process play + Game4:save preserves local
--   progress and raises a conflict instead of silently clobbering, while an
--   unchanged delayed download applies rev 2 cleanly
-- ============================================================================
do
  local function setupSyncedPair()
    fakeNow = 1700080000
    local server = newServer()
    local devA, devB = makeDevice("dev-A"), makeDevice("dev-B")
    useDevice(devA, "heartgold")
    local sl = assert(SaveData.createSlot("heartgold"))
    assert(SaveData.setActiveSlot("heartgold", sl))
    local p1 = freshHgPlayer("ETHAN", 1111)
    Profile.giveBadge(p1, 0)
    assert(makeGame4Instance(p1):save())
    runSync(server, devA)
    local _, _, _, key = cloudFor(server, "heartgold")
    assert(key)

    useDevice(devB, "heartgold")
    runSync(server, devB)

    -- Device A advances to rev 2 (money=2222, 2 badges)
    useDevice(devA, "heartgold")
    fakeNow = 1700080600
    local gA = continueGame4()
    gA.player.money = 2222
    Profile.giveBadge(gA.player, 1)
    assert(gA:save())
    runSync(server, devA)
    local _, rev2 = cloudFor(server, "heartgold")
    eq(rev2, 2, "S8 setup: server advanced to rev 2")
    return server, devA, devB, key
  end

  -- 8A: Delayed planned replace GET held across in-process play + save -> local survives, conflict raised
  do
    local server, _, devB, key = setupSyncedPair()
    useDevice(devB, "heartgold")
    devB.holdGet = true
    local engB = makeEngine(server, devB)
    assert(engB:syncNow())
    drainSync(engB, 10)
    eq(engB:busy(), true, "S8A planned replace download held in flight")
    eq(SaveSerializer.decode(assert(devB.files["saves/heartgold/slot1.lua"])).money, 1111,
      "S8A slot1 still holds 1111 before play")

    -- Player launches HG in-process, plays, saves locally (money=5555, 3 badges), returns in-process
    fakeNow = 1700081200
    local gB = continueGame4()
    gB.player.money = 5555
    Profile.giveBadge(gB.player, 1)
    Profile.giveBadge(gB.player, 2)
    eq(gB:save(), true, "S8A local in-process Game4:save succeeds")
    devB.holdGet = false
    drainSync(engB, 40)

    local afterDisk = SaveSerializer.decode(assert(devB.files["saves/heartgold/slot1.lua"]))
    eq(afterDisk.money, 5555, "S8A current local money=5555 survived delayed replace transfer")
    eq(afterDisk.badges, 3, "S8A current local badges=3 survived delayed replace transfer")
    eq(engB.phase, "conflict", "S8A stale replace transfer raised conflict instead of clobbering")
    eq(#engB.conflicts, 1, "S8A 1 conflict recorded")
    eq(engB.conflicts[1] and engB.conflicts[1].remoteRev, 2, "S8A conflict carries rev 2")
    eq(SyncState.rev(devB.state, key), 1, "S8A state rev did not silently adopt rev 2")
    local reopened = continueGame4()
    eq(reopened.player.money, 5555, "S8A Continue opens preserved local money=5555")
    if engB.conflicts[1] then
      eq(engB:resolveConflict(key, "both"), true, "S8A Keep both accepted")
      drainSync(engB, 40)
      eq(engB.phase, "idle", "S8A Keep both settled idle")
      eq(SaveSerializer.decode(assert(devB.files["saves/heartgold/slot1.lua"])).money, 5555,
        "S8A Keep both kept 5555 in slot1")
      eq(SaveSerializer.decode(assert(devB.files["saves/heartgold/slot2.lua"])).money, 2222,
        "S8A Keep both preserved remote 2222 in slot2")
    end
  end

  -- 8B: Delayed GET /sync/state held across in-process play + save -> local survives, conflict raised
  do
    local server, _, devB = setupSyncedPair()
    useDevice(devB, "heartgold")
    devB.holdState = true
    local engB = makeEngine(server, devB)
    assert(engB:syncNow())
    drainSync(engB, 10)
    eq(engB:busy(), true, "S8B state check held in flight")

    fakeNow = 1700081200
    local gB = continueGame4()
    gB.player.money = 6666
    Profile.giveBadge(gB.player, 2)
    eq(gB:save(), true, "S8B local save succeeds during held state check")
    devB.holdState = false
    drainSync(engB, 40)

    local afterDisk = SaveSerializer.decode(assert(devB.files["saves/heartgold/slot1.lua"]))
    eq(afterDisk.money, 6666, "S8B local money=6666 survived held state check")
    eq(engB.phase, "conflict", "S8B raised conflict instead of overwriting")
    eq(#engB.conflicts, 1, "S8B 1 conflict recorded")
  end

  -- 8C: Positive unchanged download control — delayed replace download applies rev 2 when player did not save
  do
    local server, _, devB, key = setupSyncedPair()
    useDevice(devB, "heartgold")
    devB.holdGet = true
    local engB = makeEngine(server, devB)
    assert(engB:syncNow())
    drainSync(engB, 10)
    eq(engB:busy(), true, "S8C planned replace download held in flight")

    fakeNow = 1700081200
    devB.holdGet = false
    drainSync(engB, 40)

    local afterDisk = SaveSerializer.decode(assert(devB.files["saves/heartgold/slot1.lua"]))
    eq(engB.phase, "idle", "S8C positive unchanged download settled idle")
    eq(#engB.conflicts, 0, "S8C positive unchanged download raised 0 conflicts")
    eq(afterDisk.money, 2222, "S8C positive unchanged download wrote rev 2 money=2222")
    eq(afterDisk.badges, 2, "S8C positive unchanged download wrote rev 2 badges=2")
    eq(SyncState.rev(devB.state, key), 2, "S8C adopted rev 2")
    local reopened = continueGame4()
    eq(reopened.player.money, 2222, "S8C Continue opens downloaded money=2222")
  end
end

-- A shared account can hold slot1 in both editions. Download each into its
-- own scope even when the other edition is mounted.
do
  local a, b, server = makeDevice("A"), makeDevice("B"), newServer()
  local trainers = { heartgold = "ETHAN", soulsilver = "LYRA" }
  for _, version in ipairs({"heartgold", "soulsilver"}) do
    useDevice(a, version)
    local slot = assert(SaveData.createSlot(version))
    assert(SaveData.setActiveSlot(version, slot))
    local game = makeGame4Instance(freshHgPlayer(trainers[version]))
    assert(game:save())
  end
  eq(runSync(server, a).phase, "idle", "both Johto games upload")
  eq(server.puts, 2, "one upload per version")
  useDevice(b, "heartgold")
  eq(runSync(server, b).phase, "idle", "Johto saves download")
  for version, trainer in pairs(trainers) do
    useDevice(b, version)
    local game = continueGame4()
    eq(game.player.version, version, "downloaded version matches its cartridge")
    eq(game.player.name, trainer, "Continue opens " .. trainer .. "'s slot")
  end
end

-- Neither a misplaced local file nor a mismatched server response may
-- replace a good save, even when both editions have the same slot number.
for version, other in pairs({ heartgold = "soulsilver", soulsilver = "heartgold" }) do
  local dev, server = makeDevice("A"), newServer()
  useDevice(dev, version)
  local slot = assert(SaveData.createSlot(version, true))
  assert(makeGame4Instance(freshHgPlayer("LOCAL")):save())
  runSync(server, dev)
  local path = "saves/" .. version .. "/" .. slot .. ".lua"
  local correct = assert(dev.files[path])
  local copy, _, meta, key = cloudFor(server, version)
  copy.version = other
  local wrong = SaveSerializer.encode(copy)
  server.saves[key].blob, server.saves[key].rev = wrong, 2
  local downloaded = runSync(server, dev)
  eq(#(downloaded.skipped or {}), 1, version .. " rejects the other edition's download")
  eq(dev.files[path], correct, version .. " original file intact")
  eq(SyncState.rev(dev.state, key), 1, version .. " refused revision not acknowledged")
  local provider = SyncEngine.defaultSaves()
  eq(provider.write(version, meta.playthroughId, wrong, "new"), false, "refuse mismatched keep-both copy")
  copy.version, copy.engine = version, "game5"
  eq(provider.write(version, meta.playthroughId, SaveSerializer.encode(copy), "new"), false,
    "refuse wrong engine even under matching version")
  eq(#SaveData.listSlots(version), 1, "refusal leaves no empty slot")

  dev.files[path] = wrong
  eq(provider.keyForSlot(version, slot), nil, "misplaced file cannot delete a remote save")
  eq(#provider.list(), 0, "misplaced file never offered for upload")
  server.saves[key].blob = correct
  runSync(server, dev)
  eq(dev.files[path], wrong, "download leaves the misplaced file alone")
  eq(server.puts, 1, "only the original file was uploaded")
end

do
  local dev = makeDevice("A")
  useDevice(dev, "heartgold")
  local id = ("ab"):rep(16)
  local old = freshHgPlayer("OLD")
  old.version, old.meta = nil, { playthroughId = id, cartId = "legacy" }
  local slot = assert(SaveData.createCartSlot("legacy"))
  local cart = { version = "red", meta = { playthroughId = id } }
  assert(SaveData.writeCartSlot("legacy", slot, cart))
  assert(SaveData.cartSlotPlaythroughId("legacy", slot, cart))
  local path = "saves/cart_legacy/" .. slot .. ".lua"
  local before = assert(dev.files[path])
  local provider = SyncEngine.defaultSaves()
  eq(provider.write("heartgold", id, SaveSerializer.encode(old), "replace"), false,
    "cart metadata cannot redirect a Gen 4 download")
  old.meta.cartId = nil
  local landed, created, target = provider.write("heartgold", id, SaveSerializer.encode(old), "replace")
  check(landed and created and not target, "legacy file gets a game slot")
  eq(dev.files[path], before, "matching playthrough ID leaves the unrelated cart untouched")
  old.meta.cartId = "legacy"
  eq(provider.write("heartgold", id, SaveSerializer.encode(old), "replace"), landed,
    "older metadata is accepted when updating the correct game slot")
  local restored = SaveSerializer.decode(assert(dev.files["saves/heartgold/slot1.lua"]))
  eq(restored.version, "heartgold", "legacy save inherits the game from its sync key")
  eq(restored.meta.cartId, "legacy", "original metadata survives")
end

-- Restore globals cleanly
os.time = realTime
SaveData.portableFs = realPortableFs
for modName, prev in pairs(savedLoaded) do
  package.loaded[modName] = prev == false and nil or prev
end

T.finish("heartgold_save_sync")
