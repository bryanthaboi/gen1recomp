local Logger = require("src.core.Logger")
local Fence = require("src.render.GraphicsFence")

local Hooks = {}
Hooks.__index = Hooks
local unpack = table.unpack or unpack

local function pack(...) return { n = select("#", ...), ... } end

-- errors raised below the chain (the vanilla function itself) must not be
-- attributed to a mod link or retried; they ride out wrapped under this key
-- so every guard re-raises instead of skipping
local PASS = {}

function Hooks.new()
  return setmetatable({ chains = {}, ownerEpochs = {} }, Hooks)
end

function Hooks:ownerEpoch(owner)
  return owner ~= nil and self.ownerEpochs and self.ownerEpochs[owner] or 0
end

-- owner is the wrapping mod id; failures are attributed to it
function Hooks:wrap(name, callback, priority, owner)
  assert(type(name) == "string" and name ~= "", "hook name is required")
  assert(type(callback) == "function", "hook callback must be a function")
  local chain = self.chains[name] or {}
  self.chains[name] = chain
  local entry = { callback = callback, priority = priority or 0, owner = owner }
  chain[#chain + 1] = entry
  table.sort(chain, function(a, b) return a.priority > b.priority end)
  return function()
    for i, candidate in ipairs(chain) do
      if candidate == entry then table.remove(chain, i) break end
    end
    -- an empty chain is dropped, as removeOwner does, so Runtime.wantsHook
    -- goes back to false; only if it is still the live chain for the name
    -- (a later wrap after removeOwner may have started a new one)
    if #chain == 0 and self.chains[name] == chain then
      self.chains[name] = nil
    end
  end
end

-- vanilla's pcall results, unpacked without a pack table: its values, or
-- the PASS-wrapped error
local function vanillaResult(ok, ...)
  if ok then return ... end
  error({ [PASS] = (...) }, 0)
end

-- the outermost pcall's results: the chain's values, or its error unwrapped
local function finish(ok, ...)
  if ok then return ... end
  local err = (...)
  if type(err) == "table" and err[PASS] ~= nil then error(err[PASS], 0) end
  error(err, 0)
end

local function drawHook(name)
  return name:sub(1, 7) == "render." or name == "battle.overlay"
end

local unbalanced = {}
local function settleLink(depth, canvas, owner, name)
  if Fence.restore(depth, canvas) == 0 then return end
  local key = tostring(owner or "?") .. "|" .. name
  if unbalanced[key] then return end
  unbalanced[key] = true
  Logger.warn("[%s] hook %s left the graphics stack or canvas changed, restored",
    tostring(owner or "?"), name)
end

local function settle(depth, canvas, ok, ...)
  if not ok then Fence.restore(depth, canvas) end
  return finish(ok, ...)
end

-- each link runs under pcall: a throwing wrapper is logged and skipped and
-- the chain continues with the current arguments, so a broken mod degrades
-- to "not installed for this call" instead of breaking the pipeline.
-- vanilla must run at most once per call -- it has side effects -- so a link
-- that throws after its next() returned keeps the downstream results (its
-- post-processing is discarded) rather than re-walking the chain, and a link
-- that swallowed a vanilla error then threw propagates instead of retrying
function Hooks:call(name, vanilla, ...)
  local chain = self.chains[name]
  if not chain or #chain == 0 then return vanilla(...) end
  local args = pack(...)
  local ranVanilla = false
  local fenced = drawHook(name)
  local function run(index)
    if index > #chain then
      ranVanilla = true
      return vanillaResult(pcall(vanilla, unpack(args, 1, args.n)))
    end
    local entry = chain[index]
    local downstream
    local function nextFn(...)
      if select("#", ...) == 0 then
        downstream = pack(run(index + 1))
      else
        local saved = args
        args = pack(...)
        downstream = pack(run(index + 1))
        args = saved
      end
      return unpack(downstream, 1, downstream.n)
    end
    local depth, canvas
    if fenced then depth, canvas = Fence.mark() end
    local res = pack(pcall(entry.callback, nextFn, unpack(args, 1, args.n)))
    if res[1] then
      if depth then settleLink(depth, canvas, entry.owner, name) end
      return unpack(res, 2, res.n)
    end
    if depth then Fence.restore(depth, canvas) end
    local err = res[2]
    if type(err) == "table" and err[PASS] ~= nil then error(err, 0) end
    if downstream ~= nil then
      Logger.warn("[%s] hook %s failed after next: %s -- downstream result kept",
        tostring(entry.owner or "?"), name, tostring(err))
      return unpack(downstream, 1, downstream.n)
    end
    if ranVanilla then
      Logger.warn("[%s] hook %s failed: %s -- vanilla already ran, not retried",
        tostring(entry.owner or "?"), name, tostring(err))
      error({ [PASS] = err }, 0)
    end
    Logger.warn("[%s] hook %s failed: %s -- link skipped",
      tostring(entry.owner or "?"), name, tostring(err))
    return run(index + 1)
  end
  if fenced then
    local depth, canvas = Fence.mark()
    if depth then return settle(depth, canvas, pcall(run, 1)) end
  end
  return finish(pcall(run, 1))
end

-- drops every wrap a mod made; used by entry-chunk rollback
function Hooks:removeOwner(owner)
  if owner == nil then return end
  self.ownerEpochs = self.ownerEpochs or {}
  self.ownerEpochs[owner] = (self.ownerEpochs[owner] or 0) + 1
  for name, chain in pairs(self.chains) do
    for i = #chain, 1, -1 do
      if chain[i].owner == owner then table.remove(chain, i) end
    end
    if #chain == 0 then self.chains[name] = nil end
  end
end

-- deprecated no-op: wrapping stays legal for the life of the process
function Hooks:seal() end

return Hooks
