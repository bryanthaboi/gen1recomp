local Battle = require("src.core.game5.Battle")
local Beats = require("src.ui.g3u.ds.Beats")
local Fill = require("src.ui.g3u.ds.Fill")
local Gen3 = require("src.ui.g3u.Gen3Presenter")
local Identity = require("src.online.xgen.Identity")
local Policy = require("src.online.xgen.Policy")
local Skin5 = require("src.ui.union.ds.Skin5")
local Strings = require("src.core.Strings")
local Text5 = require("src.ui.g3u.ds.Text5")

local Run = {}
Run.__index = Run

local STATUS = { PAR = 1, SLP = 2, FRZ = 3, BRN = 4, PSN = 5, TOX = 6 }
local HILBERT, HILDA = 0, 1
local TRANSFORM = 144
local VICTORY_MUSIC = 1149
local HOLD = 0.8

local KIND = {}
for id, name in pairs(Identity.GEN3_TYPES) do
  for own, known in pairs(Identity.GEN5_TYPES) do if known == name then KIND[id] = own end end
end

local function once(fn)
  return function(...)
    local go = fn
    fn = nil
    if go then return go(...) end
  end
end

function Run:build(rec)
  local data = self.game.battle.data
  local species = data:personal(rec.species)
  local mon = { id = rec.species, level = rec.level, hp = rec.hp, maxHp = rec.maxHp, exp = species.exp[rec.level],
    nickname = rec.nickname or species.name, friendship = rec.friendship or 0, nature = 0, ivs = { 0, 0, 0, 0, 0, 0 }, iv = 0,
    moves = {} }
  if species.genderRatio ~= 255 and (rec.gender == 0 or rec.gender == 1) then mon.gender = rec.gender end
  for i, mv in ipairs(rec.moves) do mon.moves[i] = { id = mv.id, pp = mv.pp, ups = mv.ppUps or 0 } end
  return mon
end

function Run:mon(seat, index) return self.mons[seat][index or self.active[seat]] end

local function guest(self, party)
  local p = self.game.player
  return { party = party, name = p.name, gender = p.gender, speed = p.speed, noScene = p.noScene, map = p.map, vars = {}, flags = {} }
end

function Run:open(parties)
  local game, bs = self.game, self.bs
  self.rows = bs.table and bs.table.moves or {}
  self.mons, self.active = { [0] = {}, [1] = {} }, { [0] = 1, [1] = 1 }
  for seat = 0, 1 do
    for i, rec in ipairs(parties[seat]) do self.mons[seat][i] = self:build(rec) end
  end
  game:event(function(g)
    local own = g.battle
    self.own = own
    local b = Battle.new(g.cart)
    b.game, b.data, b.audio, b.union = g, own.data, own.audio, self
    for name, fn in pairs(self.rules) do b[name] = fn end
    self.battle, g.battle = b, b
    local result = g:fight("trainer", { player = guest(self, self.mons[bs.seat]), inside = true,
      script = function() return self:script() end,
      facilityTrainer = { id = 0, class = self.foeGender == 1 and HILDA or HILBERT, name = self.names.foe or "",
        party = self.mons[bs.peer], quotes = {}, items = {} } })
    self:restore()
    g.afterEvent = function()
      self.closed = true
      self.onDone(bs.result, result)
    end
  end)
end

function Run:restore()
  if self.game.battle == self.battle then self.game.battle = self.own end
end

function Run:show(text, effect)
  self.fresh = true
  self.battle:say(text, effect)
end

function Run:phrase(id, mon)
  local b = self.battle
  return b:msg(14, id + (self.side[mon] == self.bs.seat and 0 or 2), b:label(mon))
end

function Run:script()
  local b, bs, foe = self.battle, self.bs, self.names.foe or ""
  self.side = {}
  for seat = 0, 1 do
    for _, mon in ipairs(self.mons[seat]) do self.side[mon], b.stages[mon] = seat, {} end
  end
  for _, mon in ipairs(self.mons[bs.seat]) do b.used[mon] = true end
  self:show(b:msg(15, 8, foe), { kind = "challenge" })
  self:show(b:msg(15, 17, foe, b:label(b.foe)), { kind = "enter", target = b.foe })
  self:show(b:msg(15, 11, b:label(b.hero)), { kind = "enter", target = b.hero, firstThrow = true })
  self:show(Strings(Gen3.RULES_TEXT))
  while true do
    local beat = self.beats:next()
    if not beat then
      self:wait()
    elseif beat.kind == "over" then
      return self:over(beat)
    elseif self[beat.kind] then
      self[beat.kind](self, beat)
    end
  end
