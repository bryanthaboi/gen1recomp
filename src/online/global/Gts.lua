local State = require("src.online.global.State")

local Gts = {}
Gts.__index = Gts
Gts.TRIES, Gts.PAUSE = 5, 2
Gts.clock = os.time

function Gts:pause(seconds)
  local till = self.clock() + seconds
  while self.clock() < till do coroutine.yield("pending") end
end

-- slot names where the save keeps a Pokemon that is on its way.
function Gts.new(terminal, cargo, slot)
  return setmetatable({ terminal = terminal, cargo = cargo, slot = slot or "gts" }, Gts)
end

local function mint()
  return require("src.core.SaveData").newPlaythroughId()
end

function Gts:state()
  return State.of(self.terminal.save())
end

function Gts:holding()
  return self:state()[self.slot]
end

local function pay(self)
  local state = self:state()
  while state.owed and state.owed[1] do
    local done, why = self.terminal:call("gts/claim", { op = state.owed[1] })
    if not done and why == "offline" then return end
    table.remove(state.owed, 1)
  end
  state.owed = nil
end

local function giveBack(self, why)
  local state = self:state()
  local gts = state[self.slot]
  local space, whyNot = self.cargo:space(gts.mon.item)
  if not space then return { what = "full", why = whyNot } end
  state[self.slot] = nil
  local undo = self.cargo:give(gts.mon)
  if not self.terminal.write() then
    undo()
    state[self.slot] = gts
    return { what = "not_saved" }
  end
  return { what = "returned", mon = gts.mon, kind = gts.kind, why = why }
end

local function receive(self, status)
  local state = self:state()
  local gts = state[self.slot]
  local mon = self.cargo:open(status.record)
  if not mon then
    local out = giveBack(self, "unreadable")
    if out.what ~= "returned" then return out end
    state.owed = state.owed or {}
    state.owed[#state.owed + 1] = gts.op
    if self.terminal.write() then pay(self) end
    return out
  end
  local space, whyNot = self.cargo:space(mon.item)
  if not space then return { what = "full", why = whyNot } end
  state[self.slot] = nil
  state.owed = state.owed or {}
  state.owed[#state.owed + 1] = gts.op
  local with = type(status.with) == "table" and type(status.with.name) == "string" and status.with or nil
  local kept, evolved, came = self.cargo:trade(gts.mon, mon, with and with.name, gts.kind)
  local out = { what = "received", sent = gts.mon, mon = kept, came = came, evolved = evolved, with = with, kind = gts.kind }
  if self.terminal.write() then pay(self) else out.unsaved = true end
  return out
end

-- Asks what became of the Pokemon that is held for op. It leaves the held
-- place only for an answer about op itself.
function Gts:settle(takeBack)
  local state = self:state()
  if state.owed and state.owed[1] and self.terminal.write() then pay(self) end
  local gts = state[self.slot]
  if not gts then return { what = "none" } end
  local data, why
  if takeBack or gts.kind ~= "deposit" or not gts.listed then
    data, why = self.terminal:call("gts/withdraw", { op = gts.op })
  else
    data, why = self.terminal:call("gts/mine", { op = gts.op })
    data = data and data.op
  end
  if not data then
    if why ~= "no_player" then return { what = "offline", why = why } end
    self.terminal:forget()
    return giveBack(self, why)
  end
  local status = data.status
  if data.op ~= gts.op then return { what = "offline" } end
  if status == "traded" and type(data.record) == "table" then return receive(self, data) end
  if status == "listed" then return { what = "waiting", mon = gts.mon, wanted = gts.wanted } end
  if status == "unknown" then return self:settle(true) end
  if status == "withdrawn" or status == "void" or status == "claimed" then return giveBack(self, status) end
  return { what = "offline" }
end

local function start(self, kind, ref, more)
  local state = self:state()
  if state[self.slot] then return nil, "busy" end
  local joined, why = self.terminal:join()
  if not joined then return nil, why end
  local mon, undo = self.cargo:take(ref)
  if not mon then return nil, undo end
  local record = self.cargo:pack(mon)
  if not self.cargo:open(record) then
    undo()
    return nil, "refused"
  end
  local gts = { op = mint(), kind = kind, mon = mon }
  for key, value in pairs(more) do gts[key] = value end
  state[self.slot] = gts
  if not self.terminal.write() then
    state[self.slot] = nil
    undo()
    return nil, "not_saved"
  end
  return gts, record
end

function Gts:deposit(ref, wanted)
  local gts, record = start(self, "deposit", ref, { wanted = wanted })
  if not gts then return { what = "refused", why = record } end
  local data, why = self.terminal:call("gts/deposit", { op = gts.op, record = record, wanted = wanted })
  if data and data.op == gts.op and data.status == "listed" then
    gts.listed = true
    self.cargo:listed()
    self.terminal.write()
    return { what = "waiting", mon = gts.mon, wanted = wanted }
  end
  if data or why == "offline" then return { what = "offline" } end
  local out = self:settle(true)
  out.refusal = why
  return out
end

function Gts:exchange(ref, listing)
  local gts, record = start(self, "exchange", ref, {})
  if not gts then return { what = "refused", why = record } end
  local data, why = self.terminal:call("gts/exchange", { op = gts.op, listing = listing, record = record })
  if data and data.op == gts.op and data.status == "traded" and type(data.record) == "table" then
    return receive(self, data)
  end
  if data or why == "offline" then return self:settle() end
  local out = self:settle(true)
  out.refusal = why
  return out
end

-- Both players agreed on this in a talk, and both go through with it here.
function Gts:talk(ref, match)
  local gts, record = start(self, "talk", ref, {})
  if not gts then return { what = "refused", why = record } end
  local tries = 0
  while true do
    local data, why = self.terminal:call("talks/trade", { match = match, op = gts.op })
    if data and data.op == gts.op and data.status == "traded" and type(data.record) == "table" then
      return receive(self, data)
    end
    if data and data.waiting then coroutine.yield("pending")
    elseif not data and (why == "offline" or why == "rate_limited") and tries < Gts.TRIES then
      tries = tries + 1
      self:pause(Gts.PAUSE)
    else
      local out = self:settle(true)
      out.refusal = why
      return out
    end
  end
end

function Gts:search(wanted)
  local data, why = self.terminal:call("gts/search", { wanted = wanted })
  if not data then return nil, why end
  local out = {}
  for _, row in ipairs(type(data.results) == "table" and data.results or {}) do
    if type(row) == "table" and type(row.id) == "string" and type(row.mon) == "table" and type(row.trainer) == "table"
        and type(row.trainer.name) == "string" and State.wanted(row.wanted) and self.cargo:shown(row.mon) then
      out[#out + 1] = row
    end
  end
  return out
end

return Gts
