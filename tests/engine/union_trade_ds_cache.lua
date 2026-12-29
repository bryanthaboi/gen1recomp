package.path = "./?.lua;./?/init.lua;" .. package.path
love = love or require("tests.love_stub")
local T = require("tests.harness")
local F = require("tests.engine._xgen_fixture")
local Model = require("src.online.union.TradePrepModel")
local Txn = require("src.online.union.TradeTxn")
local TradeConvert = require("src.online.xgen.TradeConvert")
local Project = require("src.online.xgen.Project")

local real, cart = {}, {}
for _, v in ipairs({ "heartgold", "black", "firered", "crystal", "red" }) do real[v] = F.real(v) end
if not (real.heartgold or real.black) then
  print("[skip] union_trade_ds: no HeartGold or Black import")
  os.exit(0)
end
for _, v in ipairs({ "heartgold", "black" }) do cart[v] = real[v] and real[v].raw.cart end
if real.firered then
  local Dataset = require("src.core.game3.dataset")
  Dataset.cacheRootOverride = F.cacheRoot("firered") .. "/firered/data/generated/gba"
  Dataset.mountExtractRoots()
  require("src.core.game3.pokemon").install(nil)
end
Model.datasetSource = function(v) return real[v] end

local function movesOf(data, national)
  local out, seen = {}, {}
  for _, row in ipairs(data.species[national].levelMoves) do
    if row.level <= 30 and #out < 3 and row.move <= 165 and not seen[row.move] then
      out[#out + 1], seen[row.move] = row.move, true
    end
  end
  return out
end

local MAKE = {}
function MAKE.heartgold(national, extra)
  local d = real.heartgold
  local rec = { species = national, level = 30, experience = d.species[national].exp[30] + 5, pid = 0x12345678,
    ivs = { 31, 20, 11, 5, 30, 2 }, evs = { 4, 100, 3, 0, 50, 6 }, moves = movesOf(d, national), pp = {},
    ball = 4, metLocation = 12, metLevel = 5, metDate = "2026-01-02", friendship = 99 }
  rec.gender = require("src.core.game4.Identity").gender(cart.heartgold, national, rec.pid)
  for k, v in pairs(extra or {}) do rec[k] = v end
  require("src.core.game4.battle.Roster").recount(cart.heartgold, rec)
  return rec
end
function MAKE.black(national, extra)
  local Data = require("src.core.game5.battle.Data")
  local rec = Data.new(cart.black):mon(national, 30, 31)
  if national < 494 then
    rec.moves = {}
    for i, id in ipairs(movesOf(real.black, national)) do rec.moves[i] = { id = id, pp = real.black.moves[id].pp } end
  end
  for k, v in pairs(extra or {}) do rec[k] = v end
  return rec
end

local function game(version, mon)
  if version == "heartgold" then
    local p = require("src.core.game4.Profile").new(0, "ETHAN")
    p.trainerId, p.party = 4242, { MAKE.heartgold(155, { isStarter = true }), mon }
    p.starter = 155
    local g = { cart = cart.heartgold, player = p }
    require("src.core.game4.SaveCheck").prepare(g.cart, p)
    return g
  end
  local p = require("src.core.game5.Profile").new()
  p.trainerId, p.name, p.party = 4242, "HILBERT", { MAKE.black(495), mon }
  local data = require("src.core.game5.battle.Data").new(cart.black)
  return { player = p, battle = { data = data, valid = function(_, m) return data:valid(m) end } }
end

local function saveOk(version, g)
  if version == "heartgold" then return require("src.core.game4.SaveCheck").check(g.cart, g.player) end
  for i, mon in ipairs(g.player.party) do
    if not require("src.core.game5.Profile").member(mon, g.battle) then return false, "member " .. i end
  end
  return true
end

local function trade(sv, dv, offered, label)
  local src = game(sv, offered)
  local dst = game(dv, MAKE[dv](19))
  local from, to = Txn.newAdapter(src, sv), Txn.newAdapter(dst, dv)
  to.writer = function() return true end
  local sender = Model.new({ version = sv, peerVersion = dv, owned = from:owned() })
  local rep = sender:choose(2)
  T.check(rep.ok, label .. ": converts (" .. tostring(rep.blocks[1] and rep.blocks[1].code) .. ")")
  if not rep.ok then return nil, rep end
  local payload, digest = sender:payload()
  local receiver = Model.new({ version = dv, peerVersion = sv, owned = to:owned() })
  local why
  local ok, bad = receiver:receive(payload, function(final)
    local good, code, detail = to:validate(final)
    why = detail and detail.error
    return good, code, detail
  end)
  T.check(ok, label .. ": the other game's own check takes it (" .. tostring(bad) .. " " .. tostring(why) .. ")")
  if not ok then return nil end
  local gd = to.gen
  local packed = to:pack(dst.player.party[2])
  local entry = { key = "room:1:" .. digest, out = { ref = { where = "party", index = 2 },
      canonical = TradeConvert.canonical(packed), identity = Txn.identityOf(gd, packed) },
    incoming = receiver.peer.final, incomingIdentity = Txn.identityOf(gd, receiver.peer.final) }
  T.eq(Txn.applyEntry(to, entry), "applied", label .. ": is put in the party")
  local good, problem = saveOk(dv, dst)
  T.check(good, label .. ": the save stays valid (" .. tostring(problem) .. ")")
  T.eq(Txn.applyEntry(to, entry), "already", label .. ": a second apply is refused")
  local got = dst.player.party[2]
  return Project.read(to:pack(got), real[dv]).national, got, dst.player
end

for _, sv in ipairs({ "heartgold", "black" }) do
  for _, dv in ipairs({ "heartgold", "black" }) do
    if real[sv] and real[dv] then
      local label = sv .. " to " .. dv
      T.eq((trade(sv, dv, MAKE[sv](25), label)), 25, label .. ": stays a Pikachu")
      local n, _, p = trade(sv, dv, MAKE[sv](64), label .. ", Kadabra")
      T.eq(n, 65, label .. ": Kadabra evolves")
      T.check(p and p.caught["65"], label .. ": the new species is registered")
      if dv == "heartgold" then
        T.eq((trade(sv, dv, MAKE[sv](67, { item = 229 }), label .. ", Everstone")), 67, label .. ": an Everstone stops Machoke")
        local id, mon = trade(sv, dv, MAKE[sv](95, { item = 233 }), label .. ", Onix")
        T.check(id == 208 and mon.item == nil, label .. ": Onix evolves and uses up its Metal Coat")
      end
    end
  end
  for _, old in ipairs({ "firered", "crystal", "red" }) do
    if real[sv] and real[old] then
      local mon = MAKE[sv](25)
      local adapter = Txn.newAdapter(game(sv, mon), sv)
      local out = Model.convert(sv, old, adapter:pack(mon))
      T.check(out.ok, sv .. " to " .. old .. ": converts")
      if out.ok then
        local back = Model.convert(old, sv, out.final)
        T.check(back.ok and adapter:validate(back.final), old .. " to " .. sv .. ": comes back valid")
        T.eq(back.national, 25, old .. " to " .. sv .. ": stays a Pikachu")
      end
    end
  end
end

if real.black and real.heartgold then
  local out = Model.convert("black", "heartgold", Txn.newAdapter(game("black", MAKE.black(495)), "black"):pack(MAKE.black(495)))
  T.check(not out.ok, "a Snivy can't go to HeartGold")
end
local EVERY = {
  heartgold = { pid = 0x92345679, otId = 9, otSecret = 65535, ot = "KAZ", otGender = 1, language = 3, nickname = "Smoky",
    metTerrain = 24, metDate = "2010-03-14", metLocation = 2010, eggDate = "2010-03-13", eggLocation = 3001, metGame = 8,
    fateful = true, pokerus = 18, markings = 63, shinyLeaves = 31, ribbons = { ["12"] = true }, cool = 1, beauty = 2,
    cute = 3, smart = 4, tough = 5, sheen = 6, ball = 500, item = 234 },
  black = { pid = 0xF2345679, otId = 9, otSecret = 65535, otName = "KAZ", otGender = 1, language = 3, nickname = "Smoky",
    metOn = { 10, 9, 18 }, metLocation = 60001, metLevel = 1, eggOn = { 10, 9, 17 }, eggLocation = 30002, origin = 21,
    fateful = true, pokerus = true, shiny = true, nature = 7, item = 234, form = 1, ability = 120, abilitySlot = 1,
    evs = { 1, 2, 3, 4, 5, 6 }, ivs = { 31, 1, 2, 3, 4, 5 }, iv = 31, ball = 25 },
}
for version, extra in pairs(EVERY) do
  if real[version] then
    local mon = MAKE[version](version == "black" and 550 or 25, extra)
    if version == "black" then
      mon.maxHp = require("src.core.game5.battle.Data").new(cart.black):stat(mon, 1)
      mon.hp = mon.maxHp
    end
    local sent = Project.copy(mon)
    sent.friendship = 70
    local _, got = trade(version, version, mon, version .. ", every field")
    for key, value in pairs(got and sent or {}) do
      T.eq(TradeConvert.canonical({ got[key] }), TradeConvert.canonical({ value }), version .. ": " .. key .. " survives a trade")
    end
  end
end

T.finish("union_trade_ds")