end

function Run:wait()
  local b = self.battle
  b.mode, b.effect, b.duration, b.elapsed = "message", nil, 0, 0
  b.message, self.standing = self.standing or "", nil
  self.waiting = true
  while not self.beats:pending() do coroutine.yield() end
  self.waiting = false
  b.message = nil
end

function Run:bars(events, text)
  local before = text
  for _, ev in ipairs(events) do
    local mon = ev.side and self:mon(ev.side)
    if ev.kind == "status" then
      mon.status = mon.hp > 0 and STATUS[ev.status] or nil
    elseif ev.kind == "hp" and ev.to ~= mon.hp then
      local old = mon.hp
      mon.hp = ev.to
      self:show(before or "", { kind = ev.to > old and "heal" or "drain", target = mon, old = old })
      text = nil
    end
  end
  return text == nil
end

function Run:quiet(beat) self:bars(beat.before) end

function Run:strike(beat, text)
  local b = self.battle
  local user, target = self:mon(beat.user), self:mon(beat.target)
  local move = b.data:move(beat.move)
  text = text or self.action or ""
  if #beat.blows == 0 then
    self:show(text, { kind = "move", source = user, target = target, move = move })
  end
  for _, blow in ipairs(beat.blows) do
    local old = target.hp
    if not blow.shielded then target.hp = blow.hp end
    self:show(text, { kind = blow.shielded and "move" or "hit", source = user, target = target, old = old, move = move })
  end
  if beat.move == TRANSFORM and target ~= user then
    user.was = user.was or { id = user.id, form = user.form or false }
    user.id, user.form = target.id, target.form
    b.appeared[user] = b.age
  end
end

function Run:used(beat)
  local b, user = self.battle, self:mon(beat.user)
  self.action = b:msg(13, 3 * beat.move + (beat.user == self.bs.seat and 0 or 2), b:label(user))
  if beat.strike then self:strike(beat.strike) else self:show(self.action) end
end

function Run:told(beat)
  return Text5.line(self.battle, beat.id, beat.fill, { seat = self.bs.seat, mover = beat.mover, about = beat.about,
    mon = function(seat, index) return self:mon(seat, index) end })
end

local FELL = { STRINGID_ATTACKERFAINTED = true, STRINGID_TARGETFAINTED = true }

function Run:effect(beat, mon)
  if beat.id == "STRINGID_CRITICALHIT" then
    return { kind = "critical", target = self:mon(1 - (beat.mover or self.bs.seat)) }
  end
  local row = Text5.LINES[beat.id]
  if row and row.stat then return { kind = "status", target = mon, up = Fill.delta(beat.fill) > 0, changed = true } end
end

function Run:say(beat)
  self:bars(beat.before)
  local text, mon = self:told(beat)
  if not text then
    if not Text5.SILENT[beat.id] then print("[g3u/black] no text for " .. tostring(beat.id)) end
    self:bars(beat.hp)
  elseif FELL[beat.id] and self.side[mon] and mon.fallen then
    mon.fallen = nil
  elseif not self:bars(beat.hp, text) then
    self:show(text, self:effect(beat, mon))
  end
  if beat.strike then self:strike(beat.strike, text) end
end

function Run:faint(beat)
  local mon = self:mon(beat.side)
  if mon.hp > 0 then self:bars({ { kind = "hp", side = beat.side, to = 0 } }) end
  mon.status, mon.fallen = nil, true
  self:show(self:phrase(0, mon), { kind = "faint", target = mon })
end

local function leave(mon)
  if mon.was then mon.id, mon.form = mon.was.id, mon.was.form or nil end
  mon.was = nil
end

function Run:withdraw(beat)
  local b, mon = self.battle, self:mon(beat.side)
  if mon.hp > 0 and beat.reason == "switch" then
    local mine = beat.side == self.bs.seat
    self:show(mine and b:msg(15, 26, b:label(mon)) or b:msg(15, 31, self.names.foe or "", b:label(mon)))
  end
