local Animation = require("src.core.game4.battle.Animation")
local Battle = require("src.core.game4.battle.Battle")
local Beats = require("src.ui.g3u.ds.Beats")
local Choice = require("src.core.game4.battle.Choice")
local Fill = require("src.ui.g3u.ds.Fill")
local Forms = require("src.core.game4.Forms")
local Gen3 = require("src.ui.g3u.Gen3Presenter")
local Intro = require("src.core.game4.battle.Intro")
local Panels = require("src.core.game4.battle.Panels")
local Policy = require("src.online.xgen.Policy")
local Roster = require("src.core.game4.battle.Roster")
local Rules = require("src.core.game4.battle.Rules")
local Show = require("src.core.game4.battle.anim.Show")
local Strings = require("src.core.Strings")
local Text4 = require("src.ui.g3u.ds.Text4")

local Run = {}
Run.__index = Run

local STATUS = { SLP = "sleep", PSN = "poison", TOX = "toxic", BRN = "burn", FRZ = "freeze", PAR = "paralyze" }
local WEATHER = { RAINY = "rain", SUNNY = "sun", SANDSTORM = "sand", HAIL = "hail" }
local STARTS = { STRINGID_STARTEDTORAIN = "rain", STRINGID_DOWNPOURSTARTED = "rain", STRINGID_SUNLIGHTGOTBRIGHT = "sun",
  STRINGID_SANDSTORMBREWED = "sand", STRINGID_STARTEDHAIL = "hail" }
local AWAY = { [19] = "air", [91] = "ground", [291] = "water", [340] = "air" }
local TRANSFORM, SUBSTITUTE = 144, 164
local BATTLE_MUSIC, VICTORY_MUSIC = 1117, 1128
-- include/constants/trainer_class.h:4
local ETHAN, LYRA = 0, 1
local COPIED = { "species", "form", "female", "pid", "primary", "secondary", "moves", "pp" }

local function once(fn)
  return function(...)
    local go = fn
    fn = nil
    if go then return go(...) end
  end
end

local function patch(move, rows)
  local row = rows[move.id]
  if not row then return move end
  move.power, move.type, move.accuracy = row[1], row[2], row[3]
  -- include/battle.h:475
  move.category = row[1] == 0 and 2 or row[2] < 9 and 0 or 1
  return move
end

local function moveRow(self, id, pp, ups)
  local key = tostring(id)
  local move = patch(Rules.move(self.game.cart, id, { [key] = pp }, { [key] = ups or 0 }), self.rows)
  local row = self.rows[id]
  if row then move.maxPP = math.min(64, Policy.maxPp(row[4], ups or 0)) end
  return move
end

function Run:build(rec)
  local ids, pp, ups = {}, {}, {}
  for i, mv in ipairs(rec.moves) do
    ids[i] = mv.id
    pp[tostring(mv.id)], ups[tostring(mv.id)] = mv.pp, mv.ppUps or 0
  end
  local record = { species = rec.species, level = rec.level, moves = ids, pp = pp, ppUps = ups, ivs = { 0, 0, 0, 0, 0, 0 },
    evs = { 0, 0, 0, 0, 0, 0 }, gender = rec.gender, nickname = rec.nickname, maxHp = rec.maxHp, hp = rec.hp,
    friendship = rec.friendship or 0, shiny = false, otId = 0 }
  local mon = Roster.mon(self.game.cart, record)
  mon.maxHp, mon.hp, mon.attack, mon.defense = rec.maxHp, rec.hp, rec.atk, rec.def
  mon.specialAttack, mon.specialDefense, mon.speed, mon.shiny = rec.spAtk, rec.spDef, rec.speed, false
  mon.ability, mon.item, mon.ups = 0, nil, ups
  mon.moves, mon.pp = {}, {}
  for i, mv in ipairs(rec.moves) do
    mon.moves[i], mon.pp[tostring(mv.id)] = moveRow(self, mv.id, mv.pp, mv.ppUps), mv.pp
  end
  return mon, record
end

function Run:mon(seat, index)
  return self.mons[seat][index or self.active[seat]]
end

function Run:foe() return self:mon(1 - self.bs.seat) end

local function hold(self, mon)
  self.battle.held[mon] = { hp = mon.hp, status = mon.status, was = mon.status, doll = mon.volatile.substitute ~= nil }
end

