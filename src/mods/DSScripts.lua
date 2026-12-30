local DSHost = require("src.mods.DSHost")
local DSHooks = require("src.mods.DSHooks")
local DSAudio = require("src.mods.DSAudio")
local DSWorld = require("src.mods.DSWorld")
local DSWorldAPI = require("src.mods.DSWorldAPI")
local Commands = require("src.script.Commands")
local Runtime = require("src.mods.Runtime")
local UnifiedWorld = require("src.mods.UnifiedWorld")
local DSScripts = {}
local unpack = table.unpack or unpack
local integer, name = DSWorldAPI.integer, DSWorldAPI.identifier

local ALIASES = { text = "show_text", setflag = "set_flag", clearflag = "clear_flag" }
local DIRS = { up = true, down = true, left = true, right = true }
local OPPOSITE = { up = "down", down = "up", left = "right", right = "left" }
local RESULTS = { win = true, lose = true, run = true, caught = true }
local ARITY = {
  label = 2, jump = 2, jump_if_true = 2, jump_if_false = 2, ["end"] = 1,
  wait = 2, wait_flag = 3, check_flag = 2, set_flag = 2, clear_flag = 2,
  check_item = 2, check_money = 2, check_dex_owned = 2, check_battle_result = 5,
  set_field = 3, set_option = 3, give_money = 2, take_money = 2, take_coins = 2,
  give_item = 7, take_item = 3, heal_party = 1, mark_seen = 2,
  ask = 3, choice = 3, show_text = 4, warp = 5, start_battle = 4,
  move_player = 3, move_npc = 4, move_npc_to = 4, face = 2,
  face_object = 4, face_npc = 1, face_player = 1, face_player_dir = 2,
  place_npc = 5, show_object = 3, hide_object = 3,
  play_sound = 2, play_music = 3, stop_music = 1, play_cry = 3, give_pokemon = 5,
  open_mart = 2, static_battle = 4, remember_outdoor = 4,
  play_once = 2, text_sound = 2, wait_sound = 1, engage_music = 2,
  fade_music = 2, play_default_music = 1,
  emote = 4, fade = 3, walk_npc = 4, text_opts = 2, trade = 3,
}
local TOKEN = "{([%w_]+):?[%w_]*}"
local queued = setmetatable({}, { __mode = "k" })

local function expect(ok, reason)
  if not ok then error(reason or "script operation failed", 0) end
  return ok
end
local function copy(value, seen)
  if type(value) ~= "table" then return value end
  seen = seen or {}
  if seen[value] then return seen[value] end
  local out = {}
  seen[value] = out
  for k, v in pairs(value) do out[copy(k, seen)] = copy(v, seen) end
  return out
end

local check = {}

local function preflight(N, S, game, modId, submitted, extra)
  expect(type(submitted) == "table" and (extra == nil or type(extra) == "table"), "invalid script rows or options")
  for key, value in pairs(extra or {}) do
    expect(key == "onDone" and type(value) == "function", "invalid script option")
  end
  local count, entries = #submitted, 0
  expect(count <= 1024, "too many script rows")
  for key in pairs(submitted) do
    expect(integer(key, 1, count), "invalid script row list")
    entries = entries + 1
  end
  expect(entries == count, "invalid script row list")
  local rows, labels, plans = copy(submitted), {}, {}
  local env = { N = N, S = S, game = game, modId = modId, labels = labels,
    map = game.player.map, npc = DSWorld.talking(game) }
  for i, row in ipairs(rows) do
    expect(type(row) == "table" and type(row[1]) == "string", "invalid script row")
    local verb = ALIASES[row[1]] or row[1]
    row[1] = verb
    local refused = S.refused and S.refused[verb]
    local custom = game.data and game.data.commands and game.data.commands[verb]
    expect(custom or not refused, refused)
    expect(custom or ARITY[verb], (verb == "replace_block" or verb == "push_screen"
      or Commands[verb]) and "native content adapter unavailable: " .. verb
      or "unsupported script command: " .. verb)
    for key in pairs(row) do
      expect(integer(key, 1, custom and 64 or ARITY[verb]), "invalid script row option: " .. verb)
    end
    local plan = { index = i }
    plans[i] = plan
    if custom then plan.custom = type(custom) == "table" and custom.fn or custom
    elseif check[verb] then check[verb](env, plan, row[2], row[3], row[4], row[5], row) end
  end
  for _, row in ipairs(rows) do
    if row[1] == "jump" or row[1] == "jump_if_true" or row[1] == "jump_if_false" then
      local target = row[2]
      expect(target == "end" or target == math.huge or integer(target, 1, count)
        or type(target) == "string" and labels[target], "missing or invalid script jump target")
    end
  end
  return rows, labels, plans, env.npc
