-- luajit tests/gen4/union_battle_test.lua
package.path = "./?.lua;./?/init.lua;" .. package.path
love = love or require("tests.love_stub")
local T = require("tests.harness").suite("HeartGold Union battle")
local Beats = require("src.ui.g3u.ds.Beats")
local Text4 = require("src.ui.g3u.ds.Text4")
local Facade = require("src.ui.g3u.Gen2Facade")

local function msg(id, fill) return { kind = "msg", id = "STRINGID_" .. id, fill = fill or {} } end
local function at(side) return { side = side, index = 1 } end

local beats = Beats.new()
beats:push({ msg("USEDMOVE", { atk = at(0), currentMove = { move = 3 } }),
  { kind = "move", user = 0, target = 1, moveId = 3, turn = 0 }, { kind = "hp", side = 1, from = 90, to = 70, max = 90, hit = true },
  { kind = "move", user = 0, target = 1, moveId = 3, turn = 1 }, { kind = "hp", side = 1, from = 70, to = 50, max = 90, hit = true },
  msg("SUPEREFFECTIVE"), msg("HITXTIMES", { buff1 = 2 }),
  { kind = "status", side = 1, status = "BRN" }, msg("PKMNWASBURNED", { eff = at(1) }),
  msg("PKMNHURTBYBURN", { atk = at(1) }), { kind = "anim", name = "BURN" }, { kind = "hp", side = 1, from = 50, to = 39, max = 90 },
  { kind = "prompt", what = "move" } })
