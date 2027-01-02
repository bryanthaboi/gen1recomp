-- GitHub release helpers for mod auto-update / other-versions.
-- Pure parsing is love-free; fetch/download use HostShell + curl when available.
-- Release lists are cached in mod_update_cache.lua for CACHE_TTL seconds
-- (default 6 hours). The launcher owns UI and install.

local ModUpdate = {}

ModUpdate.CACHE_TTL = 6 * 60 * 60  -- six hours

local Strings = require("src.core.Strings")

local function stripV(tag)
  return (tostring(tag):gsub("^[vV]", ""))
end

-- The version a tag names.  "v1.0.0-beta.2" stays whole: cut to "1.0.0" it
-- outranks the very beta that is installed, so the row offers an "update" that
-- never goes away.  So does "0.3.5.57", which semver cannot read but
-- isNewer below can.  Anything stranger falls back to its first three parts.
local function versionOf(tag)
  local full = stripV(tag):gsub("%+.*$", "")
  local triple = full:match("^%d+%.%d+%.%d+")
  if not triple then return nil end
  if full:match("^%d[%d%.]*%d$") or require("src.mods.Semver").parse(full) then
    return full
  end
  return triple
end

-- Prefer "<id>-<version>.zip", then "<id>-*.zip", then any "<id>*.zip", then
-- the first .zip.
-- Takes GitHub's asset rows or the { name, url, size } rows the cache keeps.
function ModUpdate.pickZipAsset(assets, modId, version)
  if type(assets) ~= "table" then return nil end
  local prefer, preferCore = nil, nil
  if modId and version then
    version = tostring(version)
    prefer = tostring(modId) .. "-" .. version .. ".zip"
    preferCore = tostring(modId) .. "-"
      .. (version:match("^%d+%.%d+%.%d+") or version) .. ".zip"
  end
  local idPrefix, ownZip, idPrefixZip, anyZip = nil, nil, nil, nil
  if modId then idPrefix = tostring(modId):lower() end
  for _, a in ipairs(assets) do
    if type(a) == "table" and type(a.name) == "string" then
      local name = a.name
      if name:lower():match("%.zip$") then
        local row = {
          name = name,
          url = a.browser_download_url or a.url,
          size = tonumber(a.size),
        }
        if prefer and (name == prefer or name == preferCore) then return row end
        if idPrefix and name:lower():find(idPrefix, 1, true) == 1 then
          -- "mod_online-1.0.zip" starts with "mod" but is not mod's
          if not ownZip and name:sub(#idPrefix + 1):match("^[%-%.]") then
            ownZip = row
          end
          idPrefixZip = idPrefixZip or row
        end
        if not anyZip then anyZip = row end
      end
    end
  end
  return ownZip or idPrefixZip or anyZip
end

-- Every .zip a release carries, kept only when there is a choice to make: one
-- repo can publish several mods, and which zip is right depends on the mod
-- asking, not on the mod whose check happened to fill the cache.
local function zipChoices(assets)
  if type(assets) ~= "table" then return nil end
  local out = {}
  for _, a in ipairs(assets) do
    if type(a) == "table" and type(a.name) == "string"
        and a.name:lower():match("%.zip$") then
      out[#out + 1] = { name = a.name, url = a.browser_download_url or a.url,
                        size = tonumber(a.size) }
    end
  end
  return #out > 1 and out or nil
end

-- Point a cached release list at `modId`'s own zips, and re-read each version
-- from its tag: an older build cached them cut short.
local function zipsFor(releases, modId)
  for _, rel in ipairs(releases or {}) do
    if type(rel) == "table" then
      if type(rel.tag) == "string" then
        rel.version = versionOf(rel.tag) or rel.version
      end
      if type(rel.zips) == "table" then
        rel.zip = ModUpdate.pickZipAsset(rel.zips, modId, rel.version) or rel.zip
      end
    end
  end
  return releases
end

-- Byte-length cut that never lands mid UTF-8 codepoint.
local function utf8Cut(s, maxBytes)
  if type(s) ~= "string" or maxBytes <= 0 then return "" end
  if #s <= maxBytes then return s end
  s = s:sub(1, maxBytes)
  -- Drop trailing continuation bytes (10xxxxxx).
  while #s > 0 do
    local b = s:byte(#s)
    if b < 0x80 or b >= 0xC0 then break end
    s = s:sub(1, #s - 1)
  end
  -- Drop a lead byte whose continuation was truncated away.
  if #s > 0 then
    local b = s:byte(#s)
    if b >= 0xC0 then
      s = s:sub(1, #s - 1)
    end
  end
  return s
end

-- Strip common markdown / HTML noise for the launcher changelog preview.
function ModUpdate.cleanBody(text, maxChars)
  if type(text) ~= "string" or text == "" then return "" end
  local s = text
  s = s:gsub("\r\n", "\n"):gsub("\r", "\n")
  s = s:gsub("<!%-%-.-%-%->", "")
  s = s:gsub("<[^>]+>", "")
  s = s:gsub("%[%!%[[^%]]*%]%([^%)]*%)%]", "") -- images ![alt](url)
  s = s:gsub("%[([^%]]+)%]%([^%)]+%)", "%1")   -- links [text](url) -> text
  s = s:gsub("```[^\n]*\n(.-)```", "%1")
  s = s:gsub("`([^`]+)`", "%1")
  s = s:gsub("^#+%s*", "", 1)
  s = s:gsub("\n#+%s*", "\n")
  s = s:gsub("%*%*([^*]+)%*%*", "%1")
  s = s:gsub("%*([^*]+)%*", "%1")
  s = s:gsub("__([^_]+)__", "%1")
  s = s:gsub("_([^_]+)_", "%1")
  s = s:gsub("^\n+", ""):gsub("\n+$", "")
  s = s:gsub("\n\n\n+", "\n\n")
  maxChars = tonumber(maxChars) or 0
  if maxChars > 0 and #s > maxChars then
    -- ASCII "..." (not U+2026) so later pixel ellipsize stays byte-safe.
    s = utf8Cut(s, maxChars):gsub("%s+%S*$", "") .. "..."
  end
  return s
end

-- One-line preview for tight UI rows: cleaned, newlines collapsed, ellipsized.
function ModUpdate.previewLine(text, maxChars)
  local s = ModUpdate.cleanBody(text, 0)
  if s == "" then return "" end
  s = s:gsub("\n+", " "):gsub("%s+", " ")
  s = s:match("^%s*(.-)%s*$") or s
  maxChars = tonumber(maxChars) or 80
  if #s > maxChars then
    s = utf8Cut(s, maxChars):gsub("%s+%S*$", "") .. "..."
  end
  return s
end

-- Decode one GitHub release object into { version, tag, zip, prerelease,
-- name, body, downloads }. `downloads` is the sum of every asset's
-- download_count, GitHub's own measure of a release's downloads.
function ModUpdate.parseRelease(doc, modId)
  if type(doc) ~= "table" or not doc.tag_name then
    return nil, "no tag_name in release"
  end
  local version = versionOf(doc.tag_name)
  if not version then
    return nil, "release tag is not semver-like: " .. tostring(doc.tag_name)
  end
  local zip = ModUpdate.pickZipAsset(doc.assets, modId, version)
  local body = type(doc.body) == "string" and doc.body or ""
  local downloads = 0
  if type(doc.assets) == "table" then
    for _, a in ipairs(doc.assets) do
      local d = type(a) == "table" and tonumber(a.download_count)
      if d and d > 0 then downloads = downloads + d end
    end
  end
  return {
    version = version,
    tag = tostring(doc.tag_name),
    zip = zip,
    zips = zipChoices(doc.assets),
    prerelease = doc.prerelease == true,
    name = type(doc.name) == "string" and doc.name or version,
    body = body,
    downloads = downloads,
    published = (doc.published_at or doc.created_at or ""):match("^(%d+%-%d+%-%d+)"),
  }
end

-- Decode a releases array (GET /repos/.../releases) into a sorted list
-- (newest first). Releases without a .zip asset are dropped. Never throws.
function ModUpdate.parseReleases(jsonText, modId, Json)
  Json = Json or require("src.link.Json")
  local notJson = Json.describeUnexpected(jsonText)
  if notJson then return nil, notJson end
  local ok, result, err = pcall(function()
    local doc, decodeErr = Json.decode(jsonText)
    if type(doc) ~= "table" then
      return nil, decodeErr or "releases json is not an array"
    end
    if type(doc.message) == "string" and not doc.tag_name and not doc[1] then
      return nil, "GitHub: " .. doc.message
    end
    if doc.tag_name then
      local one, oneErr = ModUpdate.parseRelease(doc, modId)
      if not one then return nil, oneErr end
      if not one.zip then return nil, "latest release has no .zip asset" end
      return { one }
    end
    local out = {}
    for _, entry in ipairs(doc) do
      local rel = ModUpdate.parseRelease(entry, modId)
      if rel and rel.zip then out[#out + 1] = rel end
    end
    return out
  end)
  if not ok then return nil, "could not parse releases: " .. tostring(result) end
  return result, err
end

function ModUpdate.apiReleasesUrl(repo)
  return "https://api.github.com/repos/" .. repo .. "/releases?per_page=100"
end

function ModUpdate.apiLatestUrl(repo)
  return "https://api.github.com/repos/" .. repo .. "/releases/latest"
end

ModUpdate.versionOf = versionOf

-- A manifest's version is free-form and Semver reads three numbers at most, so
-- "0.4.0.0" could not be compared and always read as up to date.  Where semver
-- cannot judge, the leading numbers do.
local function numericParts(version)
  local out = {}
  for part in (stripV(version):match("^%s*(%d[%d%.]*)") or ""):gmatch("%d+") do
    out[#out + 1] = tonumber(part)
  end
  return out
end

function ModUpdate.isNewer(installed, candidate)
  if type(installed) ~= "string" or type(candidate) ~= "string" then
    return false
  end
  local order = require("src.mods.Semver").compare(candidate, installed)
  if order then return order > 0 end
  local a, b = numericParts(installed), numericParts(candidate)
  if #a == 0 or #b == 0 then return false end
  for i = 1, math.max(#a, #b) do
    local x, y = a[i] or 0, b[i] or 0
    if x ~= y then return y > x end
  end
  return false
end

-- Newest non-prerelease, else newest overall.
function ModUpdate.pickBest(releases)
  if type(releases) ~= "table" or #releases == 0 then return nil end
  for _, rel in ipairs(releases) do
    if not rel.prerelease then return rel end
  end
  return releases[1]
end

-- Sum of per-release download counts.  Returns nil when no release carries
-- the field (a cache entry written before downloads existed), else
-- { total = <sum>, releases = <release count> } so a caller can tell a
-- real "0 downloads" apart from "no data yet".
function ModUpdate.totalDownloads(releases)
  if type(releases) ~= "table" or #releases == 0 then return nil end
  local total, hasData = 0, false
  for _, rel in ipairs(releases) do
    local d = type(rel) == "table" and tonumber(rel.downloads)
    if d then
      hasData = true
      total = total + d
    end
  end
  if not hasData then return nil end
  return { total = total, releases = #releases }
end

-- First and latest release dates ("YYYY-MM-DD", ISO strings compare in
-- calendar order).  Returns nil when no release carries a date -- same
-- "no data yet" rule as totalDownloads.
function ModUpdate.releaseDates(releases)
  if type(releases) ~= "table" or #releases == 0 then return nil end
  local first, latest, has = nil, nil, false
  for _, rel in ipairs(releases) do
    local p = type(rel) == "table" and rel.published
    if type(p) == "string" and p ~= "" then
      has = true
      if not first or p < first then first = p end
      if not latest or p > latest then latest = p end
    end
  end
  if not has then return nil end
  return { first = first, latest = latest }
end

-- One resolver over a release list: { total, first, latest } or nil when
-- the list carries neither counts nor dates.  The FIND MODS rows use this
-- on the repo's fetched releases, the same source the MODS tab trusts.
function ModUpdate.statsForReleases(releases)
  local dl = ModUpdate.totalDownloads(releases)
  local d = ModUpdate.releaseDates(releases)
  if not dl and not d then return nil end
  return {
    total = dl and dl.total or nil,
    first = d and d.first or nil,
    latest = d and d.latest or nil,
  }
end

-- Thousands-separated count for the launcher ("12,345"), plain for small
-- numbers.  Never throws; garbage in, "0" out.
function ModUpdate.formatCount(n)
  n = tonumber(n)
  if not n or n ~= n or n < 0 then return "0" end
  local s = tostring(math.floor(n))
  s = s:reverse():gsub("(%d%d%d)", "%1,"):reverse()
  return (s:gsub("^,", ""))
end

-- The one-line stats string both launcher panels show: "1,234 downloads
-- across all releases  -  Released 2024-05-31  -  Updated 2026-07-01".
-- Each part is optional; nil everywhere means nil, so a row with no data
-- shows no line rather than a wrong "0".
function ModUpdate.downloadsLine(total)
  if total == nil then return nil end
  return Strings("%s downloads across all releases",
    ModUpdate.formatCount(total))
end

ModUpdate.NO_COUNT = "?"

function ModUpdate.abbrevCount(n)
  n = tonumber(n)
  if not n or n ~= n or n < 0 then return ModUpdate.NO_COUNT end
  n = math.floor(n)
  if n < 1000 then return tostring(n) end
  local units, idx, value = { "k", "M", "B" }, 0, n
  repeat
    value = value / 1000
    idx = idx + 1
  until idx >= #units or math.floor(value * 10 + 0.5) / 10 < 1000
  local scaled = math.floor(value * 10 + 0.5) / 10
  local shown = (scaled % 1 == 0) and tostring(math.floor(scaled))
    or string.format("%.1f", scaled)
  return shown .. units[idx]
end

function ModUpdate.downloadsShort(total)
  return Strings("%s downloads", ModUpdate.abbrevCount(total))
end

function ModUpdate.trendingLine(recent, windowDays)
  if recent == nil then return nil end
  if not windowDays then
    return Strings("%s recently", ModUpdate.abbrevCount(recent))
  end
  return Strings("%s in the last %d days", ModUpdate.abbrevCount(recent),
    math.floor(windowDays))
end

function ModUpdate.datesLine(first, latest)
  if not (first or latest) then return nil end
  if not first then return Strings("Updated %s", latest) end
  if not latest then return Strings("Released %s", first) end
  return Strings("Released %s  -  Updated %s", first, latest)
end

function ModUpdate.statsLine(total, first, latest)
  local parts = {}
  parts[#parts + 1] = ModUpdate.downloadsLine(total)
  parts[#parts + 1] = ModUpdate.datesLine(first, latest)
  if #parts == 0 then return nil end
  return table.concat(parts, "  -  ")
end

-- ------- cache (mod_update_cache.lua beside options.lua)

ModUpdate.CACHE_FILE = "mod_update_cache.lua"

local cacheTrees = setmetatable({}, { __mode = "k" })
local migrated = setmetatable({}, { __mode = "k" })
local cacheDirty = false

local function deepCopy(v)
  if type(v) ~= "table" then return v end
  local out = {}
  for k, val in pairs(v) do out[k] = deepCopy(val) end
  return out
end

local function cacheFs()
  local SaveData = require("src.core.SaveData")
  if type(SaveData.persistenceFs) ~= "function" then return nil end
  return SaveData.persistenceFs()
end

local function readCacheFile(fs)
  if not (fs.getInfo and fs.getInfo(ModUpdate.CACHE_FILE)) then return {} end
  local body = fs.read(ModUpdate.CACHE_FILE)
  if type(body) ~= "string" then return {} end
  local ok, t = pcall(require("src.core.SaveSerializer").decode, body)
  return (ok and type(t) == "table") and t or {}
end

local function writeCacheTree(all)
  local fs = cacheFs()
  if not fs then return false end
  local ok = fs.write(ModUpdate.CACHE_FILE, require("src.core.SaveSerializer").encode(all))
  cacheTrees[fs] = ok and all or nil
  cacheDirty = false
  return ok and true or false
end

local function readRawOptions(fs)
  local name = require("src.core.SaveData").OPTIONS_FILENAME
  if type(name) ~= "string" or not (fs.getInfo and fs.getInfo(name)) then return nil end
  local body = fs.read(name)
  if type(body) ~= "string" then return nil end
  local ok, t = pcall(require("src.core.SaveSerializer").decode, body)
  return (ok and type(t) == "table") and t or nil
end

local function moveLegacy(fs, all)
  if migrated[fs] then return false end
  migrated[fs] = true
  local raw = readRawOptions(fs)
  local legacy = raw and raw.modUpdateCache
  if type(legacy) ~= "table" or next(legacy) == nil then return false end
  for repo, entry in pairs(legacy) do
    local have = all[repo]
    if type(entry) == "table" and (type(have) ~= "table"
        or (tonumber(entry.checkedAt) or 0) > (tonumber(have.checkedAt) or 0)) then
      all[repo] = entry
    end
  end
  writeCacheTree(all)
  return true
end

local function loadedTree(fs)
  local all = cacheTrees[fs]
  if not all then
    all = readCacheFile(fs)
    cacheTrees[fs] = all
  end
  return all
end

function ModUpdate._migrateLegacy()
  local fs = cacheFs()
  if not fs then return false end
  return moveLegacy(fs, loadedTree(fs))
end

local function stripLegacyOptions()
  pcall(function() require("src.mods.ModIndex")._migrateLegacy() end)
  local SaveData = require("src.core.SaveData")
  local ok, opts = pcall(SaveData.loadOptions)
  if not ok or type(opts) ~= "table" then return end
  opts.modIndexCache = nil
  opts.modUpdateCache = nil
  pcall(SaveData.saveOptions, opts)
end

local function cacheTree()
  local fs = cacheFs()
  if not fs then return nil end
  local all = loadedTree(fs)
  if moveLegacy(fs, all) then stripLegacyOptions() end
  return cacheTrees[fs] or all
end

function ModUpdate._resetCacheForTests()
  cacheTrees = setmetatable({}, { __mode = "k" })
  migrated = setmetatable({}, { __mode = "k" })
  cacheDirty = false
end

function ModUpdate.readCache(repo)
  if type(repo) ~= "string" or repo == "" then return nil end
  local ok, all = pcall(cacheTree)
  if not ok or type(all) ~= "table" then return nil end
  local entry = all[repo]
  if type(entry) ~= "table" or type(entry.checkedAt) ~= "number" then
    return nil
  end
  if type(entry.releases) ~= "table" then return nil end
  return deepCopy(entry)
end

-- When `repo` was last answered for, without readCache's copy of every release:
-- the automatic check asks this about a whole library in one frame.
function ModUpdate.checkedAt(repo)
  local ok, all = pcall(cacheTree)
  local entry = ok and type(all) == "table" and all[repo]
  return type(entry) == "table" and tonumber(entry.checkedAt) or nil
end

function ModUpdate.cacheFresh(entry, now, ttl)
  now = now or os.time()
  ttl = ttl or ModUpdate.CACHE_TTL
  return entry and type(entry.checkedAt) == "number"
    and (now - entry.checkedAt) < ttl
end

-- A cache entry written before download counts existed carries no
-- `downloads` on any release.  It is provably stale -- parseRelease always
-- sets the field now -- so treat it as expired: the next fetch rewrites
-- the entry in the current format, one refetch per repo, and the launcher's
-- download line stops hiding behind an old cache.
function ModUpdate.cacheUsable(cached)
  if type(cached) ~= "table" or type(cached.releases) ~= "table" then
    return false
  end
  if #cached.releases == 0 then return true end
  for _, rel in ipairs(cached.releases) do
    if tonumber(rel.downloads) then return true end
  end
  return false
end

-- `defer` updates the in-memory tree only; the caller owes a flushCache().
-- The file holds every repo's release notes and is rewritten whole, so a
-- batch of checks writes it once at the end instead of once per mod.
function ModUpdate.writeCache(repo, releases, defer)
  if type(repo) ~= "string" or repo == "" then return false end
  local ok, wrote = pcall(function()
    local all = cacheTree()
    if not all then return false end
    local best = ModUpdate.pickBest(releases)
    -- Persist a lean copy: enough to paint the UI and reinstall without
    -- re-fetching within the TTL.
    local lean = {}
    for i, rel in ipairs(releases or {}) do
      lean[i] = {
        version = rel.version,
        tag = rel.tag,
        name = rel.name,
        prerelease = rel.prerelease == true,
        body = type(rel.body) == "string" and rel.body or "",
        downloads = tonumber(rel.downloads) or 0,
        published = rel.published,
        zip = rel.zip and {
          name = rel.zip.name,
          url = rel.zip.url,
          size = rel.zip.size,
        } or nil,
        zips = deepCopy(rel.zips),
      }
    end
    all[repo] = {
      checkedAt = os.time(),
      latest = best and best.version or nil,
      releases = lean,
    }
    if defer then
      cacheDirty = true
      return true
    end
    return writeCacheTree(all)
  end)
  return ok and wrote == true
end

-- A repo that is gone takes its cached list with it.
local function forgetCache(repo)
  pcall(function()
    local all = cacheTree()
    if all and all[repo] then all[repo], cacheDirty = nil, true end
  end)
end

function ModUpdate.flushCache()
  if not cacheDirty then return true end
  local ok, wrote = pcall(function()
    local all = cacheTree()
    return all ~= nil and writeCacheTree(all)
  end)
  return ok and wrote == true
end

-- Status vs an installed version using a cache entry / release list.
-- Returns "available" | "current" | "unknown".
function ModUpdate.statusFor(installedVersion, releases)
  local best = ModUpdate.pickBest(releases)
  if not best then return "unknown", nil end
  if ModUpdate.isNewer(installedVersion, best.version) then
    return "available", best
  end
  return "current", best
end

-- GitHub answers an unauthenticated address 60 times an hour, and says so in
-- the body of the 403 (or a 429) that every later call gets.
function ModUpdate.isRateLimited(err)
  err = tostring(err or "")
  return err:find("HTTP 429", 1, true) ~= nil
    or err:lower():find("rate limit", 1, true) ~= nil
end

-- The repo itself is gone (or private).  Unlike every other failure this is an
-- answer: whatever an old cache lists can no longer be downloaded.
function ModUpdate.isGone(err)
  return tostring(err or ""):find("HTTP 404", 1, true) ~= nil
end

-- No answer came back at all: offline, or something blocks the way.  The phone
-- bridge has no reason to give and words it as a failed download.
function ModUpdate.isUnreachable(err)
  err = tostring(err or "")
  return err:find("^fetch failed") ~= nil or err:find("^download failed for") ~= nil
    or err:find("^empty response from") ~= nil
end

-- What a failed check should say to a player.  The second result is true when
-- the reason is GitHub's or the connection's, so that it holds for every mod.
function ModUpdate.describeFailure(err)
  if ModUpdate.isRateLimited(err) then
    return Strings("GitHub's hourly request limit is used up. Try again later."), true
  end
  if ModUpdate.isUnreachable(err) then
    return Strings("GitHub could not be reached. Check your connection and try again."), true
  end
  if ModUpdate.isGone(err) then
    return Strings("its GitHub repository was not found")
  end
  local code = tostring(err or ""):match("^HTTP (%d+)")
  if code then return Strings("GitHub answered with error %s", code) end
  return tostring(err or "release check failed")
end

-- ------- host I/O (HostShell's transport: curl, or the Android JNI bridge)

-- GitHub's API wants a User-Agent and answers the versioned Accept.
local function apiFetch(url)
  local HostShell = require("src.core.HostShell")
  return HostShell.httpGet(url, "gen1recomp-mod-updater",
    "application/vnd.github+json")
end

-- Still just the curl probe it always was.  "Can we fetch at all" is
-- HostShell.canFetch, which also knows about the Android bridge (#597); every
-- gate below asks that instead.
function ModUpdate.haveCurl()
  local HostShell = require("src.core.HostShell")
  return HostShell.haveCurl()
end

-- Fetch release list. opts.force bypasses the 6h cache.
-- Returns releases, err, meta where meta = { fromCache = bool }.
function ModUpdate.fetchReleases(repo, modId, opts)
  opts = opts or {}
  if type(repo) ~= "string" or repo == "" then
    return nil, "missing github repo"
  end
  if not opts.force then
    local cached = ModUpdate.readCache(repo)
    if ModUpdate.cacheFresh(cached) and ModUpdate.cacheUsable(cached) then
      return zipsFor(cached.releases, modId), nil, { fromCache = true }
    end
  end
  local HostShell = require("src.core.HostShell")
  if not HostShell.canFetch() then
    -- Stale cache is better than nothing when offline
    local cached = ModUpdate.readCache(repo)
    if cached and cached.releases then
      return zipsFor(cached.releases, modId), nil,
        { fromCache = true, stale = true }
    end
    return nil, "no network transport on this platform"
  end
  local body, curlErr = apiFetch(ModUpdate.apiReleasesUrl(repo))
  if not body then
    if ModUpdate.isGone(curlErr) then return nil, curlErr end
    local cached = ModUpdate.readCache(repo)
    if cached and cached.releases then
      return zipsFor(cached.releases, modId), nil,
        { fromCache = true, stale = true, err = curlErr }
    end
    return nil, curlErr
  end
  local list, parseErr = ModUpdate.parseReleases(body, modId)
  if not list then return nil, parseErr end
  ModUpdate.writeCache(repo, list)
  return list, nil, { fromCache = false }
end

-- ------- async siblings (the launcher's path; the sync functions above stay
-- for tests and non-UI callers)
--
-- Same cache and fallback rules as fetchReleases, driven one frame at a time
-- over src/net/Fetch.lua so a release check never stalls the render thread.
--     local h = ModUpdate.beginFetchReleases(repo, modId, { force = true })
--     local done, releases, err, meta = ModUpdate.pumpFetchReleases(h)
-- meta.stale marks a list that could not be refreshed, with meta.err saying
-- why.  Such a list can prove a newer release exists; it can never prove that
-- none does, so a caller must not turn it into "up to date".
-- opts: force (skip the 6h cache), cacheOnly (never touch the network),
-- deferWrite (see writeCache), maxSeconds (transfer ceiling).
function ModUpdate.beginFetchReleases(repo, modId, opts)
  opts = opts or {}
  local h = { repo = repo, modId = modId, opts = opts, stage = "start" }
  if type(repo) ~= "string" or repo == "" then
    h.stage, h.err = "done", "missing github repo"
  end
  return h
end

local function staleReleases(repo, modId, err)
  local cached = ModUpdate.readCache(repo)
  if cached and cached.releases then
    return zipsFor(cached.releases, modId), nil,
      { fromCache = true, stale = true, err = err }
  end
  return nil
end

-- Drop a check nobody will read.  The worker's transfer still runs out, but
-- its result has nowhere to land.
function ModUpdate.cancelFetchReleases(h)
  if not h or h.stage == "done" then return end
  if h.job then require("src.net.Fetch").release(h.job) end
  h.job, h.stage, h.err = nil, "done", "cancelled"
end

-- Returns done, releases, err, meta.
function ModUpdate.pumpFetchReleases(h)
  if not h then return true, nil, "no handle" end
  if h.stage == "done" then return true, h.releases, h.err, h.meta end
  local Fetch = require("src.net.Fetch")

  if h.stage == "start" then
    if not h.opts.force then
      local cached = ModUpdate.readCache(h.repo)
      if ModUpdate.cacheFresh(cached) and ModUpdate.cacheUsable(cached) then
        h.releases, h.meta = zipsFor(cached.releases, h.modId), { fromCache = true }
        h.stage = "done"
        return true, h.releases, nil, h.meta
      end
    end
    if h.opts.cacheOnly then
      h.stage = "done"
      h.releases, h.err, h.meta = staleReleases(h.repo, h.modId, h.opts.cacheOnly)
      if not h.releases then h.err = h.opts.cacheOnly end
      return true, h.releases, h.err, h.meta
    end
    h.job = Fetch.get(ModUpdate.apiReleasesUrl(h.repo), {
      userAgent = "gen1recomp-mod-updater",
      accept = "application/vnd.github+json",
      maxSeconds = h.opts.maxSeconds,
    })
    h.stage = "fetching"
    return false
  end

  local st = Fetch.poll(h.job)
  if st.status == "pending" then return false end
  Fetch.release(h.job)
  h.stage = "done"

  if st.status == "ok" and st.body then
    local list, parseErr = ModUpdate.parseReleases(st.body, h.modId)
    if list then
      ModUpdate.writeCache(h.repo, list, h.opts.deferWrite)
      h.releases, h.meta = list, { fromCache = false }
      return true, list, nil, h.meta
    end
    h.err = parseErr
    return true, nil, parseErr
  end

  -- Offline or a failed call: stale cache beats an empty list.
  local rel, meta, _
  if ModUpdate.isGone(st.err) then
    forgetCache(h.repo)
    if not h.opts.deferWrite then ModUpdate.flushCache() end
  else
    rel, _, meta = staleReleases(h.repo, h.modId,
      st.err or "release check failed")
  end
  if rel then
    h.releases, h.meta = rel, meta
    return true, rel, nil, meta
  end
  h.err = st.err or "release check failed"
  return true, nil, h.err
end

-- Async download of a mod zip into the save directory.  Returns a handle;
-- pump it for done, savePath, err.
-- Closing the window waits for a running transfer, so the usual ceiling is
-- short.  A big mod gets the time a 1 Mbit/s line needs, up to five minutes:
-- under the short one it could never be installed at all.
local function downloadSeconds(size)
  return math.floor(math.min(300, math.max(90, (tonumber(size) or 0) / 125000)))
end

function ModUpdate.beginDownloadZip(url, destName, size)
  local h = { stage = "done" }
  if type(url) ~= "string" or url == "" then
    h.err = "missing download url"
    return h
  end
  if not (love and love.filesystem) then
    h.err = "download needs LOVE"
    return h
  end
  local name = destName or ("mod_update_" .. tostring(os.time()) .. ".zip")
  name = tostring(name):gsub("[/\\]", "_")
  local Fetch = require("src.net.Fetch")
  -- a cancelled download of the same file may still be running
  local base, n = name, 1
  while Fetch.writing and Fetch.writing(name) do
    n = n + 1
    name = n .. "_" .. base
  end
  h.name = name
  h.stage = "fetching"
  h.job = Fetch.download(url, name, {
    size = size, userAgent = "gen1recomp-mod-updater",
    maxSeconds = downloadSeconds(size) })
  return h
end

-- Give up on a download.  The transfer cannot be stopped, so Fetch lets it end
-- and then deletes what it wrote.
function ModUpdate.cancelDownloadZip(h)
  if not h or h.stage == "done" then return end
  if h.job then require("src.net.Fetch").cancel(h.job) end
  h.job, h.stage, h.err = nil, "done", "cancelled"
end

function ModUpdate.pumpDownloadZip(h)
  if not h then return true, nil, "no handle" end
  if h.stage == "done" then return true, h.path, h.err end
  local Fetch = require("src.net.Fetch")
  local st = Fetch.poll(h.job)
  if st.status == "pending" then return false, nil, nil, st.progress end
  Fetch.release(h.job)
  h.stage = "done"
  if st.status == "ok" then
    h.path = st.path or h.name
    return true, h.path
  end
  h.err = st.err or "download failed"
  return true, nil, h.err
end

function ModUpdate.downloadZip(url, destName)
  if type(url) ~= "string" or url == "" then
    return nil, "missing download url"
  end
  if not (love and love.filesystem) then
    return nil, "download needs LOVE"
  end
  local HostShell = require("src.core.HostShell")
  if not HostShell.canFetch() then
    return nil, "no network transport on this platform"
  end
  local name = destName or ("mod_update_" .. tostring(os.time()) .. ".zip")
  name = tostring(name):gsub("[/\\]", "_")
  local saveOk, saveDir = pcall(function()
    return love.filesystem.getSaveDirectory()
  end)
  if not saveOk or not saveDir or saveDir == "" then
    return nil, "no save directory"
  end
  local abs = saveDir .. "/" .. name
  local got, why = HostShell.httpDownload(url, abs, "gen1recomp-mod-updater")
  if not got and why then
    pcall(love.filesystem.remove, name)
    return nil, why
  end
  -- Either transport can fail quietly; the getInfo size check below is what
  -- actually decides whether we got a file (#597).
  local infoOk, info = pcall(love.filesystem.getInfo, name)
  if not infoOk or not info or (info.size or 0) == 0 then
    pcall(love.filesystem.remove, name)
    return nil, "download failed"
  end
  return name
end

return ModUpdate
