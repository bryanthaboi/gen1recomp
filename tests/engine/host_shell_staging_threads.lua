package.path = "./?.lua;./?/init.lua;" .. package.path
love = love or require("tests.love_stub")
local T = require("tests.harness")

local realOpen, realPopen, realRemove, realTime, realRandom = io.open, io.popen, os.remove, os.time, math.random
local paths, sent = {}, {}

os.time = function() return 1700000000 end
math.random = function() return 7 end

-- Two worker threads: the same file loaded twice, at the same second.
local shells = {}
for i = 1, 2 do
  local shell = assert(loadfile("src/core/HostShell.lua"))()
  shell.haveCurl = function() return true end
  shells[i] = shell
end
os.remove = function() return true end
io.open = function(path)
  paths[#paths + 1] = path
  return { write = function() return true end, close = function() return true end }
end
io.popen = function(command)
  sent[#sent + 1] = command
  return { read = function() return "{}\n__gen1recomp_http__200" end, close = function() return true end }
end
for i, shell in ipairs(shells) do
  shell.httpRequest("https://sync.example/sync/save", { method = "PUT", body = "player " .. i })
  shell.httpPost("https://sync.example/log", "log " .. i)
end
io.open, io.popen, os.remove, os.time, math.random = realOpen, realPopen, realRemove, realTime, realRandom

local seen, twice = {}, nil
for _, path in ipairs(paths) do
  if seen[path] then twice = path end
  seen[path] = true
end
T.check(#paths >= 6, "both threads stage their requests")
T.eq(twice, nil, "no file is shared by two threads")
T.finish()
