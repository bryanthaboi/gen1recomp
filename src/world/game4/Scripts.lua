local Binary = require("src.import.gen5.Binary")
local Inventory = require("src.core.game4.Inventory")
local Mart = require("src.core.game4.Mart")
local Movement = require("src.core.game4.field.Movement")
local Profile = require("src.core.game4.Profile")
local Records = require("src.mods.gen4.Records")
local Roster = require("src.core.game4.battle.Roster")
local S = { moneyCap = 999999, giftJingle = 1187 }

local yield = coroutine.yield
local directions = { up = 0, down = 1, left = 2, right = 3 }
local delta = { up = { 0, -1 }, down = { 0, 1 }, left = { -1, 0 }, right = { 1, 0 } }
local function field(name) return require("src.core.game4.field." .. name) end

local function settle(game, who)
  who.floor = game.world:height(game.player.map, who.x, who.z, who.floor)
end

function S.running(game, token)
  return game.events.thread ~= nil and game.events.finished == token.finished
end

function S.play(game, token, npc, body, finished)
  local state, events = {}, game.events
  token.finished, events.mod = finished, state
  events.beside = function(dt)
    if state.tracks and Movement.update(state.tracks, dt, game.audio) then
      if state.walker then settle(game, state.walker) end
      state.tracks, state.walker = nil, nil
    end
    if state.reader then state.reader() end
  end
  events:play(npc, body, finished)
end
-- src/scrcmd_battle.c:202
function S.lose() return true end
function S.whiteOut(game) game:whiteOut() end

function S.wait(_, frames) if frames > 0 then yield("wait", (frames - 0.5) / 60) end end
function S.join(game)
  while game.events.mod.tracks do S.wait(game, 1) end
end

local function sing(game, opts)
  if opts.cry then game.audio:cry(opts.cry) end
  if opts.sound then S.playSound(game, opts.sound) end
end
local function singing(game, opts)
  local audio = game.audio
  return opts.cry and audio:cryPlaying() or opts.sound and (audio:fanfarePlaying() or audio:effectPlaying(opts.sound))
end
function S.text(game, text, opts)
  local state, started, engaged = game.events.mod, false, false
  if opts.cry or opts.sound or opts.engage or opts.auto then
    state.reader = function()
      if not game.dialog or game.pages[1] or game:isPrinting() then return end
      if not started then
        started = true
        return sing(game, opts)
      end
      if singing(game, opts) then return end
      if opts.engage and not engaged then
        engaged = true
        S.playMusic(game, opts.engage)
      end
      if not opts.ask and (opts.auto or opts.cry and not opts.cryWait) then game:advance("z") end
    end
  end
  local answer = yield("text", (text:gsub("[\f\v]", { ["\f"] = "\r", ["\v"] = "\f" })), opts.ask or false)
  state.reader = nil
  if not started then sing(game, opts) end
  if opts.engage and not engaged then
    while singing(game, opts) do S.wait(game, 1) end
    S.playMusic(game, opts.engage)
  end
  return answer
end
function S.choose(_, labels, default)
  local items = { cursor = default }
  for i, label in ipairs(labels) do items[i] = { text = label, value = i } end
  local value = yield("list", items)
  return labels[value] and value or nil
end

function S.mart(game, id) return id == 0 or type(id) == "number" and (pcall(Mart.stock, game.player, id)) end
function S.openMart(game, id)
  local function word(i) return game.dialogue:message(191, i) end
  while true do
    local value = yield("list", { { text = word(321), value = 0 }, { text = word(322), value = 1 }, { text = word(323), value = 2 } })
    if value == 0 then yield("mart", id ~= 0 and id or nil)
    elseif value == 1 then
      game.menu, game.fieldPanel = Mart.sell(game, function() game.menu = nil end), true
      yield("wait", 0)
    else return end
  end
end

function S.escape(_, map, x, z) return { map = map, x = x, z = z } end
function S.remember(game, at) field("Rope").set(game.player, at.map, at.x, at.z) end

function S.warp(game, map, x, z, dir)
  local dark = game.shade and game.shade.out
  local arrived
  yield("task", field("Show").start(game, function(show)
    if not dark then
      show:leave(map)
      show:fadeOut(false)
      repeat show:wait(1) until show:faded()
    end
    arrived = show:warp({ map = map, x = x, z = z, dir = dir })
    if not arrived or dark then return end
    show:fadeIn(false)
    repeat show:wait(1) until show:faded()
  end))
  return arrived
end
function S.fade(game, out, white)
  game.shade = { white = white, out = out, time = 0, length = 6 / Movement.rate }
  S.wait(game, 13)
end

local outcomes = { "win", "lose", nil, "caught", "run" }
function S.lastResult(game) return outcomes[game.player.vars["16403"]] end
function S.wild(game, species, level)
  if not Roster.first(game.player) then error("no healthy party", 0) end
  return outcomes[yield("wild", species, level)] or "lose"
end
function S.trainer(game, id)
  local ok, count = pcall(function() return Binary.reader(game.cart:member("a/0/5/5", id)).u8(3) end)
  return ok and count >= 1 and count <= 6
end
function S.fight(game, id)
  if not Roster.first(game.player) then error("no healthy party", 0) end
  return yield("trainer", id) == "won" and "win" or "lose"
end

function S.options(game) return game.options end
function S.savable(game)
  local p = game.player
  local modData = p.modData
  p.modData = nil
  local ok, why = require("src.core.game4.SaveCheck").check(game.cart, p)
  p.modData = modData
  return ok, why
