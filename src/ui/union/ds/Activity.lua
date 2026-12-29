local Flow = require("src.ui.union.Flow")
local Text = require("src.ui.union.ds.Text")

local Activity = {}
Activity.__index = Activity

Activity.screens = { battle = nil, trade = nil }

local function peerOf(room)
  local xr = room:xgRoom()
  local seat = room.client.seat and room.client.seat()
  for _, row in ipairs(xr and xr.players or {}) do
    if row.seat ~= seat then
      local av = type(row.avatar) == "table" and row.avatar or {}
      return { id = row.id, name = av.name or row.name or "?", gen = row.gen, game = av.version, seat = row.seat,
        gender = av.gender }
    end
  end
  return { name = "?" }
end

function Activity.begin(session, mode)
  if not Activity.installed then
    Activity.installed = true
    Flow.install(Activity)
  end
  local self = setmetatable({
    session = session, game = session.game, room = session.room, ui = session.ui,
    mode = mode == "trade" and "trade" or "battle", prep = session.room:prep(), peer = peerOf(session.room),
    state = "preparing", done = false,
  }, Activity)
  session:uiOpen("activity")
  self.waiter = self.ui:hold(Text.say(self.mode == "trade" and "readyTrade" or "readyBattle", self.peer.name),
    function(_, key) self:tick(key) end)
  return self
end

function Activity:closeUi()
  if self.waiter then self.waiter:close() end
  self.waiter = nil
end

function Activity:finish(why, text)
  if self.done then return end
  local gen = self.session.host.gen
  if why == "go" and not self.launched then
    self.state = "battle"
    self:closeUi()
    if Flow.launch(self, gen) then return end
    why, text = "error", require("src.ui.g3u.Launch").resultText(gen, "error")
  end
  self.why, self.state = why, "done"
  self:closeUi()
  Flow.leaveRoom(self)
  local function after()
    self.done = true
    self.session:uiDone()
  end
  if text then self.ui:say(text, after) else after() end
end

function Activity:drop(why)
  self.prep:cancel(why)
  self.prep:leave()
end

function Activity:abort(why)
  if self.done then return end
  if self.prep and self.prep:open() then self:drop(why) end
  self:closeUi()
  self.state, self.why, self.done = "done", why, true
end

function Activity:handle(e)
  if e.kind == "closed" then
    if e.seat ~= nil and e.seat == self.prep:seat() then
      self:finish("closed", Text.say("cancelled"))
    else
      self.ui.skin:sfx("wrong")
      self:finish("peer", Text.say("peerCancel", self.peer.name))
    end
    return true
  elseif e.kind == "blocked" then
    self:drop("blocked")
    self:finish("blocked", Text.say("mismatch"))
    return true
  end
end

function Activity:tick(key)
  if self.done or self.state == "done" then return end
  if not self.prep then return self:finish("gone", Text.say("cancelled")) end
  for _, e in ipairs(self.prep:poll()) do
    if self:handle(e) then return end
  end
  if self.prep.state == "prep" and self.state == "preparing" then
    self.state = "ready"
    self:closeUi()
    return Activity.screens[self.mode](self)
  end
  if key == "b" then
    self:drop("cancel")
    self.ui.skin:sfx("cancel")
    self:finish("cancel", Text.say("cancelled"))
  end
end

return Activity
