-- Background worker for the self-update flow (driven by src/update/Check.lua).
--
-- Runs on a love.thread so no curl call, sha256 pass or archive probe ever
-- touches the render thread.  Talks over two channels:
--   "update_check_cmd"   in:  { cmd = "check" | "download" |
--                                "download_full" | "quit" }
--   "update_check_state" out: { status, latest, progress, error }
--
-- Transport is HostShell: curl via io.popen on desktop, the JNI
-- love.system.httpDownload bridge on Android (same path the mod catalog
-- already uses).  A missing transport, an HTTP error, or a hung download
-- degrades to "error"/"needs_full" rather than blocking or crashing the game.
--
-- Fresh love threads do not carry the "src.*" package searcher, so sibling
-- modules are pulled in with love.filesystem.load exactly like
-- src/core/chip_worker.lua does.  Semver and Boot are authored in parallel; we
-- load them defensively, using a local semver fallback and requiring a full
-- package when payload compatibility cannot be established.

require("love.thread")
require("love.filesystem")
require("love.data")
require("love.timer")
require("love.system")

local function loadModule(path)
  local ok, chunk = pcall(love.filesystem.load, path)
  if not ok or type(chunk) ~= "function" then return nil end
  local ok2, mod = pcall(chunk)
  if not ok2 then return nil end
  return mod
end

local Json    = loadModule("src/link/Json.lua")
local Check   = loadModule("src/update/Check.lua")
local Version = loadModule("src/core/Version.lua")
local Semver  = loadModule("src/update/Semver.lua")
local WinApi  = loadModule("src/core/WinApi.lua")
if WinApi then package.loaded["src.core.WinApi"] = WinApi end
local HostShell = loadModule("src/core/HostShell.lua")
-- Boot's top-level require("src.update.Semver") cannot resolve in this thread
-- (no src.* searcher), which would leave Boot nil and the minShell gate
-- unavailable. Seed the loaded table first so it resolves.
if Semver then package.loaded["src.update.Semver"] = Semver end
local Boot    = loadModule("src/update/Boot.lua")

local cmdCh   = love.thread.getChannel("update_check_cmd")
local stateCh = love.thread.getChannel("update_check_state")

-- The release chosen by the last check. Declare this before post() so status
-- messages consistently preserve its release notes instead of accidentally
-- reading a global named `pending`.
local pending = nil
local fullRequired = false -- did the last check end in needs_full?
local installedShell = nil -- the installed package's shell, from Check's target

local function post(t)
  if pending and type(t) == "table" and t.notes == nil then
    t.notes = pending.notes
  end
  stateCh:push(t)
end

local osName    = (love.system and love.system.getOS and love.system.getOS()) or ""
local isWindows = osName == "Windows"
local saveDir   = love.filesystem.getSaveDirectory()

local API_URL = "https://api.github.com/repos/bryanthaboi/gen1recomp/releases/latest"

-- ---------------------------------------------------------------------------
-- shell / fetch
-- ---------------------------------------------------------------------------

local UA = "gen1recomp-updater"
local GH_ACCEPT = "application/vnd.github+json"

local function shq(s)
  s = tostring(s)
  if isWindows then
    return '"' .. s:gsub('"', '') .. '"'
  end
  return "'" .. s:gsub("'", "'\\''") .. "'"
end

-- Small text resources (release JSON, sums file) through HostShell so Android
-- hits the JNI bridge instead of a curl binary that is never on the device.
local function fetchText(url, accept)
  if not HostShell then return nil end
  local body = HostShell.httpGet(url, UA, accept)
  if type(body) ~= "string" or body == "" then return nil end
  return body
end

local function canFetch()
  return HostShell and HostShell.canFetch()
end

-- ---------------------------------------------------------------------------
-- version compare (Semver per contract item 5, with a local fallback)
-- ---------------------------------------------------------------------------

local function parseTriple(s)
  s = (tostring(s):gsub("^[vV]", ""))
  local a, b, c = s:match("^(%d+)%.(%d+)%.(%d+)")
  if not a then return nil end
  return { tonumber(a), tonumber(b), tonumber(c) }