local function store(self)
  local party = self.battle.player.party
  for i, mon in ipairs(self.mons[self.bs.seat]) do party[i].hp, party[i].status = mon.hp, mon.status end
end

local function guest(self, party)
  local p = self.game.player
  local out = { party = party, box = {}, seen = {}, caught = {}, inventory = {}, flags = {}, vars = {}, badges = 16,
    money = 0, settings = {} }
  for k, v in pairs(p.settings or {}) do out.settings[k] = v end
  for _, key in ipairs({ "name", "sprite", "trainerId", "map", "friendName", "rivalName" }) do out[key] = p[key] end
  out.settings[3] = 1
  return out
end

function Run:open(parties)
  local game, bs = self.game, self.bs
  self.rows = bs.table and bs.table.moves or {}
  self.mons, self.active = { [0] = {}, [1] = {} }, { [0] = 1, [1] = 1 }
  local records = {}
  for seat = 0, 1 do
    for i, rec in ipairs(parties[seat]) do
      local mon, record = self:build(rec)
      self.mons[seat][i] = mon
      if seat == bs.seat then records[i] = record end
    end
  end
  local trainer = { id = 0, class = self.foeGender == 1 and LYRA or ETHAN, name = self.names.foe or "", title = "", party = {}, items = {},
    prize = 0, double = false, flags = 0, battleMusic = BATTLE_MUSIC, victoryMusic = VICTORY_MUSIC }
  for i, mon in ipairs(self.mons[bs.peer]) do trainer.party[i] = mon end
  local b = Battle.trainer(game.cart, guest(self, records), trainer)
  self.battle, b.union = b, self
  b.held, b.called, b.fell = {}, {}, {}
  b.frontier, b.lastStand = true, true
  b:put(1, 1, self:mon(bs.seat), 1)
  for name, fn in pairs(self.rules) do b[name] = fn end
  b.game, b.audio, b.hud = game, game.audio, game.hud
  b.tile, b.backdrop, b.terrain = 0, 6, 9
  hold(self, b.ally)
  hold(self, b.foe)
  b:_display(b:_text(970, trainer.name), function()
    b:_display(Strings(Gen3.RULES_TEXT), function() self:firstOut() end, 2.4)
  end, 1.8)
  if game.audio.ambient then game.audio:ambient(nil) end
  game.battle = b
  game.audio:play(BATTLE_MUSIC)
  b.transition = Intro.new(game, b)
  if not b.transition then b:intro() end
end

function Run:firstOut()
  local b = self.battle
  b.trainerPose = nil
  b:_display(b:_text(974, { b.trainer.name, b.foe.name }), function()
    b:_display(b:_text(979, b.ally.name), function() self:play() end)
    Animation.send(b, b.ally)
  end)
  Animation.send(b, b.foe)
end

function Run:idle()
  local b = self.battle
  b.phase, b.resume, b.timer, self.waiting = "action", nil, nil, true
end

function Run:play()
  self.waiting = false
  for beat in function() return self.beats:next() end do
    local handle = self[beat.kind]
    if handle and handle(self, beat) then return end
  end
  self:idle()
end

local function after(self, fn)
  local b = self.battle
  b.phase, b.actor, b.timer = "action", nil, 1 / 30
  b.resume = fn or function() self:play() end
end

