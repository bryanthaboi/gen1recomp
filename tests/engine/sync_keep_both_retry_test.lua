-- #1792: Keep both must save a usable second slot before it can replace the
-- original cloud key. Run the actual launcher actions against an in-memory
-- disk and a transport that enforces the cloud revision on conditional PUT.
package.path = "./?.lua;./?/init.lua;" .. package.path
local T = require("tests.harness")
love = require("tests.love_stub")
love.thread = nil
local memfs = require("tests.modkit.sdk").memfs
local Json = require("src.link.Json")
local Version = require("src.core.GameVersion")
local Save = require("src.core.SaveData")
local Profile = require("src.core.game4.Profile")
local State = require("src.sync.SyncState")
local Engine = require("src.sync.SyncEngine")
local Launcher = require("src.import.RomImporter")
local ID = ("ab"):rep(16)
local LOCAL, CLOUD, NEWER = 555, 333, 777

local function decode(blob)
  return blob and assert(Save.decode(blob))
end

local function slotPath(d, slot)
  return "saves/" .. d.version .. "/" .. slot .. ".lua"
end

-- Inspect persisted bytes at request time, without consulting the slot cache
-- or backfilling the very mapping we're testing. An unlisted file is not a
-- copy the player can Continue. A stamped ID can outlive a failed mapping.
local function storedCopy(d, money)
  local opts = decode(d.files["options.lua"])
  local reg = opts.saveSlots[d.version]
  for _, slot in ipairs(reg.list) do
    local save = decode(d.files[slotPath(d, slot)])
    if slot ~= d.slot and save and save.money == money then
      local id = save.meta.playthroughId
      if type(id) == "string" and id ~= "" and id ~= ID then return id end
    end
  end
end

local function row(d, money, rev)
  local save = decode(d.localBlob)
  save.money = money
  save.meta.savedAt = 1700000000 + rev
  if d.missingCart then save.meta.cartId = "not-installed" end
  return { rev = rev, meta = save.meta, blob = Save.encode(save) }
end

local function reply(code, body)
  return { status = "ok", code = code, body = Json.encode(body) }
end

local function transport(d)
  local t = {}
  function t:begin(req)
    if req.url:match("/sync/state$") then
      local saves = {}
      for k, r in pairs(d.cloud) do saves[k] = { rev = r.rev, meta = r.meta } end
      return reply(200, { saves = saves })
    end
    if req.method == "GET" then
      local id = assert(req.url:match("[?&]id=(%w+)"))
      local r = assert(d.cloud[State.key(d.version, id)])
      d.gets = d.gets + 1
      if d.fault == "503" then return reply(503, { error = "offline" }) end
      local h = reply(200, r)
      if d.fault == "cancel" then h.status = "pending" end
      -- Another device advances the revision after this response was read.
      if d.fault == "race" then
        d.cloud[d.key] = row(d, NEWER, 10)
        d.fault = nil
      end
      return h
    end
    assert(req.method == "PUT" and req.url:match("/sync/save$"))
    local p = Json.decode(req.body)
    local key = State.key(p.version, p.meta.playthroughId)
    local old = d.cloud[key]
    if key == d.key then
      d.puts = d.puts + 1
      d.upload = p
      if d.choice == "both" then
        T.check(storedCopy(d, d.copyMoney), d.label .. " registered copy before PUT")
      end
    end
    if old and not p.force and old.rev ~= p.baseRev then
      d.refusals = d.refusals + 1
      return reply(409, { error = "conflict", rev = old.rev, meta = old.meta })
    end
    local rev = old and old.rev + 1 or 1
    d.cloud[key] = { rev = rev, meta = p.meta, blob = p.blob }
    return reply(200, { rev = rev })
  end
  function t:poll(h) return h end
  function t:release(h) h.released = true end
  return t
end