end

local function find(env, ref)
  if ref == "player" then return "player" end
  return DSWorldAPI.find(env.N, env.game, env.N.name(env.game, env.map), env.map, ref)
end
local function person(env, ref, reason, player)
  expect(player and ref == "player" or (name(ref) or integer(ref, 0)) and (env.warped or find(env, ref)), reason)
end
local function species(env, value)
  local number
  if integer(value, 1) then number = env.N.speciesName(env.game, value) and value
  elseif name(value) then number = env.N.species(env.game, value) end
  return expect(number, "unknown species: " .. tostring(value))
end
local function store(env)
  local data = env.game.player.modData
  expect(data == nil or type(data) == "table", "invalid mod save store")
  local bucket = data and data[env.modId]
  expect(bucket == nil or type(bucket) == "table", "invalid mod save store")
  return bucket
end
local function flag(env, id)
  local key, problem = UnifiedWorld.modFlagKey(id, env.modId)
  expect(not problem, problem)
  if key then
    local bucket = store(env)
    expect(not bucket or bucket.worldFlags == nil or type(bucket.worldFlags) == "table", "invalid mod flag store")
  else expect(env.N.flag(env.game, id) ~= nil, "invalid or unknown flag") end
end
local function amount(_, _, a) expect(integer(a, 0), "invalid script amount") end
local function audio(kind)
  return function(env, _, a, b)
    expect(name(a) or integer(a, 0), "invalid audio id")
    expect(b == nil or type(b) == "table", "invalid music options")
    local list = kind == "music" and "music" or "sfx"
    local number = DSAudio.number(env.game, list, a)
    expect(DSAudio.own(number) or env.S.sound(env.game, number, kind), "native audio unavailable: " .. tostring(a))
  end
end

function check.label(env, plan, a)
  expect(name(a) and env.labels[a] == nil, "invalid or duplicate script label: " .. tostring(a))
  env.labels[a] = plan.index
end
function check.warp(env, _, a, b, c, d)
  local map, why = DSWorldAPI.warpArgs(env.N, env.game, a, b, c, d)
  expect(map, why)
  env.warped, env.map = true, map
end
function check.remember_outdoor(env, plan, a, b, c)
  local map, why = DSWorldAPI.warpArgs(env.N, env.game, a, b, c)
  expect(map, why)
  plan.escape = expect(env.S.escape(env.game, map, b, c), "native escape point unavailable")
end
function check.open_mart(env, _, a)
  expect(name(a) or integer(a, 0), "invalid mart text constant")
  expect(env.S.mart(env.game, a), "native mart content unavailable: " .. tostring(a))
end
function check.start_battle(env, plan, a, b, c)
  expect(a == "wild" or a == "trainer", "invalid script battle")
  if a == "wild" then
    local ok, number = pcall(species, env, b)
    plan.species = expect(ok and number, "unknown battle species")
    expect(integer(c, 1, 100), "invalid battle level")
  else
    plan.trainer = tonumber(b)
    expect(integer(plan.trainer, 1) and env.S.trainer(env.game, plan.trainer), "trainer content unavailable: " .. tostring(b))
  end
end
function check.static_battle(env, plan, a, b, c)
  if c ~= nil then flag(env, c) end
  check.start_battle(env, plan, "wild", a, b)
