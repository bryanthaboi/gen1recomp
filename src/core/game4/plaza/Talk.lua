-- src/wifi_plaza/wifi_plaza_talk.c
local Talk = {}

local BANK, HOURS = 766, 767
local HELLO, HERE, SHARED, TAKE, SAME, CHAT, FIRST, STOP = 0, 1, 2, 3, 4, 5, 6, 126
local QUESTIONS, ANSWERS = 30, 4
local QUIET = 450
local GOT = 1471

local function t(id) return {BANK, id} end

local function hello()
  local hour = os.date("*t").hour
  return hour >= 4 and hour < 11 and 0 or hour >= 11 and hour < 19 and 1 or 2
end
-- src/wifi_plaza/wifi_plaza_talk.c:148, English to English.
function Talk:greet()
  local words = self:line({HOURS, hello()})
  self:tell(t(32), {words, words})
end

function Talk:toyName(toy) return self:line({756, toy}) end

function Talk:talking(id)
  local talk = self.hall.talk
  return talk and talk.id == id and talk or nil
end

-- The next thing the other one says, or nil when nobody is there any more.
function Talk:hear(chat)
  local waited, shown = 0, false
  while true do
    local talk, n = self:talking(chat.id), 0
    if not talk then return end
    for _, turn in ipairs(talk.turns) do
      if not turn[1] then
        n = n+1
        if n > chat.heard then
          chat.heard = n
          if shown then self:hush() end
          return turn[2]
        end
      end
    end
    waited = waited+1
    if waited == QUIET then
      self:say(t(684), {chat.who.name})
      shown = true
    end
    self:beat()
  end
end

function Talk:turn(chat, value)
  local room, id = self.hall.room, chat.id
  return self:send(function() return self.plaza:turn(room, id, value) end) ~= nil
end

local function gone(self, chat)
  self:tell(t(45), {chat.who.name})
end
local function bye(self, chat) self:tell(t(43), {chat.who.name}) end

local function stop(self)
  local room = self.hall.room
  self:send(function() return self.plaza:stop(room) end)
end

local function begin(self, chat)
  local known = self.met[chat.who.name..chat.who.number]
  self.met[chat.who.name..chat.who.number] = true
  self:tell(t(known and 41 or 40), {chat.who.name, self.own.name})
end

local function same(self, chat, mine, theirs)
  if theirs ~= STOP then self:tell(t(mine == theirs and 51 or chat.mine and 50 or 52), {chat.who.name}) end
end

-- What the other one answered: src/wifi_plaza/wifi_plaza_talk.c, messages 236 to 356.
local function answered(self, chat, value) self:tell(t(value == STOP and 356 or 236+value-FIRST), {chat.who.name}) end

local function share(self, chat)
  local who = chat.who
  if self.own.toy == who.toy then
    self:turn(chat, SAME)
    self:tell(t(507), {who.name, self:toyName(who.toy)})
    self:hear(chat)
    return "over"
  end
  self:say(t(508), {who.name, self:toyName(self.own.toy), self:toyName(who.toy)})
  if self:pick({self:line(t(518)), self:line(t(517))}, {}) ~= 1 then return end
  local room, id, toy = self.hall.room, chat.id, who.toy
  if not self:send(function() return self.plaza:toy(room, id) end) or not self:turn(chat, TAKE) then return "gone" end
  self:tell(t(510), {who.name, self:toyName(toy)})
  self.game:effect(GOT)
  if not self:hear(chat) then return "gone" end
end

