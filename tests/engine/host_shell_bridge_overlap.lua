-- Two fetch workers on a phone must not read each other's reply.
--   luajit tests/engine/host_shell_bridge_overlap.lua
--
-- Android and iOS have no curl: a GET goes to a file through the native
-- bridge and is read back.  Every worker loads its own HostShell and they all
-- used one file name, so of two overlapping release checks one came back
-- empty or, worse, as the other repo's list -- which was then cached.

package.path = "./?.lua;./?/init.lua;" .. package.path
if not _G.love then _G.love = require("tests.love_stub") end

local T = require("tests.harness")
local eq, check = T.eq, T.check

local fs, sys = love.filesystem, love.system
local files = {}
love.filesystem = setmetatable({
  getSaveDirectory = function() return "/save" end,
  remove = function(name) files["/save/" .. name] = nil return true end,
  read = function(name) return files["/save/" .. name] end,
}, { __index = fs })

local during
love.system = setmetatable({
  getOS = function() return "Android" end,
  httpDownload = function(url, path)
    if url:find("refused", 1, true) then
      files[path] = "half a reply"
      return false
    end
    files[path] = "body of " .. url
    local overlap = during
    during = nil
    if overlap then overlap() end
    return true
  end,
}, { __index = sys })

local function worker()
  local shell = assert(loadfile("src/core/HostShell.lua"))()
  shell.haveCurl = function() return false end
  return shell
end

local a, b = worker(), worker()
local other
during = function() other = b.httpGet("https://api.invalid/b") end
local mine, err = a.httpGet("https://api.invalid/a")
eq(mine, "body of https://api.invalid/a", "the first worker reads its own reply")
eq(err, nil, "without an error")
eq(other, "body of https://api.invalid/b", "and the overlapping one reads its own")
eq(next(files), nil, "no hand-off file is left behind")

local body, why = a.httpGet("https://api.invalid/refused")
eq(body, nil, "a refused fetch has no body")
check(why ~= nil, "and says so")
eq(next(files), nil, "and cleans up what the bridge left")

love.filesystem, love.system = fs, sys
T.finish("host shell bridge overlap")
