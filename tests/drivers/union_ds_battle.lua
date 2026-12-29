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

local function foe(t, n, level, moves, hp)
  local b = Table.baseStats(t, n)
  local function st(base) return math.floor(2 * base * level / 100) + 5 end
  hp = math.floor(2 * b.hp * level / 100) + level + 10
  local out = { species = n, level = level, hp = hp, maxHp = hp, atk = st(b.atk), def = st(b.def), speed = st(b.spe),
    spAtk = st(b.spa), spDef = st(b.spd), gender = 0, friendship = 70, moves = {} }
  for i, id in ipairs(moves) do out.moves[i] = { id = id, pp = t.moves[id][4], ppUps = 0 } end
  return out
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

  local menus, switched, seen = 0, false, {}
  still("standby")
  for _ = 1, 60000 do
    step()
    U.wait(1)
    if result then break end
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
  U.wait(60)
  still("back")
  ok(result ~= nil and result.why == "faint", "played to the end: " .. tostring(result and result.outcome) .. "/" .. tostring(result and result.why))
  ok(count == 1, "reported once")
  ok(menus >= 3, "asked for moves " .. menus .. " times")
  ok(host.battle(game) == nil, "the field is back")
  ok(require("src.link.Json").encode(game.player.party) == party, "the party is untouched")
  print(fails == 0 and "ALL PASS" or (fails .. " FAILURES"))
  love.event.quit(fails == 0 and 0 or 1)
  coroutine.yield()
end
