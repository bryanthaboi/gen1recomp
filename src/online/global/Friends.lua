local Live = require("src.online.global.Live")
local State = require("src.online.global.State")

-- Friend Codes and the friends who are in the Wi-Fi Club.
local Friends = setmetatable({}, { __index = Live })
Friends.__index = Friends

Friends.MOST, Friends.RULES = 32, 8

local function whole(value, low, high)
  return type(value) == "number" and value % 1 == 0 and value >= low and value <= high
end

function Friends.code(value) return type(value) == "string" and #value == 12 and not value:find("%D") end

function Friends.new(terminal, gen, game)
  return setmetatable(Live.new(terminal, gen, game), Friends)
end

local function doing(raw)
  if type(raw) ~= "table" then return end
  if raw.busy == true then return { act = raw.act, busy = true } end
  if raw.act == "battle" and whole(raw.rule, 0, Friends.RULES - 1) then
    return { act = "battle", rule = raw.rule, only = raw.only == true }
  end
  if raw.act == "trade" then return { act = "trade", only = raw.only == true } end
end

local function friend(raw)
  if type(raw) ~= "table" or not Friends.code(raw.code) then return end
  if raw.both ~= true then return { code = raw.code } end
  if type(raw.pair) ~= "string" or #raw.pair ~= 32 or raw.pair:find("[^0-9a-f]") or not Live.named(raw.name)
      or not whole(raw.gender, 0, 1) then
    return
  end
  local here = raw.here == true and whole(raw.look, 0, 15)
  return { code = raw.code, pair = raw.pair, name = raw.name, gender = raw.gender, here = here,
    look = here and raw.look or nil, line = here and raw.line or nil, doing = here and doing(raw.doing) or nil }
end

-- ------- what the save keeps

function Friends:kept()
  local state = State.of(self.terminal.save())
  state.friends = state.friends or { list = {} }
  return state.friends
end

function Friends:find(code)
  for i, one in ipairs(self:kept().list) do
    if one.code == code then return one, i end
  end
end

-- Answers the friends, with what is known of each, or nil and a reason.
function Friends:take(data, why)
  if not data then return nil, why end
  if not Friends.code(data.code) or type(data.friends) ~= "table" or #data.friends > Friends.MOST then return nil, "offline" end
  local kept, list, out = self:kept(), {}, {}
  local changed = kept.code ~= data.code or #kept.list ~= #data.friends
  for i, raw in ipairs(data.friends) do
    local one = friend(raw)
    if not one then return nil, "offline" end
    local known = self:find(one.code) or { code = one.code, wins = 0, losses = 0, trades = 0 }
    for _, key in ipairs({ "pair", "name", "look" }) do
      if one[key] ~= nil and one[key] ~= known[key] then known[key], changed = one[key], true end
    end
    if self.gen == 4 and one.gender and known.look ~= one.gender then known.look, changed = one.gender, true end
    one.known, list[i], out[i] = known, known, one
  end
  kept.code, kept.list = data.code, list
  if changed then self.terminal.write() end
  return out
end

-- With a look the player is in the Club, and without one they only read.
function Friends:list(look, line)
  return self:take(self:ask("friends/list", { look = look, line = line }))
end
function Friends:leave() return self:ask("friends/leave", {}) end
function Friends:add(code) return self:take(self:ask("friends/add", { code = code })) end
function Friends:drop(code) return self:take(self:ask("friends/drop", { code = code })) end

-- what is "wins", "losses" or "trades".
function Friends:played(pair, what, date)
  for _, one in ipairs(self:kept().list) do
    if one.pair == pair then
      if what then one[what] = math.min(9999, one[what] + 1) end
      one.last = { date.year, date.month, date.day }
      return self.terminal.write()
    end
  end
end

return Friends
