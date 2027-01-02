-- A download that is cut off or called off leaves nothing behind it, and never
-- passes for a finished one.
--   luajit tests/engine/fetch_leftovers.lua

package.path = "./?.lua;./?/init.lua;" .. package.path
love = love or require("tests.love_stub")

local T = require("tests.harness")
local check, eq = T.check, T.eq

local channels = {}
local function channel(name)
  local c = channels[name]
  if c then return c end
  c = { items = {} }
  function c:push(v) self.items[#self.items + 1] = v end
  function c:pop() return table.remove(self.items, 1) end
  function c:peek() return self.items[1] end
  function c:clear() self.items = {} end
  function c:demand() return self:pop() or { kind = "quit" } end
  channels[name] = c
  return c
end
local realThread = love.thread
love.thread = { getChannel = channel, newThread = function()
  return { start = function() end, wait = function() end, getError = function() end }
end }
package.preload["love.thread"] = function() return love.thread end
for _, m in ipairs({ "filesystem", "timer", "system" }) do
  package.preload["love." .. m] = function() return love[m] end
end

-- ------- the job table

local Fetch = require("src.net.Fetch")
local results = channel("fetch_result")

local job = Fetch.download("https://x/a.zip", "dl/a.zip")
check(Fetch.writing("dl/a.zip"), "a running download holds its file name")
check(not Fetch.writing("dl/b.zip"), "and no other")

Fetch.cancel(job)
eq(Fetch.poll(job).status, "cancelled", "it can be called off")
check(Fetch.writing("dl/a.zip"), "while the worker is still writing the file")
love.filesystem.write("dl/a.zip", "the whole thing")
results:push({ id = job, ok = true, path = "dl/a.zip", done = true })
check(not Fetch.writing("dl/a.zip"), "until the worker is through")
check(love.filesystem.getInfo("dl/a.zip") == nil, "and then the file goes")

job = Fetch.download("https://x/c.zip", "dl/c.zip")
love.filesystem.write("dl/c.zip", "wanted")
results:push({ id = job, ok = true, path = "dl/c.zip", done = true })
eq(Fetch.poll(job).status, "ok", "a download nobody cancelled arrives")
eq(love.filesystem.read("dl/c.zip"), "wanted", "with its file in place")

-- ------- the worker

local function work(download, cmd)
  channel("fetch_cmd"):clear()
  channel("fetch_quit"):clear()
  results:clear()
  channel("fetch_cmd"):push(cmd)
  local realLoad = love.filesystem.load
  love.filesystem.load = function() return function() return { httpDownload = download } end end
  dofile("src/net/fetch_worker.lua")
  love.filesystem.load = realLoad
  return results:pop()
end

local reply = work(function()
  love.filesystem.write("dl/d.zip", "half a fi")
  love.filesystem.write("dl/d.etag", "abc")
  return nil, "curl: (28) Operation timed out"
end, { id = 90, kind = "download", url = "u", dest = "dl/d.zip", etagRel = "dl/d.etag" })
check(reply and reply.ok == false, "a transfer that was cut off fails")
check(reply and tostring(reply.err):find("timed out", 1, true), "with the reason")
check(love.filesystem.getInfo("dl/d.zip") == nil, "half a file is not kept")
check(love.filesystem.getInfo("dl/d.etag") == nil,
  "nor the ETag that would call it current next time")

love.filesystem.write("dl/e.etag", "abc")
reply = work(function() return nil, "HTTP 500" end,
  { id = 91, kind = "download", url = "u", dest = "dl/e.zip", etagRel = "dl/e.etag" })
eq(love.filesystem.read("dl/e.etag"), "abc", "a refusal before any data leaves the old ETag")

love.thread = realThread
T.finish("fetch leftovers")