local function question(self, chat)
  local all, picked, rows = {}, {}, {}
  for i = 0, QUESTIONS-1 do all[i+1] = i end
  for i = 1, 4 do
    picked[i] = table.remove(all, math.random(#all))
    rows[i] = self:line(t(519+picked[i]))
  end
  if not self:turn(chat, CHAT) or not self:hear(chat) then return "gone" end
  self:say(t(506), {self.own.name})
  local q = picked[self:pick(rows, {cancel=1})]
  self:hush()
  self:say(t(477+q), {chat.who.name})
  rows = {}
  for i = 1, ANSWERS do rows[i] = self:line(t(114+ANSWERS*q+i)) end
  local mine = FIRST+ANSWERS*q+self:pick(rows, {cancel=1})-1
  self:hush()
  if not self:turn(chat, mine) then return "gone" end
  self:tell(t(357+mine-FIRST), {chat.who.name})
  self:tell(t(85+q), {chat.who.name})
  local theirs = self:hear(chat)
  if not theirs then return "gone" end
  answered(self, chat, theirs)
  same(self, chat, mine, theirs)
end

-- src/wifi_plaza/wifi_plaza_talk.c, the one who asked.
function Talk:start(who)
  local room, slot = self.hall.room, who.slot
  local ok = self:send(function() return self.plaza:invite(room, slot) end)
  local id = ok and self.hall.talk and self.hall.talk.mine and self.hall.talk.id
  while id and self:talking(id) and self:talking(id).stage == "ask" do self:beat() end
  if not id or not self:talking(id) then return self:tell(t(42)) end
  local chat = {id=id, who=who, heard=0, mine=true}
  self:greet()
  self:greet()
  if not self:turn(chat, HELLO) or not self:hear(chat) then return gone(self, chat) end
  begin(self, chat)
  self:say(t(46), {who.name})
  while true do
    local n = self:pick({self:line(t(515)), self:line(t(516)), self:line(t(517))}, {})
    self:hush()
    if not self:talking(id) then return gone(self, chat) end
    if n == 3 then
      stop(self)
      return bye(self, chat)
    end
    local result
    if n == 1 then result = share(self, chat) else result = question(self, chat) end
    if result == "gone" then return gone(self, chat) end
    if result == "over" then
      stop(self)
      return bye(self, chat)
    end
    self:say(t(54), {who.name})
  end
end

local function reply(self, chat)
  self:turn(chat, HERE)
  self:say(t(687), {chat.who.name})
  local theirs = self:hear(chat)
  self:hush()
  if not theirs or theirs < FIRST or theirs >= STOP then return "gone" end
  local q = math.floor((theirs-FIRST)/ANSWERS)
  self:tell(t(55+q), {chat.who.name})
  self:tell(t(85+q), {chat.who.name})
  answered(self, chat, theirs)
  self:say(t(477+q), {chat.who.name})
  local rows = {}
  for i = 1, ANSWERS do rows[i] = self:line(t(114+ANSWERS*q+i)) end
  rows[5] = self:line(t(235))
  local n = self:pick(rows, {cancel=5})
  self:hush()
  local mine = n == 5 and STOP or FIRST+ANSWERS*q+n-1
  if not self:turn(chat, mine) then return "gone" end
  if mine == STOP then self:tell(t(49), {chat.who.name}) else
    self:tell(t(357+mine-FIRST), {chat.who.name})
    same(self, chat, mine, theirs)
  end
  self:say(t(53), {chat.who.name})
end

-- The one who was asked.
function Talk:meet(talk)
  local who = self:visitor(talk.with)
  local room, id = self.hall.room, talk.id
  if not who or not self:send(function() return self.plaza:answer(room, id, true) end) or not self:talking(id) then return end
  self:face(who)
  local chat = {id=id, who=who, heard=0}
  self:greet()
  self:greet()
  if not self:hear(chat) or not self:turn(chat, HELLO) then return gone(self, chat) end
  begin(self, chat)
  self:say(t(47), {who.name})
  while true do
    local value = self:hear(chat)
    self:hush()
    if not value then return bye(self, chat) end
    if value == TAKE then
      self:tell(t(511), {who.name, self:toyName(self.own.toy)})
      self:tell(t(512), {who.name, self:toyName(self.own.toy)})
      self:tell(t(513), {who.name, self:toyName(self.own.toy)})
      self.game:effect(GOT)
      self:tell(t(514), {who.name})
      if not self:turn(chat, SHARED) then return gone(self, chat) end
      self:say(t(53), {who.name})
    elseif value == SAME then
      self:tell(t(507), {who.name, self:toyName(who.toy)})
      self:turn(chat, SHARED)
      return bye(self, chat)
    elseif value == CHAT then
      if reply(self, chat) == "gone" then return gone(self, chat) end
    end
  end
end

return Talk
