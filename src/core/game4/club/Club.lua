-- src/wifi_club/wifi_club_app.c. One waits for something and a friend joins in.
local App = require("src.core.game4.gts.App")
local Friends = require("src.online.global.Friends")
local Gts = require("src.online.global.Gts")
local Kit = require("src.core.game4.dex.Kit")
local Link = require("src.core.game4.global.Link")
local Match = require("src.core.game4.club.Match")
local TalkClient = require("src.online.global.Talks")
local Connection = require("src.core.game4.field.WifiClub")
local Club = setmetatable({}, {__index=App})
Club.__index = Club
for name, method in pairs(require("src.core.game4.club.Swap")) do Club[name] = method end

Club.music = 1149
Club.answers = {200, 248, 80, 144}
local CLUB, SYSTEM = 778, 800
local floor = math.floor
local PER = 8
local REFRESH = 6*30
local LINE = {bank=0, number=0, words={}}
local GIRL, BOY, EMPTY = 0, 1, 2
-- src/wifi_club/wifi_club_app.c:143
local RISE, STEPS = {[0]=8, 7, 5, 7}, {1, 1, 2, 2, 3}
local ICONS = {battle=6, trade=7, idle=4}
local MONTHS = 239

function Club:prepare()
  local terminal = Link.terminal(self.game)
  self.plates = Kit.new(self.cart, self.kit.ui, "a/0/8/8", {})
  self.friends = Friends.new(terminal, 4, self.game)
  self.talks = TalkClient.new(terminal, 4, self.game)
  self.gts = Gts.new(terminal, self.cargo, "talk")
  self.look = self.player.sprite == 97 and 1 or 0
  self.asked = {}
end

-- What the save keeps, for the desks.
function Club.kept(game) return Friends.new(Link.terminal(game), 4, game):kept() end

-- Numbers alone are of the bank that the shared pages use.
function Club:text(id, values)
  if type(id) == "string" then return id end
  if type(id) ~= "table" then return App.text(self, id, values) end
  return ((self.game.dialogue:message(id[1], id[2], values, true) or ""):gsub("[\r\n\f ~]+$", ""))
end

function Club:frame()
  if self.link then self.link:beat() end
end

-- ------- the pictures

local function slotTile(style, step)
  local wide, from = step == 2 and 16 or 32, step == 2 and 576 or step == 1 and 16 or 0
  return function(col, row, _, source) return source[from+(row+style*6)*wide+col] or 0 end
end

-- src/wifi_club/wifi_club_app.c:4742
function Club:slot(style, step, x, y)
  love.graphics.setColor(1, 1, 1)
  love.graphics.draw(self.plates:layer(19, 21, 20, {w=16, h=6, bank=style, key=style.."/"..step, at=slotTile(style, step)}), x, y)
end

-- src/wifi_club/wifi_club_app.c:1293
function Club:mark(index, seeking, x, y)
  love.graphics.setColor(1, 1, 1)
  love.graphics.draw(self.plates:layer(13, 15, 14, {x=index*2, y=0, w=2, h=2, bank=seeking and 1 or 0}), x, y)
end

local function doingIcon(one)
  local act = one.doing
  if not act then return ICONS.idle end
  return ICONS[act.act], not act.busy
end

-- src/wifi_club/wifi_club_app.c:4760
function Club:state(one)
  local act = one.doing
  if not act then return self:text({CLUB, 79}) end
  if act.act == "trade" then return self:text({CLUB, act.busy and 29 or 28}), act.busy end
  return self:text({CLUB, act.busy and 27 or 95+act.rule}), act.busy
end

function Club:name(text, look, x, y)
  local female = look == 1
  self.plates:print(text, x, y, 20, female and 0 or 1, female and 3 or 5, female and 4 or 6)
end

function Club:roomPage(page)
  love.graphics.setColor(1, 1, 1)
  self.plates:back(17)
  love.graphics.draw(self.plates:layer(16, 18, 17, {bank=floor((page.at-1)/PER)%4, key="page"}))
  local first = floor((page.at-1)/PER)*PER
  for i = 1, PER do
    local one = page.rows[first+i]
    local x, y = floor((i-1)/4)*128, (i-1)%4*48
    local since = self.tick-(page.since or 0)
    local step = one and first+i == page.at and STEPS[since+1] or 0
    if step == 3 then step = 1 end
    self:slot(not one and EMPTY or one.look == 1 and GIRL or BOY, step, x, y)
    if one then
      local rise = y+8+RISE[step]
      local icon, seeking = doingIcon(one)
      if not one.own then self:mark(icon, seeking, x+8, rise) end
      self:inked(one.name, one.look, x+32, rise)
    end
    if first+i == page.at then
      love.graphics.setColor(1, .45, .1)
      love.graphics.setLineWidth(2)
      love.graphics.rectangle("line", x+2, y+2, 124, 44, 5)
      love.graphics.setLineWidth(1)
      love.graphics.setColor(1, 1, 1)
    end
  end
end

