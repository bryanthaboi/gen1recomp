local Avatars = require("src.online.union.Avatars")
local Participant = require("src.online.union.Participant")
local Room = require("src.online.union.Room")

local Session = {}
Session.__index = Session

Session.CONNECT_SECONDS = 20
Session.FADE = 0.35
Session.FADE_STEP = 1 / 16
Session.TAG_RANGE = 2

local STEP = { up = { 0, -1 }, down = { 0, 1 }, left = { -1, 0 }, right = { 1, 0 } }

local function now()
  local t = love and love.timer and love.timer.getTime
  return t and t() or os.clock()
end

local function look(p, host)
  return Avatars.resolve(p, { version = host.version })
end

function Session.new(game, host, opts)
  opts = opts or {}
  local client = opts.client or require("src.online.Client")
  return setmetatable({
    game = game, host = host, ui = host.ui, client = client, connect = opts.connect,
    room = opts.room or Room.new({ client = client }),
    state = "idle", lost = false, bySlot = {}, pending = {}, notices = {}, seen = {}, abandoned = {},
  }, Session)
end

function Session:start()
  local cs = self.client.state()
  if cs == "online" then return self:join() end
  self.state, self.since = "connecting", now()
  if cs == "connecting" or cs == "reconnecting" then return end
  local ctx = self.host:ctx()
  local profile = Room.buildProfile(ctx)
  if not profile then return self:fail("profile") end
  local okCall, ok = pcall((self.connect or require("src.online.Connect")).start, {
    source = "game", version = ctx.version, trainerName = ctx.name, profiles = { profile },
    presence = { where = "game", status = "idle" },
  })
  if not (okCall and ok) then return self:fail("offline") end
  self:notice({ kind = "connecting" })
end

function Session:join()
  local ok, err = self.room:join(self.host:ctx())
  if not ok then return self:fail(err and err.error or "profile") end
  self.state = "joined"
end

function Session:leaveRoom()
  if self.room.state ~= "idle" and self.room.state ~= "left" then self.room:leave() end
end

function Session:fail(code)
  self:clear()
  self:leaveRoom()
  self.state, self.err, self.lost = "offline", code, false
  self:notice({ kind = "error", code = code })
end

