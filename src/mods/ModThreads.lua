local Logger = require("src.core.Logger")

local ModThreads = {}

ModThreads.modCodeRan = false

local tracked = {}

local function running(thread)
  local ok, alive = pcall(thread.isRunning, thread)
  return ok and alive == true
end

function ModThreads.track(modId, thread)
  if thread ~= nil then
    tracked[#tracked + 1] = { modId = tostring(modId or "mod"), thread = thread }
  end
  return thread
end

function ModThreads.alive()
  local live = {}
  for i = #tracked, 1, -1 do
    local entry = tracked[i]
    if running(entry.thread) then
      table.insert(live, 1, entry)
    else
      table.remove(tracked, i)
    end
  end
  return live
end

function ModThreads.facade(modId, threadModule)
  return setmetatable({
    newThread = function(...)
      return ModThreads.track(modId, threadModule.newThread(...))
    end,
  }, { __index = threadModule })
end

function ModThreads.settle(timeout)
  local live = ModThreads.alive()
  local timer = love and love.timer
  local deadline = timer and timer.getTime and (timer.getTime() + (timeout or 1))
  while #live > 0 and deadline and timer.sleep and timer.getTime() < deadline do
    timer.sleep(0.01)
    live = ModThreads.alive()
  end
  if #live == 0 then return true end
  local owners = {}
  for _, entry in ipairs(live) do
    if not owners[entry.modId] then
      owners[entry.modId] = true
      Logger.error("mod %s left a love.thread running after its session ended", entry.modId)
    end
  end
  return false, live
end

function ModThreads._reset()
  tracked = {}
  ModThreads.modCodeRan = false
end

return ModThreads