local INKS = {[0]={color={.19, .32, .9}, shadow={.6, .75, 1}}, {color={.93, .25, .25}, shadow={1, .68, .62}}}
local WHITE, GREEN = {color={1, 1, 1}, shadow={.4, .4, .4}}, {color={.1, .6, .2}, shadow={.6, .9, .6}}
function Club:inked(text, look, x, y) self.kit.ui.normal:draw(text, x, y, INKS[look] or INKS[0]) end

function Club:right(text, y) self:put(text, 240, y, false, "right") end

-- src/wifi_club/wifi_club_app.c:4470
function Club:profile(one)
  local style = one.look == 1 and 3 or 4
  self.plates:back(20)
  love.graphics.draw(self.plates:layer(19, 22, 20, {bank=style, key="profile"}))
  local known = one.known
  self:inked(one.name, one.look, 40, 16)
  local said, busy = self:state(one)
  self.kit.ui.normal:draw(said, 112, 16, busy and GREEN or nil)
  self:put(self:text({CLUB, 44}), 16, 64)
  self:put(self:text({CLUB, 45}, {tostring(known.wins)}), 128, 64)
  self:right(self:text({CLUB, 46}, {tostring(known.losses)}), 64)
  self:put(self:text({CLUB, 47}), 16, 88)
  self:right(tostring(known.trades), 88)
  self:put(self:text({CLUB, 51}), 16, 136)
  local last = known.last
  if last then self:right(self:text({CLUB, 74}, {tostring(last[1]), self:text({MONTHS, last[2]-1}), tostring(last[3])}), 136) end
  local icon, seeking = doingIcon(one)
  self:mark(icon, seeking, 16, 16)
end

function Club:upperScreen()
  local scene = self.scene
  local one = scene and scene.rows and scene.rows[scene.at] or self.with
  love.graphics.setColor(1, 1, 1)
  if scene and scene.upper then scene.upper(self, scene)
  elseif one and one.known then self:profile(one)
  else
    self.sky = self.sky or Connection.background(self, 11, 12)
    Connection.drawBackground({time=self.tick/30}, self.sky)
    WHITE.align = "center"
    self.kit.ui.normal:draw(self:text({CLUB, 21}), 128, 8, WHITE)
    local code = self.friends:kept().code
    if code then
      self.kit.ui.normal:draw(self.player.name, 128, 160, WHITE)
      self.kit.ui.normal:draw(code:sub(1, 4).." "..code:sub(5, 8).." "..code:sub(9), 128, 176, WHITE)
    end
    WHITE.align = nil
  end
  self:shut(self.high)
end

function Club:waitPage()
  self.floor = self.floor or Connection.background(self, 2, 6)
  Connection.drawBackground({time=self.tick/30}, self.floor)
end

-- ------- the steps

function Club:enter() return self.friends:list(self.look, LINE) end
function Club:trouble() self:tell({SYSTEM, 14}) end

