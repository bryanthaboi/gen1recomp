-- luajit tests/gen5/union_battle_test.lua
package.path = "./?.lua;./?/init.lua;" .. package.path
love = love or require("tests.love_stub")
local T = require("tests.harness").suite("Black Union battle")
local Facade = require("src.ui.g3u.Gen2Facade")
local Text5 = require("src.ui.g3u.ds.Text5")

local BUILT = { STRINGID_MAGNITUDESTRENGTH = true, STRINGID_PKMNSXWOREOFF = true }
for id in pairs(Facade.MSG) do
  T.check(BUILT[id] or Text5.LINES[id] or Text5.SILENT[id], "Black has a line or a decision for " .. id)
end

local path = os.getenv("BLACK_ROM")
if not path or path == "" then return T.finish() end
local file = assert(io.open(path, "rb"))
local cart = require("src.import.gen5.Cart").open(file:read("*a"))
file:close()

local Battle = require("src.core.game5.Battle")
local BattleSession = require("src.online.union.BattleSession")
local Datasets = require("src.online.xgen.Datasets")
local F = require("tests.engine._g3u_fixture")
local L = require("tests.support.g3u_loopback")
local Presenter = require("src.ui.g3u.DSPresenter")
local Table = require("src.battle.g3u.Table")

local Art = require("src.core.game5.battle.Art")
local Cells = require("src.import.gen5.Cells")
local Lz = require("src.import.gen5.Lz")
T.eq(Cells.parse(Lz.decode(cart:member("a/0/7/2", 8 + 2))).mapping, 1, "Hilda's pieces are numbered for the packed picture")
T.eq(Cells.parse(Lz.decode(cart:member("a/0/7/2", 37 * 8 + 2))).mapping, 4, "Cheren's for the sheet")
for _, id in ipairs({ "class0", "class1", "class2", "cheren" }) do
  for i, oam in ipairs(Art.new(cart):actor(id).sprite.cells.cells[1].oams) do
    T.eq(oam.tile_index, (oam.draw_x + 40) / 8 + (oam.draw_y + 40) * 4, id .. " piece " .. i .. " comes from its place on the sheet")
  end
end

local data = assert(Datasets.build("black", { cart = cart }))
local rules = assert(Table.build(data, 3))
local native = Battle.new(cart)

local bad = {}
local say = Battle.say
function Battle:say(message, ...)
  if type(message) ~= "string" or message:find("\240\159\143\183") or message:find("table:") then bad[#bad + 1] = tostring(message) end
  return say(self, message, ...)
end

local printed, realPrint = {}, print
local function quiet(fn)
  print = function(...) printed[#printed + 1] = table.concat({ tostring((...)) }, " ") end
  local ok, why = xpcall(fn, debug.traceback)
  print = realPrint
  if not ok then error(why, 0) end
end

local function fight(seed)
  local rnd = F.lcg(seed)
  local mine, theirs = F.randomParty(rules, rnd, 3), F.randomParty(rules, rnd, 3)
  local netA, netB = L.pair()
  local go = { seed = seed * 7919, size = 3 }
  local gens, names = { [0] = 5, [1] = 3 }, { [0] = "HILBERT", [1] = "MAY" }
  local me = BattleSession.new({ net = netA, seat = 0, go = go, gens = gens, data = data, records = mine, names = names })
  local bot = BattleSession.new({ net = netB, seat = 1, go = go, gens = gens, data = data, records = theirs, names = names })
  local step = L.bot(bot, { seed = seed, switches = true })
  local audio = setmetatable({}, { __index = function() return function() return false end end })
  local waiter, result, count, event, resumed
  local player = { name = "Hilbert", gender = 0, speed = 3, noScene = seed % 3 ~= 0, map = "zone:422", party = { { id = 495, hp = 5 } } }
  local field = { data = native.data, audio = audio }
  local game
  game = { cart = cart, player = player, battle = field, text = native.data.text, mode = "field",
    event = function(self, fn) event = coroutine.create(fn) assert(coroutine.resume(event, self)) end,
    fight = function(self, kind, options)
      self.battle:begin(options.player, kind, options)
      self.mode = "battle"
      local got = coroutine.yield()
      self.mode = "field"
      return got
    end,
    unionRoom = { ui = { skin = {},
      hold = function(_, _, tick) waiter = { tick = tick, close = function() waiter = nil end } return waiter end,
      say = function(_, _, done) done() end } } }
  local run = assert(Presenter.start(game, me, { names = { me = "HILBERT", foe = "MAY" }, foeGender = 1,
    onDone = function(r) result, count = r, (count or 0) + 1 end }))
  local wrong, menus = nil, 0
  for _ = 1, 400000 do
    step()
    if result then break end
    if waiter then waiter.tick() end
    local b = game.battle
    if b ~= field and not resumed then
      if b.opponent.class ~= 1 then wrong = "the picture of the other player" end
      b:update(1 / 15)
      if b.result then
        resumed = true
        assert(coroutine.resume(event, b.result))
        game.afterEvent()
      elseif b.mode == "party" and b.roster.page == "menu" then
        b:press("a") -- Confirm SHIFT for both voluntary and forced switches.
      elseif b.mode == "commands" and me.phase == "choose" then
        menus = menus + 1
        for seat = 0, 1 do
          local live, mon = me.match:party(seat)[me.match:active(seat)], run:mon(seat)
          if live.hp ~= mon.hp then wrong = wrong or ("menu %d seat %d: %s ~= %s"):format(menus, seat, live.hp, mon.hp) end
        end
        local live = me:myParty()[me.match:active(0)]
        for i, m in ipairs(b.hero.moves) do
          if m.id ~= live.moves[i] or m.pp ~= live.pp[i] then wrong = wrong or "move " .. i end
        end
        local legal = {}
        for _, a in ipairs(me:legal()) do if a.kind ~= "forfeit" then legal[#legal + 1] = a end end
        local pick = legal[rnd(#legal)]
        b.cursor = pick.kind == "switch" and 3 or 1
        b:press("a")
        if b.mode == "moves" or b.mode == "party" then
          b.cursor = pick.kind == "switch" and pick.index or pick.slot
          b:press("a")
        end
      elseif b.mode == "party" and me.phase == "replace" then
        local legal = me:legal()
        b.cursor = legal[rnd(#legal)].index
        b:press("a")
      end
    end
  end
  return { result = result, count = count, wrong = wrong, menus = menus, player = player, back = game.battle == field, bot = bot }
end

for seed = tonumber(arg[1]) or 1, tonumber(arg[2]) or 12 do
  local out
  quiet(function() out = fight(seed) end)
  local label = "fight " .. seed .. ": "
  T.check(out.result, label .. "ends")
  T.eq(out.count, 1, label .. "is reported once")
  T.eq(out.result and out.result.why, "faint", label .. "is played to the end")
  T.eq(out.bot.result and out.bot.result.why, "faint", label .. "on both sides")
  T.eq(out.wrong, nil, label .. "shows what the rules have at every menu")
  T.check(out.menus > 0, label .. "asks for moves")
  T.check(out.back, label .. "gives the field its own battle back")
  T.eq(#out.player.party, 1, label .. "leaves the party alone")
  T.eq(out.player.party[1].hp, 5, label .. "and its HP")
end
T.eq(table.concat(bad, " | "), "", "every message is filled in")
T.eq(table.concat(printed, " | "), "", "nothing is reported as missing")
T.finish()