local function disk(d)
  local fs = memfs(d.files)
  function fs.remove(path) d.files[path] = nil return true end
  function fs.createDirectory() return true end
  local write = fs.write
  function fs.write(path, body)
    local fail = path == d.fault
    if d.fault == "mapping" and path == "options.lua.tmp" then
      fail = storedCopy(d, CLOUD) and not d.denied
    elseif d.fault == "state" and path == "options.lua" and d.puts > 0 then
      fail = true
    end
    if fail then
      d.denied = true
      return false, "injected disk full"
    end
    return write(path, body)
  end
  love.filesystem = fs
  Save.portableFs = function() return fs end
  Save.resetSlotState()
  Save.invalidateOptionsCache()
  Version.set(d.version)
  assert(Save.persistenceFs() == fs)
end

local function launch(d)
  disk(d)
  Engine.forgetShared()
  d.engine = assert(Engine.shared({ baseUrl = "http://offline.invalid",
    transport = transport(d), fs = love.filesystem }))
  assert(d.engine:linked() and d.engine.state.enabled)
  d.launcher = setmetatable({ launcher = true, _syncTransportOk = true,
    slots = {}, activeSlot = {}, slotScroll = {}, saveNotice = {} }, Launcher)
end

local function pump(d)
  for _ = 1, 100 do
    d.launcher:_pumpSync(0.01)
    if not d.engine:busy() then return end
  end
  error(d.label .. " did not settle")
end

local function conflict(d)
  T.eq(d.engine.phase, "conflict", d.label .. " asks before overwriting")
  local c = d.engine.conflicts[1]
  T.check(c and c.key == d.key and c.remoteRev == d.cloud[d.key].rev,
    d.label .. " reviews the current cloud revision")
end

local function start(version, label, missingCart)
  local d = { version = version, label = version .. " " .. label, missingCart = missingCart,
    files = {}, key = State.key(version, ID), gets = 0, puts = 0, refusals = 0 }
  disk(d)
  d.slot = assert(Save.createSlot(version))
  assert(Save.setActiveSlot(version, d.slot))
  local save
  if version == "heartgold" then
    save = Profile.new(0, "GOLD")
    Profile.prepare(save)
  else
    save = Save.newGame()
  end
  save.meta = Save.buildMeta({}, { playthroughId = ID })
  save.meta.savedAt, save.money = 1700000008, LOCAL
  assert(Save.save(save))
  d.localBlob = assert(d.files[slotPath(d, d.slot)])
  d.cloud = { [d.key] = row(d, CLOUD, 9) }
  local s = State.defaults()
  s.account, s.deviceToken, s.enabled = "fixture", "offline", true
  State.setRev(s, d.key, 7, 1700000007)
  State.save(s)
  launch(d)
  pump(d)
  conflict(d)
  assert(d.gets == 1 and d.puts == 0)
  return d
end

local function choose(d, choice, fault)
  d.choice, d.fault = choice, fault
  d.copyMoney = decode(d.cloud[d.key].blob).money
  assert(d.launcher:_syncResolve(d.key, choice))
  if fault == "cancel" then
    d.launcher:_pumpSync(0.01)
    local pending = assert(d.engine.pending)
    d.engine:cancel()
    T.check(pending.handle.released, d.label .. " cancelled pending download")
  end
  pump(d)
  d.fault = nil
  T.check(d.files[slotPath(d, d.slot)] == d.localBlob, d.label .. " local bytes intact")
end

local function retry(d, restart)
  if restart then launch(d) else assert(d.launcher:_syncNow()) end
  pump(d)
  T.check(d.files[slotPath(d, d.slot)] == d.localBlob, d.label .. " retry retains local bytes")
end

local world = { setPlayer = function() end, resetObjects = function() end,
  restore = function() end, canStand = function() return true end }

