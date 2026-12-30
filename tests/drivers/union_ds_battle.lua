local U = require("tests.drivers.util")
local BattleSession = require("src.online.union.BattleSession")
local Client = require("src.online.Client")
local Datasets = require("src.online.xgen.Datasets")
local FakeRelay = require("tests.support.fake_relay")
local GameVersion = require("src.core.GameVersion")
local L = require("tests.support.g3u_loopback")
local Project = require("src.online.xgen.Project")
local Protocol2 = require("src.online.Protocol2")
local Table = require("src.battle.g3u.Table")

local HOST = {}

HOST.heartgold = {
  gen = 4,
  start = function(game)
    local p = require("src.core.game4.Profile").new(0, "Ethan")
    p.starter, p.spawn = 155, 7
    p.map, p.x, p.z, p.dir = 2, 8, 8, "down"
    p.dynamicWarp = { map = 81, warp = 0, x = 7, z = 2, dir = "down" }
    p.party = { { species = 157, level = 50, moves = { 53, 19, 108, 156 }, isStarter = true },
      { species = 16, level = 20, moves = { 33 } }, { species = 248, level = 60, moves = { 89, 157, 242, 201 } } }
    p.dex, p.bag, p.gear, p.trainerCard, p.canSave, p.optionsButton = true, true, true, true, true, true
    require("src.core.game4.battle.Roster").prepare(game.cart, p)
    game.title, game.player = nil, p
    game.world:setPlayer(p)
    game:place()
  end,
  records = function(game, data)
    local out, cart = {}, game.cart
    for i, record in ipairs(game.player.party) do
      out[i] = assert(Project.mon(record, data, { cart = cart }))
    end
    return out
  end,
  battle = function(game) return game.battle end,
}

HOST.black = {
  gen = 5,
  start = function(game)
    local p = require("src.core.game5.Profile").new(require("src.core.GameVersion").get())
    p.name, p.stage, p.starter, p.postgame = "Hilbert", 65, 495, true
    p.map, p.x, p.y, p.dir = "zone:422", 9, 12, "up"
    p.unionReturn = { map = "zone:41", x = 4, y = 5, dir = "down" }
    p.party = {}
    for i, row in ipairs({ { 157, 50, 53, 19, 108, 156 }, { 16, 20, 33 }, { 248, 60, 89, 157, 242, 201 } }) do
      local mon = game.battle:mon(row[1], row[2])
      mon.moves = {}
      for at = 3, #row do mon.moves[at - 2] = { id = row[at], pp = game.battle:move(row[at]).pp } end
      p.party[i] = mon
    end
    game.player, game.continue = p, nil
    game:scene("field")
  end,
  records = function(game, data)
    local out = {}
    for i, record in ipairs(game.player.party) do out[i] = assert(Project.mon(record, data, { cart = game.cart })) end
    return out
  end,
  battle = function(game) return game.battle.union and game.battle or nil end,
}
HOST.soulsilver, HOST.white = HOST.heartgold, HOST.black

local function foe(t, n, level, moves, hp)
  local b = Table.baseStats(t, n)
  local function st(base) return math.floor(2 * base * level / 100) + 5 end
  hp = math.floor(2 * b.hp * level / 100) + level + 10
  local out = { species = n, level = level, hp = hp, maxHp = hp, atk = st(b.atk), def = st(b.def), speed = st(b.spe),
    spAtk = st(b.spa), spDef = st(b.spd), gender = 0, friendship = 70, moves = {} }
  for i, id in ipairs(moves) do out.moves[i] = { id = id, pp = t.moves[id][4], ppUps = 0 } end
  return out
end