local function bars(self, events)
  local out = {}
  for _, ev in ipairs(events) do
    if ev.kind == "status" then
      local mon = self:mon(ev.side)
      local held = self.battle.held[mon]
      mon.status = mon.hp > 0 and STATUS[ev.status] or nil
      if held then held.was, held.status = held.status, mon.status end
    elseif ev.kind == "hp" then
      local mon = self:mon(ev.side)
      mon.hp = ev.to
      out[#out + 1] = { mon = mon, hp = ev.to }
    end
  end
  store(self)
  return out
end

local function part(self, p)
  local b = self.battle
  p.user = p.user or b.ally
  p.target, p.blows, p.bars = p.target or p.user, p.blows or {}, p.bars or {}
  p.move = p.move or { type = -1 }
  return Animation.part(b, p)
end

function Run:quiet(beat)
  local list = bars(self, beat.before)
  if #list == 0 then return false end
  after(self)
  return part(self, { bars = list })
end

local function become(self, mon, target)
  if not mon.volatile.was then
    local was = {}
    for _, key in ipairs(COPIED) do was[key] = mon[key] or false end
    mon.volatile.was = was
  end
  for _, key in ipairs(COPIED) do
    if key ~= "moves" and key ~= "pp" then mon[key] = target[key] end
  end
end

local function leave(mon)
  for key, value in pairs(mon.volatile.was or {}) do mon[key] = value or nil end
  mon.volatile, mon.stages = {}, {}
end

function Run:strike(beat, opening)
  local b = self.battle
  local user, target = self:mon(beat.user), self:mon(beat.target)
  local p = { user = user, target = target, move = moveRow(self, beat.move, 0), pictures = true, blows = {},
    opening = opening }
  local held = b.held[target]
  for i, blow in ipairs(beat.blows) do
    p.blows[i] = { hp = blow.shielded and held.hp or blow.hp, dealt = blow.dealt, shielded = blow.shielded, again = i > 1 }
    if not blow.shielded then target.hp = blow.hp end
  end
  store(self)
  user.volatile.rolling = AWAY[beat.move] and beat.turn == 0 and #beat.blows == 0 and { away = AWAY[beat.move] } or nil
  if beat.move == SUBSTITUTE then
    p.outcome, user.volatile.substitute = 348, true
  end
  local shape
  if beat.move == TRANSFORM and target ~= user then
    shape = { species = user.species, female = user.female, form = Forms.of(user), pid = user.pid }
    b.held[user].body = shape
    become(self, user, target)
  end
  if not opening then after(self) end
  local shown = part(self, p)
  if shape then
    b.held[user].body = nil
    local last = 0
    for _, show in ipairs(shown and b.anim.shows or {}) do last = math.max(last, show.at + show.length) end
    if shown then b.anim.bodies = { untilFrame = last, [user] = shape } end
  end
  return shown
end

function Run:used(beat)
  local b = self.battle
  local user = self:mon(beat.user)
  if not beat.strike then
    user.volatile.rolling = nil
    Animation.settle(b)
  end
  b:_display(Rules.message(b.cart, 3, 3 * beat.move + b:side(user), user.name, true), function() self:play() end,
    beat.strike and 0 or nil)
  if beat.strike then self:strike(beat.strike, true) end
  return true
end

local function told(self, beat)
  return Text4.line(self.battle, beat.id, beat.fill, { mover = beat.mover, about = beat.about,
    mon = function(seat, index) return self:mon(seat, index) end })
end

local function effect(self, number, mon, beat)
  local id = Show.after[number]
  if id then return { id, mon }, true end
  id = Show.alone[number]
  if number == 262 then id = Show.wraps[Fill.moveOf(beat.fill.buff1)] or id end
  if not id then return nil end
  mon = mon or self.battle.ally.hp > 0 and self.battle.ally or self.battle.foe
  if number == 296 then
    local seat = Fill.who(beat.fill, "atk")
    return { id, mon, self:mon(1 - seat) }, true
  end
  return { id, mon }, false
end

function Run:say(beat)
  local b = self.battle
  local text, number, mon = told(self, beat)
  local before = bars(self, beat.before)
  if not text then
    print("[g3u/heartgold] no text for " .. tostring(beat.id))
    return #before > 0 and self:quiet({ before = beat.before })
  end
  b.weather = STARTS[beat.id] or b.weather
  local picture, first = effect(self, number, mon, beat)
  local fades = beat.id == "STRINGID_PKMNSUBSTITUTEFADED"
  if fades then mon.volatile.substitute = nil end
  local function speak()
    b:_display(text, function()
      if beat.strike and self:strike(beat.strike) then return end
      self:play()
    end)
    local p = { bars = bars(self, beat.hp), item = not first and picture or nil }
    if beat.id == "STRINGID_ITHURTCONFUSION" and p.bars[1] then
      p.user = p.bars[1].mon
      p.blows, p.bars = { { hp = p.bars[1].hp, dealt = 1 } }, {}
    end
    if p.item or #p.bars > 0 or p.blows then part(self, p) end
  end
  if #before > 0 or first or fades then
    after(self, speak)
    local p = { bars = before, target = fades and mon or nil, fades = fades }
    if first then p[number == 296 and "item" or "effect"] = picture end
    if part(self, p) then return true end
  end
  speak()
  return true
end

function Run:faint(beat)
  local b, mon = self.battle, self:mon(beat.side)
  local held = b.held[mon]
  mon.hp = 0
  store(self)
  local function sunk()
    mon.fainted, mon.status = true, nil
    b.held[mon], b.fell[mon] = nil, b.time
    self:play()
  end
  local function fall()
    after(self, sunk)
    if not Animation.fall(b, mon) then sunk() end
  end
  if held and held.hp > 0 then
    after(self, fall)
    if part(self, { bars = { { mon = mon, hp = 0 } } }) then return true end
  end
  fall()
  return true
end

function Run:withdraw(beat)
  local b, mon = self.battle, self:mon(beat.side)
  if mon.hp <= 0 or beat.reason == "roar" then
    leave(mon)
    return false
  end
  local function gone()
    leave(mon)
    b.held[mon], b.called[mon] = nil, true
    self:play()
  end
  local function recall()
    after(self, gone)
    Animation.recall(b, mon)
  end
  if beat.reason ~= "switch" then
    recall()
    return true
  end
  b:_display(beat.side == self.bs.seat and b:_recallText() or b:_text(990, { b.trainer.name, mon.name }), recall)
  return true
end

function Run:sendout(beat)
  if beat.reason == "start" then return false end
  local b, mine = self.battle, beat.side == self.bs.seat
  local old, mon = self:mon(beat.side), self:mon(beat.side, beat.index)
  leave(old)
  b.held[old], b.called[mon] = nil, nil
  self.active[beat.side] = beat.index
  b:put(mine and 1 or 2, 1, mon, beat.index)
  hold(self, mon)
  b.entryHP = math.max(1, b.foe.hp)
  if mine then b.lastMove = nil end
  local text
  if beat.dragged then
    text = b:_text(603 + b:side(mon), mon.name)
  elseif mine then
    local left = b.foe.hp == 0 and 1000 or math.floor(1000 * b.foe.hp / b.foe.maxHp)
    text = b:_text(left < 100 and 982 or left < 325 and 983 or left < 550 and 981 or left < 775 and 980 or 979, mon.name)
  else
    text = b:_text(974, { b.trainer.name, mon.name })
  end
  b:_display(text, function() self:play() end)
  Animation.send(b, mon, beat.dragged and "dragged" or nil)
  return true
end

function Run:weather(beat) self.battle.weather = WEATHER[beat.weather] end

local function sync(self)
  local bs = self.bs
  local mon = self:mon(bs.seat)
  local live = bs:myParty()[self.active[bs.seat]]
  local moves, pp = {}, {}
  for i, id in ipairs(live.moves) do
    if id ~= 0 then
      local known = mon.moves[i]
      moves[i] = known and known.id == id and known or moveRow(self, id, live.pp[i])
      pp[tostring(id)] = live.pp[i]
    end
  end
  mon.moves, mon.pp = moves, pp
  local State = require("src.core.game3.battle.state")
  for seat = 0, 1 do
    local b = State.battler(bs.match.st, seat)
    if not (b and b.semiInvulnerable) then self:mon(seat).volatile.rolling = nil end
  end
  Animation.settle(self.battle)
end

function Run:menu()
  local b = self.battle
  self.legal = Gen3.menu(self.bs:legal())
  sync(self)
  if self.legal.locked then
    self:choose({ kind = "move", slot = self.legal.locked.slot, locked = true })
    return
  end
  b:_choose()
  if self.legal.struggle then b.moves = Choice.available({ moves = {} }) else b.moves = b.ally.moves end
end

function Run:panel(kind)
  local b = self.battle
  local panel = Panels.new(b.cart, b.player, kind, function() b.panel = nil end, b)
  for at, index in pairs(panel.order) do panel.mons[at] = self:mon(self.bs.seat, index) end
  panel.mon = panel.mons[panel.selected]
  b.panel = panel
end

function Run:prompt(beat)
  if self.bs.result then return false end
  if beat.ev.what == "replace" then
    self.legal = Gen3.menu(self.bs:legal())
    self.battle:_ask()
    self:panel("forced")
  else
    self:menu()
  end
  return true
end

function Run:standby()
  local b = self.battle
  b.panel, b.options, b.asking, b.printer = nil, nil, nil, nil
  self:idle()
  b.message = b:_text(923)
end

function Run:choose(act)
  local ok = self.bs:choose(act)
  if ok then self:standby() end
  return ok
end

function Run:over(beat)
  local b = self.battle
  local ev = beat.ev
  b.result = ev.outcome or "draw"
  local ended = ev.why == "faint" or ev.why == "forfeit"
  if ev.outcome == "win" and ended then b.audio:play(VICTORY_MUSIC, true) end
  local text
  if ended then
    text = b:_text(ev.outcome == "win" and 785 or ev.outcome == "lose" and 787 or 789, b.trainer.name)
  else
    text = Strings(Gen3.END_TEXT[ev.why] or Gen3.END_TEXT.error)
  end
  local function close() self:close() end
  if ev.why == "forfeit" then
    local who = ev.outcome == "win" and b.trainer.name or b.player.name
    b:_display(b:_text(956, who), function() b:_display(text, close, 2) end)
  else
    b:_display(text, close, 2)
  end
  return true
end

function Run:close()
  local game = self.game
  if game.battle == self.battle then
    game.battle, game.fade = nil, 0.22
    game.audio:play(game.player.map)
    require("src.core.game4.field.Sound").ambient(game)
  end
  if self.battle.alertAt then game.audio:stopEffect(1796) end
  self.closed = true
  self.onDone(self.bs.result)
end

function Run:abort(why)
  print("[g3u/heartgold] presenter failed: " .. tostring(why))
  if not self.bs.result then self.bs:quit() end
  if self.battle then self:close() else self:refuse() end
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

function Run:step()
  self:pull()
  local b = self.battle
  if self.bs.result and b.phase == "choose" then
    b.panel, b.options, b.asking, b.emptyPP, b.blockedNotice = nil, nil, nil, nil, nil
    self:idle()
  end
  if self.waiting and self.beats:pending() then self:play() end
end

local rules = {}
Run.rules = rules

function rules:update(dt)
  local run = self.union
  local ok, why = xpcall(function()
    run:step()
    if not run.closed then Battle.update(self, dt) end
  end, debug.traceback)
  if not ok and not run.closed then run:abort(why) end
end

function rules:_save() end

function rules:_advance()
  if self.anim or self.transition or self.printer and not self.printer.done then return end
  self.printer = nil
  local go = self.resume
  self.resume, self.timer = nil, nil
  if go then go() end
end

local function again(self)
  self.panel = nil
  self.union:menu()
end

function rules:_select()
  if self.menu == "command" and self.cursor == 2 then
    return self:_display(self:_text(593), function() again(self) end)
  elseif self.menu == "command" and self.cursor == 4 then
    return self.union:panel("party")
  end
  return Battle._select(self)
end

function rules:_act(move)
  local run = self.union
  if not move then
    return self:_display(self:_text(955), function()
      self:_options(940, function(yes)
        if not yes then return again(self) end
        run.bs:forfeit()
        run:idle()
      end)
    end)
  end
  if not move.key then return run:choose({ kind = "move", slot = 0 }) end
  local slot
  for i, known in ipairs(self.moves) do if known == move then slot = i end end
  if run.legal.moves[slot] then return run:choose({ kind = "move", slot = slot }) end
  local id, fill = Fill.refusal(run.bs.match.st, run.bs.seat, slot, run.rows)
  self.menu, self.cursor = "moves", slot
  self.blockedNotice = { timer = 1.4, text = told(run, { id = id or "STRINGID_PKMNMOVEISDISABLED",
    fill = fill or { active = { side = run.bs.seat }, currentMove = { move = move.id } } }) }
end

function rules:switch(index, forced)
  local run = self.union
  if not run.legal.switches[index] then return false end
  if not forced then return run:choose({ kind = "switch", index = index }) end
  if not run.bs:pickReplacement(index) then return false end
  run:standby()
  return true
end

local M = { Run = Run }

function M.start(game, bs, opts)
  if game.battle then return nil, "battle_active" end
  local ui = game.unionRoom and game.unionRoom.ui
    or require("src.ui.union.ds.Ui").new(game, require("src.ui.union.ds.Skin4").new(game))
  local run = setmetatable({ game = game, bs = bs, ui = ui, names = opts.names or {}, foeGender = opts.foeGender, beats = Beats.new(),
    onDone = once(opts.onDone) }, Run)
  run.waiter = ui:hold(Rules.message(game.cart, 197, 923), function()
    local ok, why = xpcall(function() run:connect() end, debug.traceback)
    if not ok and not run.closed then run:abort(why) end
  end)
  return run
end

return M