end

-- -1 | 0 | 1 for a<b | a==b | a>b
local function compareVersions(a, b)
  if Semver and Semver.compare then
    local ok, r = pcall(Semver.compare, a, b)
    if ok and r ~= nil then return r end
  end
  local pa, pb = parseTriple(a), parseTriple(b)
  if not pa or not pb then return 0 end
  for i = 1, 3 do
    if pa[i] ~= pb[i] then return pa[i] < pb[i] and -1 or 1 end
  end
  return 0
end

-- ---------------------------------------------------------------------------
-- verification and the shell gate
-- ---------------------------------------------------------------------------

local function sha256hex(data)
  local digest = love.data.hash("sha256", data)
  if type(digest) == "userdata" and digest.getString then
    digest = digest:getString()
  end
  return love.data.encode("string", "hex", digest)
end

-- Confirm the save-dir file `rel` hashes to the sum listed for `payloadName`.
local function verifyPayload(rel, payloadName, sumsText)
  local want = Check.parseSums(sumsText, payloadName)
  if not want then return false, "no checksum for " .. payloadName end
  local data = love.filesystem.read(rel)
  if not data then return false, "cannot read downloaded payload" end
  if sha256hex(data):lower() ~= want:lower() then
    return false, "checksum mismatch"
  end
  return true
end

local function verifyFullPackage(rel, assetName, sumsText)
  return verifyPayload(rel, assetName, sumsText)
end

-- Only offer a restart after this shell has successfully probed the payload.
-- An unavailable or failed probe requires the full native package instead.
local function gatePasses(rel)
  if not (Boot and type(Boot.probePayload) == "function") then
    return false, "payload_probe_unavailable"
  end
  local ok, info = pcall(Boot.probePayload, rel)
  if not ok or type(info) ~= "table" then return false, "payload_probe_failed" end
  -- This thread reads the mounted payload's Version.lua, so the installed
  -- package's shell has to come from the main thread.
  local shell = installedShell or (Version and Version.shell) or 1
  local payloadHost = (Version and Version.payloadHost) or "love"
  if info.payloadHost and info.payloadHost ~= payloadHost then return false, "payload_host" end
  if info.minShell and info.minShell > shell then return false, "min_shell" end
  if Boot.canHost and not Boot.canHost(info, shell, payloadHost) then return false, "shell_gate" end
  return true
end

local function postFullRequirement(rel, reason)
  fullRequired = true
  post({ status = "needs_full", latest = rel and rel.version, reason = reason,
    full = rel and rel.full and { name = rel.fullName, url = rel.full.url, size = rel.full.size } or nil })
end

-- ---------------------------------------------------------------------------
-- check
-- ---------------------------------------------------------------------------

