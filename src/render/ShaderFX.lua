-- ShaderFX: runtime libretro slang-shader presets. Translated ahead of time
-- into a cached Lua artifact, then run as a LOVE canvas pass-graph over the
-- finished frame. Two independent slots, "main" and "secondary", chain in
-- that order. See docs/shaderfx.md.

local ShaderFX = {}

local Json = require("src.link.Json")
local FrameProfiler = require("src.core.FrameProfiler")
local SaveData = require("src.core.SaveData")
local Performance = require("src.core.Performance")
local PixelCanvas = require("src.render.PixelCanvas")

-- ------- preset discovery: the local drop-in folder

-- A real OS path, not a love.filesystem mount: the native bridge and the LUT
-- loads both read it directly.
function ShaderFX.presetDir()
  local base = (SaveData.portableBaseDir and SaveData.portableBaseDir())
    or (love.filesystem and love.filesystem.getSaveDirectory and love.filesystem.getSaveDirectory())
  if not base then return nil end
  local sep = package.config:sub(1, 1)
  return base .. sep .. "shaders"
end

local function realFullPath(rel, fallbackDir)
  local fs = love and love.filesystem
  local getReal = fs and fs.getRealDirectory
  if getReal then
    local ok, root = pcall(getReal, rel)
    if ok and type(root) == "string" and root ~= "" then
      local sep = package.config:sub(1, 1)
      local path = (root:gsub("[/\\]+$", "")) .. sep .. rel
      local f = SaveData.openNative(path, "rb")
      if f then
        f:close()
        return path
      end
    end
  end
  return fallbackDir .. rel:gsub("^shaders", "")
end