local used = beats:next()
T.eq(used.kind, "used", "a move is told with its name")
T.eq(#used.strike.blows, 2, "both hits belong to it")
T.eq(used.strike.blows[2].hp, 50, "the second hit ends at the HP that is left")
T.eq(beats:next().id, "STRINGID_SUPEREFFECTIVE", "then what is said about it")
T.eq(beats:next().id, "STRINGID_HITXTIMES", "and the number of hits")
local burn = beats:next()
T.eq(burn.before[1].status, "BRN", "a new status comes before its message")
local hurt = beats:next()
T.eq(hurt.hp[1].to, 39, "HP lost to a burn goes with its message")
T.eq(beats:next().kind, "prompt", "the prompt comes last")
T.eq(beats:next(), nil, "nothing is left")

for id in pairs(Facade.MSG) do T.check(Text4.LINES[id], "HeartGold has a line for " .. id) end

local path = os.getenv("HEARTGOLD_ROM")
if not path or path == "" then return T.finish() end
local file = assert(io.open(path, "rb"))
local cart = require("src.import.gen4.Cart").open(file:read("*a"))
file:close()

local BattleSession = require("src.online.union.BattleSession")
local Datasets = require("src.online.xgen.Datasets")
local F = require("tests.engine._g3u_fixture")
local L = require("tests.support.g3u_loopback")
local Presenter = require("src.ui.g3u.DSPresenter")
local Table = require("src.battle.g3u.Table")

local data = assert(Datasets.build("heartgold", { cart = cart }))
local rules = assert(Table.build(data, 3))
local font = { wrap = function(_, text)
  local out = {}
  for line in (text .. "\n"):gmatch("(.-)\n") do out[#out + 1] = line end
  return out
end }

local said, bad = {}, {}
local BattleClass = require("src.core.game4.battle.Battle")
local display = BattleClass._display
function BattleClass:_display(message, ...)
  if type(message) ~= "string" or message:find("@%d") or message:find("table:") then bad[#bad + 1] = tostring(message) end
  said[message or "nil"] = true
  return display(self, message, ...)
end

local printed, realPrint = {}, print
local function quiet(fn)
  print = function(...) printed[#printed + 1] = table.concat({ tostring((...)) }, " ") end
  local ok, why = pcall(fn)
  print = realPrint
  if not ok then error(why, 0) end
end

local function fight(seed, animated)
  local rnd = F.lcg(seed)
  local mine, theirs = F.randomParty(rules, rnd, 3), F.randomParty(rules, rnd, 3)
  local netA, netB = L.pair()
  local go = { seed = seed * 7919, size = 3 }
  local gens, names = { [0] = 4, [1] = 3 }, { [0] = "LYRA", [1] = "MAY" }
  local me = BattleSession.new({ net = netA, seat = 0, go = go, gens = gens, data = data, records = mine, names = names })
  local bot = BattleSession.new({ net = netB, seat = 1, go = go, gens = gens, data = data, records = theirs, names = names })
  local step = L.bot(bot, { seed = seed, switches = true })
  local audio = setmetatable({}, { __index = function() return function() return false end end })
  local waiter
  local player = { name = "LYRA", sprite = 97, map = 2, settings = { 1, animated and 0 or 1, 0 }, party = { { species = 152, hp = 5 } } }
  local result, count
  local game = { cart = cart, player = player, audio = audio, hud = { font = font }, unionRoom = { ui = {
    hold = function(_, _, tick) waiter = { tick = tick, close = function() waiter = nil end } return waiter end,
    say = function(_, _, done) done() end } } }
  package.loaded["src.core.game4.field.Sound"] = { ambient = function() end }
  local run = assert(Presenter.start(game, me, { names = { me = "LYRA", foe = "MAY" }, foeGender = 1,
    onDone = function(r) result, count = r, (count or 0) + 1 end }))
  local wrong, menus = nil, 0
  for _ = 1, 400000 do
    step()
    if result then break end
    if waiter then waiter.tick() end
    local b = game.battle
    if b then
      b.transition = nil
      if b.trainer.class ~= 1 then wrong = "the picture of the other player" end
      if not animated then b.animated = false end
      b:update(1 / 15)
      if b.phase == "choose" and me.phase == "choose" and not b.anim and not b.options then
        menus = menus + 1
        for seat = 0, 1 do
          local live, mon = me.match:party(seat)[me.match:active(seat)], run:mon(seat)
          if live.hp ~= mon.hp then wrong = wrong or ("menu %d seat %d: %s ~= %s"):format(menus, seat, live.hp, mon.hp) end
        end
        for i, m in ipairs(b.moves) do
          local live = me:myParty()[me.match:active(0)]
          if m.key and (m.id ~= live.moves[i] or b.ally.pp[m.key] ~= live.pp[i]) then wrong = wrong or "move " .. i end
        end
        local legal = {}
        for _, a in ipairs(me:legal()) do if a.kind ~= "forfeit" then legal[#legal + 1] = a end end
        local pick = legal[rnd(#legal)]
        if pick.kind == "switch" then b:switch(pick.index, false)
        elseif pick.slot == 0 then b:_act(b.moves[1])
        else b:_act(b.moves[pick.slot]) end
      elseif b.phase == "choose" and me.phase == "replace" and b.panel then
        local legal = me:legal()
        b:switch(legal[rnd(#legal)].index, true)
      end
    end
  end
  return { result = result, count = count, wrong = wrong, menus = menus, player = player, game = game, bot = bot }
end

for seed = tonumber(arg[1]) or 1, tonumber(arg[2]) or 12 do
  local animated = seed % 3 == 0
  local out
  quiet(function() out = fight(seed, animated) end)
  local label = "fight " .. seed .. (animated and " with pictures: " or ": ")
  T.check(out.result, label .. "ends")
  T.eq(out.count, 1, label .. "is reported once")
  T.eq(out.result and out.result.why, "faint", label .. "is played to the end")
  T.eq(out.bot.result and out.bot.result.why, "faint", label .. "on both sides")
  T.eq(out.wrong, nil, label .. "shows what the rules have at every menu")
  T.check(out.menus > 0, label .. "asks for moves")
  T.eq(out.game.battle, nil, label .. "gives the field back")
  T.eq(#out.player.party, 1, label .. "leaves the party alone")
  T.eq(out.player.party[1].hp, 5, label .. "and its HP")
end
T.eq(table.concat(bad, " | "), "", "every message is filled in")
T.eq(table.concat(printed, " | "), "", "nothing is reported as missing")
T.finish()