local function doCheck(target)
  fullRequired = false
  installedShell = type(target) == "table" and tonumber(target.shell) or nil
  post({ status = "checking" })

  if not canFetch() then
    -- No curl and no JNI bridge: the chip becomes "Open releases" so a tap
    -- still does something instead of retrying a check that cannot succeed.
    post({ status = "needs_full" })
    return
  end

  local body = fetchText(API_URL, GH_ACCEPT)
  if not body then
    post({ status = "error", error = "release check failed" })
    return
  end

  local rel, perr = Check.parseRelease(body, Json, target)
  if not rel then
    post({ status = "error", error = perr or "bad release json" })
    return
  end
  pending = rel

  -- Unstamped dev build: the working tree always looks "newer", so never
  -- pester the developer with an update (contract item, Check design).
  local currentEngine = (Version and Version.engine) or "0.0.0-dev"
  if currentEngine:match("^0%.0%.0%-dev") then
    post({ status = "uptodate", latest = rel.version })
    return
  end

  if Check.androidNeedsInstallerBootstrap(osName,
      type(love.system.installApk) == "function") then
    postFullRequirement(rel, "native_installer_missing")
    return
  end

  if compareVersions(rel.version, currentEngine) <= 0 then
    -- We are now running a native shell at least as new as GitHub's latest
    -- release, so a former minShell/payloadHost prompt no longer applies.
    post({ status = "uptodate", latest = rel.version, clearFull = true })
    return
  end

  -- A newer release, but without the .love payload or its sums we cannot do an
  -- in-place update: send the user to the full installers.
  if not (rel.payload and rel.payload.url and rel.sums and rel.sums.url) then
    postFullRequirement(rel, "payload_missing")
    return
  end

  -- Already downloaded on a previous run?  Verify and gate it rather than
  -- pulling the bytes again.
  local finalRel = "updates/" .. rel.payloadName
  if Boot and Boot.isBad and Boot.isBad(rel.payloadName) then
    if love.filesystem.getInfo(finalRel) and not love.filesystem.remove(finalRel) then
      postFullRequirement(rel, "payload_failed")
      return
    end
    love.filesystem.remove(finalRel .. ".bad")
  end
  if love.filesystem.getInfo(finalRel) then
    local sums = fetchText(rel.sums.url)
    if sums == nil or verifyPayload(finalRel, rel.payloadName, sums) then
      local allowed, reason = gatePasses(finalRel)
      if allowed == false then
        -- Like Boot.select, leave another app's cached update in the shared profile.
        if reason ~= "payload_host" then love.filesystem.remove(finalRel) end
        postFullRequirement(rel, reason)
        return
      end
      post({ status = "ready", latest = rel.version })
      return
    end
    -- stale / corrupt: drop it and offer a fresh download
    love.filesystem.remove(finalRel)
  end

  post({ status = "available", latest = rel.version })
end

-- ---------------------------------------------------------------------------
-- download
-- ---------------------------------------------------------------------------

-- Launch curl in the background writing `partAbs`, touching `doneAbs` when it
-- exits.  Returns without waiting so the caller can poll the growing file for
-- progress.  We deliberately do not capture curl's exit code: an incomplete or
-- failed transfer simply fails the checksum below, which is the real gate.
local function launchDownload(url, partAbs, doneAbs, batRel)
  if isWindows then
    local batName = batRel:match("[^/]+$")
    local partName = partAbs:match("[^/\\]+$")
    local doneName = doneAbs:match("[^/\\]+$")
    love.filesystem.write(batRel,
      "@echo off\r\n"
      .. "cd /d \"%~dp0\"\r\n"
      .. "curl -fsSL --connect-timeout 15 --max-time 900 -o \""
      .. partName .. "\" \"" .. url:gsub("%%", "%%%%") .. "\"\r\n"
      .. "type nul > \"" .. doneName .. "\"\r\n")
    local updatesDir = (saveDir .. "/updates"):gsub("/", "\\")
    local comspec = os.getenv("ComSpec")
    if type(comspec) ~= "string" or comspec == "" or comspec:find("[\128-\255]") then
      comspec = (os.getenv("SystemRoot") or "C:\\Windows") .. "\\System32\\cmd.exe"
    end
    if not (WinApi and WinApi.spawn(comspec, { "/d", "/c", batName }, {
      cwd = updatesDir,
      flags = WinApi.CREATE_NO_WINDOW + WinApi.CREATE_NEW_PROCESS_GROUP,
    })) then
      os.execute('start "" /b ' .. shq(saveDir .. "/" .. batRel))
    end
  else
    -- ( ... ) & backgrounds the whole group so os.execute returns at once.
    -- Use the same dual-env curl resolution as HostShell.http*: bundled
    -- AppDir/Flatpak curl keeps APPDIR libs; host curl scrubs them.
    local curlPath, curlKind = HostShell.resolveCurl()
    os.execute("( " .. HostShell.curlEnvPrefix(curlKind)
      .. HostShell.quote(curlPath)
      .. " -fsSL --connect-timeout 15 --max-time 900 -o "
      .. shq(partAbs) .. " " .. shq(url)
      .. " ; touch " .. shq(doneAbs) .. " ) >/dev/null 2>&1 &")
  end
end

-- A quit leaves its detached curl running, so every attempt gets its own file
-- names: a leftover one can then neither write into nor finish a new download.
local attempts = 0
local function attemptToken()
  attempts = attempts + 1
  return string.format("%x-%x-%d", os.time(),
    math.floor(os.clock() * 1e6) % 0x1000000, attempts)