local function rows(self, list)
  local out = {{own=true, name=self.player.name, look=self.look}}
  for _, one in ipairs(list) do if one.here then out[#out+1] = one end end
  return out
end

-- Reads the list again and again while the player looks at it.
local function freshen(self, page)
  self.aged = (self.aged or 0)+1
  if self.job then
    local over, list = self.job()
    if not over then return end
    self.job, self.aged = nil, 0
    if not list then return end
    local on = page.rows[page.at]
    page.rows = rows(self, list)
    page.at = math.min(page.at, #page.rows)
    for i, one in ipairs(page.rows) do if not on.own and one.pair == on.pair then page.at = i end end
  elseif self.aged >= REFRESH then self.job = Link.job(function() return (self:enter()) end) end
end

-- The connection carries one request at a time.
local function quiet(self)
  if self.job then self.friends.terminal:cancel() end
  self.job, self.aged = nil, 0
end

local function trade(self, own)
  if #self.player.party < 2 then return self:tell({CLUB, 89}) end
  own.act = "trade"
  return own
end

local function battle(self, own, rule)
  local why = Match.closed(self.game)
  if why then return self:tell(why) end
  own.act, own.rule = "battle", rule
  own.team, own.mine = Match.gather(self.game, rule)
  if not own.team then return self:tell({CLUB, 103}) end
  return own
end

local function wish(self, own)
  self:say({CLUB, 8})
  local what = self:choice({{CLUB, 93}, {CLUB, 94}, {CLUB, 28}, {CLUB, 41}})
  if what == 4 then return end
  if what == 3 then return trade(self, own) end
  self:say({CLUB, 8})
  local first = what == 1 and 95 or 98
  local level = self:choice({{CLUB, first}, {CLUB, first+1}, {CLUB, first+2}, {CLUB, 41}})
  if level < 4 then return battle(self, own, first-95+level-1) end
end

local function join(self, one)
  local own, act = {pairs={one.pair}, with=one}, one.doing
  self:say({CLUB, act.act == "trade" and 3 or 2}, {one.name})
  if self:choice({act.act == "trade" and {CLUB, 28} or {CLUB, 95+act.rule}, {CLUB, 41}}) ~= 1 then return end
  if act.act == "trade" then return trade(self, own) end
  return battle(self, own, act.rule)
end

local function choose(self, page)
  local one = page.rows[page.at]
  if one.own then
    local all = {}
    for _, each in ipairs(self.friends:kept().list) do if each.pair then all[#all+1] = each.pair end end
    return wish(self, {pairs=all})
  end
  if not one.doing then return wish(self, {pairs={one.pair}, with=one}) end
  if one.doing.busy then return self:tell({CLUB, one.doing.act == "trade" and 82 or 81}, {one.name}) end
  return join(self, one)
end

local function invited(self, page)
  for i, one in ipairs(page.rows) do
    local act = one.doing
    if not (act and act.only and not act.busy) then self.asked[one.pair or ""] = nil
    elseif not self.asked[one.pair] then
      self.asked[one.pair], page.at = true, i
      return one
    end
  end
end

local function room(self, list)
  local page = {lower=self.roomPage, rows=rows(self, list), at=1, since=self.tick}
  self.with = nil
  self:turn(page)
  while true do
    freshen(self, page)
    local key, x, y = self:poll()
    local at, first, hit = page.at, floor((page.at-1)/PER)*PER, nil
    if key == "up" or key == "down" then at = at+(key == "up" and -1 or 1)
    elseif key == "left" or key == "right" then at = at+(key == "left" and -4 or 4)
    elseif key == "z" then hit = at
    elseif key == "x" then hit = 0
    elseif x then
      at = first+(x >= 128 and 4 or 0)+math.min(3, floor(y/48))+1
      hit = page.rows[at] and at
    end
    if not page.rows[at] then at = page.at end
    if at ~= page.at or hit then
      self:effect("select")
      page.at, page.since = at, self.tick
    end
    local caller = not hit and invited(self, page)
    if hit or caller then
      quiet(self)
      local own
      if hit == 0 then
        if self:ask({CLUB, 12}) then return end
      elseif hit then own = choose(self, page)
      else
        self:effect("arrive")
        self:tell({CLUB, 76}, {caller.name})
        own = join(self, caller)
      end
      if own then return own end
    end
  end
end

-- Waits until the friend comes, and answers what the server says of them.
local function seek(self, own)
  local client = own.act == "battle" and self.friends or self.talks
  local out = {look=self.look, line=LINE, pairs=own.pairs}
  if own.act == "battle" then out.rule, out.mode, out.team = own.rule, "friend", own.team end
  self.with = own.with
  self:turn({lower=self.waitPage})
  local job, got, why
  local function hunt()
    job = Link.job(function()
      got, why = client:seek(out)
    end)
  end
  hunt()
  self:say({CLUB, 9})
  self.busy = true
  while true do
    if job() then
      self.busy = nil
      self:hush()
      if not got then self:trouble(why) end
      return got
    end
    local key, x = self:poll()
    if key == "x" or key == "z" or x then
      self.busy = nil
      client.terminal:cancel()
      if self:ask({CLUB, 10}) then
        self:during({CLUB, 102}, function() return client:stop() end)
        return
      end
      out.again = true
      hunt()
      self:say({CLUB, 9})
      self.busy = true
    end
  end
end

local RESULTS = {won="win", lost="lose", draw="draw", gone="win", broken="void"}
local COUNTS = {win="wins", lose="losses"}

local function played(self, pair, what) if pair then self.friends:played(pair, what, os.date("*t")) end end

local function duel(self, own, got)
  local game, result = self.game, nil
  self:both(16)
  local function words(why) return self:text(why == "gone" and {CLUB, 101} or {SYSTEM, 14}) end
  game.pc = nil
  Match.start(game, self.friends, own.rule, got, own.mine, words, function(how)
    result, game.pc = how, self
  end)
  repeat self:wait() until result
  if game.audio then game.audio:play(self.music, true) end
  self.scene, self.key, self.tap = {lower=self.waitPage}, nil, nil
  self:both(0)
  self:fade(0, 3)
  local ended = RESULTS[result]
  local card, counted = self:during({CLUB, 102}, function() return self.friends:finish(got.match, ended) end)
  if card and counted and ended ~= "void" then played(self, got.pair, COUNTS[ended]) end
end

local function meet(self, own)
  local got = seek(self, own)
  if not got then return end
  self:effect("arrive")
  self:tell({CLUB, 11}, {got.rival.name})
  if own.act == "battle" then return duel(self, own, got) end
  if self:swap(got) then played(self, got.pair, "trades") end
end

function Club:main()
  self.scene = {lower=self.waitPage}
  self:both(0)
  self:fade(0, 3)
  while self:settled() do
    local list, why = self:during({CLUB, 102}, function() return self:enter() end)
    if not list then
      self:trouble(why)
      break
    end
    local own = room(self, list)
    if not own then
      self:during({CLUB, 102}, function() return self.friends:leave() end)
      break
    end
    meet(self, own)
  end
  quiet(self)
  self:both(16)
  return self:close()
end

function Club.open(game, done) return App.open(game, done, Club) end

return Club