local function heartgold(game, host, me, step, still, ok, done)
  local menus, switched, seen = 0, false, {}
  still("standby")
  for _ = 1, 60000 do
    step()
    U.wait(1)
    if done() then break end
    local b = host.battle(game)
    if b then
      local text = tostring(b.message or "")
      for _, find in ipairs({ "challenged", "Gen 3", "sent out", "Go!", "used", "fainted", "withdrew", "defeated", "substitute" }) do
        if text:find(find) and not seen[find] and not b.transition and b.phase ~= "choose" then
          seen[find] = (b.timer or 0)
        elseif seen[find] and seen[find] ~= true and text:find(find) then
          seen[find] = seen[find] + 0.02
          local printed = not b.printer or b.printer.done
          if printed then
            seen[find] = true
            still((find:gsub("[^%a%d]", "")))
          end
        end
      end
      if b.anim and b.anim.flicker and b.anim.frame >= b.anim.flicker + 10 then still("hit") end
      if b.phase == "choose" and not b.anim and not b.options and me.phase == "choose" and not b.panel then
        menus = menus + 1
        if menus == 1 then
          U.wait(20)
          still("menu")
          b.menu, b.cursor = "moves", 1
          U.wait(10)
          still("moves")
          b.menu, b.cursor = "command", 4
          b:_select()
          U.wait(20)
          still("party")
          b.panel = nil
          b.menu, b.cursor = "command", 1
        end
        local slots = {}
        for _, a in ipairs(me:legal()) do
          if a.kind == "move" then slots[#slots + 1] = a.slot end
          if a.kind == "switch" and not switched and menus == 3 then switched = a.index end
        end
        if menus == 3 and switched then ok(b:switch(switched, false), "a switch is taken")
        elseif slots[1] == 0 then b:_act(b.moves[1])
        else b:_act(b.moves[slots[(menus - 1) % #slots + 1]]) end
      elseif b.phase == "choose" and me.phase == "replace" and b.panel then
        U.wait(20)
        still("replacement")
        b:switch(me:legal()[1].index, true)
      end
    end
  end
  return menus
end

local function black(game, host, me, step, still, ok, done)
  local menus, switched, seen, stage = 0, false, {}, nil
  local shots = { challenge = 2.2, enter = 1, hit = 1.7, move = 0.8, faint = 1.6, victory = 0.8, drain = 0.3, status = 0.4 }
  still("standby")
  for _ = 1, 90000 do
    step()
    U.wait(1)
    if done() then break end
    local b = host.battle(game)
    if game.mode == "battle" and b and b.script then
      local e = b.mode == "message" and b.effect
      local name = e and (e.kind == "enter" and (e.target == b.hero and "go" or "sentout") or e.kind)
      if name and shots[e.kind] and not seen[name] and b.elapsed >= shots[e.kind] and b.elapsed < shots[e.kind] + 0.4 then
        seen[name] = true
        still(name)
      end
      local text = b.mode == "message" and not e and b.message or ""
      for _, find in ipairs({ "Gen 3", "come back", "withdrew", "stand by", "substitute" }) do
        if text:find(find) and not seen[find] and b.elapsed > 0.7 then
          seen[find] = true
          still((find:gsub("%W", "")))
        end
      end
      if b.mode == "commands" and me.phase == "choose" then
        if stage ~= b.age and b.elapsed > 0.3 then
          menus = menus + 1
          if menus == 1 then
            still("menu")
            b.cursor = 4
            b:press("a")
            U.wait(30)
            still("forfeit")
            ok(b.asking ~= nil, "running asks about forfeiting")
            b:press("b")
            U.wait(10)
            ok(b.mode == "commands" and not me.result, "no keeps the battle going")
          end
          if menus == 3 then
            b.cursor = 3
            b:press("a")
            U.wait(20)
            still("party")
            for _, a in ipairs(me:legal()) do if a.kind == "switch" then switched = a.index end end
            b.cursor = switched or 1
            b:press(switched and "a" or "b")
            if b.mode == "party" then b:press("a") end
          else
            b.cursor = 1
            b:press("a")
          end
        end
      elseif b.mode == "moves" and me.phase == "choose" then
        if menus == 1 then U.wait(20) still("moves") end
        local slots = {}
        for _, a in ipairs(me:legal()) do if a.kind == "move" then slots[#slots + 1] = a.slot end end
        b.cursor = slots[(menus - 1) % #slots + 1]
        b:press("a")
      elseif b.mode == "party" and me.phase == "replace" then
        U.wait(20)
        still("replacement")
        b.cursor = me:legal()[1].index
        b:press("a")
        if b.mode == "party" then b:press("a") end
      end
    end
  end
  ok(switched and seen["come back"], "a switch is taken")
  return menus
end

return function(game)
  local fails = 0
  local function ok(cond, line)
    if not cond then fails = fails + 1 end
    print((cond and "PASS " or "FAIL ") .. line)
    return cond
  end
  local version = GameVersion.get()
  local host = assert(HOST[version])
  local dir = assert(os.getenv("POKEPORT_SHOT_DIR"))
  U.wait(30)
  local seat = FakeRelay.new({ clock = function() return love.timer.getTime() end }):seat("00000001", "ETHAN")
  Client.reset()
  Client.configure({ relayAddress = "fake:3", connect = function() return seat.transport end })
  Protocol2.XGEN = 2
  host.start(game)
  U.wait(60)
  local party = require("src.link.Json").encode(game.player.party)

  local data = assert(Datasets.get(version))
  local records = host.records(game, data)
  local t = assert(Table.build(data, 3))
  local theirs = { foe(t, 121, 45, { 57, 109, 164, 86 }), foe(t, 143, 50, { 34, 156 }), foe(t, 94, 40, { 247, 101 }) }
  local netA, netB = L.pair()
  local go, gens, names = { seed = 4242, size = 3 }, { [0] = host.gen, [1] = 3 }, { [0] = "ETHAN", [1] = "MAY" }
  local bot = BattleSession.new({ net = netB, seat = 1, go = go, gens = gens, data = data, records = theirs, names = names })
  local step = L.bot(bot, { seed = 11, switches = true })

  local result, count = nil, 0
  local handle, why = require("src.ui.g3u.Launch").start(game, host.gen, { ruleset = "g3u", net = netA, seat = 0,
    go = go, gens = gens, names = names, records = records, foeGender = 1, onDone = function(r) result, count = r, count + 1 end })
  if not ok(handle, "the battle starts " .. tostring(why or "")) then return love.event.quit(1) end
  local me = handle.bs

  local taken, number = {}, 0
  local function still(name)
    if taken[name] then return end
    taken[name], number = true, number + 1
    ok(U.still(game, ("%s/union_battle_%s_%02d_%s.png"):format(dir, version, number, name)), "shot " .. name)
  end

  local menus = 0
  if host.gen == 5 then menus = black(game, host, me, step, still, ok, function() return result end)
  else menus = heartgold(game, host, me, step, still, ok, function() return result end) end
  U.wait(60)
  still("back")
  ok(result ~= nil and result.why == "faint", "played to the end: " .. tostring(result and result.outcome) .. "/" .. tostring(result and result.why))
  ok(count == 1, "reported once")
  ok(menus >= 3, "asked for moves " .. menus .. " times")
  ok(host.battle(game) == nil and game.mode ~= "battle", "the field is back")
  ok(require("src.link.Json").encode(game.player.party) == party, "the party is untouched")
  print(fails == 0 and "ALL PASS" or (fails .. " FAILURES"))
  love.event.quit(fails == 0 and 0 or 1)
  coroutine.yield()
end
