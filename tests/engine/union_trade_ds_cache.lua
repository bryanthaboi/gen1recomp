package.path = "./?.lua;./?/init.lua;" .. package.path
love = love or require("tests.love_stub")
local T = require("tests.harness")
local F = require("tests.engine._xgen_fixture")
local Model = require("src.online.union.TradePrepModel")
local Txn = require("src.online.union.TradeTxn")
local TradeConvert = require("src.online.xgen.TradeConvert")
local Project = require("src.online.xgen.Project")
local GameVersion = require("src.core.GameVersion")

local ds = { "heartgold", "soulsilver", "black", "white" }
local real, cart = {}, {}
for _, v in ipairs(ds) do
  real[v] = F.real(v)
  cart[v] = real[v] and real[v].raw.cart
  if cart[v] and GameVersion.generation(v) == 4 then T.eq(cart[v].version, v, v .. ": the dataset uses its own cartridge") end
end
if not next(cart) then
  print("[skip] union_trade_ds: no HeartGold, SoulSilver, Black or White import")
  os.exit(0)
end
for _, v in ipairs({ "firered", "crystal", "red" }) do real[v] = F.real(v) end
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

local function johto(version, national, extra)
  local d = real[version]
  local rec = { species = national, level = 30, experience = d.species[national].exp[30] + 5, pid = 0x12345678,
    ivs = { 31, 20, 11, 5, 30, 2 }, evs = { 4, 100, 3, 0, 50, 6 }, moves = movesOf(d, national), pp = {},
    ball = 4, metLocation = 12, metLevel = 5, metDate = "2026-01-02", friendship = 99 }
  rec.gender = require("src.core.game4.Identity").gender(cart[version], national, rec.pid)
  for k, v in pairs(extra or {}) do rec[k] = v end
  require("src.core.game4.battle.Roster").recount(cart[version], rec)
  return rec
end
local MAKE = {}
function MAKE.heartgold(...) return johto("heartgold", ...) end
function MAKE.soulsilver(...) return johto("soulsilver", ...) end
local function unova(version, national, extra)
  local Data = require("src.core.game5.battle.Data")
  local rec = Data.new(cart[version]):mon(national, 30, 31)
  if national < 494 then
    rec.moves = {}
    for i, id in ipairs(movesOf(real[version], national)) do rec.moves[i] = { id = id, pp = real[version].moves[id].pp } end
  end
  for k, v in pairs(extra or {}) do rec[k] = v end
  return rec
end

function MAKE.black(...) return unova("black", ...) end
function MAKE.white(...) return unova("white", ...) end

local function game(version, mon)
  if GameVersion.generation(version) == 4 then
    local p = require("src.core.game4.Profile").new(0, "ETHAN", version)
    p.trainerId, p.party = 4242, { MAKE[version](155, { isStarter = true }), mon }
    p.starter = 155
    local g = { version = version, cart = cart[version], player = p }
    require("src.core.game4.SaveCheck").prepare(g.cart, p)
    return g
  end
  local p = require("src.core.game5.Profile").new(version)
  p.trainerId, p.name, p.party = 4242, "HILBERT", { MAKE[version](495), mon }
  local data = require("src.core.game5.battle.Data").new(cart[version])
  return { player = p, battle = { data = data, valid = function(_, m) return data:valid(m) end } }
end

local function saveOk(version, g)
  if GameVersion.generation(version) == 4 then return require("src.core.game4.SaveCheck").check(g.cart, g.player) end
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

for _, sv in ipairs(ds) do
  for _, dv in ipairs(ds) do
    if real[sv] and real[dv] then
      local label = sv .. " to " .. dv
      local species, received = trade(sv, dv, MAKE[sv](25), label)
      T.eq(species, 25, label .. ": stays a Pikachu")
      if sv ~= dv then
        local gen = GameVersion.generation(dv)
        local origin = gen >= GameVersion.generation(sv) and ({ heartgold = 7, soulsilver = 8, black = 21, white = 20 })[sv] or 0
        T.eq(received and received[gen == 4 and "metGame" or "origin"], origin, label .. ": preserves the original game")
      end
      local n, _, p = trade(sv, dv, MAKE[sv](64), label .. ", Kadabra")
      T.eq(n, 65, label .. ": Kadabra evolves")
      T.check(p and p.caught["65"], label .. ": the new species is registered")
      if GameVersion.generation(dv) == 4 then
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

for _, v in ipairs({ "heartgold", "soulsilver" }) do
  if real.black and real[v] then
    local out = Model.convert("black", v, Txn.newAdapter(game("black", MAKE.black(495)), "black"):pack(MAKE.black(495)))
    T.check(not out.ok, "a Snivy can't go to " .. v)
  end
