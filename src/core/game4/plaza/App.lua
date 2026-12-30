-- src/wifi_plaza/wifi_plaza_room.c, src/wifi_plaza/wifi_plaza_player_states.c
local Base = require("src.core.game4.gts.App")
local Client = require("src.online.global.Plaza")
local Data = require("src.core.game4.plaza.Data")
local Input = require("src.core.Input")
local Kit = require("src.core.game4.dex.Kit")
local Link = require("src.core.game4.global.Link")
local Panel = require("src.core.game4.plaza.Panel")
local People = require("src.core.game4.plaza.People")
local Show = require("src.core.game4.plaza.Show")
local Stage = require("src.core.game4.plaza.Stage")
local App = setmetatable({}, {__index=Base})
App.__index = App
for _, part in ipairs{Panel, require("src.core.game4.plaza.Words"), require("src.core.game4.plaza.Talk")} do
  for name, method in pairs(part) do App[name] = method end
end

App.music = 1151
local PARADE = 1153
local DOOR, DECIDE, GOT, JUMP, ACT, DONE = 3, 1501, 1471, 1473, 1500, 1509
local CROWD, SYSTEM = 776, 800
local AGAIN, TRIES, OFTEN, SELDOM, HOLD = 60, 10, 24, 60, 50
local NORTH, SOUTH, WEST, EAST = People.NORTH, People.SOUTH, People.WEST, People.EAST
local KEYS = {{"up",NORTH}, {"down",SOUTH}, {"left",WEST}, {"right",EAST}}
local GAMES = {[39]=0, [40]=1, [41]=2}

function App.open(game, done) return Base.open(game, done, App) end

function App:prepare()
  self.view = 1
  self.data = Data.load(self.cart)
  self.kit = Kit.new(self.cart, self.kit.ui, "a/2/0/7", Panel.sets)
  self:inks()
  self.plaza = Client.new(Link.terminal(self.game), 4, self.game)
  self.wants, self.met, self.playing = {}, {}, {}
end

-- ------- the server: one request at a time, and the long wait gives way.

