-- BLACK_ROM=/path/to/your.nds luajit tests/gen5/test_black_talks.lua
package.path = "./?.lua;./?/init.lua;" .. package.path
love = require("tests.love_stub")
local T = require("tests.harness").suite("Black GTS Negotiations")
local rom = os.getenv("BLACK_ROM")
if not rom then T.finish() return end
local file = assert(io.open(rom, "rb"))
local cart = require("src.import.gen5.Cart").open(file:read("*a"))
file:close()
local Cargo = require("src.online.global.Cargo")
local Client = require("src.online.global.Talks")
local Gts = require("src.online.global.Gts")
local State = require("src.online.global.State")
local Profile = require("src.core.game5.Profile")
local battle = require("src.core.game5.Battle").new(cart)

-- Both seats of one talk, as the server keeps them.
local seats, trades, gone = {}, {}, false
local function other(name) return seats[name == "ANN" and "BEA" or "ANN"] end
local answers = {}
answers["talks/seek"] = function(name, body)
  seats[name] = { said = {}, wish = body }
  if not other(name) then return { waiting = true } end
  return { match = ("c"):rep(24), seat = 0, level = 1, pair = ("d"):rep(32),
    rival = { name = name == "ANN" and "BEA" or "ANN", look = other(name).wish.look, line = other(name).wish.line } }
end
answers["talks/step"] = function(name, body)
  local value = body.records or body.pick
  if value == nil then value = body.agree end
  seats[name].said[body.n] = value
  if body.records then seats[name].records = body.records end
  if body.pick then seats[name].pick = body.pick end
  local heard = other(name).said[body.n]
  if heard == nil then return { waiting = true } end
  if type(heard) == "table" then
    local shown = {}
    for i, mon in ipairs(heard) do
      shown[i] = { species = mon.id, level = mon.level, gender = 1, form = 0, nickname = mon.nickname, ot = "X", item = 0, pid = i }
    end
    heard = shown
  end
  return { value = heard }
end
answers["talks/trade"] = function(name, body)
  if gone then return nil, "gone" end
  trades[name] = body.op
  if not trades[name == "ANN" and "BEA" or "ANN"] then return { waiting = true } end
  return { op = body.op, status = "traded", record = other(name).records[seats[name].pick], with = { name = "PAL" } }
end
answers["gts/withdraw"] = function(_, body) return { op = body.op, status = "void" } end
answers["gts/claim"] = function() return {} end

local function side(name, ids)
  local p = Profile.new()
  p.name, p.stage, p.starter, p.postgame, p.party = name, 65, 495, true, {}
  for i, id in ipairs(ids) do p.party[i] = battle:mon(id, 20) end
  local terminal = { save = function() return p end, write = function() return true end, forget = function() end, join = function() return true end }
  function terminal:call(route, body)
    coroutine.yield()
    return answers[route](name, body)
  end
  local cargo = Cargo.new(5, { cart = cart, battle = battle, player = p })
  local client = Client.new(terminal, 5, {})
  return { p = p, cargo = cargo, client = client, gts = Gts.new(terminal, cargo, "talk") }
end

local function plays(own, look, agreed)
  local got = own.client:seek({ look = look, line = { bank = 0, number = 0, words = {} }, level = 1, want = 0, have = 0 })
  local link = own.client:link(got.match)
  local function step(kind, body, count)
    link:post(body)
    local value, over
    repeat
      value, over = link:take()
      coroutine.yield()
    until value ~= nil or over
    T.check(Client.sound[kind](value, own.cargo, got.level, count), kind .. " is understood")
    return value
  end
  step("offer", { records = { own.cargo:pack(own.p.party[1]), own.cargo:pack(own.p.party[2]) } })
  local index = step("pick", { pick = 2 }, 2)
  own.heard = step("agree", { agree = agreed })
  own.got = got
  own.out = agreed and own.heard and own.gts:talk({ where = "party", index = index }, got.match)
end

local function both(a, b)
  local work = { coroutine.create(a), coroutine.create(b) }
  for _ = 1, 500 do
    for _, one in ipairs(work) do
      if coroutine.status(one) ~= "dead" then
        local ok, why = coroutine.resume(one)
        assert(ok, debug.traceback(one, tostring(why)))
      end
    end
  end
  assert(coroutine.status(work[1]) == "dead" and coroutine.status(work[2]) == "dead", "nobody waits forever")
end

local ann, bea = side("ANN", { 495, 504, 506 }), side("BEA", { 498, 519, 509 })
both(function() plays(ann, 3, true) end, function() plays(bea, 9, true) end)
T.check(ann.got.rival.name == "BEA" and ann.got.rival.look == 9, "they see each other")
T.check(ann.out.what == "received" and ann.p.party[3].id == 519 and #ann.p.party == 3, "what was picked comes")
T.check(bea.out.what == "received" and bea.p.party[3].id == 504 and bea.p.party[1].id == 498, "to both")
T.eq(ann.p.globalTerminal.talk, nil, "nothing is held any more")
ann.client:met(ann.got)
ann.client:met(ann.got)
T.check(#ann.client:partners() == 1 and ann.client:partner(ann.got.pair).trades == 2, "the partner is remembered once")

seats, trades = {}, {}
both(function() plays(ann, 3, true) end, function() plays(bea, 9, false) end)
T.eq(ann.heard, false, "a no is heard as one")

-- Nothing comes of the trade: the Pokémon goes back.
gone = true
local out
both(function() out = ann.gts:talk({ where = "party", index = 1 }, ("c"):rep(24)) end, function() end)
T.check(out.what == "returned" and out.refusal == "gone" and #ann.p.party == 3, "it comes back")

local sound = Client.sound.offer
local low = { species = 1, level = 30, gender = 1, form = 0, item = 0, ot = "X" }
local high = { species = 1, level = 60, gender = 1, form = 0, item = 0, ot = "X" }
T.check(sound({ low }, ann.cargo, 1) and not sound({ low, high }, ann.cargo, 1), "the level is agreed on")
T.check(not sound({}, ann.cargo, 0) and not sound({ low, low, low, low }, ann.cargo, 0), "one to three are offered")

local function member() return true end
local held = { op = ("a"):rep(32), kind = "talk", mon = {} }
T.check(State.valid({ talk = held }, member) and not State.valid({ gts = held }, member), "a talk has its own place")
T.check(not State.valid({ partners = { { pair = "x", name = "KAZ", look = 1, trades = 1 } } }, member), "a partner has an id")
T.finish()
