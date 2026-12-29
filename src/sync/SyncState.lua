local SaveData = require("src.core.SaveData")

local SyncState = {}

SyncState.KEY = "saveSync"

function SyncState.defaults()
  return {
    enabled = false,
    lastSyncAt = 0,
    revs = {},
    stamps = {},
    pendingConflicts = {},
    pendingDeletes = {},
    heartgoldTimes = true,
  }
end

local function str(v)
  if type(v) == "string" and v ~= "" then return v end
  return nil
end

local function code(v)
  if type(v) ~= "string" and type(v) ~= "number" then return nil end
  local digits = tostring(v):gsub("[^%d]", "")
  if #digits ~= 8 then return nil end
  return digits
end

local function num(v)
  local n = tonumber(v)
  if type(n) ~= "number" or n ~= n or n == math.huge or n == -math.huge then
    return nil
  end
  return n
end

function SyncState.sanitize(raw)
  local out = SyncState.defaults()
  if type(raw) ~= "table" then return out end
  out.enabled = raw.enabled == true
  out.account = str(raw.account)
  out.deviceToken = str(raw.deviceToken)
  out.deviceId = str(raw.deviceId)
  out.deviceLabel = str(raw.deviceLabel)
  out.displayName = str(raw.displayName)
  out.code1 = code(raw.code1)
  out.code2 = code(raw.code2)
  out.lastSyncAt = num(raw.lastSyncAt) or 0
  out.boxRev = num(raw.boxRev)
  out.boxFingerprint = str(raw.boxFingerprint)
  if type(raw.revs) == "table" then
    for key, rev in pairs(raw.revs) do
      local n = num(rev)
      if type(key) == "string" and n then out.revs[key] = n end
    end
  end
  -- HeartGold once kept the time of its first save for ever, so a time that
  -- was remembered then can't tell whether the save has changed since. State
  -- without the mark is from such a build, or was last written by one.
  local trusted = raw.heartgoldTimes == true
  if type(raw.stamps) == "table" then
    for key, at in pairs(raw.stamps) do
      local n = num(at)
      if type(key) == "string" and n and (trusted or SyncState.splitKey(key) ~= "heartgold") then
        out.stamps[key] = n
      end
    end
  end
  if type(raw.pendingDeletes) == "table" then
    for key, row in pairs(raw.pendingDeletes) do
      if type(key) == "string" and type(row) == "table" then
        out.pendingDeletes[key] = { rev = num(row.rev) or 0,
                                    deletedAt = num(row.deletedAt) or 0 }
      end
    end
  end
  if type(raw.pendingConflicts) == "table" then
    for _, row in ipairs(raw.pendingConflicts) do
      if type(row) == "table" and str(row.key) then
        out.pendingConflicts[#out.pendingConflicts + 1] = {
          key = row.key,
          version = str(row.version),
          playthroughId = str(row.playthroughId),
          overlap = row.overlap == true,
        }
      end
    end
  end
  return out
end

function SyncState.load(fs)
  local opts = SaveData.loadOptions(fs)
  return SyncState.sanitize(opts and opts[SyncState.KEY])
end

function SyncState.save(state, fs)
  local opts = SaveData.loadOptions(fs)
  opts[SyncState.KEY] = SyncState.sanitize(state)
  SaveData.saveOptions(opts, fs)
  return opts[SyncState.KEY]
end

function SyncState.update(fn, fs)
  local state = SyncState.load(fs)
  fn(state)
  return SyncState.save(state, fs)
end

function SyncState.clear(fs)
  return SyncState.save(SyncState.defaults(), fs)
end

function SyncState.linked(state)
  return type(state) == "table" and str(state.account) ~= nil
    and str(state.deviceToken) ~= nil
end

function SyncState.key(version, playthroughId)
  if type(version) ~= "string" or version == "" then return nil end
  if type(playthroughId) ~= "string" or playthroughId == "" then return nil end
  return version .. "/" .. playthroughId
end

function SyncState.splitKey(key)
  if type(key) ~= "string" then return nil end
  local version, id = key:match("^([^/]+)/(.+)$")
  return version, id
end

function SyncState.rev(state, key)
  if type(state) ~= "table" or type(state.revs) ~= "table" then return nil end
  return state.revs[key]
end

function SyncState.stamp(state, key)
  if type(state) ~= "table" or type(state.stamps) ~= "table" then return nil end
  return state.stamps[key]
end

function SyncState.setRev(state, key, rev, savedAt)
  if type(state) ~= "table" or type(key) ~= "string" then return end
  state.revs = state.revs or {}
  state.stamps = state.stamps or {}
  state.revs[key] = num(rev)
  state.stamps[key] = num(savedAt)
end

function SyncState.markDeleted(state, key, rev, deletedAt)
  if type(state) ~= "table" or type(key) ~= "string" then return end
  state.pendingDeletes = state.pendingDeletes or {}
  state.pendingDeletes[key] = { rev = num(rev) or 0, deletedAt = num(deletedAt) or 0 }
end

function SyncState.clearDeleted(state, key)
  if type(state) ~= "table" or type(state.pendingDeletes) ~= "table" then return end
  state.pendingDeletes[key] = nil
end

function SyncState.forget(state, key)
  if type(state) ~= "table" or type(key) ~= "string" then return end
  if type(state.revs) == "table" then state.revs[key] = nil end
  if type(state.stamps) == "table" then state.stamps[key] = nil end
end

return SyncState
