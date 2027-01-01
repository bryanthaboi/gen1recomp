-- Mod profiles (#593): a named snapshot of one whole setup -- which mods are
-- enabled, each mod's own options, and which save slot every game version
-- plays -- plus the shareable .g1rmodlist file the manager writes and reads.
-- Pure data and filesystem: src/mods/ManagerState.lua owns the UI and the
-- staged toggles, and is the only caller.
--
-- Records live in options.modProfiles (src/core/SaveData.lua defaultOptions),
-- so a profile survives New Game exactly like the mod enable-state does:
--   { name    = "PROFILE 1",
--     enabled = { [modId] = true|false },     -- missing means enabled
--     options = { [modId] = { key = value } },-- mirrors options.modOptions
--     slots   = { red = "slot1", blue = "slot2", yellow = nil },
--     complete = true }                       -- captured here; not exported
-- Exports are SaveSerializer-encoded (data-only parse, an imported file can
-- never execute code) under profiles/<NAME>.g1rmodlist in the save dir, the
-- same shape SaveFileIO uses for exports/ (src/import/SaveFileIO.lua).

local SaveSerializer = require("src.core.SaveSerializer")
local SaveData = require("src.core.SaveData")
local GameVersion = require("src.core.GameVersion")

local ModProfile = {}

ModProfile.EXT = ".g1rmodlist"
ModProfile.DIR = "profiles"
ModProfile.FORMAT = "g1rmodlist"
ModProfile.FORMAT_VERSION = 1

-- deterministic order; GameVersion.VERSIONS is a map, and a profile file has
-- to encode the same way twice for a diff to mean anything.  GameVersion.ORDER
-- rather than a literal so the next version added is captured with the rest:
-- decode already validates against GameVersion.VERSIONS, so a gold slot in an
-- imported profile survived the read and was then dropped by capture.
local VERSION_ORDER = GameVersion.ORDER

local function fsOr(fs)
  return fs or (love and love.filesystem) or nil
end

-- one version's per-game enable overlay, copied flat (SaveData.modsByVersion)
local function copyFlags(bucket)
  if type(bucket) ~= "table" then return nil end
  local copy, any = {}, false
  for id, on in pairs(bucket) do
    if type(id) == "string" then
      copy[id] = on and true or false
      any = true
    end
  end
  return any and copy or nil
end

-- Capture the live setup.  `available` is ManagerState.status.available (the
-- loader's status manifests, m.enabled = the desired set including staged
-- flips); `modOptions` is options.modOptions; `byVersion` is
-- options.modsByVersion, the per-game answers that differ from it.
local function copyOrder(list)
  if type(list) ~= "table" then return nil end
  local clean = SaveData.modOrder({ modOrder = list })
  if #clean == 0 then return nil end
  return clean
end

function ModProfile.capture(available, modOptions, byVersion, order)
  local enabled, options = {}, {}
  for _, m in ipairs(available or {}) do
    enabled[m.id] = m.enabled and true or false
    local bucket = modOptions and modOptions[m.id]
    if type(bucket) == "table" then
      local copy = {}
      for k, v in pairs(bucket) do
        local t = type(v)
        if t == "string" or t == "number" or t == "boolean" then copy[k] = v end
      end
      options[m.id] = copy
    end
  end
  local slots, perVersion = {}, {}
  for _, id in ipairs(VERSION_ORDER) do
    local ok, slot = pcall(SaveData.activeSlot, id)
    if ok and slot then slots[id] = slot end
    local flags = copyFlags(type(byVersion) == "table" and byVersion[id])
    if flags then perVersion[id] = flags end
  end
  return { enabled = enabled, options = options, slots = slots,
           enabledByVersion = perVersion, order = copyOrder(order),
           complete = true }
end

-- Does this profile want `id` on in `version`?  The game's own answer wins and
-- the shared one fills the gaps, the order SaveData.modEnabled reads them in.
function ModProfile.wants(p, id, version)
  local byVersion = type(p.enabledByVersion) == "table" and p.enabledByVersion
  local flags = version and byVersion and byVersion[version]
  if type(flags) == "table" and type(flags[id]) == "boolean" then
    return flags[id]
  end
  return (p.enabled or {})[id] ~= false
end

function ModProfile.restoreOrder(p, options)
  if type(options) ~= "table" then return end
  local wanted = copyOrder(type(p) == "table" and p.order or nil)
  SaveData.setModOrder(options, wanted or {})
end

function ModProfile.matchesOrder(p, options)
  local wanted = copyOrder(type(p) == "table" and p.order or nil) or {}
  local live = SaveData.modOrder(options)
  if #live ~= #wanted then return false end
  for i, id in ipairs(wanted) do
    if live[i] ~= id then return false end
  end
  return true
end

-- Write a profile's per-game answers back into an options table, replacing
-- only the games it carries: a profile shared by someone who never played
-- Gold must not blank the Gold set here.
-- One captured on this machine (`complete`) saw every game, so there a missing
-- answer means the game had none: whatever was switched since has to go, or a
-- mod turned off under another profile stays off in this one.
function ModProfile.restoreVersions(p, options)
  if type(options) ~= "table" then return end
  local wanted = type(p) == "table" and p.enabledByVersion or nil
  if type(wanted) ~= "table" then return end
  options.modsByVersion = options.modsByVersion or {}
  local known = p.complete and (p.enabled or {}) or nil
  for _, id in ipairs(VERSION_ORDER) do
    local flags = copyFlags(wanted[id])
    if known then
      flags = flags or {}
      for modId, on in pairs(options.modsByVersion[id] or {}) do
        -- installed after the capture: the profile has no say in it
        if known[modId] == nil and flags[modId] == nil then flags[modId] = on end
      end
      options.modsByVersion[id] = next(flags) and flags or nil
    elseif flags then
      options.modsByVersion[id] = flags
    end
  end
end

-- Does the live per-game overlay still read the way this profile captured it?
-- Only the games the profile names are compared, matching restoreVersions.
function ModProfile.matchesVersions(p, options)
  local wanted = type(p) == "table" and p.enabledByVersion or nil
  if type(wanted) ~= "table" then return true end
  local live = (type(options) == "table" and options.modsByVersion) or {}
  for _, id in ipairs(VERSION_ORDER) do
    local want, got = wanted[id], live[id]
    if type(want) == "table" then
      for modId, on in pairs(want) do
        -- an answer that agrees with the shared switch is not stored per game
        local cur = type(got) == "table" and got[modId]
        if type(cur) ~= "boolean" then cur = SaveData.modEnabled(options, modId) end
        if (cur ~= false) ~= (on and true or false) then return false end
      end
    end
  end
  return true
end

-- The slot moves a profile may actually make: a slot id has to be registered
-- for that version already, because SaveData.setActiveSlot registers an
-- unknown id and would conjure a phantom slot the player never made.
function ModProfile.slotMoves(p)
  local moves = {}
  for _, version in ipairs(VERSION_ORDER) do
    local want = p.slots and p.slots[version]
    if want then
      local ok, list = pcall(SaveData.listSlots, version)
      if ok then
        for _, row in ipairs(list or {}) do
          if row.id == want then moves[#moves + 1] = { version, want } end
        end
      end
    end
  end
  return moves
end

-- ids the profile wants enabled that are not installed here.  Import cannot
-- fetch them (community-index install is deferred), so the manager reports
-- them rather than silently playing a different setup than the sharer's.
function ModProfile.missingIds(p, byId)
  local out = {}
  for id, on in pairs(p.enabled or {}) do
    if on and not (byId or {})[id] then out[#out + 1] = id end
  end
  table.sort(out)
  return out
end

function ModProfile.encode(p)
  return SaveSerializer.encode({
    format = ModProfile.FORMAT,
    formatVersion = ModProfile.FORMAT_VERSION,
    profile = { name = p.name, enabled = p.enabled,
                options = p.options, slots = p.slots,
                enabledByVersion = p.enabledByVersion,
                order = copyOrder(p.order) },
  })
end

-- Shape-validate rather than trust: a shared file is untrusted input, and the
-- manager indexes p.enabled/p.options straight into its row models.
function ModProfile.decode(body)
  if type(body) ~= "string" then return nil, "EMPTY FILE" end
  local ok, data = pcall(SaveSerializer.decode, body)
  if not ok or type(data) ~= "table" then return nil, "BAD FILE" end
  if data.format ~= ModProfile.FORMAT then return nil, "NOT A MODLIST" end
  local raw = data.profile
  if type(raw) ~= "table" or type(raw.name) ~= "string" or raw.name == "" then
    return nil, "BAD FILE"
  end
  local p = { name = raw.name:sub(1, 10), enabled = {}, options = {}, slots = {},
              enabledByVersion = {} }
  for id, on in pairs(type(raw.enabled) == "table" and raw.enabled or {}) do
    if type(id) == "string" then p.enabled[id] = on and true or false end
  end
  for id, bucket in pairs(type(raw.options) == "table" and raw.options or {}) do
    if type(id) == "string" and type(bucket) == "table" then
      local copy = {}
      for k, v in pairs(bucket) do
        local t = type(v)
        if type(k) == "string" and (t == "string" or t == "number" or t == "boolean") then
          copy[k] = v
        end
      end
      p.options[id] = copy
    end
  end
  for version, slot in pairs(type(raw.slots) == "table" and raw.slots or {}) do
    if GameVersion.VERSIONS[version] and type(slot) == "string" then
      p.slots[version] = slot
    end
  end
  local shared = type(raw.enabledByVersion) == "table" and raw.enabledByVersion or {}
  for version, bucket in pairs(shared) do
    if GameVersion.VERSIONS[version] then
      local flags = copyFlags(bucket)
      if flags then p.enabledByVersion[version] = flags end
    end
  end
  p.order = copyOrder(raw.order)
  return p
end

-- profiles/<NAME>.g1rmodlist; letters, digits and dashes only so a shared
-- name can never escape the folder
local function fileFor(name)
  return ModProfile.DIR .. "/" ..
    tostring(name):upper():gsub("[^%w%-]", "_") .. ModProfile.EXT
end
ModProfile.fileFor = fileFor

function ModProfile.export(p, fs)
  fs = fsOr(fs)
  if not (fs and fs.write) then return false, "NO FILESYSTEM" end
  if fs.createDirectory then fs.createDirectory(ModProfile.DIR) end
  local rel = fileFor(p.name)
  local ok, err = fs.write(rel, ModProfile.encode(p))
  if not ok then return false, tostring(err) end
  local base = fs.getSaveDirectory and fs.getSaveDirectory() or ""
  if base ~= "" then return true, base .. "/" .. rel end
  return true, rel
end

-- every .g1rmodlist sitting in profiles/, sorted, as relative paths
function ModProfile.files(fs)
  fs = fsOr(fs)
  local out = {}
  if not (fs and fs.getDirectoryItems) then return out end
  if fs.getInfo and not fs.getInfo(ModProfile.DIR) then return out end
  for _, name in ipairs(fs.getDirectoryItems(ModProfile.DIR) or {}) do
    if name:sub(-#ModProfile.EXT) == ModProfile.EXT then
      out[#out + 1] = ModProfile.DIR .. "/" .. name
    end
  end
  table.sort(out)
  return out
end

-- Read one export and land it in `profiles` (options.modProfiles) under a
-- non-colliding name, so importing twice never overwrites what the player
-- already tuned.  Returns the stored record, or nil + a short reason.
function ModProfile.import(path, profiles, fs)
  fs = fsOr(fs)
  if not (fs and fs.read) then return nil, "NO FILESYSTEM" end
  local p, err = ModProfile.decode(fs.read(path))
  if not p then return nil, err end
  local taken = {}
  for _, existing in ipairs(profiles) do taken[existing.name] = true end
  local name, n = p.name, 1
  while taken[name] do
    n = n + 1
    name = (p.name:sub(1, 8) .. n)
  end
  p.name = name
  profiles[#profiles + 1] = p
  return p
end

-- First run after this update: the setup the player already has becomes
-- PROFILE 1, then they can add more (#593).  Seeded once and remembered by
-- options.modProfilesSeeded, so deleting every profile does not resurrect it.
function ModProfile.ensureFirst(opts, available, modOptions)
  if opts.modProfilesSeeded then return nil end
  opts.modProfilesSeeded = true
  opts.modProfiles = opts.modProfiles or {}
  if #opts.modProfiles > 0 then return nil end
  local p = ModProfile.capture(available, modOptions, opts.modsByVersion)
  p.name = "PROFILE 1"
  opts.modProfiles[1] = p
  opts.activeProfile = p.name
  return p
end

return ModProfile
