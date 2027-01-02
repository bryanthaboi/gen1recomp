-- The update worker's transfers and its shell gate, run through the real
-- command loop with a simulated curl, filesystem and clock.
--   luajit tests/engine/update_worker_transfers.lua

package.path = "./?.lua;./?/init.lua;" .. package.path

local T = require("tests.harness")
local check, eq = T.check, T.eq

local Json = require("src.link.Json")
local Check = require("src.update.Check")
local Semver = require("src.update.Semver")
local Boot = require("src.update.Boot")

local PAYLOAD = "gen1recomp-0.9.0.love"
local PORT = "gen1recomp-0.9.0-sbc-portmaster.zip"
local HASH = string.rep("a", 64)
local RELEASE = Json.encode({ tag_name = "v0.9.0", assets = {
  { name = PAYLOAD, browser_download_url = "fixture:payload", size = 8 },
  { name = PORT, browser_download_url = "fixture:port", size = 8 },
  { name = "sha256sums.txt", browser_download_url = "fixture:sums" },
} })

-- opts: commands, shell, minShell, files (path -> { data, modtime }),
--   onSleep(world), onCurl(world, url, part, done), offline(world)
local function run(opts)
  local world = { files = {}, states = {}, slept = 0, curls = {}, blocking = {} }
  for path, file in pairs(opts.files or {}) do world.files[path] = file end
  local queue = {}
  for _, cmd in ipairs(opts.commands) do queue[#queue + 1] = cmd end
  function world.quit() queue[#queue + 1] = { cmd = "quit" } end
  function world.put(path, data) world.files[path] = { data = data, modtime = os.time() } end
  local function rel(path) return (path:gsub("^fixture%-save/", "")) end

  local modules = {
    ["src/link/Json.lua"] = Json,
    ["src/update/Check.lua"] = Check,
    ["src/update/Semver.lua"] = Semver,
    ["src/core/Version.lua"] = { engine = "0.8.0", shell = opts.shell or 3, payloadHost = "love" },
    ["src/update/Boot.lua"] = { canHost = Boot.canHost, probePayload = function()
      return { engine = "0.9.0", minShell = opts.minShell or 1, payloadHost = "love" }
    end },
    ["src/core/HostShell.lua"] = {
      canFetch = function() return true end,
      haveCurl = function() return true end,
      resolveCurl = function() return "curl", "host" end,
      curlEnvPrefix = function() return "" end,
      quote = function(s) return s end,
      httpGet = function(url)
        if url == "fixture:sums" then
          return HASH .. "  " .. PAYLOAD .. "\n" .. HASH .. "  " .. PORT .. "\n"
        end
        if opts.offline and opts.offline(world) then return nil end
        return RELEASE
      end,
      httpDownload = function(url, path)
        world.blocking[#world.blocking + 1] = url
        world.put(rel(path), "complete")
        return true
      end,
    },
  }

  local saved = { love = _G.love, rename = os.rename, execute = os.execute }
  local names, loaded = { "love.thread", "love.filesystem", "love.data", "love.timer", "love.system" }, {}
  for _, name in ipairs(names) do
    loaded[name] = package.loaded[name]
    package.loaded[name] = true
  end
  _G.love = {
    filesystem = {
      load = function(path) return function() return modules[path] end end,
      getSaveDirectory = function() return "fixture-save" end,
      getInfo = function(path)
        if path == "updates" then return { type = "directory" } end
        local file = world.files[path]
        return file and { type = "file", size = #file.data, modtime = file.modtime } or nil
      end,
      getDirectoryItems = function()
        local out = {}
        for path in pairs(world.files) do out[#out + 1] = path:match("^updates/(.+)$") end
        return out
      end,
      read = function(path) return world.files[path] and world.files[path].data end,
      write = function(path, data) world.put(path, data) return true end,
      remove = function(path) world.files[path] = nil return true end,
      createDirectory = function() return true end,
    },
    system = { getOS = function() return "Linux" end },
    -- the digest of anything but the whole file never matches the sums
    data = {
      hash = function(_, data) return data end,
      encode = function(_, _, data) return data == "complete" and HASH or "bad" end,
    },
    timer = { sleep = function(s)
      world.slept = world.slept + s
      assert(world.slept < 2000, "the worker never stopped waiting")
      if opts.onSleep then opts.onSleep(world) end
    end },
    thread = { getChannel = function(name)
      if name == "update_check_state" then
        return { push = function(_, state) world.states[#world.states + 1] = state end }
      end
      return {
        peek = function() return queue[1] end,
        demand = function() return table.remove(queue, 1) or { cmd = "quit" } end,
      }
    end },
  }
  os.execute = function(command)
    local part, url, done = command:match("%-o '([^']+)' '([^']+)' ; touch '([^']+)'")
    world.curls[#world.curls + 1] = { url = url, part = rel(part), done = rel(done) }
    if opts.onCurl then opts.onCurl(world, url, rel(part), rel(done)) end
    return 0
  end
  os.rename = function(from, to)
    from, to = rel(from), rel(to)
    world.files[to], world.files[from] = world.files[from], nil
    return true
  end
  local ok, err = pcall(dofile, "src/update/check_worker.lua")
  _G.love, os.rename, os.execute = saved.love, saved.rename, saved.execute
  for _, name in ipairs(names) do package.loaded[name] = loaded[name] end
  assert(ok, err)
  world.last = world.states[#world.states] or {}
  return world
end

local function finishCurl(world, _, part, done)
  world.put(part, "complete")
  world.put(done, "")
end

local TARGET = { os = "Linux", arch = "arm64", port = "portmaster", shell = 3 }
local LINUX = { os = "Linux", arch = "x64", shell = 3 }

-- ------- a full-package download stops on quit (handhelds)

do
  local world = run({ minShell = 4, shell = 3, onCurl = function(w, url, part, done)
      if url == "fixture:payload" then return finishCurl(w, url, part, done) end
    end,
    onSleep = function(w) if w.slept >= 1 and not w.quitSent then w.quitSent = true w.quit() end end,
    commands = { { cmd = "check", target = TARGET }, { cmd = "download" }, { cmd = "download_full", target = TARGET } } })
  eq(#world.blocking, 0, "the port package is not fetched through one blocking call")
  check(world.slept > 0 and world.slept <= 2, "a quit ends the full download at once, waited " .. world.slept)
  eq(world.last.status, "full_downloading", "and reports no result")
end

do
  local world = run({ minShell = 4, shell = 3, onCurl = finishCurl,
    commands = { { cmd = "check", target = TARGET }, { cmd = "download" }, { cmd = "download_full", target = TARGET } } })
  eq(world.last.status, "full_ready", "a full download still completes")
  eq(world.last.full and world.last.full.path, "fixture-save/updates/" .. PORT, "at its final name")
  check(world.files["updates/" .. PORT] ~= nil, "where the file is")
end

do
  local checked = 0
  local world = run({ minShell = 4, onCurl = finishCurl,
    offline = function() checked = checked + 1 return checked == 1 end,
    commands = { { cmd = "check", target = { os = "Linux", port = "portmaster", shell = 3 } },
      { cmd = "download_full", target = TARGET } } })
  eq(world.last.status, "available", "a saved notice looks the release up again before it downloads")
  eq(#world.curls, 0, "and downloads nothing when the release no longer needs a full package")
end

-- ------- the installed package's shell decides, not the mounted payload's

do
  local world = run({ shell = 4, minShell = 4, onCurl = finishCurl,
    commands = { { cmd = "check", target = LINUX }, { cmd = "download" } } })
  eq(world.last.status, "needs_full", "a shell 3 package running a shell 4 payload cannot run minShell 4")
  eq(world.last.reason, "min_shell", "and says why")
  world = run({ shell = 4, minShell = 3, onCurl = finishCurl,
    commands = { { cmd = "check", target = LINUX }, { cmd = "download" } } })
  eq(world.last.status, "ready", "it can run minShell 3")
end

do
  local saved = package.loaded["src.core.Version"]
  package.loaded["src.core.Version"] = { engine = "0.8.0", shell = 4 }
  local function shell(mounted, recorded, loop)
    _G.POKEPORT_PAYLOAD_MOUNTED, _G.POKEPORT_INSTALLED_SHELL = mounted, recorded
    _G.POKEPORT_LOOP_RESTART = loop
    local value = Boot.installedShell and Boot.installedShell()
    _G.POKEPORT_PAYLOAD_MOUNTED, _G.POKEPORT_INSTALLED_SHELL = nil, nil
    _G.POKEPORT_LOOP_RESTART = nil
    return value
  end
  eq(shell(nil, nil, true), 4, "without a payload the package's own number counts")
  eq(shell(true, 3, true), 3, "a payload uses the number its package recorded")
  eq(shell(true, nil, true), 3, "an older package with the shell 3 loop counts as 3")
  eq(shell(true, nil, nil), 2, "an older package without it counts as 2")
  package.loaded["src.core.Version"] = saved
end

do
  local seen
  local files = { ["updates/" .. PAYLOAD] = true }
  local savedLove, savedVersion = _G.love, package.loaded["src.core.Version"]
  package.loaded["src.core.Version"] = { engine = "0.8.0", shell = 3, payloadHost = "love",
    isDev = function() return false end }
  _G.love = { filesystem = {
    isFused = function() return true end,
    read = function(path)
      if path:find("Version.lua", 1, true) then
        return "return { engine = '0.9.0', shell = 4, minShell = 1 }"
      end
    end,
    write = function() return true end, remove = function(p) files[p] = nil return true end,
    append = function() return true end, createDirectory = function() return true end,
    getInfo = function(p) return (p == "updates" or files[p]) and {} or nil end,
    getDirectoryItems = function() return { PAYLOAD } end,
    mount = function() return true end, unmount = function() return true end,
    load = function() return function() love.load = function()
      seen = rawget(_G, "POKEPORT_INSTALLED_SHELL")
    end end end,
  } }
  eq(Boot.run({}), true, "the payload is chainloaded")
  eq(seen, 3, "and can read the installed package's shell")
  _G.love, package.loaded["src.core.Version"] = savedLove, savedVersion
  _G.POKEPORT_PAYLOAD_MOUNTED, _G.POKEPORT_INSTALLED_SHELL = nil, nil
end

-- ------- a curl left over from an earlier session cannot touch a new download

do
  local first = run({ commands = { { cmd = "check", target = LINUX }, { cmd = "download" } },
    onSleep = function(w) w.quit() end })
  local old = first.curls[1]
  local world = run({ commands = { { cmd = "check", target = LINUX }, { cmd = "download" } },
    onSleep = function(w)
      if w.slept == 1 then
        -- the old curl ends after the new one started
        w.put(old.part, "stale")
        w.put(old.done, "")
      elseif w.slept == 3 then
        finishCurl(w, nil, w.curls[1].part, w.curls[1].done)
      end
    end })
  check(world.curls[1].part ~= old.part, "each attempt writes its own part file")
  check(world.curls[1].done ~= old.done, "and its own done marker")
  eq(world.last.status, "ready", "the new download finishes: " .. tostring(world.last.error))
  eq((world.files["updates/" .. PAYLOAD] or {}).data, "complete", "with its own bytes")
end

do
  local old, new = os.time() - 3600, os.time()
  local world = run({ commands = { { cmd = "check", target = LINUX } }, files = {
    ["updates/" .. PAYLOAD .. ".part"] = { data = "x", modtime = old },
    ["updates/" .. PAYLOAD .. ".done"] = { data = "", modtime = old },
    ["updates/dl.bat"] = { data = "x", modtime = old },
    ["updates/gen1recomp-0.9.0.love.1.part"] = { data = "x", modtime = new },
    ["updates/notes_cache.json"] = { data = "{}", modtime = old },
    ["updates/gen1recomp-0.8.5.love"] = { data = "x", modtime = old },
  } })
  eq(world.files["updates/" .. PAYLOAD .. ".part"], nil, "an abandoned part file is removed")
  eq(world.files["updates/" .. PAYLOAD .. ".done"], nil, "with its marker")
  eq(world.files["updates/dl.bat"], nil, "and its batch file")
  check(world.files["updates/gen1recomp-0.9.0.love.1.part"] ~= nil, "a recent one may still have a writer")
  check(world.files["updates/notes_cache.json"] ~= nil
    and world.files["updates/gen1recomp-0.8.5.love"] ~= nil, "nothing else is touched")
end

T.finish("update_worker_transfers")
