package.path = "./?.lua;./?/init.lua;" .. package.path

local T = require("tests.harness")
local check, eq = T.check, T.eq
love = love or require("tests.love_stub")

local now = 0
love.timer = love.timer or {}
local realGetTime, realSleep = love.timer.getTime, love.timer.sleep
love.timer.getTime = function() return now end
love.timer.sleep = function(s) now = now + s end

local started = {}
local function fakeThread(stopAt)
  local t = { stopAt = stopAt }
  function t.isRunning(self) return self.started and (self.stopAt == nil or now < self.stopAt) end
  function t.start(self) self.started = true end
  return t
end
local nextStop
local realThread = love.thread
love.thread = {
  newThread = function(source)
    local t = fakeThread(nextStop)
    t.source = source
    started[#started + 1] = t
    return t
  end,
  getChannel = function(name) return { name = name } end,
}

local Sandbox = require("src.mods.Sandbox")
local ok, ModThreads = pcall(require, "src.mods.ModThreads")
check(ok, "src.mods.ModThreads exists")
if not ok then
  ModThreads = { _reset = function() end, alive = function() return {} end,
                 settle = function() return true end }
end

local env = Sandbox.envFor({ modId = "worker_mod", permissions = { compute = true } })
local threadApi = env.love.thread
check(threadApi.getChannel("x").name == "x", "the mod still reaches the rest of love.thread")
check(env.love.thread == threadApi, "the mod sees one love.thread table")

ModThreads._reset()
nextStop = 0.05
local quick = threadApi.newThread("workers/quick.lua")
quick:start()
nextStop = nil
local stubborn = threadApi.newThread("workers/stubborn.lua")
stubborn:start()
eq(#started, 2, "newThread reaches the real love.thread")
local live = ModThreads.alive()
eq(#live, 2, "both running mod threads are tracked")
eq(live[1] and live[1].modId, "worker_mod", "a tracked thread names the mod that started it")

now = 0
stubborn.stopAt = 0.3
check(ModThreads.settle(1) == true, "settle waits for threads that finish inside the deadline")
check(now >= 0.3 and now < 1, "settle stops waiting once the last thread is done")
eq(#ModThreads.alive(), 0, "finished threads are dropped")

nextStop = nil
local leftover = threadApi.newThread("workers/leftover.lua")
leftover:start()
now = 0
local settled, stragglers = ModThreads.settle(1)
check(settled == false, "settle reports a mod thread still running at the deadline")
check(now >= 1 and now < 1.1, "the wait is bounded by the deadline")
eq(stragglers and #stragglers, 1, "the straggler is returned")
check(stragglers and stragglers[1] and stragglers[1].modId == "worker_mod", "the straggler names the mod that started it")

local denied = Sandbox.envFor({ modId = "plain_mod", permissions = {} })
check(not pcall(function() return denied.love.thread end), "love.thread still needs the compute permission")

love.thread = realThread
love.timer.getTime, love.timer.sleep = realGetTime, realSleep
T.finish("mod thread tracking")