function ShaderFX.list()
  local dir = ShaderFX.presetDir()
  if not dir then return {} end
  pcall(function() require("src.import.CacheFs").root() end)
  SaveData.persistenceFs(love.filesystem).createDirectory("shaders")
  local out = {}
  local function scan(relPath)
    local items = love.filesystem.getDirectoryItems(relPath)
    for _, name in ipairs(items) do
      local rel = relPath .. "/" .. name
      local info = love.filesystem.getInfo(rel)
      if info and info.type == "directory" then
        scan(rel)
      elseif name:match("%.slangp$") then
        local entry = { name = name, relPath = rel, fullPath = realFullPath(rel, dir) }
        entry.converted = ShaderFX.isConverted(entry)
        out[#out + 1] = entry
      end
    end
  end
  local ok, err = pcall(scan, "shaders")
  if not ok then
    require("src.core.Logger").error("ShaderFX.list: scan failed: %s", tostring(err))
    return {}
  end
  table.sort(out, function(a, b) return a.name < b.name end)
  return out
end

function ShaderFX.artifactPath(entry)
  return (entry.fullPath:gsub("%.slangp$", ".lua"))
end

-- A real OS path outside any love.filesystem mount, so io.open, not getInfo.
function ShaderFX.isConverted(entry)
  local f = SaveData.openNative(ShaderFX.artifactPath(entry), "rb")
  if not f then return false end
  f:close()
  return true
end

-- ------- buildbot download: the second acquisition path, alongside the
-- local drop-in folder above. Downloaded presets arrive unconverted.
ShaderFX.BUILDBOT_URL = "https://buildbot.libretro.com/assets/frontend/shaders_slang.zip"

local DOWNLOAD_ZIP_REL = "shaderfx_buildbot.zip"
local DOWNLOAD_MOUNT = "shaderfx_buildbot_mount"
-- The buildbot's own ETag, replayed as If-None-Match so a repeat download
-- that changed nothing costs one small request instead of the full transfer.
local DOWNLOAD_ETAG_REL = "shaderfx_buildbot.etag"

-- Returns a Fetch job id; poll it with ShaderFX.downloadStatus(). A status of
-- "ok" with .notModified true means nothing was re-downloaded.
function ShaderFX.downloadPresets()
  return require("src.net.Fetch").download(ShaderFX.BUILDBOT_URL, DOWNLOAD_ZIP_REL,
    { etagRel = DOWNLOAD_ETAG_REL })
end

function ShaderFX.downloadStatus(jobId)
  return require("src.net.Fetch").poll(jobId)
end

-- Collapses "." and ".." segments; Lua has no stdlib equivalent.
local function normalizePath(path)
  local parts = {}
  for part in path:gmatch("[^/]+") do
    if part == ".." then
      if #parts > 0 and parts[#parts] ~= ".." then
        parts[#parts] = nil
      else
        parts[#parts + 1] = ".."
      end
    elseif part ~= "." and part ~= "" then
      parts[#parts + 1] = part
    end
  end
  return table.concat(parts, "/")
end

local function dirname(path)
  return path:match("^(.*)/[^/]+$") or ""
end

local function nativeDirname(path)
  return path:match("^(.*)[/\\][^/\\]+$") or ""
end

local function isAbsolutePath(path)
  return path:match("^[/\\]") ~= nil or path:match("^%a:[/\\]") ~= nil
    or path:match("^%w+:/") ~= nil
end

local function splitRoot(path)
  local p = path:gsub("\\", "/"):gsub("^//%?/", "")
  local root = p:match("^%w+:/") or p:match("^/") or ""
  local parts = {}
  for part in normalizePath(p:sub(#root + 1)):gmatch("[^/]+") do parts[#parts + 1] = part end
  return root:lower(), parts
end

local function canonicalDir(dir)
  local okFfi, ffi = pcall(require, "ffi")
  if not okFfi or type(ffi) ~= "table" or ffi.os == "Windows" then return dir end
  pcall(ffi.cdef, "char *realpath(const char *path, char *resolved_path);")
  pcall(ffi.cdef, "void free(void *ptr);")
  local ok, out = pcall(function()
    local p = ffi.C.realpath(dir, nil)
    if p == nil then return nil end
    local s = ffi.string(p)
    ffi.C.free(p)
    return s
  end)
  return ok and out or dir
end

local function relativePath(path, baseDir)
  if not isAbsolutePath(path) or not isAbsolutePath(baseDir) then return nil end
  local pRoot, p = splitRoot(path)
  local bRoot, b = splitRoot(baseDir)
  if pRoot ~= bRoot then return nil end
  local fold = pRoot:match("^%a:/$") and string.lower or tostring
  local i = 1
  while i <= #p and i <= #b and fold(p[i]) == fold(b[i]) do i = i + 1 end
  local out = {}
  for _ = i, #b do out[#out + 1] = ".." end
  for k = i, #p do out[#out + 1] = p[k] end
  return table.concat(out, "/")
end

-- .png (a LUT) is a real dependency but never itself a source of references.
local TEXT_EXT = { slang = true, slangp = true, inc = true, h = true }
local REF_EXT = { slang = true, slangp = true, inc = true, h = true, png = true }

-- Quoted assignments are matched first: the closing quote is an unambiguous
-- delimiter, so a path with spaces or parens survives (real packs ship them).
local function extractRefs(text)
  local refs, seen = {}, {}
  local function addPathRef(path)
    local ext = path:match("%.(%a+)$")
    if ext and REF_EXT[ext:lower()] and not seen[path] then
      seen[path] = true
      refs[#refs + 1] = path
    end
  end
  for line in text:gmatch("[^\r\n]+") do
    local quoted = line:match('=%s*"([^"]+)"')
    if quoted then
      addPathRef(quoted)
    else
      local bare = line:match('=%s*([%.%w/_%-]+)')
      if bare then addPathRef(bare) end
    end
  end
  for path in text:gmatch('#include%s+"([^"]+)"') do
    if not seen[path] then seen[path] = true; refs[#refs + 1] = path end
  end
  for path in text:gmatch('#reference%s+"([^"]+)"') do
    if not seen[path] then seen[path] = true; refs[#refs + 1] = path end
  end
  return refs
end

local function findAll(dir, pattern)
  local out = {}
  local function scan(rel)
    for _, name in ipairs(love.filesystem.getDirectoryItems(rel)) do
      local sub = rel .. "/" .. name
      local info = love.filesystem.getInfo(sub)
      if info and info.type == "directory" then
        scan(sub)
      elseif name:match(pattern) then
        out[#out + 1] = sub
      end
    end
  end
  scan(dir)
  return out
end

-- Curated shortlist of handheld/'s own 78 presets -- a temporary trim, expect
-- this list to change (see docs/shaderfx.md).
local KEPT_PRESETS = {
  ["gameboy.slangp"] = true,
  ["gameboy-advance-dot-matrix.slangp"] = true,
  ["gameboy-color-dot-matrix.slangp"] = true,
  ["gameboy-color-dot-matrix-white-bg.slangp"] = true,
  ["gameboy-dark-mode.slangp"] = true,
  ["gameboy-light.slangp"] = true,
  ["gameboy-light-mode.slangp"] = true,
  ["gameboy-pocket.slangp"] = true,
  ["gameboy-pocket-high-contrast.slangp"] = true,
  ["gb-palette-dmg.slangp"] = true,
  ["gb-palette-light.slangp"] = true,
  ["gb-palette-pocket.slangp"] = true,
  ["sameboy-lcd.slangp"] = true,
  ["dot.slangp"] = true,
  ["lcd1x.slangp"] = true,
  ["lcd1x_nds.slangp"] = true,
  ["lcd1x_psp.slangp"] = true,
  ["lcd3x.slangp"] = true,
  ["simpletex_lcd.slangp"] = true,
  ["simpletex_lcd_720p.slangp"] = true,
  ["simpletex_lcd-4k.slangp"] = true,
  ["zfast-lcd.slangp"] = true,
  ["bevel.slangp"] = true,
  ["sunlight_shimmer.slangp"] = true,
  ["pixel_transparency.slangp"] = true,
  ["retro-v3.slangp"] = true,
}

-- BFS over the real file-level dependency closure of every KEPT_PRESETS entry
-- inside the mounted zip, copied preserving each file's zip-relative path.
local function extractClosure(mountRoot)
  local queue = {}
  for _, s in ipairs(findAll(mountRoot .. "/handheld", "%.slangp$")) do
    if KEPT_PRESETS[s:match("([^/]+)$")] then queue[#queue + 1] = s end
  end
  local closure = {}
  for _, s in ipairs(queue) do closure[s] = true end

  local head = 1
  while queue[head] do
    local rel = queue[head]
    head = head + 1
    local zipRel = rel:sub(#mountRoot + 2) -- strip "<mountRoot>/"
    local ext = zipRel:match("%.(%a+)$")
    if ext and TEXT_EXT[ext:lower()] then
      local text = love.filesystem.read(rel)
      if text then
        local base = dirname(zipRel)
        for _, ref in ipairs(extractRefs(text)) do
          local resolved = normalizePath(base == "" and ref or (base .. "/" .. ref))
          local mounted = mountRoot .. "/" .. resolved
          if not closure[mounted] and love.filesystem.getInfo(mounted) then
            closure[mounted] = true
            queue[#queue + 1] = mounted
          end
        end
      end
    end
  end

  local CacheFs = require("src.import.CacheFs")
  local savedPrefix = CacheFs.prefix
  CacheFs.prefix = ""
  local copied = 0
  local ok, err = pcall(function()
    for rel in pairs(closure) do
      local destPath = "shaders/" .. rel:sub(#mountRoot + 2)
      local bytes = love.filesystem.read(rel)
      if bytes then
        if CacheFs.write(destPath, bytes) then copied = copied + 1 end
      end
    end
  end)
  CacheFs.prefix = savedPrefix
  if not ok then error(err, 0) end
  return copied
end

-- Returns the number of files copied, or nil + an error string; a third
-- `unchanged` return means the ETag matched and no zip was ever written.
function ShaderFX.installDownloaded(notModified)
  if notModified then
    return 0, nil, true
  end
  SaveData.persistenceFs(love.filesystem).createDirectory("shaders")
  if not love.filesystem.mount(DOWNLOAD_ZIP_REL, DOWNLOAD_MOUNT) then
    return nil, "could not open the downloaded archive"
  end
  local ok, copiedOrErr = pcall(extractClosure, DOWNLOAD_MOUNT)
  -- unmount() takes the ARCHIVE path passed to mount(), not the mountpoint.
  love.filesystem.unmount(DOWNLOAD_ZIP_REL)
  love.filesystem.remove(DOWNLOAD_ZIP_REL)
  if not ok then return nil, tostring(copiedOrErr) end
  return copiedOrErr
end

-- ------- the native bridge (translation only, called by convert())

-- Where the vendored Rust bridge crate builds to, relative to the source dir.
ShaderFX.BRIDGE_DIR = "tools/shaderfx-bridge"

-- Candidate names per OS, same shape as src/net/Gen1Tls.lua's libNames.
local function libNames()
  local osName = (love and love.system and love.system.getOS
    and love.system.getOS()) or ""
  if osName == "iOS" then
    return {}
  elseif osName == "Windows" then
    return { "librashader_bridge.dll" }
  elseif osName == "OS X" then
    return { "liblibrashader_bridge.dylib", "librashader_bridge.dylib" }
  end
  -- Android resolves the bare name through jniLibs, so try it last.
  return { "liblibrashader_bridge.so", "librashader_bridge.so" }
end

-- getSource is the game directory (where the vendored crate sits); the base
-- directory is its parent (where a packaged build puts the library).
local function sourceDirs()
  local out, seen = {}, {}
  local function add(dir)
    if type(dir) == "string" and dir ~= "" and not seen[dir] then
      seen[dir] = true
      out[#out + 1] = dir
    end
  end
  local fs = love and love.filesystem
  if fs then
    if fs.getSource then add(fs.getSource()) end
    if fs.getSourceBaseDirectory then add(fs.getSourceBaseDirectory()) end
    if fs.getWorkingDirectory then add(fs.getWorkingDirectory()) end
  end
  if type(arg) == "table" and type(arg[0]) == "string" then
    add(arg[0]:match("^(.*)[/\\]"))
  end
  add(".")
  return out
end

local function saveDir()
  if love and love.filesystem and love.filesystem.getSaveDirectory then
    local dir = love.filesystem.getSaveDirectory()
    if type(dir) == "string" and dir ~= "" then return dir end
  end
  return nil
end

local function fileReadable(path)
  local f = SaveData.openNative(path, "rb")
  if not f then return false end
  f:close()
  return true
end

-- Every place the bridge may sit, most specific first.
local function libCandidates()
  local names = libNames()
  if #names == 0 then return {} end
  local out = {}
  local override = os.getenv("LIBRASHADER_BRIDGE_DLL")
  if override and override ~= "" then out[#out + 1] = override end
  local dirs, save = sourceDirs(), saveDir()
  for _, name in ipairs(names) do
    for _, dir in ipairs(dirs) do
      out[#out + 1] = dir .. "/" .. name
      out[#out + 1] = dir .. "/" .. ShaderFX.BRIDGE_DIR .. "/target/release/" .. name
    end
    if save then out[#out + 1] = save .. "/" .. name end
    out[#out + 1] = name
  end
  return out
end

local lib
local libError

-- Survives only when a previous run died inside the bridge (#2092, #2098).
ShaderFX.PROBE_REL = "shaderfx-bridge.probe"

local function probeFs()
  return love and love.filesystem or nil
end

local function probeArmed()
  local fs = probeFs()
  if not (fs and fs.getInfo) then return nil end
  local ok, info = pcall(fs.getInfo, ShaderFX.PROBE_REL)
  if not ok or not info then return nil end
  local okR, body = pcall(fs.read, ShaderFX.PROBE_REL)
  return (okR and body and body ~= "") and body or "unknown"
end

local function armProbe(tag)
  local fs = probeFs()
  if not (fs and fs.write) then return end
  pcall(fs.write, ShaderFX.PROBE_REL, tostring(tag))
end

local function disarmProbe()
  local fs = probeFs()
  if not (fs and fs.remove) then return end
  pcall(fs.remove, ShaderFX.PROBE_REL)
end

-- A boot that died inside dlopen or the translate call leaves the probe file
-- behind; the next boot refuses the bridge instead of freezing again.
function ShaderFX.clearBridgeQuarantine()
  disarmProbe()
  if libError and libError:find("quarantined", 1, true) then libError = nil end
end

local function ensureLib()
  if lib then return lib end
  if libError then return nil, libError end
  local armed = probeArmed()
  if armed then
    libError = "librashader bridge quarantined after a failed load (" .. armed
      .. "); reinstalling the app or re-selecting the preset retries it"
    ShaderFX.recordError("bridge", libError)
    return nil, libError
  end
  local okFfi, ffi = pcall(require, "ffi")
  if not okFfi or type(ffi) ~= "table" then
    libError = "this build has no ffi, so presets cannot be converted here"
    return nil, libError
  end
  pcall(ffi.cdef, [[
    char* librashader_translate_preset(const char* preset_path, int es);
    void librashader_free_string(char* s);
  ]])
  local tried = {}
  for _, path in ipairs(libCandidates()) do
    -- A bare name goes to the system loader; a path only when a file is there.
    local bare = not path:find("[/\\]")
    if bare or fileReadable(path) then
      armProbe("dlopen " .. path)
      local ok, loaded = pcall(ffi.load, path)
      disarmProbe()
      if ok then lib = loaded; return lib end
      tried[#tried + 1] = path .. " (" .. tostring(loaded) .. ")"
    else
      tried[#tried + 1] = path
    end
  end
  local okSym, sym = pcall(function()
    return ffi.C and ffi.C.librashader_translate_preset
  end)
  if okSym and sym ~= nil then
    lib = ffi.C
    return lib
  end
  libError = "librashader bridge not found; ffi.C has no librashader_translate_preset"
  if #tried > 0 then
    libError = libError .. "; looked in " .. table.concat(tried, ", ")
  end
  ShaderFX.recordError("bridge", libError)
  return nil, libError
end

-- True when a preset can be converted on this machine. Activating an
-- already-converted preset never needs the bridge.
function ShaderFX.canConvert()
  local l = ensureLib()
  return l ~= nil
end

function ShaderFX.bridgeError()
  return libError
end

-- `es`: true for GLSL ES 1.00 (mobile), false for GLSL 1.20 (desktop). Only
-- ever called from ShaderFX.convert().
function ShaderFX.translate(fullPath, es)
  local okFfi, ffi = pcall(require, "ffi")
  if not okFfi or type(ffi) ~= "table" then
    return nil, "this build has no ffi, so presets cannot be converted here"
  end
  local ok, l, lerr = pcall(ensureLib)
  if not ok then return nil, "ffi.load failed: " .. tostring(l) end
  if not l then return nil, tostring(lerr or libError or "librashader bridge not available") end
  armProbe("call " .. tostring(fullPath))
  local ptr = l.librashader_translate_preset(fullPath, es and 1 or 0)
  disarmProbe()
  if ptr == nil then return nil, "librashader_translate_preset returned NULL" end
  local json = ffi.string(ptr)
  l.librashader_free_string(ptr)
  local preset, decodeErr = Json.decode(json)
  if not preset then return nil, "JSON decode failed: " .. tostring(decodeErr) end
  if preset.error then return nil, "translate_preset reported an error: " .. tostring(preset.error) end
  if preset.pass_count ~= #preset.passes then
    return nil, ("pass_count metadata (%s) disagrees with passes array length (%d)")
      :format(tostring(preset.pass_count), #preset.passes)
  end
  return preset
end

-- love.graphics.newImage cannot open an absolute path outside LOVE's own
-- mounts, which is where a preset's LUTs live, so read the bytes by hand.
function ShaderFX.loadImageFromPath(path)
  local f, err = SaveData.openNative(path, "rb")
  if not f then return nil, "io.open failed: " .. tostring(err) end
  local bytes = f:read("*a")
  f:close()
  local byteData = love.data.newByteData(bytes)
  local imgData = love.image.newImageData(byteData)
  return love.graphics.newImage(imgData)
end

-- librashader's wrap_mode names are not LOVE's; ES3-legal set only.
local function loveWrapMode(w)
  if w == "clamp_to_border" then return "clampzero"
  elseif w == "clamp_to_edge" then return "clamp"
  elseif w == "repeat" then return "repeat"
  elseif w == "mirrored_repeat" then return "mirroredrepeat"
  else error("loveWrapMode: unknown wrap_mode " .. tostring(w)) end
end

-- Called once per activate(). A LUT that fails to load is logged and left nil;
-- runPass's own sampler assert is the fail-loud point, not this.
local function loadLuts(preset)
  local byName = {}
  for _, t in ipairs(preset.textures) do
    local img, err = ShaderFX.loadImageFromPath(t.path)
    if img then
      img:setFilter(t.filter_mode, t.filter_mode)
      img:setWrap(loveWrapMode(t.wrap_mode))
    else
      require("src.core.Logger").error("ShaderFX: LUT %s (%s) failed to load: %s",
        t.name, tostring(t.path), tostring(err))
    end
    byName[t.name] = img
  end
  return byName
end

-- ------- the pass-graph runtime

local Fixup = require("src.render.ShaderFixup")
local Sensors = require("src.core.Sensors")
local ShaderSourcePatches = require("src.render.ShaderSourcePatches")

-- Glsl100Es (mobile) vs Glsl120 (desktop). Convert and render always run on
-- the same device, so the dialect emitted and the one validated always agree.
local function defaultEs()
  if not love or not love.system or not love.system.getOS then return false end
  local osName = love.system.getOS()
  return osName == "Android" or osName == "iOS"
end

local function roundDim(x) return math.max(1, math.floor(x + 0.5)) end
local VIEWPORT_TIE_BIAS = 0.25
local CROP_SAMPLE_BIAS = 0.25

local function resolveScale(scaling, viewportDim, inputDim, originalDim)
  local st = scaling.scale_type
  if st == "absolute" then return roundDim(scaling.factor)
  elseif st == "viewport" then return roundDim(viewportDim * scaling.factor)
  elseif st == "source" then return roundDim(inputDim * scaling.factor)
  elseif st == "original" then return roundDim(originalDim * scaling.factor)
  else error("resolveScale: unknown scale_type " .. tostring(st)) end
end

local function sizeVec(dims) return { dims.w, dims.h, 1 / dims.w, 1 / dims.h } end

-- One instance per loaded preset, never module-global, so switching presets
-- cannot leak a previous preset's canvases or dims.
local function newChainState(preset)
  local state = { preset = preset, outputDims = {}, ALL_DEFAULTS = {},
                   shaderCache = {}, canvasCache = {} }
  for _, pass in ipairs(preset.passes) do
    for _, p in ipairs(pass.parameters) do state.ALL_DEFAULTS[p.id] = p.initial end
  end
  for _, o in ipairs(preset.parameter_overrides) do state.ALL_DEFAULTS[o.name] = o.value end
  return state
end

local function passInputDims(state, i, original)
  return (i == 0) and original or assert(state.outputDims[i - 1],
    ("pass%d: input dims requested before pass%d ran"):format(i, i - 1))
end

local function computePassDims(state, i, pass, viewport, original)
  local inputDims = passInputDims(state, i, original)
  return {
    w = resolveScale(pass.scale_x, viewport.w, inputDims.w, original.w),
    h = resolveScale(pass.scale_y, viewport.h, inputDims.h, original.h),
  }
end

-- love.sensor.SensorType each built-in motion semantic reads from.
-- AccelerometerRest is librashader's calibration reference, not a real kind.
local SENSOR_KIND = { Accelerometer = "accelerometer", Gyroscope = "gyroscope" }

-- Yaw integration: deliberately a decaying spring, not a true heading --
-- gyro-only integration drifts without a magnetometer. Tuned on-device.
local YAW_SHADER_NAME = "sunlight_shimmer.slangp" -- the only twist-reactive preset
local YAW_GAIN = 0.6
local YAW_TWIST_CLAMP = 2
local YAW_DECAY_PER_SEC = 2.0 -- higher = snaps back to neutral faster

-- Throttled on-device diagnostic (~1/sec per slot), tagged for logcat.
local debugLastLog = {}
local function debugThrottle(key)
  local now = love.timer and love.timer.getTime() or os.clock()
  if not debugLastLog[key] or now - debugLastLog[key] >= 1.0 then
    debugLastLog[key] = now
    return true
  end
  return false
end

local function updateYawTwist(state, dt)
  if not state or state.entryName ~= YAW_SHADER_NAME then return end
  local gx, yawRate, gz = Sensors.read("gyroscope")
  local twist = (state.yawTwist or 0) + yawRate * dt * YAW_GAIN
  twist = twist * math.exp(-YAW_DECAY_PER_SEC * dt)
  twist = math.max(-YAW_TWIST_CLAMP, math.min(YAW_TWIST_CLAMP, twist))
  state.yawTwist = twist
  if debugThrottle("yaw:" .. tostring(state.entryName)) then
    require("src.core.Logger").info(
      "[DEBUG-tfxsns2] yaw entry=%s gyro=(%.3f,%.3f,%.3f) dt=%.4f twist=%.4f",
      tostring(state.entryName), gx, yawRate, gz, dt, twist)
  end
end

local function sizeTable(state, i, dims, sizeUniforms, viewport, original)
  local values = {
    OutputSize = sizeVec(dims),
    SourceSize = sizeVec(passInputDims(state, i, original)),
    OriginalSize = sizeVec(original),
  }
  for _, entry in ipairs(sizeUniforms) do
    if entry.kind == "unique" and entry.semantic == "Output" then
      values[entry.name] = sizeVec(dims)
    elseif entry.kind == "unique" and SENSOR_KIND[entry.semantic] then
      local x, y, z = Sensors.read(SENSOR_KIND[entry.semantic])
      local dbgRawX, dbgRawY, dbgRawZ = x, y, z
      if entry.semantic == "Accelerometer" then
        -- Calibrate against the pose captured at activate(), then swap gravity
        -- onto the axis getOrientedTilt ignores (this engine rests upright).
        if state.accelRest then
          x = x - state.accelRest[1]
          y = y - state.accelRest[2]
          z = z - state.accelRest[3]
        end
        y, z = z, y
        -- Keep getOrientedTilt's normalize denominator stable, but only against
        -- a live reading: an all-zero raw read is Sensors.lua's no-hardware sentinel.
        if state.accelRest and (dbgRawX ~= 0 or dbgRawY ~= 0 or dbgRawZ ~= 0) then
          z = 9.8
        end
        if state.entryName == YAW_SHADER_NAME and state.yawTwist then
          -- The only already-compiled channel this preset's stock math reads.
          x = x + state.yawTwist
        end
      end
      values[entry.name] = { x, y, z }
      if entry.semantic == "Accelerometer" then
        -- Test seam: the values that actually reached the packed uniform.
        state.lastAccelPacked = { x, y, z }
        if debugThrottle("accel:" .. tostring(state.entryName)) then
          local d = state.ALL_DEFAULTS or {}
          require("src.core.Logger").info(
            "[DEBUG-tfxsns2] accel entry=%s raw=(%.3f,%.3f,%.3f) packed=(%.3f,%.3f,%.3f) mag=%.3f twist=%s " ..
            "ACCEL_ENABLE=%s SHADOW_MOTION=%s YAW_ENABLE=%s SENSITIVITY=%s",
            tostring(state.entryName), dbgRawX, dbgRawY, dbgRawZ, x, y, z,
            math.sqrt(x * x + y * y + z * z), tostring(state.yawTwist),
            tostring(d.PT_ACCEL_ENABLE), tostring(d.PT_SHADOW_MOTION),
            tostring(d.PT_YAW_ENABLE), tostring(d.PT_ACCEL_SENSITIVITY))
        end
      end
    elseif entry.kind == "unique" and entry.semantic == "AccelerometerRest" then
      values[entry.name] = { 0, 0, 0 }
    elseif entry.kind == "unique" and entry.semantic == "Rotation" then
      -- retroarch_get_rotation(): the CONTENT's rotation, not the device's.
      -- Nothing here rotates GB content, so 0 is correct, not a placeholder.
      values[entry.name] = 0
    elseif entry.kind == "texture" then
      if entry.semantic == "Original" then
        values[entry.name] = sizeVec(original)
      elseif entry.semantic == "Source" then
        values[entry.name] = sizeVec(passInputDims(state, i, original))
      elseif entry.semantic == "OriginalHistory" then
        -- Steady-state fallback: every history slot reads the current frame.
        values[entry.name] = sizeVec(original)
      elseif entry.semantic == "PassOutput" then
        values[entry.name] = sizeVec(assert(state.outputDims[entry.index],
          ("pass%d: %s references pass%d's output, not yet computed")
            :format(i, entry.name, entry.index)))
      elseif entry.semantic == "PassFeedback" or entry.semantic == "User" then
        error(("pass%d: %s is a %s size uniform -- not yet supported")
          :format(i, entry.name, entry.semantic))
      end
    end
  end
  return values
end

-- ------- per-pass uniform bookkeeping
--
-- runPass used to rebuild and pcall-send every uniform every frame.  Each
-- pass's shader is private to its chain state (built at activate, dropped
-- with the state) and nothing else sends to it, so `cached.sent` remembers
-- what the shader last received and a uniform is only re-sent when its value
-- changed.  A failed send is remembered too: it would fail the same way again
-- for the same name and value.

local textureUniformNames = {}
local function textureUniform(name)
  local u = textureUniformNames[name]
  if not u then
    u = "LIBRA_TEXTURE_" .. name
    textureUniformNames[name] = u
  end
  return u
end

-- Fixup.packValues over `values` with ALL_DEFAULTS layered on top (a default
-- wins, exactly as copying it into `values` did), into tables reused across
-- frames: shader:send copies, so the vec4 groups need not be fresh.
local PACK_SLOT = { x = 1, y = 2, z = 3, w = 4 }
local function packPass(cached, manifest, defaults, values)
  local packed = cached.packed
  if not packed then
    packed = {}
    cached.packed = packed
    cached.groups = {}
    for _, entry in ipairs(manifest) do
      if entry.component and not cached.groups[entry.uniform] then
        cached.groups[entry.uniform] = { 0, 0, 0, 0 }
      end
    end
  end
  for uniform, group in pairs(cached.groups) do
    group[1], group[2], group[3], group[4] = 0, 0, 0, 0
    packed[uniform] = group
  end
  for _, entry in ipairs(manifest) do
    local value = defaults[entry.name]
    if value == nil then value = values[entry.name] end
    if entry.component then
      packed[entry.uniform][PACK_SLOT[entry.component]] = value or 0
    else
      packed[entry.uniform] = value
    end
  end
  return packed
end

-- Whether `value` differs from what `sent[name]` recorded.  Arrays of plain
-- numbers/booleans are compared element-wise; anything else always sends.
local function changedSince(sent, name, value)
  local last = sent[name]
  if last == nil then return true end
  if type(value) ~= "table" then return last ~= value end
  if type(last) ~= "table" or last.n ~= #value then return true end
  for k = 1, last.n do
    local v = value[k]
    local tv = type(v)
    if (tv ~= "number" and tv ~= "boolean") or last[k] ~= v then return true end
  end
  return false
end

local function remember(sent, name, value)
  if type(value) ~= "table" then
    sent[name] = value
    return
  end
  local snap = sent[name]
  if type(snap) ~= "table" then
    snap = {}
    sent[name] = snap
  end
  local n = #value
  for k = 1, n do snap[k] = value[k] end
  for k = n + 1, (snap.n or 0) do snap[k] = nil end
  snap.n = n
end

-- Runs pass `i`, drawing `srcImg` into a freshly sized canvas. `lutByName`
-- resolves a User-semantic sampler by the name the translation reported.
local function runPass(state, i, pass, outputs, frameSource, lutByName, viewport, original, layer)
  local dims = computePassDims(state, i, pass, viewport, original)
  state.outputDims[i] = dims

  -- Compiled once per (state, pass): a pass's GLSL and manifest depend only on
  -- the preset, never on per-frame input. fragManifest is cached alongside it.
  local cached = assert(state.shaderCache[i],
    ("pass%d: shader was not built at activate"):format(i))
  local shader, fragManifest = cached.shader, cached.fragManifest
  local sent = cached.sent
  if not sent then
    sent = {}
    cached.sent = sent
  end

  for _, s in ipairs(pass.samplers) do
    local img
    if s.semantic == "Source" then img = (i == 0) and frameSource or outputs[i - 1]
    elseif s.semantic == "Original" then img = frameSource
    elseif s.semantic == "OriginalHistory" then img = frameSource
    elseif s.semantic == "PassOutput" then img = outputs[s.index]
    elseif s.semantic == "User" then img = lutByName and lutByName[s.user_name] end
    assert(img, ("pass%d: no binding resolved for sampler %s (semantic=%s)")
      :format(i, s.name, tostring(s.semantic)))
    local uniform = textureUniform(s.name)
    if sent[uniform] ~= img then
      pcall(shader.send, shader, uniform, img)
      sent[uniform] = img
    end
  end

  local values = sizeTable(state, i, dims, pass.size_uniforms, viewport, original)
  local packed = packPass(cached, fragManifest, state.ALL_DEFAULTS, values)
  for name, value in pairs(packed) do
    if changedSince(sent, name, value) then
      pcall(shader.send, shader, name, value)
      remember(sent, name, value)
    end
  end

  local srcImg = (i == 0) and frameSource or outputs[i - 1]
  local srcDims = passInputDims(state, i, original)
  local drawScaleX, drawScaleY = dims.w / srcDims.w, dims.h / srcDims.h
  local biasX = (pass.scale_x.scale_type == "viewport" and drawScaleX >= 2
    and drawScaleX == math.floor(drawScaleX)) and VIEWPORT_TIE_BIAS or 0
  local biasY = (pass.scale_y.scale_type == "viewport" and drawScaleY >= 2
    and drawScaleY == math.floor(drawScaleY)) and VIEWPORT_TIE_BIAS or 0

  -- Reallocated only when this pass's resolved size actually changes; each
  -- layer keeps its own set so a split world/UI frame does not thrash.
  local layerCache = state.canvasCache[layer]
  if not layerCache then
    layerCache = {}
    state.canvasCache[layer] = layerCache
  end
  local cc = layerCache[i]
  local canvas
  if cc and cc.w == dims.w and cc.h == dims.h then
    canvas = cc.canvas
  else
    -- Pass dimensions already count framebuffer pixels on HiDPI windows.
    canvas = PixelCanvas.new(dims.w, dims.h, "nearest")
    if cc and cc.canvas.release then cc.canvas:release() end
    layerCache[i] = { canvas = canvas, w = dims.w, h = dims.h }
  end

  love.graphics.push("all")
  love.graphics.setCanvas(canvas)
  love.graphics.clear(0, 0, 0, 0)
  love.graphics.setShader(shader)
  if i == state.preset.pass_count - 1 then
    love.graphics.setBlendMode("replace", "premultiplied")
  else
    love.graphics.setBlendMode("replace")
  end
  love.graphics.draw(srcImg, biasX, biasY, 0, drawScaleX, drawScaleY)
  love.graphics.pop()

  outputs[i] = canvas
end

-- Runs the whole chain once over `frameSource` (sized `original`), with
-- `viewport` the size "viewport" scale_type passes resolve against.
function ShaderFX.runChain(state, frameSource, lutByName, viewport, original, layer)
  layer = layer or "main"
  local outputs = {}
  state.outputDims = {}
  for i = 0, state.preset.pass_count - 1 do
    runPass(state, i, state.preset.passes[i + 1], outputs, frameSource, lutByName, viewport, original, layer)
  end
  return outputs[state.preset.pass_count - 1]
end

-- ------- public, minimal load/render entry points

-- Loads one entry from its cached Lua artifact; never calls the bridge.
-- Returns a chain state, or nil + an error when it has not been converted.
function ShaderFX.load(entry)
  local path = ShaderFX.artifactPath(entry)
  local chunk, err = loadfile(path)
  if not chunk then
    return nil, "no cached artifact, convert this preset first: " .. tostring(err)
  end
  local ok, preset = pcall(chunk)
  if not ok then return nil, "cached artifact failed to run: " .. tostring(preset) end
  if type(preset) ~= "table" then return nil, "cached artifact did not return a table" end
  local base = nativeDirname(entry.fullPath)
  for _, t in ipairs(preset.textures or {}) do
    if type(t.path) == "string" and not isAbsolutePath(t.path) then
      t.path = base .. "/" .. t.path
    end
  end
  local state = newChainState(preset)
  state.entryName = entry.name -- see updateYawTwist/sizeTable's Accelerometer branch
  return state
end

-- Every #pragma parameter the entry's artifact declares, deduped by id, each
-- with its currently-effective default. Reads the artifact only.
function ShaderFX.listParams(entry)
  local state, err = ShaderFX.load(entry)
  if not state then return nil, err end
  local order, byId = {}, {}
  for _, pass in ipairs(state.preset.passes) do
    for _, p in ipairs(pass.parameters) do
      if not byId[p.id] then
        byId[p.id] = p
        order[#order + 1] = p.id
      end
    end
  end
  local out = {}
  for _, id in ipairs(order) do
    local p = byId[id]
    -- "!"-prefixed descriptions are engine-owned, not a player preference, so
    -- they never become an editable row. No preset uses this today.
    if not (p.description and p.description:sub(1, 1) == "!") then
      out[#out + 1] = {
        id = p.id, description = p.description,
        minimum = p.minimum, maximum = p.maximum, step = p.step,
        initial = state.ALL_DEFAULTS[p.id],
      }
    end
  end
  return out
end

-- ------- active-preset tracking and the real endFrame render entry point

-- ------- AOT convert: the one function that calls the bridge, writing its
-- decoded result to disk as a plain Lua artifact.

-- #t counts a trailing nil as absent, so walk every key instead.
local function arrayLen(t)
  local n = 0
  for _ in pairs(t) do n = n + 1 end
  for i = 1, n do
    if t[i] == nil then return nil end
  end
  return n
end

-- Serializes the string/number/boolean/nested-table shape Json.decode
-- produces; array-shaped tables (arrayLen) serialize positionally.
local function serializeLua(v, buf)
  local t = type(v)
  if t == "string" then
    buf[#buf + 1] = string.format("%q", v)
  elseif t == "number" or t == "boolean" then
    buf[#buf + 1] = tostring(v)
  elseif t == "table" then
    buf[#buf + 1] = "{"
    local n = arrayLen(v)
    if n then
      for i = 1, n do
        serializeLua(v[i], buf)
        buf[#buf + 1] = ","
      end
    else
      for k, item in pairs(v) do
        assert(type(k) == "string", "serializeLua: non-string, non-array-index table key")
        buf[#buf + 1] = "[" .. string.format("%q", k) .. "]="
        serializeLua(item, buf)
        buf[#buf + 1] = ","
      end
    end
    buf[#buf + 1] = "}"
  else
    error("serializeLua: unsupported value type " .. t)
  end
end

-- Translates `entry` via the bridge and writes ShaderFX.artifactPath(entry).
-- Sets entry.converted on success; an existing artifact survives a failure.
local function doConvert(entry, es)
  ShaderSourcePatches.apply(entry)
  local preset, err = ShaderFX.translate(entry.fullPath, es == nil and defaultEs() or es)
  if not preset then return false, err end
  local base = canonicalDir(nativeDirname(entry.fullPath))
  for _, t in ipairs(preset.textures or {}) do
    if type(t.path) == "string" then
      t.path = relativePath(t.path, base) or t.path
    end
  end
  local buf = {}
  serializeLua(preset, buf)
  local path = ShaderFX.artifactPath(entry)
  local f, ferr = SaveData.openNative(path, "wb")
  if not f then return false, "io.open failed: " .. tostring(ferr) end
  f:write("return ")
  f:write(table.concat(buf))
  f:write("\n")
  f:close()
  entry.converted = true
  return true
end

function ShaderFX.convert(entry, es)
  local ok, res, err = pcall(doConvert, entry, es)
  if not ok then return false, tostring(res) end
  return res, err
end

-- Two independent slots. "shaderfx" stays main's option key, so existing
-- saves keep meaning what they already meant.
ShaderFX.SLOTS = { "main", "secondary" }
ShaderFX.OPTION_KEY = { main = "shaderfx", secondary = "shaderfxSecondary" }

local slots = { main = {}, secondary = {} } -- slots[s] = { state=, entry= }
local autoActivateTried = false -- see applyOptions()/tryAutoActivateFromEnv() below

ShaderFX.ERROR_LOG_REL = "shaderfx-error.log"
local MAX_ERRORS = 8
ShaderFX._lastErrors = {}
local lastCropError = nil

local function rendererInfo()
  if not (love.graphics and love.graphics.getRendererInfo) then return "?" end
  local ok, name, version, vendor, device = pcall(love.graphics.getRendererInfo)
  if not ok then return "?" end
  return table.concat({ tostring(name), tostring(version), tostring(vendor), tostring(device) }, " | ")
end

local function glsl3Supported()
  if not (love.graphics and love.graphics.getSupported) then return "?" end
  local ok, t = pcall(love.graphics.getSupported)
  if not ok or type(t) ~= "table" then return "?" end
  return tostring(t.glsl3)
end

function ShaderFX.recordError(presetName, message)
  local line = ("%s: %s"):format(tostring(presetName), tostring(message))
  local errs = ShaderFX._lastErrors
  errs[#errs + 1] = line
  while #errs > MAX_ERRORS do table.remove(errs, 1) end
  require("src.core.Logger").error("ShaderFX: %s", line)
  local pfs = love.filesystem and SaveData.persistenceFs(love.filesystem)
  if pfs and pfs.write then
    local head = ("es=%s glsl3=%s renderer=%s\n\n"):format(
      tostring(defaultEs()), glsl3Supported(), rendererInfo())
    pcall(pfs.write, ShaderFX.ERROR_LOG_REL, head .. table.concat(errs, "\n\n") .. "\n")
  end
  return line
end

function ShaderFX.lastError()
  local errs = ShaderFX._lastErrors
  return errs[#errs]
end

local function buildPassShader(i, pass)
  local okF, fixedFragBody, fragManifest = pcall(Fixup.fragment, pass.fragment)
  if not okF then return nil, ("pass%d: fragment fixup: %s"):format(i, tostring(fixedFragBody)) end
  local okV, fixedVert, vertManifest = pcall(Fixup.vertex, pass.vertex)
  if not okV then return nil, ("pass%d: vertex fixup: %s"):format(i, tostring(fixedVert)) end
  if #fragManifest ~= #vertManifest then
    return nil, ("pass%d: PUSH struct member count differs"):format(i)
  end
  if not (love.graphics and love.graphics.newShader) then
    return nil, ("pass%d: love.graphics.newShader unavailable"):format(i)
  end
  local errs, isEs = {}, defaultEs()
  for headIdx, head in ipairs(Fixup.PREC_HEADS) do
    local fixedFrag = head .. fixedFragBody
    local okValidate, verr = true, nil
    if love.graphics.validateShader then
      okValidate, verr = love.graphics.validateShader(isEs, fixedFrag, fixedVert)
    end
    if okValidate then
      local okNew, shaderOrErr = pcall(love.graphics.newShader, fixedFrag, fixedVert)
      if okNew and shaderOrErr then return shaderOrErr, fragManifest end
      errs[#errs + 1] = ("variant %d newShader: %s"):format(headIdx, tostring(shaderOrErr))
    else
      errs[#errs + 1] = ("variant %d validate: %s"):format(headIdx, tostring(verr))
    end
  end
  return nil, ("pass%d: %s"):format(i, table.concat(errs, " | "))
end

-- Loads `entry`'s cached artifact into `slot` and makes it that slot's active
-- preset. `paramOverrides` layers a player's pragma edits over ALL_DEFAULTS.
function ShaderFX.activate(slot, entry, paramOverrides)
  assert(slots[slot], "ShaderFX.activate: unknown slot " .. tostring(slot))
  local state, err = ShaderFX.load(entry)
  if not state then return false, err end
  for i, pass in ipairs(state.preset.passes) do
    local shader, manifestOrErr = buildPassShader(i - 1, pass)
    if not shader then
      ShaderFX.recordError(entry.name, manifestOrErr)
      return false, manifestOrErr
    end
    state.shaderCache[i - 1] = { shader = shader, fragManifest = manifestOrErr }
  end
  if paramOverrides then
    for id, value in pairs(paramOverrides) do state.ALL_DEFAULTS[id] = value end
  end
  state.luts = loadLuts(state.preset)
  -- Snapshot whatever pose the player is actually holding right now as neutral,
  -- subtracted from every later reading. Recalibrates on every activate().
  state.accelRest = { Sensors.read("accelerometer") }
  require("src.core.Logger").info(
    "[DEBUG-tfxsns2] activate entry=%s accelRest=(%.3f,%.3f,%.3f)",
    tostring(entry and entry.name), state.accelRest[1], state.accelRest[2], state.accelRest[3])
  slots[slot].state, slots[slot].entry = state, entry
  return true
end

-- `slot` nil deactivates both.
function ShaderFX.deactivate(slot)
  lastCropError = nil
  if slot then
    slots[slot].state, slots[slot].entry = nil, nil
  else
    for _, s in pairs(slots) do s.state, s.entry = nil, nil end
  end
end

-- `slot` nil answers "is anything active".
function ShaderFX.active(slot)
  if slot then return slots[slot].state ~= nil end
  return slots.main.state ~= nil or slots.secondary.state ~= nil
end

function ShaderFX.activeEntry(slot)
  return slots[slot] and slots[slot].entry
end

-- Finds a ShaderFX.list() entry by its `name` field, or nil (e.g. the preset
-- was deleted from the drop-in folder since it was selected).
function ShaderFX.findEntry(name)
  if not name or name == "" then return nil end
  for _, entry in ipairs(ShaderFX.list()) do
    if entry.name == name then return entry end
  end
  return nil
end

-- Under AUTO, a tier that caps shaderfx off would force-deactivate a persisted
-- preset choice every boot; pin "high" instead. Never touches an explicit
-- performance choice, and never un-escalates on deactivate.
local function escalatePerformanceIfNeeded(opts)
  if not opts then return false end
  local wantsShaderfx = false
  for _, slot in ipairs(ShaderFX.SLOTS) do
    local want = opts[ShaderFX.OPTION_KEY[slot]]
    if want and want ~= "" then wantsShaderfx = true end
  end
  if not wantsShaderfx then return false end
  if opts.performance ~= nil and opts.performance ~= "auto" then return false end
  local Performance = require("src.core.Performance")
  if Performance.caps("auto").shaderfx then return false end
  opts.performance = "high"
  return true
end

function ShaderFX.applyOptions(opts)
  autoActivateTried = true
  local cleared = false
  for _, slot in ipairs(ShaderFX.SLOTS) do
    local key = ShaderFX.OPTION_KEY[slot]
    local want = opts and opts[key]
    if not want or want == "" then
      ShaderFX.deactivate(slot)
    else
      local entry = ShaderFX.findEntry(want)
      if not entry then
        if opts then opts[key] = nil end
        ShaderFX.deactivate(slot)
        cleared = true
      else
        -- A cached artifact boots without touching the native bridge; a
        -- missing or stale one converts here, never per frame (#2092, #2098).
        if not ShaderFX.isConverted(entry) then
          local convOk, convErr = ShaderFX.convert(entry)
          if not convOk then
            require("src.core.Logger").error("ShaderFX.applyOptions: convert failed for %s (%s): %s",
              want, slot, tostring(convErr))
          end
        end
        local paramOverrides = opts.shaderfxParams and opts.shaderfxParams[entry.name]
        local ok, err = ShaderFX.activate(slot, entry, paramOverrides)
        if not ok and ShaderFX.isConverted(entry) and ShaderFX.canConvert() then
          local convOk = ShaderFX.convert(entry)
          if convOk then ok, err = ShaderFX.activate(slot, entry, paramOverrides) end
        end
        if not ok then
          require("src.core.Logger").error("ShaderFX.applyOptions: %s (%s) failed to activate: %s",
            want, slot, tostring(err))
          if opts then opts[key] = nil end
          ShaderFX.deactivate(slot)
          cleared = true
        end
      end
    end
  end
  if escalatePerformanceIfNeeded(opts) then cleared = true end
  return cleared
end

-- Stand-in from before the real OPTIONS row existed; only still fires for
-- harnesses that call ShaderFX.render() without ever calling applyOptions().
local function tryAutoActivateFromEnv()
  autoActivateTried = true
  local want = os.getenv("POKEPORT_SHADERFX")
  if not want or want == "" then return end
  local entry = ShaderFX.findEntry(want)
  if not entry then
    require("src.core.Logger").error("ShaderFX: POKEPORT_SHADERFX=%s not found under %s",
      want, tostring(ShaderFX.presetDir()))
    return
  end
  local ok, err = ShaderFX.activate("main", entry)
  if not ok then
    require("src.core.Logger").error("ShaderFX: POKEPORT_SHADERFX=%s failed to activate: %s",
      want, tostring(err))
  end
end

-- Crops the playfield rect out of `canvas` at `renderScale`. The output canvas
-- is cached module-wide and reallocated only on a real size change.
local cropCanvasCache = {}
local cropQuadCache = {}

local function gridGeometry(rect, renderScale, originX, originY)
  local s = tonumber(rect.scale)
  if not s or s < 1 or s ~= math.floor(s) then return nil end
  local phaseX = (math.floor((tonumber(originX) or rect.x) + 0.5) - rect.x) % s
  local phaseY = (math.floor((tonumber(originY) or rect.y) + 0.5) - rect.y) % s
  local x0 = phaseX > 0 and phaseX - s or 0
  local y0 = phaseY > 0 and phaseY - s or 0
  local cols = math.max(1, math.ceil((rect.w - x0) / s))
  local rows = math.max(1, math.ceil((rect.h - y0) / s))
  return {
    scale = s, x0 = x0, y0 = y0, cols = cols, rows = rows,
    crop = { w = roundDim(cols * renderScale), h = roundDim(rows * renderScale) },
    viewport = { w = roundDim(cols * s * renderScale), h = roundDim(rows * s * renderScale) },
  }
end
ShaderFX._gridGeometry = gridGeometry

local function cropToGbSource(canvas, rect, srcW, srcH, renderScale, layer, geo)
  -- Cheap insurance against a read-after-write hazard between this draw and
  -- whatever last rendered into `canvas`.
  love.graphics.flushBatch()
  local outW, outH, qx, qy, qw, qh
  if geo then
    outW, outH = geo.crop.w, geo.crop.h
    qx, qy = rect.x + geo.x0 + CROP_SAMPLE_BIAS, rect.y + geo.y0 + CROP_SAMPLE_BIAS
    qw, qh = geo.cols * geo.scale, geo.rows * geo.scale
  else
    outW, outH = roundDim(srcW * renderScale), roundDim(srcH * renderScale)
    qx, qy, qw, qh = rect.x, rect.y, rect.w, rect.h
  end
  -- One quad per layer, re-aimed each frame rather than allocated.  A quad
  -- without setViewport (a test double) is simply rebuilt.
  local quad = cropQuadCache[layer]
  if quad and quad.setViewport then
    quad:setViewport(qx, qy, qw, qh, canvas:getPixelWidth(), canvas:getPixelHeight())
  else
    quad = love.graphics.newQuad(qx, qy, qw, qh,
      canvas:getPixelWidth(), canvas:getPixelHeight())
    cropQuadCache[layer] = quad
  end
  local out
  local cached = cropCanvasCache[layer]
  if cached and cached.w == outW and cached.h == outH then
    out = cached.canvas
  else
    out = PixelCanvas.new(outW, outH, "nearest")
    if cached and cached.canvas.release then cached.canvas:release() end
    cropCanvasCache[layer] = { canvas = out, w = outW, h = outH }
  end
  local invScale = renderScale / rect.scale
  love.graphics.push("all")
  love.graphics.setCanvas(out)
  love.graphics.clear(0, 0, 0, 0)
  love.graphics.setBlendMode("replace")
  -- push("all") saves the caller's draw color but does not reset it: a menu can
  -- leave it black, which would multiply the whole crop to black.
  love.graphics.setColor(1, 1, 1, 1)
  love.graphics.draw(canvas, quad, 0, 0, 0, invScale, invScale)
  love.graphics.pop()
  return out
end

-- The tier's SHADER FX chain-resolution multiplier; 1.0 when the tier's cap is
-- not a number.
local function chainRenderScale()
  local caps = Performance.CAPS[Performance.tier]
  return (caps and tonumber(caps.shaderfx)) or 1.0
end

local maskShader
local function maskedDraw()
  if maskShader == nil then
    local ok, sh = pcall(love.graphics.newShader, [[
      extern Image mask;
      extern vec4 maskRect;
      vec4 effect(vec4 color, Image tex, vec2 uv, vec2 sc) {
        vec4 c = Texel(tex, uv);
        return vec4(c.rgb, Texel(mask, maskRect.xy + uv * maskRect.zw).a) * color;
      }
    ]])
    maskShader = ok and sh or false
  end
  return maskShader or nil
end

-- Renderer.lua's endFrame entry point. `canvas` is the finished window-size
-- composite; `rect` is this frame's real game rect in PHYSICAL framebuffer
-- pixels and `source` the content size it frames. See docs/shaderfx.md.
-- `opts.layer` names a second chain of the same frame (its own canvases);
-- `opts.mask` composites that layer over what is already on screen, keyed
-- by `canvas`'s own alpha, instead of replacing the screen with it.
local function renderImpl(canvas, rect, source, dpiX, dpiY, opts)
  if not autoActivateTried then tryAutoActivateFromEnv() end
  local layer = opts and opts.layer or "main"
  local masked = opts and opts.mask and maskedDraw() or nil
  if not slots.main.state and not slots.secondary.state then
    love.graphics.setColor(1, 1, 1, 1)
    love.graphics.draw(canvas, 0, 0)
    return
  end

  dpiX, dpiY = tonumber(dpiX) or 1, tonumber(dpiY) or 1
  -- Same physical location as `rect`, in the logical units LOVE draws in.
  local uRect = {
    x = math.floor(rect.x / dpiX), y = math.floor(rect.y / dpiY),
    w = math.floor(rect.w / dpiX), h = math.floor(rect.h / dpiY),
  }
  -- Runs the chain at a reduced internal resolution on tiers that ask for one.
  local scale = chainRenderScale()
  local geo = gridGeometry(rect, scale, opts and opts.originX, opts and opts.originY)
  local viewport = geo and geo.viewport
    or { w = roundDim(uRect.w * scale), h = roundDim(uRect.h * scale) }
  local shown = opts and opts.viewport
  if shown then viewport = { w = roundDim(shown.w * scale), h = roundDim(shown.h * scale) } end

  if layer == "main" then
    -- exposed for tests only (tests/drivers/gold_shaderfx_zoom_sizing_test.lua)
    ShaderFX._lastRect, ShaderFX._lastSource = rect, source

    local dt = love.timer and love.timer.getDelta() or 0
    updateYawTwist(slots.main.state, dt)
    updateYawTwist(slots.secondary.state, dt)
    -- Test seam: the live per-frame integration, before it rides into the shader.
    ShaderFX._lastYawTwist = {
      main = slots.main.state and slots.main.state.yawTwist,
      secondary = slots.secondary.state and slots.secondary.state.yawTwist,
    }
  end

  local chainOut, chainPreset
  local clipX, clipY, clipW, clipH = love.graphics.getScissor()
  love.graphics.setScissor()
  -- A DS screen can be scaled and translated within the window. Only the
  -- final composite uses that transform, never the offscreen passes.
  love.graphics.push()
  love.graphics.origin()
  local okCrop, frameSource = pcall(cropToGbSource, canvas, rect, source.w, source.h, scale, layer, geo)
  if okCrop then
    lastCropError = nil
    -- exposed for tests only (gold_shaderfx_menu_black_crop_test.lua)
    if layer == "main" then ShaderFX._lastCrop = frameSource end
    local dims = { w = frameSource:getWidth(), h = frameSource:getHeight() }
    local img = frameSource
    for _, slotName in ipairs(ShaderFX.SLOTS) do
      local s = slots[slotName]
      if s.state then
        local okChain, out = pcall(ShaderFX.runChain, s.state, img, s.state.luts, viewport, dims, layer)
        if okChain and out then
          img, chainOut, chainPreset = out, out, s.state.preset
          dims = { w = out:getWidth(), h = out:getHeight() }
        else
          ShaderFX.recordError(s.entry and s.entry.name,
            ("%s chain failed, preset deactivated: %s"):format(slotName,
              tostring(okChain and "no output" or out)))
          s.state, s.entry = nil, nil
        end
      end
    end
  else
    local msg = tostring(frameSource)
    if msg ~= lastCropError then
      lastCropError = msg
      ShaderFX.recordError("crop", msg)
    end
  end

  love.graphics.pop()
  if clipX then love.graphics.setScissor(clipX, clipY, clipW, clipH) end
  love.graphics.setColor(1, 1, 1, 1)
  if masked then
    if not chainOut then
      love.graphics.setBlendMode("alpha")
      love.graphics.draw(canvas, 0, 0)
    end
  else
    love.graphics.setBlendMode("replace")
    love.graphics.draw(canvas, 0, 0)
  end
  if chainOut then
    -- A chain's final pass need not land on the viewport size (most presets end
    -- at scale_type="source"), so stretch, using that pass's own filter.
    local cw, ch = chainOut:getWidth(), chainOut:getHeight()
    local lastPass = chainPreset.passes[chainPreset.pass_count]
    local mode = (lastPass.filter == "linear") and "linear" or "nearest"
    chainOut:setFilter(mode, mode)
    love.graphics.setColor(1, 1, 1, 1)
    love.graphics.setBlendMode("alpha")
    local dx, dy, dw, dh = uRect.x, uRect.y, uRect.w, uRect.h
    local maskRect = { 0, 0, 1, 1 }
    if geo then
      local gx, gy = rect.x + geo.x0, rect.y + geo.y0
      local gw, gh = geo.cols * geo.scale, geo.rows * geo.scale
      dx, dy, dw, dh = gx / dpiX, gy / dpiY, gw / dpiX, gh / dpiY
      local mw, mh = canvas:getPixelWidth(), canvas:getPixelHeight()
      maskRect = { gx / mw, gy / mh, gw / mw, gh / mh }
      if not clipX then
        -- Scissors use window coordinates even for a translated DS screen.
        local x, y = uRect.x, uRect.y
        local w, h = math.ceil(rect.w / dpiX), math.ceil(rect.h / dpiY)
        if love.graphics.transformPoint then
          local right, bottom = love.graphics.transformPoint(x + w, y + h)
          x, y = love.graphics.transformPoint(x, y)
          w, h = right - x, bottom - y
        end
        love.graphics.setScissor(x, y, w, h)
      end
    end
    if masked then
      love.graphics.setShader(masked)
      masked:send("mask", canvas)
      pcall(masked.send, masked, "maskRect", maskRect)
    end
    love.graphics.draw(chainOut, dx, dy, 0, dw / cw, dh / ch)
    if masked then love.graphics.setShader() end
    if geo and not clipX then love.graphics.setScissor() end
  end
  love.graphics.setBlendMode("alpha")
  -- Test seam; set only after the real chain ran.
  ShaderFX._lastAccelPacked = {
    main = slots.main.state and slots.main.state.lastAccelPacked,
    secondary = slots.secondary.state and slots.secondary.state.lastAccelPacked,
  }
end

-- Wrapper so the profiler push/pop pairs across renderImpl's early returns.
local function popShaderFX(...)
  FrameProfiler.pop("shaderfx")
  return ...
end

function ShaderFX.render(...)
  FrameProfiler.push("shaderfx")
  return popShaderFX(renderImpl(...))
end

return ShaderFX