end

function Run:sendout(beat)
  if beat.reason == "start" then return end
  local b, mine = self.battle, beat.side == self.bs.seat
  leave(self:mon(beat.side))
  self.active[beat.side] = beat.index
  local mon = self:mon(beat.side)
  if mine then b.hero = mon else b.foe, b.foeIndex = mon, beat.index end
  local text
  if beat.dragged then text = self:phrase(845, mon)
  elseif mine then text = b:msg(15, 11, b:label(mon))
  else text = b:msg(15, 17, self.names.foe or "", b:label(mon)) end
  self:show(text, { kind = "enter", target = mon, replacement = true })
end

local function sync(self)
  local bs = self.bs
  local mon = self:mon(bs.seat)
  local live, moves = bs:myParty()[self.active[bs.seat]], {}
  for i, id in ipairs(live.moves) do
    if id ~= 0 then
      local known = mon.moves[i]
      moves[i] = { id = id, pp = live.pp[i], ups = known and known.id == id and known.ups or 0 }
    end
  end
  mon.moves = moves
end

function Run:standby() self.standing = self.game.text:get(41, 0) end

function Run:act(action)
  if not self.bs:choose(action) then return false end
  self:standby()
  return true
end

function Run:move()
  local b, bs = self.battle, self.bs
  if self.legal.struggle then
    self:show(self:phrase(836, b.hero))
    return self:act({ kind = "move", slot = 0 })
  end
  local slot = b:choose("moves", #b.hero.moves, math.min(self.slot or 1, #b.hero.moves))
  if not slot or bs.result then return end
  if self.legal.moves[slot] then
    self.slot = slot
    return self:act({ kind = "move", slot = slot })
  end
  local id, fill = Fill.refusal(bs.match.st, bs.seat, slot, self.rows)
  self:show(self:told({ id = id or "STRINGID_PKMNMOVEISDISABLED", fill = fill or { active = { side = bs.seat },
    currentMove = { move = b.hero.moves[slot].id } } }) or b:msg(15, 71))
end

function Run:party(forced)
  local b, bs = self.battle, self.bs
  local team = self.mons[bs.seat]
  local index = b:choose("party", #team, forced and next(self.legal.switches) or 1)
  if not index or bs.result then return end
  if self.legal.switches[index] then
    if not forced then return self:act({ kind = "switch", index = index }) end
    if not bs:pickReplacement(index) then return end
    self:standby()
    return true
  end
  local mon = team[index]
  self:show(b:msg(18, mon.hp == 0 and 87 or mon == b.hero and 86 or 88, b:label(mon)))
end

function Run:forfeit()
  local b = self.battle
  b.mode, b.message, b.effect, b.duration, b.elapsed, b.asking = "message", b:msg(15, 77), nil, 0, 0, 2
  local yes = coroutine.yield()
  b.asking, b.message = nil, nil
  if yes and not self.bs.result then
    self.bs:forfeit()
    return true
  end
end

function Run:menu()
  local b, bs = self.battle, self.bs
  self.legal = Gen3.menu(bs:legal())
  sync(self)
  if self.legal.locked then return self:act({ kind = "move", slot = self.legal.locked.slot, locked = true }) end
  local at = 1
  repeat
    local command = b:choose("commands", 4, at)
    at = command or 1
    local done = command == 1 and self:move() or command == 3 and self:party() or command == 4 and self:forfeit()
  until done or bs.result
end

function Run:prompt(beat)
  if self.bs.result then return end
  if beat.ev.what ~= "replace" then return self:menu() end
  self.legal = Gen3.menu(self.bs:legal())
  repeat until self:party(true) or self.bs.result
end

function Run:over(beat)
  local b, ev, foe = self.battle, beat.ev, self.names.foe or ""
  local ended = ev.why == "faint" or ev.why == "forfeit"
  if ev.why == "forfeit" then self:show(b:msg(15, 198)) end
  if ended then
    local won = ev.outcome == "win"
    if won then b.audio:play(VICTORY_MUSIC, true) end
    self:show(b:msg(15, won and 48 or ev.outcome == "lose" and 50 or 52, foe), won and { kind = "victory" } or nil)
  else
    self:show(Strings(Gen3.END_TEXT[ev.why] or Gen3.END_TEXT.error))
  end
  return ev.outcome or "draw"
end

function Run:abort(why)
  print("[g3u/black] presenter failed: " .. tostring(why))
  if not self.bs.result then self.bs:quit() end
  if self.battle then self.battle:halt("draw") else self:refuse() end
end

function Run:refuse()
  local result = self.bs.result or {}
  self.closed = true
  if self.waiter then self.waiter:close() end
  self.ui:say(Strings(Gen3.END_TEXT[result.why] or Gen3.END_TEXT.error), function() self.onDone(self.bs.result) end)
end

function Run:connect()
  self:pull()
  while self.beats:pending() do
    local ev = self.beats.queue[self.beats.at]
    self.beats.at = self.beats.at + 1
    if ev.kind == "ready" then
      self.waiter:close()
      return self:open(ev.parties)
    elseif ev.kind == "over" then
      return self:refuse()
    end
  end
end

function Run:pull()
  self.bs:update()
  self.beats:push(self.bs:events())
end

local rules = {}
Run.rules = rules

local function readTime(b)
  local _, count = b.message:gsub("[^\128-\191]", "")
  return count / (({ 30, 60, 120 })[b.p.speed or 2]) + HOLD
end

local function step(b, dt)
  local run = b.union
  run:pull()
  if run.bs.result and b.mode ~= "message" or b.asking and run.bs.result then
    b.asking = nil
    b:advance(nil)
  elseif run.waiting then
    if run.beats:pending() then b:advance() end
  end
  if run.fresh and b.mode == "message" then
    run.fresh = nil
    -- Plain dialogue has a display duration even when it has no animation.
    if b.duration > 0 and not (b.effect and b.effect.lead) and b.message ~= "" then
      b.duration = math.max(b.duration, readTime(b))
    end
  end
  Battle.update(b, dt)
  if b.mode == "message" and b.duration == 0 and not b.asking and not run.waiting and b.elapsed >= readTime(b) then b:advance() end
end

local function guarded(b, fn, ...)
  local args = { ... }
  local ok, why = xpcall(function() fn(b, unpack(args)) end, debug.traceback)
  if not ok then b.union:abort(why) end
end

function rules:update(dt)
  if self.script then guarded(self, step, dt) end
end

function rules:press(key)
  if self.union.waiting then return end
  if not self.asking then return guarded(self, Battle.press, key) end
  if key == "up" or key == "down" then
    self.asking = 3 - self.asking
    self.audio:effect(1352)
  elseif key == "a" or key == "b" then
    self.audio:effect(key == "a" and 1351 or 1361)
    guarded(self, Battle.advance, key == "a" and self.asking == 1)
  end
end

function rules:tap(x, y, dual)
  if not self.asking then return Battle.tap(self, x, y, dual) end
  local at = self.union.skin:yesNoAt(x, y)
  if at then
    self.asking = at
    self:press("a")
  end
end

function rules:draw(time, screen)
  Battle.draw(self, time, screen)
  if self.asking and screen ~= 1 then self.union.skin:yesNo(self.asking) end
end

function rules:move(id)
  local move = self.data:move(id)
  local row, max = self.union.rows[id], nil
  if not row then return move end
  for _, slot in ipairs(self.hero and self.hero.moves or {}) do
    if slot.id == id then max = Policy.maxPp(row[4], slot.ups or 0) end
  end
  return setmetatable({ kind = KIND[row[2]] or move.kind, power = row[1], accuracy = row[3], pp = max or row[4] }, { __index = move })
end

local M = { Run = Run }

function M.start(game, bs, opts)
  if game.mode == "battle" or game.script then return nil, "battle_active" end
  local ui = game.unionRoom and game.unionRoom.ui or require("src.ui.union.ds.Ui").new(game, Skin5.new(game))
  local run = setmetatable({ game = game, bs = bs, ui = ui, skin = ui.skin, names = opts.names or {}, foeGender = opts.foeGender,
    beats = Beats.new(), onDone = once(opts.onDone) }, Run)
  run.waiter = ui:hold(game.text:get(41, 0), function()
    local ok, why = xpcall(function() run:connect() end, debug.traceback)
    if not ok and not run.closed then run:abort(why) end
  end)
  return run
end

return M