end
local EVERY = {
  heartgold = { pid = 0x92345679, otId = 9, otSecret = 65535, ot = "KAZ", otGender = 1, language = 3, nickname = "Smoky",
    metTerrain = 24, metDate = "2010-03-14", metLocation = 2010, eggDate = "2010-03-13", eggLocation = 3001, metGame = 8,
    fateful = true, pokerus = 18, markings = 63, shinyLeaves = 31, ribbons = { ["12"] = true }, cool = 1, beauty = 2,
    cute = 3, smart = 4, tough = 5, sheen = 6, ball = 500, item = 234 },
  black = { pid = 0xF2345679, otId = 9, otSecret = 65535, otName = "KAZ", otGender = 1, language = 3, nickname = "Smoky",
    metOn = { 10, 9, 18 }, metLocation = 60001, metLevel = 1, eggOn = { 10, 9, 17 }, eggLocation = 30002, origin = 20,
    fateful = true, pokerus = 0x43, shiny = true, nature = 7, item = 234, form = 1, ability = 120, abilitySlot = 1,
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

local LETTER = {
  heartgold = { kind = 2, author = "KAZ", gender = 0, otId = 9, icons = { { species = 25, form = 0 }, { species = 1, form = 0, egg = true } },
    messages = { { bank = 1, number = 7, words = { 2060, 65535 } }, { bank = 0, number = 65535, words = { 65535, 65535 } },
      { bank = 2, number = 1, words = { 41, 65535 } } } },
  black = { kind = 2, author = "KAZ", gender = "girl", trainer = 9,
    lines = { { 5, 6, 65535, 65535 }, { 0, 7, 3, 65535 }, { 5, 8, 65535, 65535 } }, word = 12 },
}
local function with(version, change)
  local letter = Project.copy(LETTER[version])
  if change then change(letter) end
  return MAKE[version](25, { item = 139, mail = letter })
end
if real.black then
  local Learn = require("src.online.xgen.Datasets").learnable
  for _, row in ipairs({ { 19, 15, true }, { 19, 57, false }, { 128, 70, true }, { 128, 528, true }, { 16, 19, true }, { 16, 528, false },
    { 495, 555, false }, { 128, 15, false }, { 130, 127, true } }) do
    T.eq(Learn(real.black, row[1], row[2], 50) and true or false, row[3], ("black: %d and machine move %d"):format(row[1], row[2]))
  end
end
for version, letter in pairs(LETTER) do
  if real[version] then
    local _, got = trade(version, version, with(version), version .. ", a letter")
    T.check(got and got.item == 139 and TradeConvert.canonical(got.mail) == TradeConvert.canonical(letter), version .. ": the letter comes along")
    local _, blank = trade(version, version, MAKE[version](25, { item = 139 }), version .. ", Mail without a letter")
    T.check(blank and blank.mail and blank.mail.author == "", version .. ": a blank one too")
    local g = game(version, MAKE[version](19))
    local to = Txn.newAdapter(g, version)
    local p, box = g.player, version == "heartgold" and { where = "box", index = 1 } or { where = "box", box = 1, index = 1 }
    local stored = MAKE[version](19)
    if version == "heartgold" then stored.pcSlot = 1 p.box = { stored } else p.boxes = p.boxes or {} p.boxes[1] = { stored } end
    local final = Model.convert(version, version, to:pack(with(version))).final
    p.mailbox = {}
    for i = 1, 20 do p.mailbox[i] = Project.copy(letter) end
    local ok, why = to:validate(final, box)
    T.check(not ok and why == "mailbox_full", version .. ": a full Mailbox takes no letter")
    T.check(to:validate(final, { where = "party", index = 2 }), version .. ": the party doesn't need it")
    p.mailbox[20] = nil
    T.check(to:validate(final, box), version .. ": with room it may go to a Box")
    to:put(box, to:native(final))
    local mon = to:listFor(box)[1]
    local last = p.mailbox[#p.mailbox]
    T.check((mon.species or mon.id) == 25 and mon.item == nil and mon.mail == nil and #p.mailbox == 20 and last.author == "KAZ",
      version .. ": there the letter goes to the PC")
    T.check(saveOk(version, g), version .. ": the save stays valid")
    for what, change in pairs({
      ["another kind"] = function(l) l.kind = 3 end,
      ["a long name"] = function(l) l.author = "CALL ME NOW" end,
      ["a name with a control sign"] = function(l) l.author = "A\nB" end,
      ["a word that is text"] = function(l) if l.lines then l.lines[1][2] = "hi" else l.messages[1].words[1] = "hi" end end,
      ["a sentence that isn't one"] = function(l) if l.lines then l.lines[1][1] = 9 else l.messages[1].bank = 9 end end,
    }) do
      local bad = Project.copy(final)
      change(bad.mail)
      T.check(not to:validate(bad), version .. ": turns away " .. what)
    end
    local bad = Project.copy(final)
    bad.item = 1
    T.check(not to:validate(bad), version .. ": and a letter without its Mail")
  end
end
if real.black and real.heartgold then
  for from, into in pairs({ heartgold = "black", black = "heartgold" }) do
    local out = Model.convert(from, into, Txn.newAdapter(game(from, with(from)), from):pack(with(from)))
    T.check(not out.ok and out.blocks[1].code == "mail", from .. " to " .. into .. ": the Mail has to come off")
  end
end

T.finish("union_trade_ds")
