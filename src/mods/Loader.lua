local Json = require("src.link.Json")
local Logger = require("src.core.Logger")
local SaveData = require("src.core.SaveData")
local CartManifest = require("src.carts.CartManifest")
local CartStore = require("src.carts.CartStore")
local Data = require("src.core.Data")
local GameVersion = require("src.core.GameVersion")
local Version = require("src.core.Version")
local RequiredImports = require("src.mods.RequiredImports")
local Assets = require("src.render.Assets")
local ModUI = require("src.ui.ModUI")
local DateTime = require("src.core.DateTime")
local AssetTransform = require("src.mods.AssetTransform")
local Manifest = require("src.mods.Manifest")
local Merge = require("src.mods.Merge")
local ModTargets = require("src.mods.ModTargets")
local UnifiedBattle = require("src.mods.UnifiedBattle")
local UnifiedWorld = require("src.mods.UnifiedWorld")
local Registry = require("src.mods.Registry")
local SafePath = require("src.mods.SafePath")
local Sandbox = require("src.mods.Sandbox")
local Schemas = require("src.mods.Schemas")
local Semver = require("src.mods.Semver")
local Events = require("src.mods.Events")
local Gen2Compat = require("src.mods.Gen2Compat")
local Gen3Compat = require("src.mods.Gen3Compat")
local Hooks = require("src.mods.Hooks")
local LegacyCompat = require("src.mods.LegacyCompat")
local Runtime = require("src.mods.Runtime")
local Steps = require("src.mods.Steps")
local Net = require("src.mods.Net")
local Job = require("src.mods.Job")
local ModThreads = require("src.mods.ModThreads")
local LoadOrder = require("src.mods.LoadOrder")

local Loader = {}
Loader.__index = Loader

local MOD_STATE_FILE = "mod_state.lua" -- legacy migration only
local OPTION_SCHEMAS_FILENAME = "mod_option_schemas.json"
local OPTION_SCHEMAS_VERSION = 1

-- The working tree's engine version is the "0.0.0-dev" placeholder that CI
-- restamps into the packed game.love (src/core/Version.lua:7), and it sorts
-- BELOW every release, so a checkout would fail every mod that names a
-- floor.  A placeholder is not a compatibility statement: skip the range
-- check rather than answer it wrong.  A stamped build checks as it always did.
-- Read at call time, not captured: a build stamps Version before this loads
-- and a test stamps it after.
local function devEngine()
  return Version.engine:match("^0%.0%.0%-") ~= nil
end

-- walk a dotted target path without creating anything; the base view a
-- registry folds against must never perturb Data on a mod-free boot
local function resolvePath(root, path)
  local node = root
  for key in path:gmatch("[^%.]+") do
    if type(node) ~= "table" then return nil end
    node = node[key]
  end
  return node
end

local function readManifest(fs, root)
  local raw, err = fs.read(root .. "/manifest.json")
  if not raw then return nil, err end
  local data, decodeErr = Json.decode(raw)
  if not data then return nil, decodeErr end
  local ok, manifest = pcall(Manifest.validate, data, root)
  if not ok then return nil, manifest end
  return manifest
end