local function recovered(d)
  retry(d, true)
  T.eq(d.engine.phase, "idle", d.label .. " writable restart completes")
  local id = storedCopy(d, CLOUD)
  T.check(id, d.label .. " recovered copy carries a distinct ID")
  if not id then return end
  disk(d)
  T.eq(Save.activeSlot(d.version), d.slot, d.label .. " original still selected")
  local expected = { [ID] = LOCAL, [id] = CLOUD }
  local found = {}
  for _, slot in ipairs(Save.listSlots(d.version)) do
    if slot.exists then
      assert(Save.setActiveSlot(d.version, slot.id))
      local save
      if d.version == "heartgold" then
        T.check(Profile.nextSlot(), d.label .. " another Continue slot available")
        save = assert(Profile.open(world, Profile.prepare))
      else
        save = assert(Save.load(d.version))
      end
      local key = save.meta.playthroughId
      T.eq(save.money, expected[key], d.label .. " Continue " .. slot.id)
      T.eq(Save.loadOptions().playthroughIds[d.version][slot.id], key,
        d.label .. " durable slot mapping " .. slot.id)
      local r = d.cloud[State.key(d.version, key)]
      T.check(r and decode(r.blob).money == save.money, d.label .. " matching cloud " .. slot.id)
      T.check(not found[key], d.label .. " distinct playthrough IDs")
      found[key] = true
    end
  end
  T.check(found[ID] and found[id], d.label .. " both copies selectable after restart")
end

for _, version in ipairs({ "heartgold", "red" }) do
  -- Each retry starts from a separate failure. A restart reloads options,
  -- while Sync now must also be safe with the existing in-memory state.
  for _, restart in ipairs({ false, true }) do
    for _, fault in ipairs({ "503", "cancel", "skip", "save.tmp", "save",
                             "options.lua.tmp", "options.lua" }) do
      local d = start(version, fault .. (restart and " restart" or " Sync now"), fault == "skip")
      local path = slotPath(d, "slot2")
      local failure = fault == "save.tmp" and path .. ".tmp" or fault == "save" and path or fault
      local original = d.cloud[d.key].blob
      choose(d, "both", failure)
      T.eq(d.gets, 2, d.label .. " requested remote copy")
      if failure:match("%.lua") then T.check(d.denied, d.label .. " reached denied write") end
      T.eq(d.puts, 0, d.label .. " no premature replacement")
      if fault == "skip" then
        T.check(d.engine.skipped and #d.engine.skipped == 1, d.label .. " missing cart skipped")
      elseif fault ~= "cancel" then
        T.eq(d.engine.phase, "error", d.label .. " reports failure")
      end
      retry(d, restart)
      T.eq(d.puts, 0, d.label .. " no automatic replacement on retry")
      T.check(d.cloud[d.key].blob == original,
        d.label .. " original cloud save intact")
      conflict(d)
      -- Failed registration can leave bytes on disk with no launcher row.
      -- After an explicit retry, both saves must survive a cold selection.
      if d.engine.phase == "conflict" and fault:match("^options") then
        choose(d, "both")
        recovered(d)
      end
    end
  end
  -- Losing a later mapping or sync-state write differs from losing the
  -- registration itself. The registered copy carries its own durable ID.
  for _, fault in ipairs({ "success", "mapping", "state" }) do
    local d = start(version, fault)
    choose(d, "both", fault)
    if fault ~= "success" then T.check(d.denied, d.label .. " injected refusal") end
    T.eq(d.puts, 1, d.label .. " one upload after storing both")
    T.eq(d.upload.baseRev, 9, d.label .. " based on downloaded revision")
    T.check(not d.upload.force, d.label .. " conditional upload")
    recovered(d)
  end
  -- Keep this device reviews revision 9 in the prompt. Keep both stores
  -- revision 9 in a new slot. Neither choice authorizes replacing rev 10.
  for _, choice in ipairs({ "local", "both" }) do
    local d = start(version, choice .. " race")
    if choice == "local" then d.cloud[d.key] = row(d, NEWER, 10) end
    choose(d, choice, choice == "both" and "race" or nil)
    T.eq(d.puts, 1, d.label .. " no blind retry")
    T.eq(d.upload.baseRev, 9, d.label .. " targets the reviewed revision")
    T.check(not d.upload.force, d.label .. " no force")
    T.eq(d.refusals, 1, d.label .. " got a real 409")
    T.eq(decode(d.cloud[d.key].blob).money, NEWER, d.label .. " newer cloud progress intact")
    conflict(d)
  end
end
T.finish("Keep both and retry")
