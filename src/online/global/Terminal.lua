local State = require("src.online.global.State")

local Terminal = {}
Terminal.__index = Terminal

Terminal.SECONDS = 15

local RETRY = { [408] = true, [429] = true }

function Terminal.new(opts)
  return setmetatable({ version = opts.version, save = opts.save, write = opts.write, transport = opts.transport,
    name = opts.name, gender = opts.gender }, Terminal)
end

local function client(self)
  if not self.client then
    self.client = require("src.sync.SyncClient").new({ transport = self.transport })
  end
  return self.client
end

function Terminal:cancel()
  local handle = self.handle
  self.handle = nil
  if handle == nil then return end
  local transport = self.client.transport
  if transport.cancel then pcall(transport.cancel, transport, handle) end
  pcall(self.client.release, self.client, handle)
end

-- Answers the data, or nil and a reason. "offline" means that nobody knows
-- whether the request arrived.
function Terminal:request(method, path, body)
  local made, api = pcall(client, self)
  if not made then return nil, "offline" end
  local sent, handle = pcall(api.send, api, method, path, body, { noAuth = true, maxSeconds = Terminal.SECONDS })
  if not sent or handle == nil then return nil, "offline" end
  self.handle = handle
  local ok, res
  repeat
    ok, res = pcall(api.poll, api, handle)
    if ok and type(res) == "table" and res.status == "pending" then coroutine.yield("pending") end
  until not ok or type(res) ~= "table" or res.status ~= "pending"
  self.handle = nil
  pcall(api.release, api, handle)
  if not ok or type(res) ~= "table" then return nil, "offline" end
  if res.status == "ok" then return res.data end
  local code = res.code or 0
  if code < 400 or code >= 500 or RETRY[code] or type(res.data) ~= "table" then return nil, "offline" end
  return nil, res.err, res.data
end

function Terminal:features()
  local data = self:request("GET", "/global/status")
  return type(data) == "table" and type(data.features) == "table" and data.features or nil
end

function Terminal:join()
  local state = State.of(self.save())
  if state.player then return true end
  local data, why = self:request("POST", "/global/join",
    { version = self.version, name = self.name(), gender = self.gender() })
  if not data then return nil, why end
  local fresh = { player = data.player, token = data.token }
  if not (fresh.player and fresh.token) or not State.valid(fresh) then return nil, "offline" end
  state.player, state.token = fresh.player, fresh.token
  if not self.write() then
    state.player, state.token = nil, nil
    return nil, "not_saved"
  end
  return true
end

function Terminal:call(route, body)
  local joined, why = self:join()
  if not joined then return nil, why end
  local state = State.of(self.save())
  local out = { player = state.player, token = state.token }
  for key, value in pairs(body or {}) do out[key] = value end
  return self:request("POST", "/global/" .. route, out)
end

function Terminal:forget()
  local state = State.of(self.save())
  state.player, state.token = nil, nil
end

return Terminal