-- the ordering contract every phase walks in: priority ascending, ties by id
local function orderedIds(mods, filter)
  local ids = {}
  for id, mod in pairs(mods) do
    if not filter or filter(mod) then ids[#ids + 1] = id end
  end
  table.sort(ids, function(a, b)
    local pa, pb = mods[a].manifest.priority, mods[b].manifest.priority
    if pa == pb then return a < b end
    return pa < pb
  end)
  return ids
end

-- ------- the require gate
-- Two jobs in one interposition.  The engine_internals/network scan is
-- attribution only and stays dev-mode: it warns and delegates.  The
-- Sandbox.moduleDenial check is not -- require("io") would hand back
-- package.loaded.io and undo the whole mod environment -- so it is installed
-- in player builds too, for any boot that has mods on it.

local devShim = { installed = false, permissions = {}, apis = {}, warned = {}, depth = 0,
  -- fast path for already-loaded, undeniable modules (see fastEligible);
  -- `fast` is the test seam that forces every require down the slow path
  fast = true, memo = {}, onFastHit = nil }

-- The Gen 1 engine modules a Gold boot never instantiates.  Each one still
-- LOADS under Gen 2 -- require finds the file and hands back a module table --
-- so a mod that captures src.core.Game and reads Game.overworld gets nil for
-- the life of the process and its patches land on code nothing runs.  That is
-- the failure the generation gate exists to prevent, and it is worth naming
-- when a forced or gen2compat mod reaches for one anyway.  Gold's own
-- counterparts are src/core/Game2.lua and the src/*/gen2/ trees; the live
-- owner is in the game.ready payload and mod.world resolves per generation.
local GEN1_ONLY_MODULES = {
  ["src.core.Game"] = true,
  ["src.world.OverworldController"] = true,
  ["src.world.PikachuFollower"] = true,
  ["src.world.NPC"] = true,
  ["src.world.Collision"] = true,
  ["src.world.WorldAPI"] = true,
  ["src.world.Map"] = true,
  ["src.battle.BattleState"] = true,
  ["src.script.ScriptRunner"] = true,
  -- Not a dead patch but a dead SCRIPT: Gold's registry carries mod verbs
  -- only (src/mods/Builtins.lua:100), so every Gen 1 built-in in this table
  -- resolves here and then runs as nothing.
  ["src.script.Commands"] = true,
  -- Loads fine under Gold and paints Red's chrome over Gold's options screen,
  -- whose layout is one 18x16 box rather than four 20x4 ones.
  ["src.ui.OptionRows"] = true,
  ["src.ui.PartyMenu"] = true,
  ["src.ui.BoxMenu"] = true,
  ["src.ui.StartMenu"] = true,
  ["src.ui.OptionsMenu"] = true,
}

local function moduleGeneration(name)
  -- Lua accepts both dotted names and paths for the same module.
  name = name:gsub("[/\\]", "."):gsub("^%.+", ""):gsub("%.+", ".")
  if GEN1_ONLY_MODULES[name] or name == "src.battle.BattleAPI"
      or name:find("^src%.[%w_]+%.gen1%.") then
    return 1
  end
  if name:find("^src%.[%w_]+%.gen2%.") or name == "src.core.Game2" then
    return 2
  end
  if name:find("^src%.[%w_]+%.game3%.") or name == "src.core.Game3" then
    return 3
  end
  if name:find("^src%.[%w_]+%.game4%.") or name:find("^src%.[%w_]+%.gen4%.")
      or name == "src.core.Game4" then
    return 4
  end
  if name:find("^src%.[%w_]+%.game5%.") or name:find("^src%.[%w_]+%.gen5%.") then
    return 5
  end
  return nil
end

local function crossGenerationDenial(name, generation)
  if type(name) ~= "string" then return nil end
  local owner = moduleGeneration(name)
  generation = generation or GameVersion.generation()
  if owner == nil or owner == generation then return nil end
  -- Gold and the GBA games already serve Gen 1 names through their
  -- compatibility layers. The DS games have no such adapters.
  if owner == 1 and (generation == 2 or generation == 3) then return nil end
  if generation == 4 or generation == 5 then
    return ("%s is a Gen %d engine module and this is a Gen %d game. "
      .. "Use mod.game for the active game"):format(name, owner, generation)
  end
  return ("%s is a Gen %d engine module and this is a Gen %d game; the structs "
    .. "it reads and writes are not this game's, so anything it stores lands "
    .. "on the save in the wrong shape. Take the game from mod.game and the "
    .. "world from mod.world, which resolve per generation")
    :format(name, owner, generation)
end

local COMPAT = {
  [2] = { module = Gen2Compat, file = "src/mods/Gen2Compat.lua", tag = "gen2" },
  [3] = { module = Gen3Compat, file = "src/mods/Gen3Compat.lua", tag = "gen3" },
}

local function compatFor(generation, version, modId)
  local compat = COMPAT[generation]
  if compat and type(compat.module.appliesTo) == "function"
      and not compat.module.appliesTo(version, devShim.apis[modId]) then
    return nil
  end
  return compat
end

-- the src.* modules the mod surface points authors at: another mod's
-- exports carry a version string that wants range-checking before use, and
-- ChipAsm is the authoring path for chip music and sfx
local SUPPORTED_REQUIRES = {
  ["src.mods.Semver"] = true,
  ["src.audio.ChipAsm"] = true,
  ["src.pokemon.Stats"] = true, -- Stats.isShiny / calc for indicator mods
}

-- Where this file lives, so the shim can tell an engine require from a mod's:
-- a mod chunk is named after its own directory, and this is the only test that
-- survives a lazy require made long after Runtime.currentMod went back to nil.
local ENGINE_PREFIX = (debug.getinfo(1, "S").source or "")
  :gsub("^@", ""):gsub("mods[/\\]Loader%.lua$", "")

local ENGINE_CHUNKS = {
  ["main.lua"] = true,
  ["conf.lua"] = true,
}

local function callerIsMod(level)
  if ENGINE_PREFIX == "" then return false end
  local info = debug.getinfo(level, "S")
  local source = info and info.source
  if not source or source:sub(1, 1) ~= "@" then return false end
  local path = source:sub(2)
  if ENGINE_CHUNKS[path] then return false end
  return path:sub(1, #ENGINE_PREFIX) ~= ENGINE_PREFIX
end

local function scanRequire(name)
  local modId = Runtime.currentMod
  if type(modId) ~= "string" then modId = Runtime.modRequire end
  if type(modId) ~= "string" or type(name) ~= "string" then return end
  local granted = devShim.permissions[modId] or {}
  local function warnOnce(permission)
    local key = modId .. "|" .. permission .. "|" .. name
    if devShim.warned[key] then return end
    devShim.warned[key] = true
    Logger.warn("[%s] undeclared %s require: %s", modId, permission, name)
  end
  -- A Gen 1-only module on a Gold boot is not a permissions question, it is a
  -- dead patch: reported once, attributed, and onto the boot error feed the
  -- manager shows the player rather than a dev-only log line.
  local compat = compatFor(devShim.generation, devShim.version, modId)
  if devShim.generation ~= 1 and GEN1_ONLY_MODULES[name]
      and not (compat and compat.module.serves(name)) then
    local key = modId .. "|" .. (compat and compat.tag or "gen?") .. "|" .. name
    if not devShim.warned[key] then
      devShim.warned[key] = true
      local message = ("%s: requires %s, which a Gen %s game never runs and "
        .. "%s has no adapter for; take the game from "
        .. "the game.ready payload and mod.world")
        :format(modId, name, tostring(devShim.generation),
          compat and compat.file or "no compat layer")
      local errors = devShim.errors
      if errors then errors[#errors + 1] = message end
      Logger.error("%s", message)
    end
  end
  -- link modules are the one place a mod can reach the wire, so network is
  -- the permission that governs them
  if name:match("^src%.link%.") then
    if not granted.network then warnOnce("network") end
  elseif name:match("^src%.") and not SUPPORTED_REQUIRES[name]
      and not granted.engine_internals then
    warnOnce("engine_internals")
  end
end

-- the genuine require, captured before the shim can replace it
local rawRequire = require

-- a module the loader pulls in late on the mod's behalf.  The mod asked for
-- a facade, not for this module nor for whatever it drags in, so the whole
-- load runs at shim depth and neither level is attributed to the mod.
local function engineRequire(name)
  devShim.depth = devShim.depth + 1
  local ok, module = pcall(rawRequire, name)
  devShim.depth = devShim.depth - 1
  if not ok then return nil end
  return module
end

-- Whether a no-owner require of `name` is decided by nothing but
-- package.loaded.  For a caller with no Runtime.currentMod/modRequire the slow
-- path can only (a) deny via Sandbox.moduleDenial(name, nil) -- permissions
-- only ever lift the network denial, so nil permissions is the most
-- restrictive set; the cross-generation denial needs an owner id and does
-- not apply -- (b) warn in scanRequire, which returns at once with no owner,
-- or (c) answer from this generation's compat arm.  None of the three fires
-- when the name is undeniable and unserved.  The answer depends only on
-- (name, generation) -- both deny tables and the adapter tables are
-- load-time constants -- and the memo is keyed by generation and dropped
-- whenever the shim is (re)installed or a session ends.
local function fastEligible(name)
  if type(name) ~= "string" then return false end
  local key = devShim.generation or 0
  local memo = devShim.memo[key]
  if not memo then
    memo = {}
    devShim.memo[key] = memo
  end
  local ok = memo[name]
  if ok == nil then
    local compat = COMPAT[devShim.generation]
    ok = Sandbox.moduleDenial(name, nil) == nil
      and not (compat and compat.module.serves(name))
    memo[name] = ok
  end
  return ok
end

local function resetFastMemo()
  devShim.memo = {}
end

-- test seams: force the slow path (optionally observing each fast return via
-- onHit, nil in production), and read back the live memo
function Loader._setFastRequire(enabled, onHit)
  devShim.fast = enabled and true or false
  devShim.onFastHit = onHit
  resetFastMemo()
end

function Loader._resetShimWarned()
  devShim.warned = {}
end

function Loader._fastRequireMemo()
  return devShim.memo[devShim.generation or 0]
end

function Loader.endSession()
  devShim.generation = nil
  devShim.version = nil
  devShim.errors = nil
  devShim.permissions = {}
  devShim.apis = {}
  resetFastMemo()
end

function Loader:_installDevShim()
  devShim.permissions = {}
  devShim.apis = {}
  for id, mod in pairs(self.mods) do
    devShim.permissions[id] = mod.manifest.permissionSet
    devShim.apis[id] = mod.manifest.api or 1
  end
  devShim.dev = self.dev
  resetFastMemo()
  if devShim.installed then return end
  devShim.installed = true
  local delegate = require
  -- The stock require answers an already-loaded module straight out of
  -- package.loaded, so once every check below has passed the shim can do the
  -- same without the pcall.  Only when delegating to the stock C function:
  -- a Lua wrapper in between may want to see every call.
  local delegateIsStock = delegate == rawRequire
    and type(delegate) == "function"
    and (debug.getinfo(delegate, "S") or {}).what == "C"
  _G.require = function(name, ...)
    -- only the mod's own call is the mod's doing; whatever that module
    -- requires in turn is the engine wiring itself up
    if devShim.depth == 0 then
      -- Fast path: no owner, module already loaded, undeniable and unserved.
      -- Returns exactly what the delegate would for a real module value.
      -- LuaJIT leaves a non-module placeholder (a number, or a userdata
      -- sentinel) in package.loaded while a load is running or after it threw,
      -- and the delegate turns that into a "loop or previous error" error, so
      -- only a table, function or true is taken here.
      if devShim.fast and not (Runtime.currentMod or Runtime.modRequire) then
        local loaded = package.loaded[name]
        local kind = type(loaded)
        if (kind == "table" or kind == "function" or loaded == true)
            and fastEligible(name) then
          local onHit = devShim.onFastHit
          if onHit then onHit(name) end
          return loaded
        end
      end
      -- Backstop for the deny list Sandbox.envFor's require already applies:
      -- an engine module requiring io is the engine wiring itself up, a mod
      -- doing it is the hole this closes, and any future path that runs mod
      -- code without a sandbox env still lands here.
      local owner = Runtime.currentMod or Runtime.modRequire
      local id = type(owner) == "string" and owner or nil
      if owner then
        local denial = Sandbox.moduleDenial(name, devShim.permissions[id])
          or (id and crossGenerationDenial(name, devShim.generation))
        if denial then error(("[%s] %s"):format(id or "mod", denial), 0) end
      else
        local denial = Sandbox.moduleDenial(name, nil)
        if denial and callerIsMod(3) then error(("[mod] %s"):format(denial), 0) end
      end
      if devShim.dev or devShim.generation ~= 1 then scanRequire(name) end
      -- The Gen 1 name a mod asked for, answered by this generation's compat arm.
      -- Engine code keeps the real module: src/render/PaletteFX.lua:776
      -- requires src.core.Game on both generations and means it.
      local compat = compatFor(devShim.generation, devShim.version, id)
      if compat and compat.module.serves(name)
          and (owner or callerIsMod(3)) then
        local adapter = compat.module.resolve(name, id, devShim.apis[id])
        if adapter then
          local key = "adapter|" .. compat.tag .. "|" .. name
          if not devShim.warned[key] then
            devShim.warned[key] = true
            Logger.info("%s facade: %s -> %s", compat.tag, name,
              tostring(compat.module.ADAPTERS[name]))
          end
          return adapter
        end
      end
    end
    if delegateIsStock then
      -- a userdata or number here is require's own "loading" / failed-load
      -- placeholder (LuaJIT leaves a number after a loader threw), whose
      -- error the stock path has to raise
      local loaded = package.loaded[name]
      local kind = type(loaded)
      if kind == "table" or kind == "function" or loaded == true then
        return loaded
      end
    end
    devShim.depth = devShim.depth + 1
    local ok, result = pcall(delegate, name, ...)
    devShim.depth = devShim.depth - 1
    if not ok then error(result, 0) end
    return result
  end
end

-- opts.fs injects a filesystem (read/getInfo/load/getDirectoryItems, plus
-- write where enable-state should persist) so the loader runs headless under
-- plain Lua; the default is love.filesystem.  opts.dev forces the dev-mode
-- tripwire on for tests that cannot set the environment.
function Loader.new(opts)
  local dev = opts and opts.dev
  local version = opts and opts.version
  if dev == nil then
    dev = os.getenv("POKEPORT_DEV") == "1" or _G.POKEPORT_DEV_MODE == true
  end
  local self = setmetatable({
    mods = {}, loaded = {}, errors = {}, initialized = false,
    events = Events.new(), hooks = Hooks.new(), content = {}, assets = {},
    exports = {}, migrations = {}, order = {},
    modSave = {}, modOptions = {}, optionSchemas = {}, imageCache = {},
    modInput = {}, modEnv = {}, stepsQueues = {}, cartSwitches = {},
    fs = (opts and opts.fs) or (love and love.filesystem),
    cart = opts and opts.cart or nil,
    dev = dev == true,
    safeMode = false,
    -- Keep an injected version and its generation together even when the
    -- process-wide version still belongs to another game.
    generation = (opts and opts.generation)
      or GameVersion.generation(GameVersion.VERSIONS[version] and version),
    version = version,
  }, Loader)
  assert(self.fs, "Loader.new requires opts.fs when love is unavailable")
  if not self.version then self.version = self:_targetVersion() end
  -- Schemas.shapeFor, not the catalog spec: a registry whose Gen 2 records are
  -- shaped differently (a species' specialAttack/specialDefense, an encounter
  -- table keyed by kind, a trainer CLASS hanging off .classes) carries its Gen
  -- 2 shape beside the Gen 1 one, and resolving it once here is what makes
  -- every reader downstream generation-blind: Schemas.check off registry.spec,
  -- Registry's fold/baseAt/baseIds, _mergeOrder's depth and _merge's
  -- spec.write / spec.semantics all read this one spec and never ask again.
  -- Gen 1 and any registry with no Gen 2 shape get the catalog table itself.
  for name, spec in pairs(Schemas.REGISTRIES) do
    self.content[name] = Registry.new(name, Schemas.shapeFor(name, spec, self.generation))
  end
  self.disabled = {}
  self.gen2Forced = {}
  return self
end

-- Prefer this boot's version. Only a generation-only harness needs to
-- infer it, and only when the running game belongs to that generation.
function Loader:_targetVersion()
  if self.version then return self.version end
  local version = GameVersion.get and GameVersion.get()
  if not (version and GameVersion.VERSIONS[version]) then return nil end
  if GameVersion.generation(version) ~= self.generation then return nil end
  return version
end

-- The version an enable flag is read and written under: this running game.
-- Reads and writes go through the same answer so the two can never drift.
function Loader:_enableScope()
  return SaveData.modScope(self:_targetVersion())
end

function Loader:_loadState()
  self.disabled = {}
  if self.arenaMode then
    self.safeMode = false
    Runtime.safeMode = false
    self.gen2Forced = {}
    self.modOptions = {}
    self.playerSaved, self.playerRank, self.playerFloor = nil, {}, 1
    return
  end
  local options = SaveData.loadOptions(self.fs)
  self.safeMode = SaveData.isSafeMode(options)
  Runtime.safeMode = self.safeMode
  self.playerSaved = SaveData.modOrder(options)
  self.playerRank, self.playerFloor = LoadOrder.rank(self.playerSaved)
  local scope = self:_enableScope()
  local ids = {}
  for id in pairs(options.mods or {}) do ids[id] = true end
  local bucket = scope and (options.modsByVersion or {})[scope]
  if type(bucket) == "table" then
    for id in pairs(bucket) do ids[id] = true end
  end
  for id in pairs(ids) do
    if SaveData.modEnabled(options, id, scope) == false then
      self.disabled[id] = true
    end
  end
  -- the player's target override, resolved for THIS game: forcing a mod onto
  -- Gold never changes whether it runs on Red (SaveData.modForced)
  self.gen2Forced = {}
  local version = self:_targetVersion()
  if ModTargets.canForce(version, self.generation) then
    for id in pairs(options.modsGen2 or {}) do
      if SaveData.modForced(options, id, version, self.generation) then
        self.gen2Forced[id] = true
      end
    end
  end
  -- mod.options reads through this; M11 owns writing it back
  self.modOptions = options.modOptions or {}
  -- Migrate the original prototype manager's separate state file into the
  -- normal persistent options file once.  New Game never resets options.
  if next(options.mods or {}) == nil and self.fs.getInfo
      and self.fs.getInfo(MOD_STATE_FILE) then
    local chunk = self.fs.load(MOD_STATE_FILE)
    -- `chunk and pcall(chunk)` truncates to one value, so state came back nil
    -- however well the chunk ran and the migration below never fired once:
    -- the guard has to be a statement for pcall's second return to survive.
    local ok, state = false, nil
    if chunk then ok, state = pcall(chunk) end
    if ok and type(state) == "table" then
      for id, disabled in pairs(state) do
        if disabled then
          options.mods[id] = false
          self.disabled[id] = true
        end
      end
      if self.fs.write then SaveData.saveOptions(options, self.fs) end
    end
  end
end

function Loader:_saveState()
  -- a read-only injected fs keeps enable toggles in-memory only
  if not self.fs.write then return end
  local options = SaveData.loadOptions(self.fs)
  options.mods = options.mods or {}
  local scope = self:_enableScope()
  local version = self:_targetVersion()
  local canForce = version and ModTargets.canForce(version, self.generation)
  for id in pairs(self.mods) do
    -- a switch the cart owns is answered in the cart's scope by setEnabled,
    -- so it never rewrites what the base game runs
    if not self.cartSwitches[id] then
      SaveData.setModEnabled(options, id, not self.disabled[id], scope)
    end
    -- only the games this boot can answer for: another version's overrides
    -- are not this run's to rewrite.  With no version (an injected-generation
    -- harness) the override stays in memory for this boot only.
    if canForce then
      SaveData.setModForced(options, id, self.gen2Forced[id] == true, version)
    end
  end
  SaveData.saveOptions(options, self.fs)
end

-- Export the runtime option schemas after mod entry chunks have run.  This
-- is an optional, data-only handoff for native launchers: they must not run
-- arbitrary mod code before boot just to discover settings.  The snapshot is
-- deliberately written beside options.lua so every platform's native shell
-- can use the same filesystem contract.
function Loader:_writeOptionSchemas()
  local fs = SaveData.persistenceFs(self.fs)
  if not (fs and fs.write) then return end

  local ds = ModTargets.isDsHost(self.version)
  local mods, runtime = {}, {}
  for id, mod in pairs(self.mods) do
    if mod.enabled and not mod.failed then
      local schema = self.optionSchemas[id]
      if ds and schema and mod.state == "loaded" and mod.manifest.api == 3
          and not mod.manifest.options_schema then
        runtime[id] = { version = mod.manifest.version, rows = schema }
      end
      -- Keep the legacy manifest options_schema path visible to native
      -- consumers too. ManagerState loads this same data-only chunk on
      -- demand; using it here means older mods do not need to migrate to
      -- mod.options:define just to appear in a launcher settings screen.
      if schema == nil and mod.manifest.options_schema and self.fs.load then
        local ok, rows = pcall(function()
          local path = SafePath.join(mod.path, mod.manifest.options_schema,
            "options_schema")
          local chunk = Sandbox.loadFile(self.fs, path, self:_modEnv(mod))
          return chunk and chunk()
        end)
        if ok and type(rows) == "table" then schema = rows end
      end
      if schema ~= nil then
        mods[id] = schema
      end
    end
  end

  local function write(path, entries, game)
    -- Clear stale rows after a failed or disabled mod, without creating
    -- storage on a fresh mod-free boot.
    if not next(entries) and not (fs.getInfo and fs.getInfo(path)) then return end
    local ok, encoded = pcall(Json.encode, {
      schema_version = OPTION_SCHEMAS_VERSION, mods = entries, game = game,
    })
    if not ok then
      Logger.warn("mod option schema export: failed to encode: %s", tostring(encoded))
      return
    end
    local written, err = fs.write(path, encoded)
    if not written then
      Logger.warn("mod option schema export: failed to write: %s", tostring(err))
    end
  end

  -- Preserve the native snapshot exactly. The DS launcher also needs the
  -- last successful definitions for each game across intervening boots.
  write(OPTION_SCHEMAS_FILENAME, mods)
  if ds and not self.safeMode then
    local ok, err = pcall(write, "mod_option_schemas_" .. self.version .. ".json", runtime, self.version)
    if not ok then Logger.warn("DS option schema export failed: %s", tostring(err)) end
  end
end

function Loader:setEnabled(id, enabled)
  if self.safeMode then return false end
  if not self.mods[id] then return false end
  self.disabled[id] = not enabled
  self.mods[id].enabled = enabled
  if self.cartSwitches[id] and self.cartReport then
    SaveData.setCartModEnabled(self.cartReport.id, id, enabled, self.fs)
  end
  self:_saveState()
  return true
end

-- Takes effect on the next boot, like every other load-time decision: the
-- gate runs once, before any entry chunk.  Second return is false when the
-- choice could not be persisted for a game, so the caller does not promise a
-- restart will honour it.
function Loader:setGen2Forced(id, forced)
  if self.safeMode then return false, false end
  if not self.mods[id] then return false, false end
  if not ModTargets.canForce(self:_targetVersion(), self.generation) then return false, false end
  self.gen2Forced[id] = forced or nil
  self:_saveState()
  local persisted = self:_targetVersion() ~= nil and self.fs.write ~= nil
  if not persisted then
    Logger.warn("mod %s: target override kept for this boot only", id)
  end
  return true, persisted
end

function Loader:isGen2Forced(id)
  return self.gen2Forced[id] == true
end

function Loader:_discover()
  if not self.fs.getDirectoryItems then return end
  local roots = { "mods" }
  for _, root in ipairs(roots) do
    if self.fs.getInfo(root) then
      for _, name in ipairs(self.fs.getDirectoryItems(root)) do
        local path = root .. "/" .. name
        local info = self.fs.getInfo(path)
        -- a dev-linked mod dir (ln -s) reports type "symlink" even with
        -- setSymlinksEnabled(true) -- PhysFS never resolves the symlink's
        -- own getInfo, only traversal into it. readManifest below still
        -- correctly no-ops on a symlink that isn't a directory.
        if info and (info.type == "directory" or info.type == "symlink") then
          local manifest, err = readManifest(self.fs, path)
          if manifest then
            if self.mods[manifest.id] then
              self.errors[#self.errors + 1] =
                ("%s: duplicate mod id (ignored %s)"):format(manifest.id, path)
            else
              self.mods[manifest.id] = { manifest = manifest, path = path }
            end
          else
            Logger.warn("mod %s ignored: %s", path, tostring(err))
          end
        end
      end
    end
  end
end

-- ------- custom carts

local function installedVersions(installed)
  local out = {}
  for key, entry in pairs(installed or {}) do
    if type(entry) == "table" then
      local manifest = type(entry.manifest) == "table" and entry.manifest or entry
      local id = manifest.id or (type(key) == "string" and key or nil)
      if type(id) == "string" then out[id] = manifest.version end
    end
  end
  return out
end

local function pinnedVersion(pin)
  local version = pin.version
  if type(version) ~= "string" or version == "" then return nil end
  if pin.source == "local" and version == CartStore.UNPINNED_VERSION then return nil end
  return version
end

local function sameVersion(want, have)
  local order = Semver.compare(want, have)
  if order ~= nil then return order == 0 end
  return want == have
end

local function cartComplaints(report)
  local parts = {}
  for _, row in ipairs(report.missing) do
    parts[#parts + 1] = ("%s %s is not installed")
      :format(row.id, row.version or "(any version)")
  end
  for _, row in ipairs(report.mismatched) do
    parts[#parts + 1] = ("%s is pinned at %s but %s is installed")
      :format(row.id, row.version, row.installed)
  end
  return parts
end

-- Whether the player's own enable flag decides a pinned mod.  "sealed+" hands
-- every pin over; any other seal hands over only the pins the cart ships off.
function Loader.pinTogglable(report, pin)
  if type(report) ~= "table" or type(pin) ~= "table" then return false end
  if report.seal == "sealed+" then return true end
  if pin.enabled ~= false then return false end
  return not (report.seal == "sealed" and not report.broken)
end

function Loader.planCart(cart, installed, broken)
  local report = { seal = "sealed", sealed = true, broken = broken == true,
    order = {}, rank = {}, pins = {}, missing = {}, mismatched = {},
    floor = 1, refused = false }
  if type(cart) ~= "table" then
    report.enforced = true
    report.refused = true
    report.message = "this cart is not installed"
    return report
  end
  report.id, report.title = cart.id, cart.title
  report.seal = CartManifest.SEALS[cart.seal] and cart.seal or "sealed"
  report.sealed = report.seal ~= "open"
  report.enforced = report.sealed and not report.broken
  local have = installedVersions(installed)
  local pins = {}
  for _, pin in ipairs(cart.mods or {}) do
    if type(pin) == "table" and type(pin.id) == "string" then pins[pin.id] = pin end
  end
  for _, id in ipairs(cart.load_order or {}) do
    local pin = pins[id]
    if pin and not report.pins[id] then
      report.order[#report.order + 1] = id
      report.rank[id] = #report.order
      report.pins[id] = pin
      local want, got = pinnedVersion(pin), have[id]
      if got == nil then
        report.missing[#report.missing + 1] =
          { id = id, version = want, source = pin.source }
      elseif want and not sameVersion(want, got) then
        report.mismatched[#report.mismatched + 1] =
          { id = id, version = want, installed = got }
      end
    end
  end
  report.floor = #report.order + 1
  local parts = cartComplaints(report)
  if #parts > 0 then
    report.message = ("%s: %s"):format(cart.title or cart.id or "cart",
      table.concat(parts, "; "))
    report.refused = report.enforced
  end
  return report
end

function Loader:cartStatus()
  return self.cartReport
end

Loader.ARENA_MODES = { normal = true, disableAll = true, cartOnly = true }

local function translationCandidate(manifest)
  if type(manifest) ~= "table" then return false end
  if manifest.language ~= true then return false end
  if manifest.affects_link ~= false then return false end
  return #(manifest.permissions or {}) == 0
end

function Loader:_arenaDisableAll()
  for id, mod in pairs(self.mods) do
    if not translationCandidate(mod.manifest) then self.disabled[id] = true end
  end
end

function Loader:_arenaVerifyTranslations()
  local ok, Handshake = pcall(require, "src.link.Handshake")
  if not ok or not Handshake or not Handshake.onlineBlockers then return end
  local blocked = {}
  for _, entry in ipairs(Handshake.onlineBlockers({ mods = self })) do
    blocked[entry.id] = true
  end
  if next(blocked) == nil then return end
  for id in pairs(blocked) do
    local mod = self.mods[id]
    if mod then
      self:_rollback(id)
      mod.enabled, mod.state = false, "disabled"
      mod.skipReason = "not a verified translation"
      self.disabled[id] = true
    end
  end
  for i = #self.loaded, 1, -1 do
    if blocked[self.loaded[i].manifest.id] then table.remove(self.loaded, i) end
  end
  for i = #self.order, 1, -1 do
    if blocked[self.order[i]] then table.remove(self.order, i) end
  end
end

function Loader:_arenaCart()
  local cartId = self.arenaCartId
  if type(cartId) ~= "string" or cartId == "" then
    return false, "no cart chosen"
  end
  local cart, err = self.cart
  if not cart then cart, err = CartStore.get(cartId, self.fs) end
  if not cart then
    return false, tostring(err or "this cart is not installed")
  end
  local report = Loader.planCart(cart, self.mods, self.arenaSealBroken)
  report.id = cartId
  self.cartReport = report
  if self.arenaSealBroken then return false, "this save's seal is broken" end
  if cart.seal ~= "sealed" then
    return false, ("%s is not a sealed cart"):format(cart.title or cartId)
  end
  if report.refused or not report.enforced then
    return false, report.message or ("%s cannot be enforced"):format(cartId)
  end
  self.cartSwitches = {}
  for id, mod in pairs(self.mods) do
    local pin = report.pins[id]
    if pin then
      local on = CartManifest.modEnabled(pin)
      mod.enabled, mod.state = on, on and "pending" or "disabled"
      self.disabled[id] = not on or nil
    else
      mod.enabled, mod.state = false, "disabled"
      self.disabled[id] = true
    end
  end
  local merged = {}
  for id, pin in pairs(report.pins) do
    local bucket = {}
    for key, value in pairs(pin.options or {}) do bucket[key] = value end
    merged[id] = bucket
  end
  self.modOptions = merged
  return true
end

function Loader:_applyCart()
  local cartId = SaveData.getCart()
  if not cartId or self.safeMode then return end
  local cart, err = self.cart, nil
  if not cart then cart, err = CartStore.get(cartId, self.fs) end
  local report = Loader.planCart(cart, self.mods, SaveData.isSealBroken())
  report.id = cartId
  if not cart then
    report.message = ("%s: %s"):format(cartId, tostring(err or "this cart is not installed"))
  end
  self.cartReport = report
  if report.refused then
    for _, mod in pairs(self.mods) do
      mod.enabled, mod.state = false, "disabled"
    end
    self.errors[#self.errors + 1] = report.message
    Logger.error("cart %s refused: %s", cartId, report.message)
    return
  end
  if report.message then Logger.warn("cart %s: %s", cartId, report.message) end
  -- the pins whose switch the cart hands to the player: their answer lives in
  -- the cart's own scope, never in the per-game flags
  self.cartSwitches = {}
  local options = SaveData.loadOptions(self.fs)
  for id, mod in pairs(self.mods) do
    local pin = report.pins[id]
    if pin then
      local on = CartManifest.modEnabled(pin)
      if Loader.pinTogglable(report, pin) then
        local chosen = SaveData.cartModEnabled(options, cartId, id)
        if type(chosen) == "boolean" then on = chosen end
        self.cartSwitches[id] = true
      end
      mod.enabled, mod.state = on, on and "pending" or "disabled"
    elseif report.enforced then
      mod.enabled, mod.state = false, "disabled"
    end
  end
  local merged = {}
  for id, bucket in pairs(self.modOptions) do merged[id] = bucket end
  for id, pin in pairs(report.pins) do
    local bucket = {}
    for key, value in pairs(pin.options or {}) do bucket[key] = value end
    if not report.enforced then
      for key, value in pairs(self.modOptions[id] or {}) do bucket[key] = value end
    end
    merged[id] = bucket
  end
  self.modOptions = merged
end

function Loader:_cartRank(id)
  local report = self.cartReport
  if not report then return 0 end
  return report.rank[id] or report.floor
end

function Loader:_playerRank(id)
  local rank = self.playerRank
  if not rank then return 1 end
  return rank[id] or self.playerFloor or 1
end

-- ------- validate and resolve

-- a failed mod keeps the user's enable flag (the manager still shows it as
-- enabled-but-broken) and is treated as absent by every later phase
function Loader:_fail(mod, state, reason)
  if mod.failed then return end
  mod.failed, mod.state, mod.failure = true, state, reason
  self.errors[#self.errors + 1] = mod.manifest.id .. ": " .. reason
  Logger.error("mod %s failed: %s", mod.manifest.id, reason)
end

-- left out rather than broken: inactive like a failure, but off the boot
-- error list and rendered with its own manager row state (ManagerState:264)
function Loader:_skip(mod, state, reason)
  if mod.failed then return end
  mod.failed, mod.state, mod.skipReason = true, state, reason
  Logger.info("mod %s skipped: %s", mod.manifest.id, reason)
end

local function isActive(mod)
  return mod.enabled and not mod.failed
end

-- the Data path a registry merges into for THIS boot's generation, or nil
-- when it has no home here (Schemas.GEN2)
function Loader:_target(name, spec)
  return Schemas.targetFor(name, spec, self.generation, self.version)
end

-- Which games a mod runs on is opt-in per manifest (`games`, and the legacy
-- gen2compat it subsumes).  A mod that did not claim THIS game is left out of
-- the boot whole: not loaded, no registrations, no subscriptions.  The
-- alternative is what this replaces -- the mod loads, the manager shows it
-- enabled, and roughly four of its hooks out of a hundred actually fire --
-- which reads as a broken mod rather than an absent one.  This is a skip and
-- not a failure: it is not the mod's bug, so it stays off the boot error list
-- and out of the log's error stream, and the manager gives it its own row
-- state.
--
-- The gate is per VERSION, not only per generation: `games: ["blue"]` is a
-- claim about Blue, and the two mod UIs already say "For Blue, not Red" off
-- the same ModTargets answer, so enforcing it here is what makes that line a
-- verdict instead of a decoration.
--
-- The player owns the override.  The manifest is the AUTHOR's claim, and a mod
-- written before the field existed can never carry it, so `options.modsGen2`
-- (the manager's TRY HERE ANYWAY toggle, scoped to one game) forces one on for
-- this boot; a forced mod loads normally and keeps a note saying it was never
-- verified here.
function Loader:_gateGeneration()
  local version = self:_targetVersion()
  for _, id in ipairs(orderedIds(self.mods, isActive)) do
    local mod = self.mods[id]
    local forced = self.gen2Forced[id]
    if ModTargets.runsHere(mod.manifest, version, self.generation, forced) then
      if forced and not ModTargets.supports(mod.manifest, version, self.generation) then
        mod.forcedGen2 = true
        mod.skipReason = ("forced onto this Gen %d game; not verified by its author")
          :format(self.generation)
        Logger.warn("mod %s: %s", id, mod.skipReason)
      end
    elseif self.generation == 2 and not mod.manifest.gen2compat then
      -- the whole-generation miss keeps its own wording: gen2compat is the
      -- field the author has to add, so the skip line names it
      self:_skip(mod, "wrong_generation",
        ("not marked gen2compat; this is a Gen %d game"):format(self.generation))
    elseif version then
      -- claimed some game, just not this one (ModTargets.detail)
      self:_skip(mod, "wrong_generation", ModTargets.detail(mod.manifest, version))
    else
      -- worded from the loader's own generation, not from GameVersion's
      -- current id: the two agree in a real boot, and a harness that injects
      -- a generation should not produce a sentence naming the wrong game
      self:_skip(mod, "wrong_generation",
        ("not made for a Gen %d game"):format(self.generation))
    end
  end
end

function Loader:_exists(path)
  if not self.fs.getInfo then return true end
  return self.fs.getInfo(path) ~= nil
end

-- static per-manifest checks that need the filesystem or the engine version.
-- Enabled mods only: a mod the user switched off is not a boot problem
function Loader:_validate()
  for _, id in ipairs(orderedIds(self.mods, isActive)) do
    local mod = self.mods[id]
    local manifest = mod.manifest
    local reason
    if not self:_exists(mod.path .. "/" .. manifest.entry) then
      reason = "entry file missing: " .. manifest.entry
    elseif manifest.options_schema
        and not self:_exists(mod.path .. "/" .. manifest.options_schema) then
      reason = "options_schema file missing: " .. manifest.options_schema
    elseif manifest.assets_transforms
        and not self:_exists(mod.path .. "/" .. manifest.assets_transforms) then
      reason = "assets_transforms file missing: " .. manifest.assets_transforms
    end
    if not reason and #(manifest.required_imports or {}) > 0 then
      for _, import in ipairs(manifest.required_imports) do
        local path = mod.path .. "/baseroms/" .. import.file
        if not self:_exists(path) then
          reason = "required import missing: " .. import.name
          break
        end
        local valid, importErr = RequiredImports.validateStored(
          manifest, import, self.fs)
        if not valid then
          reason = "required import invalid: " .. import.name
            .. " (" .. tostring(importErr) .. ")"
          break
        end
      end
    end
    if not reason and #(manifest.required_assets or {}) > 0 then
      local Importers = engineRequire("src.import.Importers")
      for _, spec in ipairs(Importers and manifest.required_assets or {}) do
        local pack, packErr = Importers.resolve(spec, self.fs)
        if not pack then
          reason = "required asset pack unavailable: " .. tostring(packErr)
            .. " -- import it from the launcher's IMPORTERS tab"
          break
        end
      end
    end
    if not reason and manifest.game_version and not devEngine() then
      local ok, err = Semver.satisfies(Version.engine, manifest.game_version)
      if not ok then
        reason = ("needs game version %s, engine is %s")
          :format(manifest.game_version, Version.engine)
        if err then reason = reason .. " (" .. err .. ")" end
      end
    end
    if reason then self:_fail(mod, "invalid", reason) end
  end
end

-- hard dependencies must exist, be enabled, have survived, and satisfy their
-- range; run to a fixpoint so failures propagate to dependents transitively
function Loader:_enforceDependencies()
  local targetVersion = self:_targetVersion()
  local generation = self.generation
  local changed = true
  while changed do
    changed = false
    for _, id in ipairs(orderedIds(self.mods, isActive)) do
      local mod = self.mods[id]
      for _, spec in ipairs(mod.manifest.dependencySpecs) do
        if ModTargets.specApplies(spec, targetVersion, generation) then
          local dep = self.mods[spec.id]
          local reason, skip
          if not dep then
            reason = "missing dependency: " .. spec.id
          elseif not dep.enabled then
            reason = ("dependency %s is disabled"):format(spec.id)
          elseif dep.state == "wrong_generation" then
            -- the gate's skip is contagious as a SKIP, not as a failure: the
            -- dependency has no bug to report and neither does this mod, so
            -- nothing here lands on the boot error list
            skip = true
            -- carry the dependency's own reason: it names the game or the
            -- missing gen2compat, and a guess here would name the wrong one
            reason = ("depends on %s, which does not run here (%s)")
              :format(spec.id, dep.skipReason or "not made for this game")
          elseif dep.failed then
            reason = ("dependency %s failed to load"):format(spec.id)
          elseif spec.range
              and not Semver.satisfies(dep.manifest.version, spec.range) then
            reason = ("needs %s@%s, found %s")
              :format(spec.id, spec.range, dep.manifest.version)
          end
          if reason then
            if skip then
              self:_skip(mod, "wrong_generation", reason)
            else
              self:_fail(mod, "blocked_dependency", reason)
            end
            changed = true
            break
          end
        end
      end
    end
  end
end

-- Tarjan SCC over the hard-dependency graph: only a cycle's own members
-- fail, so an unrelated mod beside a cycle still loads
function Loader:_failCycles()
  local targetVersion = self:_targetVersion()
  local generation = self.generation
  local mods = self.mods
  local counter, stack, onStack, index, low = 0, {}, {}, {}, {}
  local cycles = {}
  local function connect(id)
    counter = counter + 1
    index[id], low[id] = counter, counter
    stack[#stack + 1] = id
    onStack[id] = true
    local selfEdge = false
    for _, spec in ipairs(mods[id].manifest.dependencySpecs) do
      if ModTargets.specApplies(spec, targetVersion, generation) then
        local dep = mods[spec.id]
        if spec.id == id then selfEdge = true end
        if dep and isActive(dep) and spec.id ~= id then
          if not index[spec.id] then
            connect(spec.id)
            if low[spec.id] < low[id] then low[id] = low[spec.id] end
          elseif onStack[spec.id] and index[spec.id] < low[id] then
            low[id] = index[spec.id]
          end
        end
      end
    end
    if low[id] == index[id] then
      local component = {}
      repeat
        local top = table.remove(stack)
        onStack[top] = false
        component[#component + 1] = top
      until top == id
      if #component > 1 or selfEdge then cycles[#cycles + 1] = component end
    end
  end
  for _, id in ipairs(orderedIds(mods, isActive)) do
    if not index[id] then connect(id) end
  end
  for _, component in ipairs(cycles) do
    table.sort(component)
    local trace = table.concat(component, " -> ") .. " -> " .. component[1]
    for _, id in ipairs(component) do
      self:_fail(mods[id], "blocked_dependency", "circular dependency: " .. trace)
    end
  end
end

-- the declaring mod loses: it asserted the incompatibility, and judging every
-- claim against one snapshot makes a mutual pair fail together
function Loader:_enforceConflicts()
  local doomed = {}
  for _, id in ipairs(orderedIds(self.mods, isActive)) do
    local mod = self.mods[id]
    for _, spec in ipairs(mod.manifest.conflictSpecs) do
      local other = self.mods[spec.id]
      if other and isActive(other)
          and (not spec.range
            or Semver.satisfies(other.manifest.version, spec.range)) then
        doomed[#doomed + 1] = { mod = mod,
          reason = ("conflicts with %s %s"):format(spec.id, other.manifest.version) }
        break
      end
    end
  end
  for _, entry in ipairs(doomed) do
    self:_fail(entry.mod, "conflict", entry.reason)
  end
end

-- Kahn over the surviving graph with the ready set kept in (priority, id)
-- order, so dependencies come first and the rest matches the v1 contract
function Loader:_order()
  local targetVersion = self:_targetVersion()
  local generation = self.generation
  local pending, indegree, dependents = {}, {}, {}
  if self.playerSaved and #self.playerSaved > 0 then
    local entries = {}
    for id, mod in pairs(self.mods) do
      entries[#entries + 1] = { id = id, priority = mod.manifest and mod.manifest.priority }
    end
    self.playerRank, self.playerFloor =
      LoadOrder.rank(LoadOrder.materialize(self.playerSaved, entries))
  end
  for _, id in ipairs(orderedIds(self.mods, isActive)) do
    pending[id], indegree[id] = true, 0
  end
  for id in pairs(pending) do
    local manifest = self.mods[id].manifest
    local function edge(depId)
      if not pending[depId] or depId == id then return end
      dependents[depId] = dependents[depId] or {}
      dependents[depId][#dependents[depId] + 1] = id
      indegree[id] = indegree[id] + 1
    end
    for _, spec in ipairs(manifest.dependencySpecs) do
      if ModTargets.specApplies(spec, targetVersion, generation) then
        edge(spec.id)
      end
    end
    -- optional dependencies order without requiring anything
    for _, spec in ipairs(manifest.optionalSpecs) do
      if ModTargets.specApplies(spec, targetVersion, generation) then
        edge(spec.id)
      end
    end
  end
  local ordered = {}
  local function nextId()
    local best
    for id in pairs(pending) do
      if indegree[id] == 0 then
        if not best then
          best = id
        else
          local ra, rb = self:_cartRank(id), self:_cartRank(best)
          local ua, ub = self:_playerRank(id), self:_playerRank(best)
          local pa, pb = self.mods[id].manifest.priority,
            self.mods[best].manifest.priority
          if ra < rb or (ra == rb and (ua < ub or (ua == ub
              and (pa < pb or (pa == pb and id < best))))) then
            best = id
          end
        end
      end
    end
    if best then return best end
    -- optional dependencies can close a loop the hard-dependency cycle check
    -- deliberately ignores; break it at the lowest-ordered id rather than
    -- silently dropping the mods
    local leftovers = {}
    for id in pairs(pending) do leftovers[#leftovers + 1] = id end
    if #leftovers == 0 then return nil end
    table.sort(leftovers)
    Logger.warn("optional dependency loop broken at %s", leftovers[1])
    return leftovers[1]
  end
  while true do
    local id = nextId()
    if not id then break end
    pending[id], indegree[id] = nil, nil
    ordered[#ordered + 1] = self.mods[id]
    for _, dependent in ipairs(dependents[id] or {}) do
      if indegree[dependent] then indegree[dependent] = indegree[dependent] - 1 end
    end
  end
  return ordered
end

-- merge order is a property of the target paths, never of pairs(): a
-- whole-table registry ("audio") has to land before the granular ones nested
-- under it ("audio.sfx"), or its subtable swap discards every id they already
-- wrote into the object it replaces.  A strict prefix always has fewer
-- segments, so shallowest-first buys that; the name breaks ties so the same
-- content always merges the same way.
function Loader:_mergeOrder()
  local names, depth = {}, {}
  for name, registry in pairs(self.content) do
    names[#names + 1] = name
    local segments = 0
    -- the routed path, not spec.target: nesting is a property of where the
    -- content actually lands, and that is per generation (Schemas.GEN2)
    for _ in (self:_target(name, registry.spec) or ""):gmatch("[^%.]+") do
      segments = segments + 1
    end
    depth[name] = segments
  end
  table.sort(names, function(a, b)
    if depth[a] ~= depth[b] then return depth[a] < depth[b] end
    return a < b
  end)
  return names
end

function Loader:_resolve()
  self:_enforceDependencies()
  self:_failCycles()
  self:_enforceDependencies()
  self:_enforceConflicts()
  self:_enforceDependencies()
  return self:_order()
end

-- per-registry accessor bound to one mod: schema violations are load
-- errors for api 2 mods and attributed warnings for api 1 (compat), and a
-- deprecated name warns once per mod on first use
function Loader:_contentApi(mod, registry, deprecation)
  local loader = self
  local modId = mod.manifest.id
  local apiLevel = mod.manifest.api or 1
  local warned = false
  local function note()
    if deprecation and not warned then
      warned = true
      Logger.warn("[%s] %s", modId, deprecation)
    end
  end
  local function validate(mode, id, value)
    local ok, err = Schemas.check(registry.spec, registry.name, id, value, mode)
    if ok then return end
    if apiLevel >= 2 then error(err, 0) end
    Logger.warn("[%s] %s", modId, err)
  end
  local function prepare(id, value, mode)
    if loader.generation == 2 then
      if registry.name == "marts" then return Schemas.gen2MartValue(id, value) end
      if registry.name == "fly_points" then
        return Schemas.gen2FlyPointValue(registry, id, value, loader.baseData)
      end
      return Schemas.gen2Index(registry, id, value, loader.baseData, mode)
    end
    return value
  end
  -- A registry with no home in this generation (Schemas.routing) takes the
  -- write and drops it.  Reported once per mod per registry, into the same feed
  -- the manager shows, because a mod that declared gen2compat and then wrote
  -- here is owed the reason -- but NOT fatal: a mod that supports both
  -- generations registers its content unconditionally and should still load
  -- the half that does apply.
  --
  -- Worded from loader.generation, the way _gateGeneration's skipReason is,
  -- because the gating runs BOTH ways now: Schemas.GEN1 gates the six Gen
  -- 2-only registries (held_items, phone_contacts, decorations, apricorns,
  -- landmarks, radio_channels), so a Red boot rejecting a write to
  -- `decorations` must not claim it has "no Gen 2 target".
  local gated = Schemas.gatedFor(registry.name, loader.generation, loader.version)
  local toldGated = false
  local function dropped()
    if not gated then return false end
    if not toldGated then
      toldGated = true
      local message = ("%s: the %s registry has no Gen %d target; those "
        .. "registrations do not apply here")
        :format(modId, registry.name, loader.generation)
      loader.errors[#loader.errors + 1] = message
      Logger.warn("%s", message)
    end
    return true
  end
  return {
    register = function(_, id, value)
      note()
      if dropped() then return nil end
      value = prepare(id, value)
      validate("register", id, value)
      loader:_journal(registry.name)
      return registry:register(id, value, modId)
    end,
    override = function(_, id, value)
      note()
      if dropped() then return nil end
      value = prepare(id, value)
      validate("override", id, value)
      loader:_journal(registry.name)
      return registry:override(id, value, modId)
    end,
    patch = function(_, id, partial)
      note()
      if dropped() then return nil end
      partial = prepare(id, partial, "patch")
      validate("patch", id, partial)
      loader:_journal(registry.name)
      if loader.generation == 2 and registry.name == "marts" then
        return registry:override(id, partial, modId)
      end
      return registry:patch(id, partial, modId)
    end,
    remove = function(_, id)
      note()
      if dropped() then return nil end
      if loader.generation == 2 and registry.name == "marts" then prepare(id, Merge.DELETE) end
      loader:_journal(registry.name)
      return registry:remove(id, modId)
    end,
    get = function(_, id)
      note()
      return registry:get(id)
    end,
    each = function()
      note()
      return registry:each()
    end,
  }
end

-- mod.commands is sugar over the commands registry; the engine's own verbs
-- are registered there too, so replacing one has to say override
function Loader:_registerCommand(modId, verb, fn)
  assert(type(verb) == "string" and verb ~= "", "command verb is required")
  assert(type(fn) == "function", "command handler must be a function")
  self:_journal("commands")
  return self.content.commands:register(verb, fn, modId)
end

-- the GB buttons mod.input may drive (#807)
local GB_BUTTONS = {
  up = true, down = true, left = true, right = true,
  a = true, b = true, start = true, select = true,
}
local LATER_BUTTONS = { l = 3, r = 3, x = 4, y = 4 }

local function checkButton(btn, generation)
  local since = LATER_BUTTONS[btn]
  if since then
    assert(generation >= since, "this game has no " .. btn:upper() .. " button")
  else
    assert(GB_BUTTONS[btn], "unknown GB button: " .. tostring(btn))
  end
end

-- per-mod mod.input ledger (#807): seq numbers this mod's Input sources,
-- tokens maps each opaque press token to what release must undo.  Living
-- on the loader (not the api closure) is what lets rollback, hot reload
-- and input recovery retire a mod's holds from outside the mod's own code.
function Loader:_modInput(modId)
  local bucket = self.modInput[modId]
  if not bucket then
    bucket = { seq = 0, tokens = {} }
    self.modInput[modId] = bucket
  end
  return bucket
end

-- Release every outstanding mod.input hold: one mod's on entry-chunk
-- rollback, everyone's (no argument) on hot reload and input recovery
-- (#807).  When Input:reset already dropped the sources these releases
-- are no-ops; the point is the stale tokens die with the code that took
-- them, so a later mod.input:release on one is refused instead of
-- touching a button someone else now holds.
function Loader:releaseModInput(modId)
  if modId == nil then
    for id in pairs(self.modInput) do self:releaseModInput(id) end
    return
  end
  local bucket = self.modInput[modId]
  if not bucket then return end
  self.modInput[modId] = nil
  for _, rec in pairs(bucket.tokens) do
    rec.input:sourceRelease(rec.btn, rec.source)
  end
end

local GEN3_API = {
  firered = { battle = "src.battle.game3.BattleAPI", world = "src.world.game3.WorldAPI" },
  leafgreen = { battle = "src.battle.game3.BattleAPI", world = "src.world.game3.WorldAPI" },
}
local GEN3_API_BY_ENGINE = { game3 = GEN3_API.firered }
local GEN3_API_DEFAULT = GEN3_API.firered

function Loader.apiModule(kind, generation, version)
  generation = generation or GameVersion.generation(version)
  if generation == 4 or generation == 5 then
    if kind == "world" then return UnifiedWorld.moduleFor(generation) end
    if kind == "battle" then return UnifiedBattle.moduleFor(generation) end
  end
  if generation == 3 then
    local row = type(version) == "string"
      and (GEN3_API[version] or (GameVersion.VERSIONS[version]
        and GEN3_API_BY_ENGINE[GameVersion.engine(version)])) or nil
    return (row and row[kind]) or GEN3_API_DEFAULT[kind]
  end
  if generation == 2 then
    return kind == "battle" and "src.battle.gen2.BattleAPI" or "src.world.gen2.WorldAPI"
  end
  if generation == 1 then
    return kind == "battle" and "src.battle.BattleAPI" or "src.world.WorldAPI"
  end
  return nil, ("mod.%s has no Gen %d adapter"):format(kind, generation)
end

function Loader:_api(mod)
  local loader = self
  local modId = mod.manifest.id
  local Storage = engineRequire("src.mods.Storage")
  local storage = Storage and Storage.new(modId, loader.fs)
  local Checkpoint = engineRequire("src.core.Checkpoint")
  local ImportAccess = engineRequire("src.mods.ImportAccess")
  local importApi, installCache = ImportAccess.new(mod.manifest, loader.fs)
  local AssetPacks = engineRequire("src.mods.AssetPacks")
  local packApi = AssetPacks and AssetPacks.new(mod.manifest, loader.fs)
  local api = {
    id = modId,
    version = mod.manifest.version,
    path = mod.path,
    -- Fixed at Loader construction and copied as plain data: a sandboxed
    -- entry chunk can decide whether to register developer-only diagnostics
    -- without receiving the process environment or the loader itself.
    developer = loader.dev == true,
    generation = loader.generation,
    -- a deep copy: what a mod does to its own view never reaches the loader
    manifest = Merge.deepCopy(mod.manifest),
    datasets = {
      open = function(_, version)
        if not loader.datasetViews then
          local DatasetViews = engineRequire("src.mods.DatasetViews")
          loader.datasetViews = DatasetViews.new(loader.fs, engineRequire)
        end
        return loader.datasetViews:open(version)
      end,
    },
    content = {},
    exports = {},
    DELETE = Registry.DELETE,
    events = {
      on = function(_, name, callback, priority)
        return loader.events:on(name, callback, priority, modId)
      end,
      once = function(_, name, callback, priority)
        return loader.events:once(name, callback, priority, modId)
      end,
      -- mods broadcast under their own prefix only, so no mod can forge an
      -- engine event; exports stay the call-style channel
      emit = function(_, name, payload)
        local prefix = "mod." .. modId .. "."
        if type(name) ~= "string" or name:sub(1, #prefix) ~= prefix then
          error(("[%s] mods may only emit %s* events"):format(modId, prefix), 0)
        end
        return loader.events:emit(name, payload)
      end,
    },
    hooks = { wrap = function(_, name, callback, priority)
      return loader.hooks:wrap(name, callback, priority, modId)
    end },
    -- source-safe scripted GB input (#807): tap queues exactly one
    -- wasPressed edge for the next fixed step with no held state; press
    -- holds until release.  Every call is its own "mod:<id>:<n>" source in
    -- game.input, so releasing a token can never drop a button the
    -- keyboard, a pad, the touch overlay, or another mod still holds.
    input = {
      tap = function(_, game, btn)
        local input = game and game.input
        assert(input, "mod.input needs the live game (see game.ready)")
        checkButton(btn, loader.generation)
        local bucket = loader:_modInput(modId)
        bucket.seq = bucket.seq + 1
        local source = "mod:" .. modId .. ":" .. bucket.seq
        input:sourcePress(btn, source)
        input:sourceRelease(btn, source)
      end,
      press = function(_, game, btn)
        local input = game and game.input
        assert(input, "mod.input needs the live game (see game.ready)")
        checkButton(btn, loader.generation)
        local bucket = loader:_modInput(modId)
        bucket.seq = bucket.seq + 1
        local source = "mod:" .. modId .. ":" .. bucket.seq
        input:sourcePress(btn, source)
        local token = {}
        bucket.tokens[token] = { input = input, btn = btn, source = source }
        return token
      end,
      -- idempotent, and a token another mod took is simply not in this
      -- ledger, so cross-mod release is refused by construction
      release = function(_, token)
        local bucket = loader.modInput[modId]
        local rec = bucket and bucket.tokens[token]
        if not rec then return false end
        bucket.tokens[token] = nil
        rec.input:sourceRelease(rec.btn, rec.source)
        return true
      end,
    },
    -- the widget toolkit facade (12 4.5) is one shared surface, not
    -- per-mod state; each widget inside it loads on first touch
    ui = ModUI.forApi(mod.manifest.api or 1),
    -- Read-only shared timestamp presentation using current options.lua
    -- preferences. The live game supplies only the current option context;
    -- checkpoint/save data never changes as a side effect.
    datetime = {
      date = function(_, game, timestamp) return DateTime.date(game, timestamp) end,
      time = function(_, game, timestamp) return DateTime.time(game, timestamp) end,
      dateTime = function(_, game, timestamp)
        return DateTime.dateTime(game, timestamp)
      end,
    },
    -- The read-only part of love.system that device UIs legitimately need.
    -- Do not expose the module: openURL and clipboard access stay sandboxed.
    device = {
      powerInfo = function()
        local getPowerInfo = love and love.system and love.system.getPowerInfo
        if not getPowerInfo then return "unknown", nil end
        local state, percent = getPowerInfo()
        return state, percent
      end,
    },
    -- The native step bridge (#1186), behind the "steps" permission the
    -- player sees in the mod manager: sync asks the platform to refresh
    -- its count, poll hands this mod its copy of what the bridge
    -- delivered.  The engine owns the pending file -- a mod never names a
    -- path, it only receives { steps, from, to }.  available() answers
    -- false without the permission (a probe stays quiet); the calls that
    -- would do something name the missing permission instead, the way the
    -- network gate does.
    steps = (function()
      if mod.manifest.permissionSet.steps then
        loader.stepsQueues[modId] = loader.stepsQueues[modId] or {}
        return {
          available = function() return Steps.available() end,
          sync = function() return Steps.sync() end,
          poll = function() return Steps.poll(loader, modId) end,
        }
      end
      local function refuse()
        error(('[%s] mod.steps needs the "steps" permission in '
          .. "manifest.json"):format(modId), 2)
      end
      return { available = function() return false end,
               sync = refuse, poll = refuse }
    end)(),
    -- Background HTTP, behind the "network" permission the player already
    -- sees.  This is what love.thread is NOT: the worker runs engine code in
    -- an engine-owned pool, so a mod gets asynchrony without getting a Lua
    -- state the sandbox cannot reach.  get() hands back an opaque handle;
    -- poll() is non-blocking, so nothing here can hang a frame.
    fetch = (function()
      if mod.manifest.permissionSet.network then
        return {
          available = function() return Net.available() end,
          get = function(_, url, opts) return Net.get(loader, modId, url, opts) end,
          request = function(_, url, opts) return Net.request(loader, modId, url, opts) end,
          poll = function(_, handle) return Net.poll(loader, modId, handle) end,
          release = function(_, handle) return Net.release(loader, modId, handle) end,
          cancel = function(_, handle) return Net.cancel(loader, modId, handle) end,
        }
      end
      local function refuse()
        error(('[%s] mod.fetch needs the "network" permission in '
          .. "manifest.json"):format(modId), 2)
      end
      return { available = function() return false end,
               get = refuse, request = refuse, poll = refuse, release = refuse,
               cancel = refuse }
    end)(),
    -- One-way crash-log reporting to the https URL the manifest declares in
    -- log_url.  The destination is reviewed at load, not chosen per call, so
    -- a mod cannot aim this at arbitrary hosts; the response body is never
    -- returned, and the worker pool bounds the transfer.  Same handle/poll/
    -- release shape as mod.fetch, so mod.job's sibling patterns carry over.
    postLog = (function()
      if mod.manifest.permissionSet.network and mod.manifest.log_url then
        return function(_, body, opts)
          return Net.postLog(loader, modId, mod.manifest.log_url, body, opts)
        end
      end
      local function refuse()
        error(('[%s] mod.postLog needs the "network" permission and a '
          .. "log_url in manifest.json"):format(modId), 2)
      end
      return refuse
    end)(),
    -- Background compute, behind the "background" permission.  The worker
    -- rebuilds this mod's sandbox before loading the script, so a job is the
    -- one thing love.thread is not: off the main thread without a Lua state
    -- that escapes the sandbox.  Plain data in, plain data out.
    job = (function()
      if mod.manifest.permissionSet.background then
        return {
          available = function() return Job.available() end,
          run = function(_, script, arg, opts)
            return Job.run(loader, modId, mod.path, script, arg, opts)
          end,
          poll = function(_, handle) return Job.poll(loader, modId, handle) end,
          release = function(_, handle) return Job.release(loader, modId, handle) end,
          cancel = function(_, handle) return Job.cancel(loader, modId, handle) end,
        }
      end
      local function refuse()
        error(('[%s] mod.job needs the "background" permission in '
          .. "manifest.json"):format(modId), 2)
      end
      return { available = function() return false end,
               run = refuse, poll = refuse, release = refuse, cancel = refuse }
    end)(),
    -- namespaced per mod; M11 backs these with save.modData /
    -- options.modOptions, the shape mods compile against is already final
    save = {
      get = function(_, key, default)
        local bucket = loader.modSave[modId]
        local value = bucket and bucket[key]
        if value == nil then return default end
        return value
      end,
      set = function(_, key, value)
        local bucket = loader.modSave[modId]
        if not bucket then
          bucket = {}
          loader.modSave[modId] = bucket
        end
        bucket[key] = value
      end,
    },
    -- Data-only and opaque-byte state independent of the vanilla progress
    -- checkpoint. The
    -- engine binds version/playthrough/mod scope and portable persistence;
    -- callers never receive paths or a raw filesystem handle.
    -- Read-only bounded access to this mod's manifest-declared, launcher-validated
    -- imports. No host path is exposed; large sources are read in bounded ranges.
    imports = importApi,
    packs = packApi,
    -- Installation-scoped generated data, independent from Pokémon save slots.
    -- This is where ROM-derived caches belong; mod.storage remains playthrough-scoped.
    cache = installCache,
    storage = {
      context = function(_, game) return storage:context(game) end,
      selected = function(_, game) return storage:selected(game) end,
      write = function(_, game, key, value) return storage:write(game, key, value) end,
      read = function(_, game, key) return storage:read(game, key) end,
      writeBytes = function(_, game, key, bytes)
        return storage:writeBytes(game, key, bytes)
      end,
      readBytes = function(_, game, key) return storage:readBytes(game, key) end,
      list = function(_, game, prefix) return storage:list(game, prefix) end,
      delete = function(_, game, key) return storage:delete(game, key) end,
    },
    -- Runtime safety and reconstruction stay engine-owned. Checkpoints contain
    -- data only; no controller, stack, coroutine or renderer object crosses out.
    checkpoints = {
      inspect = function(_, game) return Checkpoint.inspect(game) end,
      capture = function(_, game) return Checkpoint.capture(game) end,
      restore = function(_, game, checkpoint)
        return Checkpoint.restore(game, checkpoint)
      end,
      resume = function(_, game, checkpoint)
        return Checkpoint.resume(game, checkpoint)
      end,
      ensureNormalSave = function(_, game, checkpoint)
        return Checkpoint.ensureNormalSave(game, checkpoint, loader.fs)
      end,
    },
    options = {
      define = function(_, schema)
        assert(type(schema) == "table", "options schema must be a table of rows")
        for _, row in ipairs(schema) do
          assert(type(row) == "table" and type(row.key) == "string" and row.key ~= "",
            "each options row needs a string key")
        end
        loader.optionSchemas[modId] = schema
        return schema
      end,
      get = function(_, key)
        local stored = loader.modOptions[modId]
        if stored ~= nil and stored[key] ~= nil then return stored[key] end
        for _, row in ipairs(loader.optionSchemas[modId] or {}) do
          if row.key == key then return row.default end
        end
        return nil
      end,
    },
    commands = { register = function(_, verb, fn)
      return loader:_registerCommand(modId, verb, fn)
    end },
    -- M11 runs these against save.meta; recording them is what M2 owes
    migrations = { add = function(_, since, fn)
      assert(type(since) == "string" and since ~= "",
        "migrations need the version they upgrade from")
      assert(type(fn) == "function", "migration must be a function")
      local list = loader.migrations[modId]
      if not list then
        list = {}
        loader.migrations[modId] = list
      end
      list[#list + 1] = { since = since, apply = fn }
      return fn
    end },
    log = {
      info = function(_, fmt, ...) Logger.info("[%s] " .. fmt, modId, ...) end,
      warn = function(_, fmt, ...) Logger.warn("[%s] " .. fmt, modId, ...) end,
      error = function(_, fmt, ...) Logger.error("[%s] " .. fmt, modId, ...) end,
    },
  }
  self.exports[modId] = api.exports
  -- a handle, not the mod object: {id, version, exports} or nil when the
  -- other mod is absent, disabled, failed, or has not run yet.  Tolerates
  -- mod:find(id) as well as the documented mod.find(id).
  api.find = function(first, second)
    local otherId = second == nil and first or second
    local other = loader.mods[otherId]
    if not other or not isActive(other) then return nil end
    local exports = loader.exports[otherId]
    if exports == nil then return nil end
    return { id = otherId, version = other.manifest.version, exports = exports }
  end
  for name, registry in pairs(self.content) do
    local deprecation = registry.spec.deprecated
      and ("the %s registry is deprecated; use %s")
        :format(name, registry.spec.deprecated.useInstead)
    api.content[name] = self:_contentApi(mod, registry, deprecation)
  end
  for alias, canonical in pairs(Schemas.ALIASES) do
    api.content[alias] = self:_contentApi(mod, self.content[canonical],
      ("the %s registry is deprecated; use %s"):format(alias, canonical))
  end
  if (mod.manifest.api or 1) >= 3 then
    local UnifiedContent = assert(engineRequire("src.mods.UnifiedContent"),
      "API 3 content service unavailable")
    local UnifiedCallbacks = assert(engineRequire("src.mods.UnifiedCallbacks"),
      "API 3 callback service unavailable")
    api.content = UnifiedContent.new(loader, mod, api.content)
    local openDataset = api.datasets.open
    local function trustedDataset(fn, ...)
      local function pack(...) return { n = select("#", ...), ... } end
      devShim.depth = devShim.depth + 1
      local result = pack(pcall(fn, ...))
      devShim.depth = devShim.depth - 1
      if not result[1] then error(result[2], 0) end
      return (table.unpack or unpack)(result, 2, result.n)
    end
    api.datasets.open = function(_, version)
      local view, reason = trustedDataset(openDataset, nil, version)
      if not view then return nil, reason end
      local content = {}
      for name, handle in pairs(view.content) do
        local native = handle
        content[name] = {
          get = function(_, id) return trustedDataset(native.get, native, id) end,
          has = function(_, id) return trustedDataset(native.has, native, id) end,
          each = function()
            local iter = trustedDataset(native.each, native)
            return function() return trustedDataset(iter) end
          end,
        }
      end
      local context = { generation = view.generation, version = view.version }
      local assets = {}
      for name, method in pairs(view.assets) do
        local fn = method
        assets[name] = function(_, ...) return trustedDataset(fn, view.assets, ...) end
      end
      return {
        generation = view.generation,
        version = view.version,
        content = UnifiedContent.new(context, mod, content),
        assets = assets,
      }, reason
    end
    local callbacks = UnifiedCallbacks.new(loader, modId)
    api.events, api.hooks = callbacks.events, callbacks.hooks
    local function gameProvider() return loader:_game() end
    api.world = UnifiedWorld.new(gameProvider, loader.generation, loader.version,
      modId, engineRequire)
    -- Expose a battle handle only when it has a native adapter. Otherwise
    -- access uses the same named refusal as the legacy API below.
    local battlePath = Loader.apiModule("battle", loader.generation, loader.version)
    if battlePath then
      api.battle = UnifiedBattle.new(gameProvider, loader.generation, loader.version,
        engineRequire)
    end
    function api:supports(surface, name)
      if surface == "content" then
        return UnifiedContent.supports(name, loader.generation, loader.version)
      elseif surface == "world" then
        return UnifiedWorld.supports(name, loader.generation, loader.version, engineRequire)
      elseif surface == "battle" then
        return UnifiedBattle.supports(name, loader.generation)
      elseif surface == "hooks" or surface == "events" then
        return UnifiedCallbacks.supports(surface, name, loader.generation, loader.version)
      end
      return false, "unsupported surface: " .. tostring(surface)
    end
  end
  -- A relative path inside this mod, or the mod root when relative is
  -- omitted.  Empty is the one listing case SafePath.safe rejects on
  -- purpose (it is not a file), so it is special-cased here.
  local function ownPath(relative, what)
    if relative == nil or relative == "" then return mod.path end
    return SafePath.join(mod.path, relative, what)
  end

  -- Shallow directory listing, the sandboxed stand-in for
  -- love.filesystem.getDirectoryItems.  Names only, sorted, never a host
  -- path.  A missing directory is an empty list, not an error.
  local function listOwn(_, relative)
    local dir = ownPath(relative, "mod:list")
    local fs = loader.fs
    if not (fs and fs.getDirectoryItems) then return {} end
    local items = fs.getDirectoryItems(dir) or {}
    local out = {}
    for i = 1, #items do out[i] = items[i] end
    table.sort(out)
    return out
  end

  -- love.filesystem.getInfo for a path inside this mod.  type is "file" or
  -- "directory"; size is set for files.  nil when the path does not exist.
  local function infoOwn(_, relative)
    local path = ownPath(relative, "mod:info")
    local fs = loader.fs
    if not (fs and fs.getInfo) then return nil end
    local info = fs.getInfo(path)
    if not info then return nil end
    return { type = info.type, size = info.size }
  end

  -- assets keeps the v1 alias to the content accessors and adds the file
  -- helpers on top, so mod.assets.pokemon and mod.assets:image both resolve
  api.assets = setmetatable({
    path = function(_, relative)
      return SafePath.join(mod.path, relative, "mod.assets:path")
    end,
    image = function(_, relative)
      local full = SafePath.join(mod.path, relative, "mod.assets:image")
      local cached = loader.imageCache[full]
      if cached then return cached end
      assert(love and love.graphics,
        ("[%s] mod.assets:image needs a graphics context"):format(modId))
      local image = love.graphics.newImage(full)
      loader.imageCache[full] = image
      return image
    end,
    list = listOwn,
    info = infoOwn,
  }, { __index = api.content })
  -- the mod's own directory and nothing above it: PhysFS already refuses a
  -- climb, but loader.fs is injectable and has no such floor
  function api:read(relative)
    return loader.fs.read(SafePath.join(self.path, relative, "mod:read"))
  end
  api.list = listOwn
  api.info = infoOwn
  -- mod.world materializes on first touch, like the image helper above: a
  -- headless load must not drag the world stack in, and the Game the facade
  -- acts on is still being wired when the entry chunk runs
  local world, battle
  setmetatable(api, { __index = function(_, key)
    -- mod.game is the live service owner, resolved per generation the way
    -- mod.world is: src/core/Game.lua's singleton under Gen 1, the Game2
    -- INSTANCE Gold injected under Gen 2.  Read on every touch rather than
    -- cached, because the Gen 1 singleton's stack and save fill in after the
    -- entry chunk runs.  This is what a mod should hold instead of requiring
    -- src.core.Game, which under Gold hands back a table nothing instantiated.
    if key == "game" then return loader:_game() end
    if key ~= "world" and key ~= "battle" then return nil end
    local path, reason = Loader.apiModule(key, loader.generation, loader.version)
    if not path then error(("[%s] %s"):format(modId, reason), 2) end
    local game = loader:_game()
    if key == "battle" then
      if battle then return battle end
      local module = game and engineRequire(path)
      if not module then return nil end
      battle = module.new(game)
      return battle
    end
    if world then return world end
    -- one facade name, one arm per generation: Gold's world is not a stack
    -- state and its flags are a bitfield, so the resolution differs even
    -- where the method set does not (src/world/gen2/WorldAPI.lua)
    local module = game and engineRequire(path)
    if not module then return nil end
    world = module.new(game, modId)
    return world
  end })
  return api
end

-- the live Game.  An injected reference wins so a headless caller can hand
-- over a stub; otherwise the boot singleton, whose stack and overworld fill
-- in after this loader returns -- holding the table keeps the facade live.
--
-- Gen 2 has no fallback to reach for: src/core/Game.lua is the Gen 1 service
-- owner and a Gold boot never loads it, so returning it would hand mod.world a
-- live-looking object with no stack, no save and no overworld.  Gold injects
-- itself (src/core/Game2.lua), and nil here is the honest answer if it
-- somehow did not.
function Loader:_game()
  if self.game then return self.game end
  if self.generation ~= 1 then return nil end
  return engineRequire("src.core.Game")
end

-- The environment every chunk this mod authors runs in, built once per mod so
-- its entry file and its options_schema share one globals table.
function Loader:_modEnv(mod)
  local id = mod.manifest.id
  local env = self.modEnv[id]
  if not env then
    local loader = self
    local compat = LegacyCompat.new({
      modId = id, modPath = mod.path, fs = self.fs,
      game = function() return loader:_game() end,
    })
    env = Sandbox.envFor({ modId = id, permissions = mod.manifest.permissionSet,
      compat = compat })
    self.modEnv[id] = env
  end
  return env
end

-- Which pre-sandbox calls each loaded mod actually took, for the manager's
-- "needs updating" badge; nil id answers for every mod.
function Loader:legacyReport(modId)
  return LegacyCompat.report(modId)
end

function Loader:_loadMod(mod)
  local path = SafePath.join(mod.path, mod.manifest.entry, "manifest entry")
  local chunk, err = Sandbox.loadFile(self.fs, path, self:_modEnv(mod))
  if not chunk then error(err or ("unable to load " .. path)) end
  local api = self:_api(mod)
  local result = chunk(api)
  if type(result) == "function" then result(api) end
  -- a mod that replaced the table wholesale (mod.exports = {...}) still
  -- publishes what its dependents will see
  self.exports[mod.manifest.id] = api.exports
end

-- remember which registries a mod touched so a failing entry chunk can be
-- undone with one owner-wide op purge per registry
function Loader:_journal(name)
  local journal = self.journal
  if journal then journal[name] = true end
end

-- a failing mod leaves zero residue: its ops are dropped before the merge
-- loop ever runs, and every subscription, export, command, option schema and
-- migration it took goes with them.  The journal only exists around an
-- entry chunk; a later failure (script validation) purges every registry.
function Loader:_rollback(modId)
  for name in pairs(self.journal or self.content) do
    self.content[name]:rollback(modId)
  end
  self.events:removeOwner(modId)
  self.hooks:removeOwner(modId)
  self:releaseModInput(modId)
  self.exports[modId] = nil
  self.optionSchemas[modId] = nil
  self.migrations[modId] = nil
  self.modSave[modId] = nil
  self.stepsQueues[modId] = nil
  Net.releaseAll(self, modId)
  Job.releaseAll(self, modId)
end

-- a mod that explicitly swears it stays link-compatible while writing into a
-- link-relevant registry gets one attributed warning; the default for a
-- content profile is not a claim, so only a written affects_link is judged.
-- The fingerprint itself is derived from merged data either way (M12)
function Loader:_checkLinkClaims(mod)
  if mod.manifest.raw.affects_link ~= false then return end
  for name, registry in pairs(self.content) do
    if Manifest.LINK_REGISTRIES[name] then
      for _, list in pairs(registry.ops) do
        for _, entry in ipairs(list) do
          if entry.owner == mod.manifest.id then
            Logger.warn("[%s] declares affects_link = false but writes to %s",
              mod.manifest.id, name)
            return
          end
        end
      end
    end
  end
end

-- ------- script validation (09 §4.9)

-- Every row list reachable from a map_scripts contribution is checked
-- against the merged command set once all entry chunks have run, before the
-- merge writes the chains home.  Findings fail an api 2 owner outright --
-- the mod is purged like an entry-chunk error -- while api 1 and engine
-- owners keep the v1 runtime skip and get attributed warnings.
function Loader:_validateScripts()
  local registry = self.content.map_scripts
  if not registry or next(registry.ops) == nil then return end
  if registry.spec.semantics ~= "compose" then return end
  local MapScripts = engineRequire("src.script.MapScripts")
  if not MapScripts then return end
  local commands = self.content.commands
  local native = self.generation >= 4 and engineRequire("src.mods.DSScripts")
  local function lookup(verb) return native and native.knows(verb) or commands:get(verb) ~= nil end
  local failed = false
  for mapId in pairs(registry.ops) do
    local chain = registry:chain(mapId)
    local owners = registry:chainOwners(mapId)
    for i = 1, #chain do
      local findings = MapScripts.validateContribution(chain[i], lookup)
      if #findings > 0 then
        local owner = owners[i]
        local mod = owner and self.mods[owner]
        local reason = ("map_scripts %s: %s"):format(mapId,
          table.concat(findings, "; "))
        if mod and (mod.manifest.api or 1) >= 2 then
          self:_fail(mod, "failed", reason)
          failed = true
        else
          Logger.warn("[%s] %s", tostring(owner or Schemas.ENGINE), reason)
        end
      end
    end
  end
  if not failed then return end
  -- purge the failed mods and whatever dependency enforcement takes with
  -- them, exactly as an entry-chunk failure would have
  self:_purgeFailed()
end

function Loader:_purgeFailed()
  self:_enforceDependencies()
  for i = #self.loaded, 1, -1 do
    local mod = self.loaded[i]
    if mod.failed then
      self:_rollback(mod.manifest.id)
      table.remove(self.loaded, i)
    end
  end
  for i = #self.order, 1, -1 do
    local mod = self.mods[self.order[i]]
    if mod and mod.failed then table.remove(self.order, i) end
  end
end

function Loader:_preindexNative()
  for _ = 1, 64 do
    local failures = Schemas.gen3View.preindex(self.content)
    if #failures == 0 then return end
    local purged = false
    for _, failure in ipairs(failures) do
      local registry = failure.registry and self.content[failure.registry]
      local ownerId = registry and failure.id and registry.owners[failure.id]
      local mod = ownerId and self.mods[ownerId]
      if mod and not mod.failed then
        self:_fail(mod, "failed", failure.message)
        purged = true
      else
        local message = tostring(failure.registry) .. ": " .. failure.message
        local seen = false
        for _, existing in ipairs(self.errors) do
          if existing == message then seen = true end
        end
        if not seen then
          self.errors[#self.errors + 1] = message
          Logger.error("%s", message)
        end
      end
    end
    if not purged then return end
    self:_purgeFailed()
  end
end

-- ------- audio provenance
-- An audio def only fails when its cue fires, long after the load phase has
-- handed its report to the manager, so the merge leaves behind who wrote
-- each def for Music/Sound to name in the failure (13.3).  Engine records
-- stay unstamped on purpose: they resolve to "base", which Runtime.reportError
-- keeps out of the manager's error feed because no mod can be blamed for them.

local AUDIO_OWNERS = {
  music = "songs", sfx = "sfx", cries = "cries", map_songs = "mapSongs",
}

local function stampAudioOwners(data, name, registry)
  local key = AUDIO_OWNERS[name]
  if not key then return end
  local owners = Data.ensure(data, "audio._owners")
  local map = owners[key] or {}
  for id in pairs(registry.ops) do
    local owner = registry.owners[id]
    -- a tombstoned id has no def left to attribute, and a resurrected one
    -- belongs to whoever wrote it last
    if owner == nil or owner == Schemas.ENGINE or registry:get(id) == nil then
      map[id] = nil
    else
      map[id] = owner
    end
  end
  owners[key] = map
end

function Loader:load(data, opts)
  opts = opts or {}
  local mode = opts.mode or "normal"
  if not Loader.ARENA_MODES[mode] then
    return false, ("unknown loader mode %q"):format(tostring(mode))
  end
  self.arenaMode = mode ~= "normal" and mode or nil
  self.arenaCartId = mode == "cartOnly" and opts.cartId or nil
  self.arenaSealBroken = opts.sealBroken == true
  self.baseData = data
  if self.generation == 3 then Schemas.bindGen3(data, self.version) end
  -- every registry folds against the pristine view of its Data target;
  -- resolution is lazy so optional namespaces may appear later
  for name, registry in pairs(self.content) do
    local target = self:_target(name, registry.spec)
    if target then
      registry.base = function()
        return data and resolvePath(data, target)
      end
    end
  end
  -- vanilla content is registrations too, and they land before discovery so
  -- a mod's register collides with the engine's and has to say override
  -- the generation decides WHICH module owns a registry's vanilla records:
  -- Gold reimplements the battle rules, so its own statuses/balls/AI records
  -- go in instead of Red's, not beside them (src/mods/Builtins.lua)
  require("src.mods.Builtins").install(self.content, data, self.generation)
  self:_loadState()
  self:_discover()
  if self.safeMode then
    for id in pairs(self.mods) do self.disabled[id] = true end
  end
  if self.arenaMode == "disableAll" then
    self:_arenaDisableAll()
  elseif self.arenaMode == "cartOnly" then
    local ok, reason = self:_arenaCart()
    if not ok then return false, reason end
  end
  -- Existing installs stored one shared answer.  Once their manifests are
  -- known, split that answer across every game before the next launcher/game
  -- toggle can change one independently.  _loadState already used the same
  -- fallback, so this write cannot change the current boot's result.
  if not self.arenaMode then
    local options = SaveData.loadOptions(self.fs)
    local installed = {}
    for id, mod in pairs(self.mods) do
      installed[#installed + 1] = {
        id = id,
        experimental = mod.manifest and mod.manifest.experimental == true,
      }
    end
    if SaveData.migrateModEnablement(options, installed) and self.fs.write then
      SaveData.saveOptions(options, self.fs)
    end
  end
  -- Experimental mods stay off until the player opts in: a missing
  -- options.mods entry normally means enabled, but experimental flips that.
  if not self.arenaMode then
    local options = SaveData.loadOptions(self.fs)
    local scope = self:_enableScope()
    for id, mod in pairs(self.mods) do
      if not self.disabled[id] and SaveData.modEnabled(options, id, scope) == nil
          and mod.manifest.experimental then
        self.disabled[id] = true
      end
    end
  end
  -- A manifest may name an env var that force-enables it regardless of a
  -- saved disable in options.mods -- generic, not tied to any mod id, for
  -- a mod (e.g. a native-launcher bridge) that cannot function disabled on
  -- the one build where its env var is set.
  for id, mod in pairs(self.mods) do
    local envName = mod.manifest.force_enable_env
    if not self.safeMode and not self.arenaMode and envName
        and os.getenv(envName) == "1" then
      self.disabled[id] = nil
    end
  end
  for id, mod in pairs(self.mods) do
    mod.enabled = not self.disabled[id]
    mod.state = mod.enabled and "pending" or "disabled"
  end
  if not self.arenaMode then self:_applyCart() end
  -- engine call sites reach these buses -- and this error feed, for failures
  -- that only surface at play time -- through Runtime from here on
  Runtime.install(self.events, self.hooks, self.errors)
  -- before _validate: a mod that is not running on this generation should not
  -- also be reported for a missing entry file it will never be asked for
  self:_gateGeneration()
  self:_validate()
  local ordered = self:_resolve()
  -- The shim is a process singleton, so whichever loader is running owns these
  -- two: a harness that builds a Gen 1 loader after a Gen 2 one must not keep
  -- reporting against the old generation or the old error feed.
  devShim.generation = self.generation
  devShim.version = self.version
  devShim.errors = self.errors
  -- The Gen 1 Game facade proxies THIS loader's live game, and reads it on
  -- every touch: a mod captures the facade at file scope, before Game2 has a
  -- save or a world (src/mods/Gen2Compat.lua).
  Gen2Compat.bind(function() return self:_game() end)
  Gen3Compat.bind(function() return self:_game() end)
  -- Any boot with mods on it needs the gate, because require("io") is how a
  -- mod would walk out of Sandbox.envFor.  Dev mode adds the permissions
  -- tripwire on top, and a Gold boot the Gen 1-only require report -- the
  -- difference between "the mod does nothing" and knowing why.  A boot with no
  -- mods pays nothing.
  if self.dev or next(self.mods) ~= nil then
    self:_installDevShim()
  end
  for _, mod in ipairs(ordered) do
    -- a mod ahead of this one may have failed and taken its dependents with
    -- it, so the order list is filtered as it is walked
    if isActive(mod) then
      local modId = mod.manifest.id
      self.journal = {}
      -- the dev tripwire attributes requires to whoever is running
      Runtime.currentMod = modId
      local success, err = pcall(self._loadMod, self, mod)
      Runtime.currentMod = nil
      if not success then self:_rollback(modId) end
      self.journal = nil
      if success then
        mod.state = "loaded"
        ModThreads.modCodeRan = true
        self.loaded[#self.loaded + 1] = mod
        self.order[#self.order + 1] = modId
        self:_checkLinkClaims(mod)
        Logger.info("loaded mod %s %s", modId, mod.manifest.version)
      else
        self:_fail(mod, "failed", tostring(err))
        self:_enforceDependencies()
      end
    end
  end
  -- the commands registry is final once every entry chunk has run, so
  -- each map_scripts contribution's rows can be judged before they merge
  self:_validateScripts()
  if self.arenaMode == "disableAll" then self:_arenaVerifyTranslations() end
  -- merge: fold every touched id from its pristine base value and write it
  -- home, creating the Data namespace when the base modules never shipped
  -- one.  A registry nobody wrote to -- engine included -- is skipped, so
  -- the namespaces that appear are exactly the ones with content behind them.
  if self.generation == 3 then self:_preindexNative() end
  for _, name in ipairs(self:_mergeOrder()) do
    local registry = self.content[name]
    local spec = registry.spec
    local path = self:_target(name, spec)
    if data and path and next(registry.ops) ~= nil then
      local target = Data.ensure(data, path)
      if spec.write then
        -- ids that do not map one-to-one onto target keys (type_chart's
        -- ordered rows, battle_anims' per-kind subtables) place themselves
        local wrote, writeErr = pcall(spec.write, target, registry)
        if not wrote then
          local message = name .. ": " .. tostring(writeErr)
          self.errors[#self.errors + 1] = message
          Logger.error("%s", message)
        end
      elseif spec.semantics == "compose" then
        for id in pairs(registry.ops) do
          local chain = registry:chain(id)
          if #chain == 0 then
            -- an emptied chain still has to say which kind of empty it is:
            -- a tombstone keeps the (empty) chain so the consumer drops its
            -- own base contribution too, while a chain nobody wrote to
            -- leaves the id untouched and base dispatches as it always did
            if registry:chainReplacesBase(id) then
              target[id] = { replacesBase = true }
            else
              target[id] = nil
            end
          else
            -- owner records ride the chain under a named key ipairs
            -- skips, so the consumer can attribute each contribution
            -- (map_scripts builds runner sources from these)
            local owners = registry:chainOwners(id)
            for i = 1, #chain do
              local owner = owners[i]
              local mod = owner and self.mods[owner]
              owners[i] = { modId = mod and owner or nil,
                            strict = mod and (mod.manifest.api or 1) >= 2 or nil }
            end
            chain.owners = owners
            -- an override chain is a total conversion: the consumer must
            -- leave its own base contribution out (09 4.4)
            chain.replacesBase = registry:chainReplacesBase(id) or nil
            target[id] = chain
          end
        end
      else
        local tombstones = {}
        for id in pairs(registry.ops) do
          local value = registry:get(id)
          if value == nil then
            tombstones[#tombstones + 1] = id
          else
            if name == "evolution_methods" and self.generation == 2
                and type(value) == "table" then
              local checkOwner = registry.owners[id]
              local list = registry.ops[id] or {}
              for i = #list, 1, -1 do
                local entry = list[i]
                if type(entry.value) == "table" and entry.value.check ~= nil then
                  checkOwner = entry.owner
                  break
                end
              end
              local owner = self.mods[checkOwner]
              if owner and (owner.manifest.api or 1) >= 3 then
                local copy = {}
                for key, field in pairs(value) do copy[key] = field end
                copy.gen1Shape = true
                value = copy
              end
            end
            target[id] = value
          end
        end
        -- tombstones survive the fold as an explicit delete pass so
        -- consumers see the id as absent, not as a stale record
        for _, id in ipairs(tombstones) do target[id] = nil end
      end
      stampAudioOwners(data, name, registry)
    end
  end
  -- dangling f.id references are attributed to the id's last writer;
  -- api 1 mods keep the warning-only compat path
  if data then
    for _, problem in ipairs(Schemas.crossValidate(self, data)) do
      local ownerMod = problem.owner and self.mods[problem.owner]
      local apiLevel = ownerMod and (ownerMod.manifest.api or 1) or 1
      local message = tostring(problem.owner or "?") .. ": " .. problem.message
      if apiLevel >= 2 then
        self.errors[#self.errors + 1] = message
        Logger.error("%s", message)
      else
        Logger.warn("%s", message)
      end
    end
  end
  -- content freezes at the merge boundary; the event/hook buses stay open
  -- so mods may subscribe at any point for the life of the process
  for _, registry in pairs(self.content) do
    registry:freeze()
  end
  -- the load set is final here, so every surviving mod's recipe builds its
  -- derived art before the resolver is first asked to serve it; stamped, so
  -- a boot that changed nothing pays only the stat
  AssetTransform.run(self)
  -- and the same final load set becomes the asset search path, so an
  -- overrides/ file or a transform's output shadows the generated cache
  -- from the next image load on.  No mods means an empty search path,
  -- which resolves every path to itself (14 §asset resolution).
  Assets.installLoader(self)
  self.events:emit("mods.loaded", { loader = self, data = data })
  self:_writeOptionSchemas()
  self.initialized = true
  return #self.errors == 0
end

-- the manager reads api, profile, permissions, per-mod state and the load
-- order from here; enabled stays the user's flag so a failed mod still
-- renders as enabled-but-broken instead of silently switching itself off
function Loader:status()
  local available, loaded = {}, {}
  for _, mod in pairs(self.mods) do
    local manifest = {}
    for key, value in pairs(mod.manifest) do manifest[key] = value end
    manifest.enabled = mod.enabled ~= false
    manifest.safeMode = self.safeMode == true
    manifest.state = mod.state or (manifest.enabled and "loaded" or "disabled")
    manifest.error = mod.failure
    -- set instead of `error` when the mod was left out for a reason that is
    -- not a fault of the mod (today: the gen2compat gate)
    manifest.note = mod.skipReason
    -- the player's override, which the manager offers on a Gen 2 boot for a
    -- mod whose author never claimed one
    manifest.gen2Forced = self.gen2Forced[mod.manifest.id] == true
    available[#available + 1] = manifest
    if manifest.state == "loaded" then loaded[#loaded + 1] = manifest end
  end
  table.sort(available, function(a, b) return a.id < b.id end)
  table.sort(loaded, function(a, b) return a.id < b.id end)
  return { available = available, loaded = loaded, errors = self.errors,
    order = self.order, cart = self.cartReport,
    arenaMode = self.arenaMode or "normal" }
end

return Loader