end
function S.setFlag(game, id, on)
  local State = require("src.core.game4.State")
  return State.writeFlag(game.player, id, on)
end
function S.takeCoins(game, n)
  game.player.coins = math.max(0, Profile.get(game.player, "coins") - n)
end

function S.item(game, id) return Records.number(game, "item", id) end
function S.itemId(game, number) return Records.name(game, "item", number) end
function S.count(game, id) return Inventory.count(game.player, id) end
function S.addItem(game, id, n) return Inventory.add(game.player, id, n) end
function S.removeItem(game, id, n) return Inventory.remove(game.player, id, n) end

function S.heal(game) Roster.heal(game.cart, game.player) end
function S.see(game, species) require("src.core.game4.dex.Seen").see(game.player, { species = species }) end

function S.give(game, gift)
  local p = game.player
  if not Roster.hasSpace(p) then return end
  local mon = require("src.core.game4.Identity").new(game.cart, gift.species)
  mon.species, mon.level, mon.ball, mon.nickname = gift.species, gift.level, 4, gift.nickname
  require("src.core.game4.summary.Memo").met(p, mon)
  Roster.store(mon, Roster.mon(game.cart, mon))
  require("src.core.game4.dex.Seen").catch(p, mon)
  if #p.party < 6 then
    p.party[#p.party + 1] = mon
    Roster.prepare(game.cart, p)
    return mon
  end
  p.box[#p.box + 1] = mon
  Roster.boxSlots(p)
  return mon, math.ceil(mon.pcSlot / 30)
end
function S.nickname(_, mon) return yield("name", "pokemon", mon) end

-- files/msgdata/msg/msg_0040.gmm:122
function S.words(game, kind, about)
  local text, p = game.dialogue, game.player
  local species = about.species and text:message(237, about.species)
  if kind == "item" then return text:message(40, 28, { p.name, Inventory.name(game.cart, about.item) }) end
  if kind == "full" then return text:message(40, 27) end
  if kind == "gift" then return text:message(40, 28, { p.name, species }) end
  if kind == "nickname" then return text:message(146, 32, { species, species }) end
  return text:message(197, p.flags["2422"] and 1175 or 1174, { about.nickname or species,
    p.boxNames and p.boxNames[tostring(about.box)] or text:message(24, 5 + about.box) })
end

function S.node(game, who)
  local at = who == "player" and game.player or who
  return { x = at.x, y = at.z, floor = who ~= "player" and at.floor or at.y, who = who }
end
function S.step(game, node, dir)
  local p, d = game.player, delta[dir]
  local x, z = node.x + d[1], node.y + d[2]
  if x == p.x and z == p.z then return end
  local barred, floor = game.world:barred(p.map, setmetatable({ x = node.x, z = node.y, floor = node.floor },
    { __index = node.who }), dir)
  return not barred and { x = x, y = z, floor = floor, who = node.who } or nil
end
function S.move(game, who, dirs, wait)
  local state = game.events.mod
  S.join(game)
  local actor = who
  if who == "player" then actor = game.player else field("Wander").settle(who) end
  local moves = {}
  for _, dir in ipairs(dirs) do
    local last, code = moves[#moves], 12 + directions[dir]
    if last and last[1] == code then last[2] = last[2] + 1 else moves[#moves + 1] = { code, 1 } end
  end
  local tracks = { Movement.start(actor, moves) }
  if not wait then
    state.tracks, state.walker = tracks, who ~= "player" and who or nil
    return
  end
  yield("move", tracks)
  if who ~= "player" then settle(game, who) end
end

-- src/field/field_emote_bubble.c:146
S.emotes = { shock = 9, question = 8, happy = 5 }
function S.emote(game, who, id, frames)
  local actor = who == "player" and game.player or who
  game:effect(1501)
  actor.emote = id
  S.wait(game, frames)
  actor.emote = nil
end

function S.sound(_, id, kind)
  if type(id) ~= "number" then return false end
  local jingle = id >= 1183 and id <= 1215
  if kind == "music" then return id >= 1000 and id <= 1360 and not jingle end
  return jingle or id >= 1372 and id <= 2377
end
function S.playSound(game, id)
  if id <= 1215 then return game.audio:fanfare(id) end
  game.events.mod.effect = id
  game.audio:effect(id)
end
function S.playJingle(game, id)
  game.audio:fanfare(id)
  while game.audio:fanfarePlaying() do S.wait(game, 1) end
end
function S.sounding(game)
  local id = game.events.mod.effect
  return game.audio:fanfarePlaying() or id and game.audio:effectPlaying(id)
end
function S.playMusic(game, id) game.audio:play(id, true) end
function S.stopMusic(game) game.audio:stopMusic() end
function S.mapMusic(game) game.audio:play(game.player.map) end

local function offered(game, id) return Binary.reader(game.cart:member("a/1/1/2", id)) end
function S.offer(game, id) return (pcall(function() return offered(game, id).u32(76) end)) end
function S.trade(game, id)
  local wanted = offered(game, id).u32(76)
  local slot = yield("party") + 1
  local old = game.player.party[slot]
  if not old or old.egg or old.species ~= wanted then return false end
  yield("task", field("TradeFilm").start(game, slot, field("Loan").record(game.cart, game.dialogue, id, old.level)))
  return true
end

return S