end
check.set_flag = function(env, _, a) flag(env, a) end
check.clear_flag = check.set_flag
function check.wait_flag(env, _, a, b)
  flag(env, a)
  expect(b == nil or integer(b, 0), "invalid flag timeout")
end
function check.check_flag(env, _, a)
  local private = type(a) == "string" and a:match("^mod:(.+)$")
  if private then expect(name(private), "invalid mod field") else flag(env, a) end
end
function check.wait(_, _, a) expect(integer(a, 0), "invalid wait frames") end
function check.show_text(_, _, a, b, c)
  expect(type(a) == "string" and #a <= 65536, "invalid script text")
  expect(b == nil or type(b) == "table", "invalid text substitutions")
  for token, value in pairs(b or {}) do
    expect(name(token) and (type(value) == "string" or type(value) == "number"), "invalid text substitution")
  end
  expect(c == nil, "native text options adapter unavailable")
end
check.ask = check.show_text
function check.choice(_, _, a, b)
  expect(type(a) == "table" and #a > 0 and #a <= 64, "invalid choice labels")
  for key, value in pairs(a) do expect(integer(key, 1, #a) and type(value) == "string", "invalid choice label") end
  expect(b == nil or type(b) == "table", "invalid choice options")
  for key, value in pairs(b or {}) do
    expect((key == "default" or key == "cancel") and integer(value, 1, #a), "invalid choice option")
  end
end
function check.set_field(env, _, a, b)
  expect(name(a) and not a:match("^mod%."), "invalid or foreign script field")
  expect(not a:find(":", 1, true) or a:match("^mod:"), "foreign script field")
  expect(a ~= "mod:", "invalid mod field")
  if a:match("^mod:") then store(env)
  else
    local before = env.game.player[a]
    expect(before ~= nil and type(before) ~= "table" and type(before) == type(b),
      "native field unavailable: " .. a)
  end
end
function check.set_option(env, _, a, b)
  expect(name(a) and not a:match("^mod%."), "invalid or foreign script field")
  expect(not a:find(":", 1, true), "foreign script field")
  local before = env.S.options(env.game)[a]
  expect(before ~= nil and type(before) ~= "table" and type(before) == type(b), "native option unavailable: " .. a)
end
check.give_money, check.take_money, check.take_coins, check.check_money = amount, amount, amount, amount
function check.check_dex_owned(_, _, a) expect(a == nil or integer(a, 0), "invalid script amount") end
function check.check_item(env, plan, a, b)
  local number
  if integer(a, 1) then number = env.S.itemId(env.game, a) and a
  elseif name(a) then number = env.S.item(env.game, a) end
  plan.item = expect(number, "unknown item: " .. tostring(a))
  expect(b == nil or integer(b, 1, 999), "invalid item count")
end
check.take_item = check.check_item
function check.give_item(env, plan, a, b, c, d)
  check.check_item(env, plan, a, b)
  expect(c == nil or c == false or type(c) == "string", "invalid gift text")
  expect(d == nil or type(d) == "string", "invalid bag full text")
end
function check.mark_seen(env, plan, a) plan.species = species(env, a) end
function check.play_cry(env, plan, a, b)
  plan.species = species(env, a)
  expect(b == nil or type(b) == "boolean", "invalid cry button option")
end
function check.give_pokemon(env, plan, a, b, c, d)
  plan.species = species(env, a)
  expect(integer(b, 1, 100), "invalid gift level")
  expect(c == nil or type(c) == "boolean", "invalid nickname option")
  expect(d == nil or type(d) == "boolean", "invalid gift text option")
  expect(not d or env.S.giftJingle, "native gift text unavailable")
end
function check.check_battle_result(_, _, _, _, _, _, row)
  for i = 2, #row do expect(RESULTS[row[i]], "invalid battle result") end
end
function check.move_player(_, _, a, b)
  expect(DIRS[a] and (b == nil or integer(b, 0, 1024)), "invalid script movement")
end
function check.move_npc(env, _, a, b, c)
  person(env, a, "native NPC unavailable")
  check.move_player(env, nil, b, c)
end
function check.move_npc_to(env, _, a, b, c, d)
  person(env, a, "invalid NPC position")
  expect(integer(b, 0) and integer(c, 0) and env.N.inside(env.game, env.map, b, c), "invalid NPC position")
  expect(d == nil or DIRS[d], "invalid NPC facing")
end
check.place_npc = check.move_npc_to
function check.face_object(env, _, a, b, c)
  person(env, a, "invalid object facing")
  expect(DIRS[b], "invalid object facing")
  expect(c == nil or type(c) == "table", "invalid facing options")
end
function check.face_player_dir(_, _, a) expect(DIRS[a], "invalid facing") end
function check.face(env, _, a)
  expect(DIRS[a], "invalid facing")
  expect(env.npc, "script NPC unavailable")
end
function check.face_npc(env) expect(env.npc, "script NPC unavailable") end
check.face_player = check.face_npc
function check.show_object(env, plan, a, b)
  local map = name(a) and env.N.map(env.game, a)
  expect(map and (name(b) or integer(b, 0)), "invalid script object")
  local object = DSWorldAPI.find(env.N, env.game, a, map, b)
  expect(object and not object.runtime, "native object unavailable: " .. tostring(b))
  plan.map = map
end
check.hide_object = check.show_object
function check.fade_music(_, _, a) expect(a == nil or integer(a, 0), "invalid music fade") end
check.play_sound, check.text_sound, check.play_once = audio("sound"), audio("jingle"), audio("jingle")
check.play_music, check.engage_music = audio("music"), audio("music")
function check.emote(env, _, a, b, c)
  person(env, a, "native emote target unavailable", true)
  expect(b == "shock" or b == "question" or b == "happy", "invalid emote bubble")
  expect(env.S.emotes[b], "native emote bubble unavailable: " .. b)
  expect(c == nil or integer(c, 1, 3600), "invalid emote frames")
end
function check.fade(_, _, a, b)
  expect(a == "out" or a == "in", "invalid fade direction")
  expect(b == nil or b == "black" or b == "white", "invalid fade color")
end
function check.walk_npc(env, _, a, b, c)
  person(env, a, "native NPC unavailable", true)
  expect(type(b) == "table" and #b <= 1024, "invalid script movement")
  for key, dir in pairs(b) do expect(integer(key, 1, #b) and DIRS[dir], "invalid script movement") end
  expect(c == nil or type(c) == "table", "invalid walk options")
  for key, value in pairs(c or {}) do
    expect(key == "wait" and type(value) == "boolean", "invalid walk option")
  end
end
function check.text_opts(_, _, a)
  expect(type(a) == "table" and a.auto == true, "invalid text options")
  for key in pairs(a) do expect(key == "auto", "native text option unavailable: " .. tostring(key)) end
end
function check.trade(env, _, a, b)
  expect(integer(a, 0) and b == nil, "invalid native trade")
  expect(env.S.offer(env.game, a), "native trade unavailable: " .. tostring(a))
end

local function path(S, game, object, tx, ty)
  local start = S.node(game, object)
  local function key(node) return node.x .. ":" .. node.y end
  local pending, previous, at = { start }, { [key(start)] = false }, 1
  while pending[at] and at <= 16384 do
    local node = pending[at]
    at = at + 1
    if node.x == tx and node.y == ty then
      local out, k = {}, key(node)
      while previous[k] do
        table.insert(out, 1, previous[k][2])
        k = previous[k][1]
      end
      return out
    end
    for _, dir in ipairs({ "up", "down", "left", "right" }) do
      local after = S.step(game, node, dir)
      if after and previous[key(after)] == nil then
        previous[key(after)] = { key(node), dir }
        pending[#pending + 1] = after
      end
    end
  end
  error("native movement path unavailable", 0)
end

local run = {}

local function target(t, ref)
  if ref == "player" then return ref end
  local object = DSWorldAPI.find(t.N, t.game, t.ctx.mapId, t.map, ref)
  return expect(object, "native NPC unavailable")
end
local function speaker(t)
  local npc = expect(t.ctx.npc, "script NPC unavailable")
  return expect(t.N.object(t.game, t.map, npc.id), "script NPC unavailable")
end
local function say(t, text, subs, ask)
  text = text:gsub(TOKEN, function(token)
    local value = subs and subs[token]
    if value == nil and token == "PLAYER" then value = t.game.player.name end
    return value ~= nil and tostring(value) or nil
  end)
  text = DSHooks.tokens(text, t.game)
  local opts = t.pending
  t.pending = {}
  opts.ask = ask
  return t.S.text(t.game, text, opts)
end
local function mayWrite(t, id, on)
  local key = UnifiedWorld.modFlagKey(id, t.modId)
  if key then expect(DSWorldAPI.writeFlag(t.game, t.modId, key, on)) else t.S.setFlag(t.game, id, on) end
end
local function readFlag(t, id)
  local p = t.game.player
  local private = type(id) == "string" and id:match("^mod:(.+)$")
  local bucket = private and p.modData and p.modData[t.modId]
  if bucket and bucket[private] ~= nil then return not not bucket[private] end
  local key = UnifiedWorld.modFlagKey(id, t.modId)
  if key then return (expect(UnifiedWorld.modFlag(p, t.modId, key) ~= nil, "invalid mod save store")
    and UnifiedWorld.modFlag(p, t.modId, key)) end
  return t.N.flag(t.game, id)
end
local function battle(t, start)
  t.S.join(t.game)
  local result = start()
  t.ctx.lastBattleResult, t.ctx.lastCheck = result, result == "win"
  if result == "lose" then error({ lost = true }, 0) end
end

function run.jump(_, _, a) return a end
function run.jump_if_true(t, _, a) if t.ctx.lastCheck then return a end end
function run.jump_if_false(t, _, a) if not t.ctx.lastCheck then return a end end
run["end"] = function() return "end" end
function run.label() end
function run.wait(t, _, a) t.S.wait(t.game, a) end
function run.wait_flag(t, _, a, b)
  local left = b
  t.ctx.lastCheck = readFlag(t, a) == true
  while not t.ctx.lastCheck and (not left or left > 0) do
    t.S.wait(t.game, 1)
    if t.changed() then return end
    left = left and left - 1
    t.ctx.lastCheck = readFlag(t, a) == true
  end
end
function run.set_flag(t, _, a) mayWrite(t, a, true) end
function run.clear_flag(t, _, a) mayWrite(t, a, false) end
function run.check_flag(t, _, a) t.ctx.lastCheck = readFlag(t, a) == true end
function run.show_text(t, _, a, b) say(t, a, b) end
function run.ask(t, _, a, b) t.ctx.lastCheck = say(t, a, b, true) == true end
function run.choice(t, _, a, b)
  b = b or {}
  local index = t.S.choose(t.game, a, b.default or 1) or b.cancel or #a
  t.ctx.lastChoice, t.ctx.lastCheck = { index = index, label = a[index] }, index == 1
end
function run.open_mart(t, _, a) t.S.openMart(t.game, a) end
function run.remember_outdoor(t, plan) t.S.remember(t.game, plan.escape) end
function run.warp(t, _, a, b, c, d)
  t.S.join(t.game)
  local map = expect(t.N.map(t.game, a), "unknown map")
  expect(t.N.landing(t.game, map, b, c), "destination is blocked")
  expect(t.S.warp(t.game, map, b, c, d or t.game.player.dir), "warp failed")
  map = t.game.player.map
  t.map = map
  t.ctx.mapId = t.N.name(t.game, map)
  t.ctx.source.mapId = t.ctx.mapId
end
function run.start_battle(t, plan, a, _, c)
  battle(t, function()
    if a == "wild" then return t.S.wild(t.game, plan.species, c) end
    return t.S.fight(t.game, plan.trainer)
  end)
end
function run.static_battle(t, plan, _, b, c)
  battle(t, function() return t.S.wild(t.game, plan.species, b) end)
  if c then mayWrite(t, c, true) end
  if t.ctx.npc and not t.ctx.npc.runtime and t.ctx.mapId == t.home then
    run.hide_object(t, { map = t.map }, t.ctx.mapId, t.ctx.npc.id)
  end
end
function run.set_field(t, _, a, b)
  local private, p = a:match("^mod:(.+)$"), t.game.player
  if private then
    p.modData = p.modData or {}
    p.modData[t.modId] = p.modData[t.modId] or {}
    p.modData[t.modId][private] = b
  else
    local before = p[a]
    p[a] = b
    local ok, why = t.S.savable(t.game)
    if not ok then
      p[a] = before
      error("invalid field value: " .. tostring(why or a), 0)
    end
  end
end
function run.set_option(t, _, a, b)
  t.S.options(t.game)[a] = b
  t.game:writeOptions()
end
function run.check_money(t, _, a) t.ctx.lastCheck = (t.game.player.money or 0) >= a end
function run.give_money(t, _, a)
  local p = t.game.player
  p.money = math.max(p.money or 0, math.min(t.S.moneyCap, (p.money or 0) + a))
end
function run.take_money(t, _, a) t.game.player.money = math.max(0, (t.game.player.money or 0) - a) end
function run.take_coins(t, _, a) t.S.takeCoins(t.game, a) end
function run.check_item(t, plan) t.ctx.lastCheck = t.S.count(t.game, plan.item) > 0 end
function run.give_item(t, plan, _, b, c, d)
  if not t.S.addItem(t.game, plan.item, b or 1) then
    say(t, d or t.S.words(t.game, "full", { item = plan.item }))
    return "end"
  end
  if c ~= false then say(t, c or t.S.words(t.game, "item", { item = plan.item, count = b or 1 })) end
end
function run.take_item(t, plan, _, b)
  local count = math.min(b or 1, t.S.count(t.game, plan.item))
  if count > 0 then expect(t.S.removeItem(t.game, plan.item, count), "item can't be taken") end
end
function run.heal_party(t) t.S.heal(t.game) end
function run.mark_seen(t, plan) t.S.see(t.game, plan.species) end
function run.check_dex_owned(t, _, a)
  local count = 0
  for _, value in pairs(t.game.player.caught or {}) do if value then count = count + 1 end end
  t.ctx.lastCheck = count >= (a or 1)
end
function run.check_battle_result(t, _, ...)
  local result = t.ctx.lastBattleResult or t.S.lastResult(t.game)
  t.ctx.lastCheck = false
  for i = 1, select("#", ...) do if result ~= nil and result == select(i, ...) then t.ctx.lastCheck = true end end
end
function run.give_pokemon(t, plan, _, level, skipNickname, gotText)
  local S, game, ctx = t.S, t.game, t.ctx
  local gift = DSHooks.gift(game, { species = plan.species, level = level }, ctx)
  local mon, box
  if not gift.cancelled then mon, box = S.give(game, gift) end
  ctx.lastCheck, ctx.addedToParty, ctx.boxNum = mon ~= nil, mon ~= nil and box == nil, box
  if not mon then return end
  if gotText then
    t.pending.sound = S.giftJingle
    say(t, S.words(game, "gift", { species = gift.species }))
  end
  if not gift.nickname and not skipNickname and say(t, S.words(game, "nickname", { species = gift.species }), nil, true) then
    local nick = S.nickname(game, mon)
    if nick and nick ~= "" and not t.changed() then mon.nickname = nick end
  end
  if box then say(t, S.words(game, "box", { species = gift.species, nickname = mon.nickname, box = box })) end
  ctx.lastCheck = true
end
local function move(t, who, dirs, wait)
  if #dirs == 0 then return end
  local at = t.S.node(t.game, who)
  local x, y = at.x, at.y
  for _, dir in ipairs(dirs) do
    x = x + (dir == "left" and -1 or dir == "right" and 1 or 0)
    y = y + (dir == "up" and -1 or dir == "down" and 1 or 0)
  end
  expect(t.N.inside(t.game, t.map, x, y), "script movement leaves the map")
  t.S.move(t.game, who, dirs, wait)
end
local function straight(dir, count)
  local dirs = {}
  for i = 1, count or 1 do dirs[i] = dir end
  return dirs
end
function run.move_player(t, _, a, b) move(t, "player", straight(a, b), true) end
function run.move_npc(t, _, a, b, c) move(t, target(t, a), straight(b, c), true) end
function run.walk_npc(t, _, a, b, c) move(t, target(t, a), b, not (c and c.wait == false)) end
function run.move_npc_to(t, _, a, b, c)
  t.S.join(t.game)
  move(t, target(t, a), path(t.S, t.game, target(t, a), b, c), true)
end
function run.place_npc(t, _, a, b, c, d)
  t.S.join(t.game)
  local object = target(t, a)
  t.N.place(t.game, object, b, c, d or object.dir)
end
local function face(t, who, dir)
  t.S.join(t.game)
  if who == "player" then t.game.player.dir = dir
  else t.N.place(t.game, who, who.x, t.N.y(who), dir) end
end
function run.face_object(t, _, a, b) face(t, target(t, a), b) end
function run.face_player_dir(t, _, a) face(t, "player", a) end
function run.face(t, _, a) face(t, speaker(t), a) end
local function toward(t)
  local npc, p = speaker(t), t.game.player
  local dx, dy = p.x - npc.x, t.N.y(p) - t.N.y(npc)
  return npc, math.abs(dx) > math.abs(dy) and (dx > 0 and "right" or "left") or (dy > 0 and "down" or "up")
end
function run.face_player(t) face(t, toward(t)) end
function run.face_npc(t)
  local _, dir = toward(t)
  face(t, "player", OPPOSITE[dir])
end
function run.show_object(t, plan, a, b, shown)
  t.S.join(t.game)
  local visible = shown ~= false
  local object = expect(DSWorldAPI.find(t.N, t.game, a, plan.map, b), "native object unavailable: " .. tostring(b))
  local ok, why = t.N.show(t.game, plan.map, object, visible, t.S.setFlag)
  expect(ok, why)
  DSWorld.toggled(t.game, a, b, visible)
end
function run.hide_object(t, plan, a, b) run.show_object(t, plan, a, b, false) end
function run.play_sound(t, _, a) t.S.playSound(t.game, DSAudio.number(t.game, "sfx", a)) end
function run.play_once(t, _, a) t.S.playJingle(t.game, DSAudio.number(t.game, "sfx", a)) end
function run.wait_sound(t)
  local left = 600
  while left > 0 and t.S.sounding(t.game) do
    left = left - 1
    t.S.wait(t.game, 1)
  end
end
function run.play_music(t, _, a) t.S.playMusic(t.game, DSAudio.number(t.game, "music", a)) end
function run.stop_music(t) t.S.stopMusic(t.game) end
function run.fade_music(t, _, a) t.game.audio:fadeMusic(0, (a or 10) / 2) end
function run.play_default_music(t) t.S.mapMusic(t.game) end
function run.play_cry(t, plan, _, b) t.pending.cry, t.pending.cryWait = plan.species, b end
function run.text_sound(t, _, a) t.pending.sound = DSAudio.number(t.game, "sfx", a) end
function run.engage_music(t, _, a) t.pending.engage = DSAudio.number(t.game, "music", a) end
function run.text_opts(t) t.pending.auto = true end
function run.emote(t, _, a, b, c)
  t.S.join(t.game)
  t.S.emote(t.game, target(t, a), t.S.emotes[b], c or 60)
end
function run.fade(t, _, a, b)
  t.S.join(t.game)
  t.S.fade(t.game, a == "out", b == "white")
end
function run.trade(t, _, a)
  t.S.join(t.game)
  t.ctx.lastCheck = t.S.trade(t.game, a) and true or false
end

function DSScripts.knows(verb) return ARITY[ALIASES[verb] or verb] ~= nil end

function DSScripts.queue(N, game, modId, submitted, extra, greet)
  local S = N.scripts()
  local ok, rows, labels, plans, npc = pcall(preflight, N, S, game, modId, submitted, extra)
  if not ok then return nil, tostring(rows) end
  local last = queued[game]
  if last and S.running(game, last) then return nil, "a script is already running" end
  if not N.idle(game) then return nil, "world is busy" end

  local p, hooks = game.player, Runtime.hooks
  local loader, adopted = DSHost.active(game), game.adopted
  local epoch = hooks and hooks.ownerEpoch and hooks:ownerEpoch(modId)
  local ctx = DSWorld.scriptContext(game, nil, npc)
  ctx.source = { modId = modId, mapId = ctx.mapId, strict = true }
  local t = { N = N, S = S, game = game, modId = modId, ctx = ctx, map = p.map, home = ctx.mapId, pending = {} }
  function t.changed()
    return game.player ~= p or game.adopted ~= adopted or p.map ~= t.map or DSHost.active(game) ~= loader
      or Runtime.hooks ~= hooks or hooks and hooks.ownerEpoch and hooks:ownerEpoch(modId) ~= epoch
  end

  local function invoke(plan)
    return function(hctx, verb, args)
      expect(hctx == ctx, "script context cannot change ownership")
      if plan.custom then return plan.custom(ctx, unpack(args, 1, args.n or #args)) end
      return run[verb](t, plan, unpack(args, 1, args.n or #args))
    end
  end
  local function row(index)
    local values = rows[index]
    local args = { n = 0 }
    for key, value in pairs(values) do
      if key > 1 then args[key - 1], args.n = value, math.max(args.n, key - 1) end
    end
    local act, verb = invoke(plans[index]), values[1]
    if DSHost.active(game) and Runtime.wantsHook("script.command") then
      return Runtime.call("script.command", act, ctx, verb, args)
    end
    return act(ctx, verb, args)
  end
  local function body()
    local index = 1
    if greet and npc then run.face_player(t) end
    while rows[index] do
      if t.changed() then error({ reason = "world changed" }, 0) end
      local jump = row(index)
      if t.changed() then error({ reason = "world changed" }, 0) end
      local before = index
      if type(jump) == "string" then index = jump == "end" and math.huge or expect(labels[jump], "missing script label: " .. jump)
      elseif type(jump) == "number" then
        expect(jump == math.huge or integer(jump, 1, #rows), "invalid script jump target")
        index = jump
      else index = index + 1 end
      if index <= before then S.wait(game, 1) end
    end
    S.join(game)
  end

  local token = { reason = "world changed" }
  local function finish()
    if token.done then return end
    token.done = true
    if queued[game] == token then queued[game] = nil end
    if token.lost then S.whiteOut(game) end
    local fine, why = pcall(function()
      if DSHost.active(game) and Runtime.wants("script.ended") then
        Runtime.emit("script.ended", { ctx = ctx, completed = token.reason == nil })
      end
    end)
    if not fine then Runtime.reportError(modId, "world script event failed: " .. tostring(why)) end
    if not (extra and extra.onDone) then return end
    local previous = Runtime.currentMod
    Runtime.currentMod = modId
    fine, why = pcall(extra.onDone, token.reason == nil, token.reason)
    Runtime.currentMod = previous
    if not fine then Runtime.reportError(modId, "world script callback failed: " .. tostring(why)) end
  end

  queued[game] = token
  if loader and Runtime.wants("script.started") then
    local fine, why = pcall(Runtime.emit, "script.started", { ctx = ctx })
    if not fine then Runtime.reportError(modId, "world script event failed: " .. tostring(why)) end
  end
  S.play(game, token, npc, function()
    local fine, why = pcall(body)
    if fine then token.reason = nil
    elseif type(why) == "table" then
      if why.lost then token.lost = S.lose(game) ~= false
      elseif why.cancelled then token.reason = "battle cancelled"
      elseif why.reason then token.reason = why.reason end
    else token.reason = "world operation failed: " .. tostring(why) end
  end, function(reason)
    if reason then token.reason = reason end
    finish()
  end)
  return true
end

return DSScripts