function Session:notice(n)
  for i = #self.notices, 1, -1 do
    local kind = self.notices[i].kind
    if kind == "connecting" or kind == "lost" then table.remove(self.notices, i) end
  end
  self.notices[#self.notices + 1] = n
end

function Session:idle()
  return not self.open and not self.activity and self.host:idle()
end

function Session:blocked(x, y)
  local at = self.host:player()
  return at.x == x and at.y == y or at.tx == x and at.ty == y
end

function Session:spawn(p)
  local x, y, dir = self.host:cell(p.slot)
  if not x then return end
  self:despawn(p.slot)
  if self:blocked(x, y) then
    self.pending[p.slot] = p
    return
  end
  local e = { unionSlot = p.slot, participant = p, x = x, y = y, dir = dir, home = dir,
    avatar = look(p, self.host), alpha = self.lost and Session.FADE or 0 }
  self.bySlot[p.slot] = e
  self.host:add(e)
end

function Session:despawn(slot)
  self.pending[slot] = nil
  local e = self.bySlot[slot]
  if not e then return end
  self.host:remove(e)
  if self.tagged == e then self.tagged = nil end
  self.bySlot[slot] = nil
end

function Session:clear()
  for slot in pairs(self.bySlot) do self:despawn(slot) end
  self.pending = {}
end

function Session:apply(diff)
  for _, p in ipairs(diff.left or {}) do
    local held = self.bySlot[p.slot] and self.bySlot[p.slot].participant or self.pending[p.slot]
    if held and held.id == p.id then self:despawn(p.slot) end
  end
  for _, p in ipairs(diff.joined or {}) do self:spawn(p) end
  for _, p in ipairs(diff.changed or {}) do
    local e = self.bySlot[p.slot]
    if e then
      local old = e.participant
      e.participant = p
      if Avatars.key(old) ~= Avatars.key(p) or Avatars.pickKey(old) ~= Avatars.pickKey(p) then
        e.avatar = look(p, self.host)
      end
    elseif self.pending[p.slot] then
      self.pending[p.slot] = p
    end
  end
end

function Session:retryPending()
  local ready = {}
  for slot, p in pairs(self.pending) do
    local x, y = self.host:cell(slot)
    if not self:blocked(x, y) then ready[#ready + 1] = p end
  end
  for _, p in ipairs(ready) do self:spawn(p) end
end

function Session:entity(slot) return self.bySlot[slot] end

function Session:at(x, y)
  for _, e in pairs(self.bySlot) do
    if e.x == x and e.y == y then return e end
  end
end

function Session:pickTagged()
  local at = self.host:player()
  local d = STEP[at.dir] or STEP.down
  local best, bestD = self:at(at.x + d[1], at.y + d[2]), nil
  if not best then
    for _, e in pairs(self.bySlot) do
      local dist = math.abs(e.x - at.x) + math.abs(e.y - at.y)
      if dist <= Session.TAG_RANGE and (not bestD or dist < bestD
          or dist == bestD and e.unionSlot < best.unionSlot) then
        best, bestD = e, dist
      end
    end
  end
  self.tagged = best
end

function Session:watchLink()
  local cs = self.client.state()
  if cs == "online" then
    self.lost = false
  elseif cs == "reconnecting" or cs == "connecting" then
    if not self.lost then
      self.lost = true
      self:notice({ kind = "lost" })
    end
  else
    self:fail("lost")
  end
end

function Session:watchActivity()
  local xr = self.room:xgRoom()
  if self.activity then
    if self.activity.done then
      self.activity = nil
      self.room:dropPrep()
    end
    return
  end
  if not xr or self.open then return end
  for handle in pairs(self.abandoned) do
    if handle.room and handle.room == xr.room then
      self.abandoned[handle] = nil
      local prep = self.room:prep()
      if prep then
        prep:cancel("cancel")
        prep:leave()
      end
      self.room:dropPrep()
      return
    end
  end
  if self.closedRoom == xr.room then return end
  self.closedRoom = xr.room
  self.activity = require("src.ui.union.ds.Activity").begin(self, xr.mode or (xr.xg and xr.xg.mode))
end

function Session:watchInvites()
  if not self:idle() then return end
  for _, inv in ipairs(self.room:incoming()) do
    if not self.seen[inv.id] then
      self.seen[inv.id] = true
      return require("src.ui.union.ds.Talk").prompt(self, inv)
    end
  end
end

function Session:pumpNotices()
  while self.notices[1] and (self.notices[1].kind == "lost" and not self.lost
      or self.notices[1].kind == "connecting" and self.state ~= "connecting") do
    table.remove(self.notices, 1)
  end
  if not self.notices[1] or not self:idle() then return end
  require("src.ui.union.ds.Talk").notice(self, table.remove(self.notices, 1))
end

function Session:update()
  if self.state == "idle" then self:start() end
  if self.state == "connecting" then
    local cs = self.client.state()
    if cs == "online" then
      self:join()
    elseif cs == "error" or now() - self.since > Session.CONNECT_SECONDS then
      self:fail("offline")
    end
  end
  if self.state == "joined" then self:watchLink() end
  if self.state == "joined" then
    local diff = self.room:poll()
    self:apply(diff)
    if diff.error then
      self:fail(diff.error.error)
    else
      self:retryPending()
      self:watchActivity()
      self:watchInvites()
    end
  end
  local goal = self.lost and Session.FADE or 1
  for _, e in pairs(self.bySlot) do
    if e.alpha < goal then e.alpha = math.min(goal, e.alpha + Session.FADE_STEP)
    else e.alpha = math.max(goal, e.alpha - Session.FADE_STEP) end
    self.host:sync(e)
  end
  self:pickTagged()
  self:pumpNotices()
end

function Session:face(e)
  local at = self.host:player()
  local dx, dy = at.x - e.x, at.y - e.y
  if math.abs(dx) > math.abs(dy) then e.dir = dx > 0 and "right" or "left"
  else e.dir = dy > 0 and "down" or "up" end
  self.host:sync(e)
end

function Session:talk(e)
  if self.open or self.activity then return end
  self:face(e)
  require("src.ui.union.ds.Talk").open(self, e)
end

function Session:board(kind)
  if self.open or self.activity then return end
  require("src.ui.union.ds.Board")[kind](self)
end

function Session:uiOpen(kind) self.open = kind end
function Session:atOrigin(save) return self.host:atOrigin(save) end

function Session:uiDone()
  self.open = nil
  for _, e in pairs(self.bySlot) do e.dir = e.home end
end

function Session:close()
  if self.activity then self.activity:abort("left") end
  self.activity = nil
  self:clear()
  if self.boardEntry then
    self.boardEntry = nil
    self.room:setBoard(false)
  end
  self:leaveRoom()
  self.ui:clear()
  self.state = "closed"
end

function Session:drawTags()
  local Tag = require("src.ui.union.ds.Tag")
  local list = {}
  for _, e in pairs(self.bySlot) do list[#list + 1] = e end
  table.sort(list, function(a, b)
    if (a == self.tagged) ~= (b == self.tagged) then return b == self.tagged end
    return a.y < b.y or a.y == b.y and a.unionSlot < b.unionSlot
  end)
  for _, e in ipairs(list) do
    local x, y = self.host:project(e)
    if x then
      Tag.draw(self.ui.skin, x, y - Avatars.artHeight(e.avatar), e.participant.name,
        Participant.badgeDigit(e.participant), e == self.tagged)
    end
  end
end

return Session
