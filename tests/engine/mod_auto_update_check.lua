-- The launcher notices new mod releases by itself.
--   luajit tests/engine/mod_auto_update_check.lua
--
-- The release check was once taken out of _refreshMods to smooth scrolling on
-- phones, and nothing else ever started one: rows sat on whatever was
-- installed until the player pressed "Check for updates".  This drives the
-- real controller, cache and parser over a fake fetch pool.

package.path = "./?.lua;./?/init.lua;" .. package.path
if not _G.love then _G.love = require("tests.love_stub") end

local T = require("tests.harness")
local check, eq = T.check, T.eq

local Fetch = require("src.net.Fetch")
local Json = require("src.link.Json")
local ModUpdate = require("src.mods.ModUpdate")
local Platform = require("src.core.Platform")
local SaveData = require("src.core.SaveData")
local RomImporter = require("src.import.RomImporter")

local real = {
  get = Fetch.get, poll = Fetch.poll, release = Fetch.release,
  can = Platform.canFetchRemote, fs = SaveData.persistenceFs, time = os.time,
}

-- ------- fakes: one fetch pool, one disk, one clock

local clock = 1000000
os.time = function(t) if t then return real.time(t) end return clock end
Platform.canFetchRemote = function() return true end

local files, writes = {}, 0
local disk = {
  getInfo = function(name) return files[name] and { size = #files[name] } end,
  read = function(name) return files[name] end,
  write = function(name, body)
    files[name] = body
    if name == ModUpdate.CACHE_FILE then writes = writes + 1 end
    return true
  end,
}
SaveData.persistenceFs = function() return disk end

local replies, asked, live, mostLive = {}, {}, 0, 0
local jobs, nextJob = {}, 0
Fetch.get = function(url, opts)
  nextJob = nextJob + 1
  local repo = url:match("/repos/(.-)/releases")
  asked[#asked + 1] = repo
  live = live + 1
  mostLive = math.max(mostLive, live)
  jobs[nextJob] = { repo = repo, polls = 0, maxSeconds = opts.maxSeconds }
  return nextJob
end
Fetch.poll = function(id)
  local job = jobs[id]
  if not job then return { status = "error", err = "unknown job" } end
  job.polls = job.polls + 1
  if job.polls < 2 then return { status = "pending" } end
  local reply = replies[job.repo] or replies["*"]
  if type(reply) == "string" then return { status = "error", err = reply } end
  return { status = "ok", body = Json.encode(reply) }
end
Fetch.release = function(id)
  if jobs[id] then live = live - 1 end
  jobs[id] = nil
end

local LIMITED = "HTTP 403: { \"message\": \"API rate limit exceeded for 1.2.3.4\" }"
  .. " (https://api.github.com/repos/x/y/releases?per_page=100)"
local OFFLINE = "fetch failed: curl: (6) Could not resolve host: api.github.com"
local GONE = "HTTP 404: { \"message\": \"Not Found\" } (https://api.github.com/x)"

local function release(version, zips, extra)
  local assets = {}
  for _, name in ipairs(zips or { "mod-" .. version .. ".zip" }) do
    assets[#assets + 1] = { name = name, size = 1, download_count = 1,
      browser_download_url = "https://x.invalid/" .. name }
  end
  local rel = { tag_name = "v" .. version, assets = assets, body = "",
                published_at = "2026-10-01T00:00:00Z" }
  for k, v in pairs(extra or {}) do rel[k] = v end
  return rel
end

local function mod(id, version, github)
  return { id = id, name = id:upper(), version = version, github = github }
end

local function reset(opts)
  if not (opts and opts.keepCache) then
    files = {}
    ModUpdate._resetCacheForTests()
  end
  replies, asked, live, mostLive, writes, jobs = {}, {}, 0, 0, 0, {}
end

local function launcher(mods, more)
  local imp = { launcher = true, mods = mods }
  for k, v in pairs(more or {}) do imp[k] = v end
  return setmetatable(imp, RomImporter)
end

-- what update() does for this feature on one frame
local function frames(imp, n)
  for _ = 1, n or 200 do
    if imp._autoCheckModUpdates then imp:_autoCheckModUpdates() end
    imp:_pumpModInfoFetch()
  end
end

local function status(imp, id)
  local info = imp:_modUpdateInfo(id)
  return info and info.status
end

-- ------- the regression itself

do
  reset()
  replies["me/one"] = { release("1.1.0"), release("1.0.0") }
  replies["me/two"] = { release("2.0.0") }
  local imp = launcher({ mod("one", "1.0.0", "me/one"),
    mod("two", "2.0.0", "me/two"), mod("local_only", "1.0.0") })
  frames(imp)
  eq(status(imp, "one"), "available",
    "a new release is noticed with no button pressed")
  eq(imp:_modUpdateInfo("one") and imp:_modUpdateInfo("one").latest, "1.1.0",
    "and the row names it")
  eq(status(imp, "two"), "current", "a mod on its newest release is up to date")
  eq(status(imp, "local_only"), nil, "a mod with no repo is not judged")
  eq(#imp:_updateAllRows(), 1, "Update all sees the same one update")
  eq(#asked, 2, "one request per repo")
  eq(writes, 1, "the cache file is written once for the batch")

  -- a toggle relists: same mods, new table
  frames(imp)
  imp.mods = { mod("one", "1.0.0", "me/one"), mod("two", "2.0.0", "me/two") }
  frames(imp)
  eq(#asked, 2, "relisting the same mods asks nobody again")

  imp.mods = { imp.mods[1], imp.mods[2], mod("three", "0.1.0", "me/three") }
  replies["me/three"] = { release("0.2.0") }
  frames(imp)
  eq(#asked, 3, "a mod that was not there before is asked about on its own")
  eq(status(imp, "three"), "available", "and judged")

  -- importing a .zip changes the version without going through the updater
  imp.mods = { mod("one", "1.1.0", "me/one"), imp.mods[2], imp.mods[3] }
  frames(imp)
  eq(status(imp, "one"), "current",
    "a row stops offering the version that was just installed by hand")
  eq(#asked, 3, "with no request")
end

-- a second launcher in the same six hours answers from disk; later it asks
do
  local mods = { mod("one", "1.0.0", "me/one") }
  reset()
  replies["me/one"] = { release("1.0.0") }
  frames(launcher(mods))
  eq(#asked, 1, "first launch asks")
  ModUpdate._resetCacheForTests()
  local again = launcher(mods)
  frames(again)
  eq(#asked, 1, "a relaunch inside the cache window does not")
  eq(status(again, "one"), "current", "and still has an answer")

  clock = clock + ModUpdate.CACHE_TTL + 1
  replies["me/one"] = { release("1.0.1") }
  frames(again)
  eq(#asked, 2, "a launcher left open asks again once the answer is old")
  eq(status(again, "one"), "available", "and notices the release")
end

-- what is already on disk shows before anybody is asked
do
  reset()
  ModUpdate.writeCache("me/one", ModUpdate.parseReleases(
    Json.encode({ release("1.5.0") }), "one"))
  ModUpdate.writeCache("me/two", ModUpdate.parseReleases(
    Json.encode({ release("1.0.0") }), "two"))
  clock = clock + 30 * 86400
  local imp = launcher({ mod("one", "1.0.0", "me/one"),
    mod("two", "1.0.0", "me/two") }, { _findFetch = {} })
  frames(imp, 1)
  eq(#asked, 0, "nothing is on the wire yet")
  eq(status(imp, "one"), "available", "last month's find is on the row at once")
  check((imp:_modUpdateInfo("two") or {}).downloads ~= nil,
    "with the download count the default sort needs")
  eq(status(imp, "two"), "unknown", "but an old list is not proof of being current")
end

-- ------- being a good neighbour

do
  reset()
  replies["*"] = { release("1.0.0") }
  local mods = {}
  for i = 1, 45 do mods[i] = mod("m" .. i, "1.0.0", "big/m" .. i) end
  local imp = launcher(mods)
  frames(imp, 400)
  eq(#asked, 30, "one pass stays well inside GitHub's 60 an hour")
  check(mostLive <= 2, "and never holds the whole fetch pool")
  imp.mods = { unpack(mods) }
  frames(imp, 400)
  eq(#asked, 30, "relisting does not buy a second helping")
  clock = clock + 3601
  frames(imp, 400)
  eq(#asked, 45, "the rest get their turn an hour later")
  local seen = {}
  for _, repo in ipairs(asked) do seen[repo] = (seen[repo] or 0) + 1 end
  eq(seen["big/m45"], 1, "including the last one")
end

do
  for _, refusal in ipairs({ LIMITED, OFFLINE }) do
    reset()
    replies["*"] = refusal
    local mods = {}
    for i = 1, 20 do mods[i] = mod("m" .. i, "1.0.0", "big/m" .. i) end
    local imp = launcher(mods)
    frames(imp)
    check(#asked <= 3, "the pass stops when it is refused: " .. refusal:sub(1, 12))
    eq(imp._modInfoFetch, nil, "and finishes rather than hanging")
    eq(status(imp, "m1"), "unknown", "claiming nothing about a mod")
    eq(imp.modNotice, nil, "and nobody is nagged about a check they did not ask for")
  end
  reset()
  replies["*"] = { release("1.1.0") }
  replies["me/gone"] = GONE
  local imp = launcher({ mod("gone", "1.0.0", "me/gone"), mod("one", "1.0.0", "me/one") })
  frames(imp)
  eq(status(imp, "one"), "available", "one deleted repo does not end the pass")
end

do
  reset()
  local imp = launcher({ mod("one", "1.0.0", "me/one") }, { _findFetch = {} })
  replies["me/one"] = { release("1.1.0") }
  frames(imp)
  eq(#asked, 0, "the check waits for the index prewarm")
  imp._findFetch = nil
  frames(imp)
  eq(status(imp, "one"), "available", "then runs")
end

-- turning safe mode on relists the mods and drops the check that was running
do
  reset()
  replies["me/one"] = { release("1.1.0") }
  local mods = { mod("one", "1.0.0", "me/one") }
  local imp = launcher(mods)
  imp:_autoCheckModUpdates()
  imp:_pumpModInfoFetch()
  eq(#asked, 1, "the check is under way")
  imp:_toggleSafeMode()
  eq(live, 0, "safe mode calls it off")
  imp.mods = { mods[1] }
  frames(imp)
  eq(status(imp, "one"), "available", "and it is made again for the new list")
end

-- ------- a check that failed never says "up to date"

local function withOldCache(version)
  reset()
  ModUpdate.writeCache("me/one", ModUpdate.parseReleases(
    Json.encode({ release(version) }), "one"))
  clock = clock + ModUpdate.CACHE_TTL + 1
end

do
  withOldCache("1.0.0")
  replies["me/one"] = LIMITED
  local imp = launcher({ mod("one", "1.0.0", "me/one") })
  imp:_syncModUpdateInfo(true)
  frames(imp)
  eq(status(imp, "one"), "error", "Check for updates admits it could not check")
  check(imp.modNotice and imp.modNotice.ok == false, "and says so")
  check(imp.modNotice and (imp.modNotice.failures or {})[1]
    and imp.modNotice.failures[1]:find("hourly request limit", 1, true),
    "in words a player can act on")

  withOldCache("1.2.0")
  replies["me/one"] = LIMITED
  imp = launcher({ mod("one", "1.0.0", "me/one") })
  imp:_syncModUpdateInfo(true)
  frames(imp)
  eq(status(imp, "one"), "available",
    "an old list that already shows a newer release still counts")

  withOldCache("1.0.0")
  replies["me/one"] = LIMITED
  imp = launcher({ mod("one", "1.0.0", "me/one") })
  imp._setBusy, imp._clearBusy = function() end, function() end
  imp:_modGithubAction("one", "update")
  for _ = 1, 5 do imp:_pumpModCheck() end
  check(imp.modNotice and imp.modNotice.ok == false
      and not imp.modNotice.text:find("up to date", 1, true),
    "the button on a single mod does not claim it is up to date either")
end

do
  withOldCache("1.0.0")
  replies["me/one"] = LIMITED
  local imp = launcher({ mod("one", "1.0.0", "me/one") }, { findSources = {} })
  imp._refreshMods, imp._refreshFindSources = function() end, function() end
  imp._setBusy, imp._clearBusy = function() end, function() end
  imp._updateAllCartRows = function() return {} end
  imp:pressUpdateAllMods()
  for _ = 1, 20 do imp:_pumpModInfoFetch(); imp:_pumpUpdateAll() end
  eq(imp._updateAll, nil, "Update all finishes")
  check(imp.modNotice and imp.modNotice.ok == false
      and imp.modNotice.text ~= "Everything is up to date.",
    "Update all does not report a clean bill of health it never got")
end

-- a repo that no longer exists has nothing left to install
do
  withOldCache("1.8.0")
  replies["me/one"] = GONE
  local imp = launcher({ mod("one", "1.0.0", "me/one") }, { findIndex = { mods = {
    { id = "one", github = "me/one", update_check = "ok", latest = {
      version = "1.8.0", zip = { url = "https://x.invalid/one.zip" } } } } } })
  frames(imp)
  eq(status(imp, "one"), "unknown", "an old list is not offered from a dead repo")
  eq(#imp:_updateAllRows(), 0, "so Update all does not trip over it")
  eq(ModUpdate.readCache("me/one"), nil, "nor brought back by the next launch")
  imp:_syncModUpdateInfo(true)
  frames(imp)
  check(imp.modNotice and imp.modNotice.failures[1]:find("not found", 1, true),
    "and the button says why")
end

-- the button on a big library also stops at the first refusal
do
  reset()
  replies["*"] = LIMITED
  local mods = {}
  for i = 1, 50 do mods[i] = mod("m" .. i, "1.0.0", "big/m" .. i) end
  local imp = launcher(mods)
  imp:_syncModUpdateInfo(true)
  frames(imp)
  check(#asked <= 12, "a refused batch does not keep hammering GitHub")
  eq(status(imp, "m50"), "error", "every row still gets its answer")
  eq(imp.modNotice and #imp.modNotice.failures, 1, "and one line explains them all")
end

-- a player reads one sentence, not curl's own words and a web address per mod
do
  reset()
  replies["*"] = OFFLINE
  replies["me/gone"] = GONE
  replies["me/broken"] = "HTTP 502: Bad Gateway (https://api.github.com/x)"
  local imp = launcher({ mod("one", "1.0.0", "me/one"), mod("two", "1.0.0", "me/two"),
    mod("gone", "1.0.0", "me/gone"), mod("broken", "1.0.0", "me/broken") })
  imp:_syncModUpdateInfo(true)
  frames(imp)
  local lines = imp.modNotice and imp.modNotice.failures or {}
  eq(imp.modNotice and imp.modNotice.text, "Could not check 4 of 4 mods for updates:",
    "the button counts what it could not check")
  eq(lines[1], "GitHub could not be reached. Check your connection and try again.",
    "no connection is explained once for every mod")
  eq(lines[2], "GONE: its GitHub repository was not found", "a mod's own problem names it")
  eq(lines[3], "BROKEN: GitHub answered with error 502", "without the page GitHub sent")
  eq(#lines, 3, "and there is nothing else")
  eq(ModUpdate.describeFailure("download failed for https://api.github.com/x"), lines[1],
    "a phone says the same")
end

-- ------- the mod index answers when GitHub will not

do
  local function index(github, version)
    return { mods = { { id = "one", github = github, update_check = "ok",
      latest = { version = version,
                 zip = { url = "https://x.invalid/one.zip" } } } } }
  end
  withOldCache("1.0.0")
  replies["me/one"] = LIMITED
  local imp = launcher({ mod("one", "1.0.0", "me/one") },
    { findIndex = index("Me/One", "1.3.0") })
  frames(imp)
  eq(status(imp, "one"), "available", "a listed release is offered")
  eq(imp:_modUpdateInfo("one").best.zip.url, "https://x.invalid/one.zip",
    "with the zip to install")

  withOldCache("1.0.0")
  replies["me/one"] = LIMITED
  imp = launcher({ mod("one", "1.0.0", "me/one") },
    { findIndex = index("someone/else", "9.0.0") })
  frames(imp)
  eq(status(imp, "one"), "unknown", "but never from another author's repo")
end

-- ------- reading releases

do
  local list = ModUpdate.parseReleases(Json.encode({
    release("1.0.0-beta.2", nil, { prerelease = true }) }), "mod")
  eq(list[1].version, "1.0.0-beta.2", "a pre-release keeps its suffix")
  eq(ModUpdate.statusFor("1.0.0-beta.2", list), "current",
    "so the installed beta is not offered to itself for ever")
  eq(ModUpdate.statusFor("1.0.0-beta.1", list), "available",
    "and the next beta is still an update")
  list = ModUpdate.parseReleases(Json.encode({ release("2.1.5.3") }), "mod")
  eq(list[1].version, "2.1.5.3", "a four-part tag keeps all four")
  check(ModUpdate.isNewer("0.4.0.0", "0.5.0"),
    "a four-part version can be out of date")
  check(ModUpdate.isNewer("0.3.5.58", "0.3.5.59"), "in its last part too")
  check(not ModUpdate.isNewer("0.4.0.0", "0.4.0"), "and trailing zeros are equal")
  check(not ModUpdate.isNewer("dev", "1.0.0"), "a version with no number is not judged")
  local zip = ModUpdate.pickZipAsset({
    { name = "aaa.zip", browser_download_url = "a" },
    { name = "mod-1.0.0.zip", browser_download_url = "b" } }, "mod", "1.0.0-beta")
  eq(zip.url, "b", "a zip named without the suffix is still the right zip")
end

-- two mods, one repo: each gets its own zip from the shared cache entry
do
  reset()
  replies["me/pair"] = { release("2.0.0", { "one-2.0.0.zip", "one_online-2.0.0.zip" }) }
  local imp = launcher({ mod("one", "1.0.0", "me/pair"),
    mod("one_online", "1.0.0", "me/pair") })
  frames(imp)
  ModUpdate._resetCacheForTests()
  for _, id in ipairs({ "one", "one_online" }) do
    local h = ModUpdate.beginFetchReleases("me/pair", id, {})
    local _, releases = ModUpdate.pumpFetchReleases(h)
    eq(releases and releases[1].zip.name, id .. "-2.0.0.zip",
      "the cached release points " .. id .. " at its own zip")
  end
end

Fetch.get, Fetch.poll, Fetch.release = real.get, real.poll, real.release
Platform.canFetchRemote, SaveData.persistenceFs = real.can, real.fs
os.time = real.time

-- the launcher's own frame loop is what starts it
do
  local imp = RomImporter.new(function() end, { launcher = true })
  imp._findFetch = nil
  local calls = 0
  imp._autoCheckModUpdates = function() calls = calls + 1 end
  imp:update(0.016)
  eq(calls, 1, "update() drives the automatic check")
end

T.finish("mod auto update check")