end

-- Remove what abandoned attempts left behind.  curl gives up after 900s, so a
-- file untouched for longer than that has no writer.
local STALE_SECONDS = 1200
local function sweepStaleTransfers()
  local fs = love.filesystem
  if not (fs.getDirectoryItems and fs.getInfo("updates")) then return end
  for _, name in ipairs(fs.getDirectoryItems("updates")) do
    if (name:match("^gen1recomp") and (name:match("%.part$") or name:match("%.done$")))
        or name:match("^dl.*%.bat$") then
      local rel = "updates/" .. name
      local info = fs.getInfo(rel)
      if info and info.modtime and os.time() - info.modtime > STALE_SECONDS then
        fs.remove(rel)
      end
    end
  end
end

-- A queued quit means the window already closed or the game is being left.  It
-- stays on the channel for the command loop.
local function quitting()
  local peeked = cmdCh:peek()
  return type(peeked) == "table" and peeked.cmd == "quit"
end

-- Fetch url into a fresh file under updates/.  Returns "done", "failed" or
-- "quit", plus the save-relative path of the file when there is one to verify.
local function transfer(url, name, size, onProgress)
  love.filesystem.createDirectory("updates")
  local token   = attemptToken()
  local partRel = "updates/" .. name .. "." .. token .. ".part"
  local doneRel = "updates/" .. name .. "." .. token .. ".done"
  local batRel  = "updates/dl-" .. token .. ".bat"
  local partAbs = saveDir .. "/" .. partRel

  if quitting() then return "quit" end
  if not (HostShell and HostShell.haveCurl()) then
    -- Android JNI bridge: blocking write, same as fetch_worker.  Progress
    -- cannot be sampled from inside httpDownload, and neither can a quit
    -- (Check.blocksExit keeps the main thread from waiting on it).
    local ok = HostShell and HostShell.httpDownload(url, partAbs, UA, nil, 900)
    if ok and not quitting() then return "done", partRel end
    love.filesystem.remove(partRel)
    return ok and "quit" or "failed"
  end

  launchDownload(url, partAbs, saveDir .. "/" .. doneRel, batRel)

  -- poll the .part size for progress until curl drops the done-marker; a
  -- stalled or run-away transfer gives up
  local outcome = "failed"
  local waited, lastSize, lastChange = 0, -1, 0
  while true do
    -- Bail on a quit so the join in Check.shutdown does not hold the dead
    -- window's process (and, on Windows, its folder) open for up to the whole
    -- transfer (#727).  The detached curl times out on its own.
    if quitting() then outcome = "quit" break end
    if love.filesystem.getInfo(doneRel) then outcome = "done" break end
    local pinfo = love.filesystem.getInfo(partRel)
    local cur = (pinfo and pinfo.size) or 0
    local p
    if size > 0 then p = math.min(cur / size, 0.999) end -- 1.0 is reserved for "ready"
    onProgress(p)
    if cur ~= lastSize then lastSize, lastChange = cur, waited end
    if waited - lastChange > 60 then break end -- 60s with no growth: give up
    if waited > 960 then break end             -- absolute ceiling
    love.timer.sleep(0.25)
    waited = waited + 0.25
  end
  if outcome == "done" then
    love.filesystem.remove(doneRel)
    love.filesystem.remove(batRel)
    if love.filesystem.getInfo(partRel) then return "done", partRel end
    return "failed" -- curl -f writes nothing on an HTTP error
  end
  love.filesystem.remove(partRel)
  return outcome
end

local function doDownload()
  if not (pending and pending.payload and pending.payload.url) then
    post({ status = "error", error = "nothing to download" })
    return
  end
  local rel = pending
  local function progress(p)
    post({ status = "downloading", latest = rel.version, progress = p })
  end
  progress(0)
  sweepStaleTransfers()

  local finalRel = "updates/" .. rel.payloadName
  local outcome, partRel = transfer(rel.payload.url, rel.payloadName,
    rel.payload.size or 0, progress)
  if outcome == "quit" then return end
  if outcome ~= "done" then
    post({ status = "error", error = "download failed" })
    return
  end
  progress(0.999)

  local sums = fetchText(rel.sums and rel.sums.url or "")
  if not sums then
    love.filesystem.remove(partRel)
    post({ status = "error", error = "checksum fetch failed" })
    return
  end

  local ok, verr = verifyPayload(partRel, rel.payloadName, sums)
  if not ok then
    love.filesystem.remove(partRel)
    post({ status = "error", error = verr or "verification failed" })
    return
  end

  local allowed, reason = gatePasses(partRel)
  if allowed == false then
    love.filesystem.remove(partRel)
    postFullRequirement(rel, reason)
    return
  end

  -- finalize: rename the verified .part to its real name (fall back to a
  -- love.filesystem copy if os.rename is unavailable on this platform)
  if not os.rename(saveDir .. "/" .. partRel, saveDir .. "/" .. finalRel) then
    local data = love.filesystem.read(partRel)
    if not data then
      post({ status = "error", error = "finalize failed" })
      return
    end
    love.filesystem.write(finalRel, data)
    love.filesystem.remove(partRel)
  end

  post({ status = "ready", latest = rel.version })
end

-- Full native-package download. At present Android consumes the verified file
-- through its Package Installer bridge. Other platforms retain the same
-- release metadata and fall back to their platform-specific external update
-- channel rather than attempting to overwrite a running executable.
local function doDownloadFull(target)
  -- The notice can come from the saved record after a check that failed
  -- offline; look the release up now, and stop if it no longer needs this.
  if not pending then
    doCheck(target)
    if not (pending and fullRequired) then return end
  end
  if not (pending.full and pending.full.url and pending.fullName
      and pending.sums and pending.sums.url) then
    post({ status = "error", error = "full package is unavailable" })
    return
  end

  local rel = pending
  local asset = rel.full
  local name = rel.fullName
  local finalRel = "updates/" .. name
  local finalAbs = saveDir .. "/" .. finalRel
  local function progress(p)
    post({ status = "full_downloading", latest = rel.version, progress = p,
      reason = "full_package_required", full = { name = name, url = asset.url, size = asset.size } })
  end
  love.filesystem.remove(finalRel)
  progress(0)
  sweepStaleTransfers()

  local outcome, partRel = transfer(asset.url, name, asset.size or 0, progress)
  if outcome == "quit" then return end
  if outcome ~= "done" then
    postFullRequirement(rel, "full_download_failed")
    return
  end

  local sums = fetchText(rel.sums.url)
  if not sums then
    love.filesystem.remove(partRel)
    postFullRequirement(rel, "full_checksum_fetch_failed")
    return
  end
  local valid, err = verifyFullPackage(partRel, name, sums)
  if not valid then
    love.filesystem.remove(partRel)
    post({ status = "error", error = err or "full package verification failed" })
    return
  end
  if not os.rename(saveDir .. "/" .. partRel, finalAbs) then
    local data = love.filesystem.read(partRel)
    if not data then
      post({ status = "error", error = "full package finalize failed" })
      return
    end
    love.filesystem.write(finalRel, data)
    love.filesystem.remove(partRel)
  end
  post({ status = "full_ready", latest = rel.version, reason = "full_package_required",
    full = { name = name, url = asset.url, size = asset.size, path = finalAbs } })
end

-- ---------------------------------------------------------------------------
-- command loop
-- ---------------------------------------------------------------------------

while true do
  local cmd = cmdCh:demand() -- blocks until the main thread pushes work
  if type(cmd) == "table" then
    if cmd.cmd == "quit" then
      break
    elseif cmd.cmd == "check" then
      pcall(sweepStaleTransfers)
      local ok, err = pcall(doCheck, cmd.target)
      if not ok then post({ status = "error", error = tostring(err) }) end
    elseif cmd.cmd == "download" then
      local ok, err = pcall(doDownload)
      if not ok then post({ status = "error", error = tostring(err) }) end
    elseif cmd.cmd == "download_full" then
      local ok, err = pcall(doDownloadFull, cmd.target)
      if not ok then post({ status = "error", error = tostring(err) }) end
    end
  end
end