function App:post(run)
  local want = {run=run}
  self.wants[#self.wants+1] = want
  return want
end
function App:send(run)
  if self.lost then return nil end
  local want = self:post(run)
  repeat self:beat() until want.over or self.lost
  return want.value, want.why
end

local function begin(self, want)
  local work = {want=want, long=want == nil}
  work.poll = Link.job(function()
    if want then return {want.run()} end
    return {self.plaza:wait(self.hall.room, self.hall.rev, HOLD)}
  end)
  self.work = work
end

function App:net()
  if self.lost then return end
  local work = self.work
  if self.wants[1] then self.pausing = 0 end
  if not work and self.pausing and self.pausing > 0 then
    self.pausing = self.pausing-1
    return
  end
  if work and work.long and self.wants[1] then
    self.plaza.terminal:cancel()
    self.work, work = nil, nil
  end
  if not work then
    if self.wants[1] then begin(self, table.remove(self.wants, 1)) elseif self.hall then begin(self) else return end
    work = self.work
  end
  local over, result = work.poll()
  if not over then return end
  self.work = nil
  local value, why = result[1], result[2]
  if type(value) == "table" and value.room then
    self.failed = 0
    self:absorb(value)
  elseif value == nil and work.long then
    self.failed = (self.failed or 0)+1
    if why ~= "offline" and why ~= "rate_limited" and why ~= "busy" or self.failed > TRIES then self.lost = true end
    self.pausing = AGAIN*2^math.min(4, self.failed)
  elseif value == nil and (why == "gone" or why == "no_room") then self.lost = true end
  if value ~= nil then self.pausing = self.hall and self.hall.talk and OFTEN or SELDOM end
  local want = work.want
  if want then want.value, want.why, want.over = value, why, true end
end

function App:visitor(slot) return self.guests and self.guests[slot] end

-- What the server says replaces what was known.
function App:absorb(room)
  local first, before = self.hall == nil, self.guests or {}
  self.hall, self.guests = room, {}
  for _, one in ipairs(room.visitors) do
    local known = before[one.slot]
    if known and (known.number ~= one.number or known.name ~= one.name) then known = nil end
    if known then for k, v in pairs(one) do known[k] = v end else known = one end
    known.heard = known.heard or one.plays
    self.guests[one.slot] = known
  end
  self.own = self.guests[room.slot] or self.own
  if self.card and self.card ~= self.own and self.guests[self.card.slot] ~= self.card then self:hold(nil) end
  if not first then self.show:schedule(room.plan, room.at) end
end

-- ------- the others: src/wifi_plaza/wifi_plaza_player_states.c:2422

local function home(self, slot)
  local n = 0
  while true do
    local x, y = self.data.map:find(slot+4, n)
    if not x then return end
    if not self.data.map:blocked(x, y) and not self.people:at(x, y) then return x, y end
    n = n+1
  end
end

function App:crowd()
  for _, who in ipairs({unpack(self.people.list)}) do
    if who.slot and who ~= self.me then
      local guest = self.guests[who.slot]
      if guest ~= who.guest and not who.leaving then
        who.leaving = true
        who:wander(false)
        who:depart()
      end
      if who.gone then self.people:remove(who) end
    end
  end
  for slot, guest in pairs(self.guests) do
    if guest ~= self.own and not self.people:of(slot) then
      local x, y = home(self, slot)
      if x then
        local who = self.people:add(self.data.looks[guest.look].sprite, x, y, SOUTH, slot)
        who.guest = guest
        who:arrive()
        who:wander(true)
      end
    end
    if guest ~= self.own and guest.plays > guest.heard then
      guest.heard = guest.plays
      local who = self.people:of(slot)
      if who and not who:busy() then self:perform(who, guest) end
    end
  end
end

function App:perform(who, guest)
  guest.playing, who.plays = 90, 0
  self.playing[who] = guest
  who.held = who.stroll
  who:wander(false)
  self.game:effect(self.data.toys[guest.toy])
end
local function perform(self)
  local audio = self.game.audio
  for who, guest in pairs(self.playing) do
    who.plays, guest.playing = who.plays+1, guest.playing-1
    local sound = audio and audio.effectPlaying and audio:effectPlaying(self.data.toys[guest.toy])
    if guest.playing <= 0 or who.plays > 20 and not sound then
      guest.playing, who.plays = nil, nil
      self.playing[who] = nil
      if who.held then who:wander(true) end
      who.held = nil
    end
  end
end

function App:frame()
  self:net()
  if not self.show then return end
  if self.pushed and self.pushed > 0 then self.pushed = self.pushed-1 end
  self.show:update()
  self:crowd()
  perform(self)
  self.people:update()
  if self.guide then
    self.guide.hops = self.show:lighting() and not self.show:closing() and not self.show:parade() and not self.guide.speaks
  end
  if self.follow then self.stage:look(self.me:place()) end
  local audio = self.game.audio
  if self.show:parade() and not self.marching then
    self.marching = true
    if audio then audio:play(PARADE, true) end
  end
end

-- ------- coming in: src/wifi_plaza/wifi_plaza_player_states.c:942

function App:rest(who) repeat self:beat() until not (who or self.me):busy() end
function App:walk(dir)
  self.me:step(dir)
  self:rest()
end

local function kinds(self)
  local rows = {self:line(7)}
  for i, kind in ipairs(self.data.types) do rows[i+1] = self:line({735, kind}) end
  while true do
    self:say(#self.chosen == 0 and 5 or 10, nil, true)
    local n = self:pick(rows, {cancel=1})
    if n == 1 then return end
    local kind = self.data.types[n-1]
    self:say(8, {self:line({735, kind})}, true)
    if self:ask() then
      self:effect("select")
      return kind
    end
  end
end

function App:arrival()
  local x, y = self.data.map:find(DOOR)
  self.me = self.people:add(self.data.looks[self.own.gender].sprite, x, y, SOUTH, self.own.slot)
  self.stage:look(16*x, 0, 16*y+16)
  self.me:arrive()
  self:fade(0,3)
  self:rest()
  self.follow = true
  self:wait(16)
  self:walk(NORTH)
  self:walk(NORTH)
  self.me:turn(EAST)
  self:rest()
  self:walk(EAST)
  self:say(0)
  self.panel = true
  self.game:effect(GOT)
  self:say(1, {self.own.name, self:toyName(self.own.toy)})
  repeat local key, tap = self:beat() until key == "z" or key == "x" or tap
  self:say(4)
  self:hold(self.own)
  self.chosen = {}
  for _ = 1, 2 do
    local kind = kinds(self)
    if not kind then break end
    self.game:effect(DONE)
    self.chosen[#self.chosen+1] = kind
    local room, types = self.hall.room, {unpack(self.chosen)}
    self.own.types = types
    self:send(function() return self.plaza:types(room, types) end)
  end
  local a, b = self.chosen[1], self.chosen[2]
  if a then self:say(b and a ~= b and 11 or 12, {self:line({735, a}), b and self:line({735, b})}) end
  self:tell(2)
end

function App:hold(card)
  if self.card == card then return end
  local who = self.card and self.card ~= self.own and self.people:of(self.card.slot)
  if who and not self.playing[who] then who:wander(true) end
  self.card = card
end

-- ------- walking about: src/wifi_plaza/wifi_plaza_player_states.c:1337

function App:face(guest)
  local who = self.people:of(guest.slot)
  if not who then return end
  local dx, dy = who.cx-self.me.cx, who.cy-self.me.cy
  if math.abs(dx) > math.abs(dy) then
    self.me.dir, who.dir = dx > 0 and EAST or WEST, dx > 0 and WEST or EAST
  elseif dy ~= 0 then
    self.me.dir, who.dir = dy > 0 and SOUTH or NORTH, dy > 0 and NORTH or SOUTH
  end
end

local function talkTo(self, who, run)
  local strolls = who and who.stroll
  if who then who:wander(false) end
  self:hold(nil)
  run()
  self:hush()
  self.list = nil
  if who and strolls and not who.leaving then who:wander(true) end
end

function App:back(dir)
  self.me:step(dir)
  self:rest()
end

function App:exit()
  self.game:effect(DECIDE)
  self:say(65)
  self:say({SYSTEM, 25})
  local yes = self:ask(true)
  self:hush()
  if yes then return self:goodbye() end
  self:back(NORTH)
end

function App:goodbye()
  self.follow, self.leaving = nil, true
  local over
  self.me:depart(function() over = true end)
  repeat self:beat() until over
end

-- src/wifi_plaza/wifi_plaza_player_states.c:1583, for what the port doesn't have.
function App:refuse()
  if self.show:closing() then self:tell({CROWD, 22}, {self:line({755, 5})}) else self:tell({CROWD, 20}) end
end

function App:activity(n)
  local name = self:line({755, n})
  while true do
    self:say({CROWD, 0}, {name})
    local pick = self:pick({self:line({CROWD, 1}), self:line({CROWD, 2}), self:line({CROWD, 3})}, {})
    self:hush()
    if pick == 2 then self:tell({CROWD, 34+n}, {name})
    else
      if pick == 1 then self:refuse() end
      return self:back(SOUTH)
    end
  end
end

function App:counter()
  if self.show:closing() then return self:tell(3) elseif self.show:parade() then return self:tell(78) end
  self:say(15)
  local at = 1
  while true do
    self:say(16)
    local ids = {31,32,33,34,35,40,36,37}
    local rows = {}
    for i, id in ipairs(ids) do rows[i] = self:line(id) end
    at = self:pick(rows, {at=at})
    if at == 8 then return self:tell(22) end
    if at == 2 or at == 7 then
      local bank, from = at == 2 and 755 or 753, at == 2 and 24 or 27
      rows = {}
      for i = 0, 2 do rows[i+1] = self:line({bank, i}) end
      rows[4] = self:line(37)
      local n = self:pick(rows, {})
      if n < 4 then self:say(from+n-1, {rows[n]}) end
    else self:say(({23,nil,18,19,20,30})[at]) end
  end
end

function App:desk()
  if self.show:closing() then return self:tell(3) elseif self.show:parade() then return self:tell(78) end
  self:tell(next(self.met) and 76 or 75)
end

function App:survey()
  local guide = self.guide
  guide.speaks = true
  self:wait()
  guide.dir = ({[NORTH]=SOUTH, [SOUTH]=NORTH, [WEST]=EAST, [EAST]=WEST})[self.me.dir]
  if self.show:closing() then self:tell(3) else self:refuse() end
  guide.dir, guide.speaks = SOUTH, nil
end

-- What is new in the room: src/wifi_plaza/wifi_plaza_news.c
function App:headlines()
  local lines, soon = {}, self.show:soon()
  if self.show:closing() then lines[1] = self:line({757, 17}) end
  if soon then lines[#lines+1] = self:line({757, 15}, {self:line({753, soon})}) end
  for i = #self.hall.news, 1, -1 do
    local one = self.hall.news[i]
    lines[#lines+1] = one.kind == "toy" and self:line({757, 8}, {one.who, one.other, self:toyName(one.toy)})
      or self:line({757, 7}, {one.who, one.other})
  end
  return lines
end
function App:news()
  local lines = self:headlines()
  self.board = {at=1, lines=lines}
  repeat
    local key, tap = self:beat()
    local most = math.max(1, #lines-4)
    if key == "up" then self.board.at = math.max(1, self.board.at-1)
    elseif key == "down" then self.board.at = math.min(most, self.board.at+1) end
  until key == "z" or key == "x" or tap
  self:effect("select")
  self.board = nil
end

function App:ride(side)
  local show, me = self.show, self.me
  if not show:parade() then
    self:back(SOUTH)
    return self:tell({CROWD, show:closing() and 33 or 30})
  end
  local index = show:next(16*me.cx, side)
  if not index then
    self:back(SOUTH)
    return self:tell({CROWD, 32})
  end
  self:say({CROWD, 31}, nil, true)
  self.busy = true
  repeat
    local key = self:beat()
    if key == "x" or key == "down" then
      self.busy = nil
      self:hush()
      return self:back(SOUTH)
    end
  until show:here(index, 16*me.cx, side)
  self.busy = nil
  self:hush()
  self.follow, self.leaving = nil, true
  show.riding = index
  self.game:effect(JUMP)
  local x, _, z = me:place()
  for n = 1, 24 do
    local _, high, to = show:seat(index, side)
    local at = {x, high*n/24, z+(n > 4 and (to-z)*(n-4)/20 or 0)}
    self.stage:look(unpack(at))
    me.ride = {at[1], at[2]+16*math.sin(math.pi*n/24), at[3]}
    me.spin = true
    self:beat()
  end
  me.spin, me.dir = nil, WEST
  local n, out = 0, 0
  repeat
    n = n+1
    local at = {show:seat(index, side)}
    if out == 0 then self.stage:look(unpack(at)) end
    if n <= 16 then at[2] = at[2]+3*math.sin(math.pi*(n%8)/8) end
    me.ride = at
    if at[1] < 96 then out = out+1 end
    self:beat()
  until out > 120
end

function App:stand(tile)
  if tile == 1 then self:exit()
  elseif tile >= 33 and tile <= 35 then self:ride(35-tile)
  elseif tile >= 6 and tile <= 32 or tile == 44 then
    self:refuse()
    self:back(SOUTH)
  else return false end
  return true
end

function App:check(tile)
  if GAMES[tile] then self:activity(GAMES[tile])
  elseif tile == 36 then self:tell(self.show:closing() and 3 or self.show:parade() and 78 or 2)
  elseif tile == 37 then self:counter()
  elseif tile == 38 then self:desk()
  elseif tile == 43 then self:survey()
  else return false end
  return true
end

function App:pressed()
  for _, row in ipairs(KEYS) do if Input:isDown(row[1]) then return row[2] end end
end

function App:roam()
  while not self.leaving do
    local key, tap = self:beat()
    if self.game.extraKey == "c" then key, self.game.extraKey = key or "c", nil end
    if self.lost or self.show.ms >= self.hall.over then return self:shutdown() end
    if self.show:closing() and not self.warned then
      self.warned = true
      self:tell(70)
    end
    local me, map = self.me, self.data.map
    if me:busy() then
      if self.card then self:hold(nil) end
    elseif not self.playing[me] then
      local talk = self.hall.talk
      local tile, x, y = map:attr(me.cx, me.cy), me:ahead()
      local front, who, held = map:attr(x, y), self.people:at(x, y), self:pressed()
      local guest = who and who.guest
      if self:stand(tile) then self:hush()
      elseif tap and self:press(tap[1], tap[2]) then
        local room = self.hall.room
        self:perform(me, self.own)
        self:post(function() return self.plaza:play(room) end)
      elseif talk and not talk.mine and talk.stage == "ask" and talk.id ~= self.answered then
        self.answered = talk.id
        talkTo(self, self.people:of(talk.with), function() self:meet(talk) end)
      elseif key == "z" and guest and not who:busy() and not self.playing[who] then
        talkTo(self, who, function()
          self:effect("select")
          self:start(guest)
        end)
      elseif key == "z" and me.dir == NORTH and front >= 2 and front <= 5 then self.show:touch(x, y)
      elseif key == "z" and not guest and self:check(front) then self:hush()
      elseif held == me.dir and held == NORTH and (GAMES[front]) then self:activity(GAMES[front])
      elseif held == me.dir and guest and not self.card and not who:busy() then
        who:wander(false)
        self:hold(guest)
      elseif key == "c" then
        if not self.card then self:hold(self.own) elseif self.card == self.own then self:hold(nil) end
        self.game:effect(ACT)
      elseif held and held ~= me.dir then me:turn(held)
      elseif held then me:step(held, Input:isDown("b")) end
    end
  end
end

function App:shutdown()
  self.list, self.leaving = nil, true
  if self.lost and self.show.ms < self.hall.over and not self.show:closing() then self:tell({SYSTEM, 14}) else self:tell(70) end
  self:goodbye()
end

function App:main()
  local p = self.player
  local look = Data.look(self.data, p.avatarClass or 0, p.sprite == 97)
  local toy = math.random(0, Client.TOYS-1)
  local want = self:post(function() return self.plaza:enter(look, toy, (p.trainerId or 0)%65536) end)
  repeat self:wait() until want.over
  if not want.value then
    self.dark = 0
    self:tell({SYSTEM, 14})
    return self:close()
  end
  local room = self.hall
  self.show = Show.new(self.game, self.data, room.season, room.kind)
  self.show:schedule(room.plan, room.at)
  self.show:enter()
  self.people = People.new(self.game, self.data.map)
  for _, one in ipairs(self.data.persons) do
    local x, y = self.data.map:find(one.tag)
    if x then
      local who = self.people:add(one.sprite, x, y, one.dir)
      if one.guide then self.guide = who end
    end
  end
  self.stage = Stage.new(self.game, self.show)
  self:arrival()
  self:roam()
  self.wants = {}
  self:send(function() return self.plaza:leave() end)
  self:fade(16,3)
  self:close()
end

function App:close()
  self.plaza.terminal:cancel()
  if self.show then self.show:quiet() end
  if self.stage then self.stage:release() end
  if self.sepia then self.sepia:release() end
  Base.close(self)
end

-- ------- drawing

function App:upperScreen()
  local g = love.graphics
  if self.stage then self.stage:draw(self.people:views(self.game.scene.actors)) else
    g.setColor(0,0,0)
    g.rectangle("fill",0,0,256,192)
    g.setColor(1,1,1)
  end
  if self.board then
    self.game.hud:window(8, 8, 240, 176)
    self:put(self:line({757, 0}), 128, 12, nil, "center")
    local y = 32
    for i = self.board.at, #self.board.lines do
      for _, line in ipairs(self.game.hud.font:wrap(self.board.lines[i], 224)) do
        if y <= 168 then self:put(line, 16, y) end
        y = y+16
      end
      y = y+4
    end
  end
  self:speech()
  self:lists()
  self:shut(self.dark)
end
function App:lowerScreen()
  self:panels()
  self:shut(self.dark)
end
function App:draw()
  local game = self.game
  love.graphics.setColor(1,1,1)
  if self:dual() then
    game:screen(1)
    self:upperScreen()
    game:screen(2)
    self:lowerScreen()
  elseif self.view == 1 then self:upperScreen() else self:lowerScreen() end
  love.graphics.setColor(1,1,1)
end

return App
