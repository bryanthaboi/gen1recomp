local T = require("tests.harness").suite("Global Terminal GTS")
local Json = require("src.link.Json")
local Serializer = require("src.core.SaveSerializer")
local Gts = require("src.online.global.Gts")
local State = require("src.online.global.State")
local Terminal = require("src.online.global.Terminal")
local eq, check, same = T.eq, T.check, T.same

local CRASH = {}

local function newServer()
  local s = { players = {}, listings = {}, done = {}, count = 0 }
  local function find(player, op)
    for _, l in ipairs(s.listings) do
      if l.seller == player and l.op == op then return l, "seller" end
      if l.buyer == player and l.buyerOp == op then return l, "buyer" end
    end
  end
  local function status(player, op)
    if s.done[player .. op] then return { op = op, status = s.done[player .. op] } end
    local l, side = find(player, op)
    if not l then return { op = op, status = "unknown" } end
    if not l.buyer then return { op = op, status = "listed" } end
    return { op = op, status = "traded", record = side == "seller" and l.offered or l.record, with = { name = "ANN" } }
  end
  local routes = {}
  function routes.join()
    s.count = s.count + 1
    local id = ("%016x"):format(s.count)
    s.players[id] = true
    return 200, { player = id, token = ("0"):rep(32) }
  end
  function routes.mine(b) return 200, { op = status(b.player, b.op) } end
  function routes.deposit(b)
    local known = status(b.player, b.op)
    if known.status == "listed" or known.status == "traded" then return 200, known end
    if known.status ~= "unknown" then return 409, { error = "op_finished" } end
    if s.refuse then return 400, { error = "bad_record" } end
    s.listings[#s.listings + 1] = { id = "L" .. #s.listings, seller = b.player, op = b.op, record = b.record }
    return 200, status(b.player, b.op)
  end
  function routes.withdraw(b)
    local known = status(b.player, b.op)
    if known.status == "listed" then s.done[b.player .. b.op] = "withdrawn" end
    if known.status == "unknown" then s.done[b.player .. b.op] = "void" end
    return 200, status(b.player, b.op)
  end
  function routes.exchange(b)
    local known = status(b.player, b.op)
    if known.status == "traded" then return 200, known end
    if known.status ~= "unknown" then return 409, { error = "op_finished" } end
    for _, l in ipairs(s.listings) do
      if l.id == b.listing and not l.buyer and not s.done[l.seller .. l.op] then
        l.buyer, l.buyerOp, l.offered = b.player, b.op, b.record
        return 200, status(b.player, b.op)
      end
    end
    return 409, { error = "gone" }
  end
  function routes.claim(b)
    s.done[b.player .. b.op] = "claimed"
    return 200, { op = b.op, status = "claimed" }
  end
  function s.handle(req)
    local body = Json.decode(req.body)
    local name = req.url:match("([%w]+)$")
    if name ~= "join" and not s.players[body.player] then return 401, { error = "no_player" } end
    return routes[name](body)
  end
  return s
end

local function mon(name) return { species = 1, name = name } end
local function member(m) return type(m) == "table" and type(m.name) == "string" end

local function machine(server, party)
  local m = { disk = Serializer.encode({ party = party }), step = 0, late = {} }
  local function tick(kind)
    m.step = m.step + 1
    if m.crashAt == m.step then error(CRASH, 0) end
    return m.fault and m.fault[m.step] == kind
  end
  local transport = {}
  function transport:begin(req)
    tick("begin")
    m.asked = m.asked or {}
    m.asked[#m.asked + 1] = req.url:match("([%w]+)$")
    if m.offline then return { error = true } end
    if tick("lost") then
      m.late[#m.late + 1] = req
      return { error = true }
    end
    local code, body = server.handle(req)
    if tick("unanswered") then return { error = true } end
    return { code = code, body = Json.encode(body) }
  end
  function transport:poll(h)
    if h.error then return { status = "error", err = "no route" } end
    return { status = "ok", code = h.code, body = h.body }
  end
  function transport:release() end
  function m.boot()
    m.save = Serializer.decode(m.disk)
    assert(m.save.globalTerminal == nil or State.valid(m.save.globalTerminal, member), "a save the game refuses")
    local cargo = {}
    function cargo:take(ref)
      local party = m.save.party
      if #party < 2 then return nil, "last" end
      local taken = table.remove(party, ref.index)
      return taken, function() table.insert(party, ref.index, taken) end
    end
    function cargo:listed() m.listed = (m.listed or 0) + 1 end
    function cargo:space() return #m.save.party < 6 end
    function cargo:give(got)
      table.insert(m.save.party, got)
      return function() table.remove(m.save.party) end
    end
    function cargo:trade(_, got) table.insert(m.save.party, got); return got end
    function cargo:pack(got) return { species = got.species, name = got.name } end
    function cargo:open(record) return record.name ~= "BAD" and mon(record.name) or nil end
    local terminal = Terminal.new({ version = "heartgold", transport = transport,
      save = function() return m.save end, name = function() return "A" end, gender = function() return 0 end,
      write = function()
        if tick("full") then return false end
        m.disk = Serializer.encode(m.save)
        tick()
        return true
      end })
    m.gts = Gts.new(terminal, cargo)
  end
  function m.run(fn)
    local co = coroutine.create(fn)
    repeat
      local ok, out = coroutine.resume(co)
      if not ok then
        if out ~= CRASH then error(out, 0) end
        m.crashAt = nil
        m.boot()
        return "crash"
      end
      if coroutine.status(co) == "dead" then return out end
    until false
  end
  m.boot()
  return m
end

local function owned(m)
  local names = {}
  for _, got in ipairs(m.save.party) do names[#names + 1] = got.name end
  local gts = m.save.globalTerminal and m.save.globalTerminal.gts
  if gts then names[#names + 1] = gts.mon.name end
  table.sort(names)
  return table.concat(names, ",")
end

local WANT = { species = 2, gender = 0, min = 1, max = 100 }

local function sellAndBuy(prepare, label)
  local server = newServer()
  local a, b = machine(server, { mon("a1"), mon("a2") }), machine(server, { mon("b1"), mon("b2") })
  prepare(a, b)
  local function deliverLate(m)
    for _, req in ipairs(m.late) do server.handle(req) end
    m.late = {}
  end
  a.run(function() return a.gts:deposit({ where = "party", index = 1 }, WANT) end)
  a.fault = nil
  b.run(function()
    local l = server.listings[1]
    return b.gts:exchange({ where = "party", index = 1 }, l and l.id or "L0")
  end)
  b.fault = nil
  local tries = 0
  repeat
    local left = false
    for _, m in ipairs({ a, b }) do
      m.run(function() return m.gts:settle() end)
      deliverLate(m)
      local held = m.gts:holding()
      left = left or held ~= nil and not (held.kind == "deposit" and held.listed)
    end
    tries = tries + 1
  until not left and tries > 1 or tries > 6
  local traded = owned(a) == "a2,b1" and owned(b) == "a1,b2"
  local kept = owned(a) == "a1,a2" and owned(b) == "b1,b2"
  check(traded or kept, label .. ": " .. owned(a) .. " / " .. owned(b))
  check(tries <= 6, label .. ": it ends")
  return a, b, traded, server
end

local a, b, traded, server = sellAndBuy(function() end, "nothing goes wrong")
check(traded, "both have what they wanted")
eq(a.gts:holding(), nil, "the desk is free")
eq(#(a.save.globalTerminal.owed or {}), 0, "and the server was told")
eq(server.done[a.save.globalTerminal.player .. server.listings[1].op], "claimed", "that the seller has it")
local steps = { a.step, b.step }

local happened = { traded = 0, kept = 0 }
local function count(went) happened[went and "traded" or "kept"] = happened[went and "traded" or "kept"] + 1 end
for at = 1, steps[1] do
  count(select(3, sellAndBuy(function(x) x.crashAt = at end, "seller stops at " .. at)))
end
for at = 1, steps[2] do
  count(select(3, sellAndBuy(function(_, y) y.crashAt = at end, "buyer stops at " .. at)))
end
for _, kind in ipairs({ "lost", "unanswered", "full" }) do
  for at = 1, steps[1] do
    count(select(3, sellAndBuy(function(x) x.fault = { [at] = kind } end, "seller " .. kind .. " at " .. at)))
  end
  for at = 1, steps[2] do
    count(select(3, sellAndBuy(function(_, y) y.fault = { [at] = kind } end, "buyer " .. kind .. " at " .. at)))
  end
end
check(happened.traded > 5 and happened.kept > 5, "some of those traded and some didn't")

local srv = newServer()
local c = machine(srv, { mon("c1"), mon("c2") })
c.run(function() return c.gts:deposit({ where = "party", index = 1 }, WANT) end)
eq(owned(c), "c1,c2", "a deposit stays in the save")
eq(#c.save.party, 1, "but not in the party")
same({ c.run(function() return c.gts:deposit({ where = "party", index = 1 }, WANT) end) },
  { { what = "refused", why = "busy" } }, "one deposit at a time")
c.offline = true
eq(c.run(function() return c.gts:settle(true) end).what, "offline", "no connection, no answer")
check(c.gts:holding(), "so it is still held")
c.offline = nil
eq(c.run(function() return c.gts:settle() end).what, "waiting", "nobody has come yet")
eq(c.run(function() return c.gts:settle(true) end).what, "returned", "taken back")
eq(#c.save.party, 2, "to the party")
eq(c.run(function() return c.gts:settle() end).what, "none", "and nothing is left")

c.run(function() return c.gts:deposit({ where = "party", index = 1 }, WANT) end)
srv.players = {}
eq(c.run(function() return c.gts:settle() end).what, "returned", "a server that lost its data loses no Pokemon")
check(c.save.globalTerminal.player == nil, "and gives out a new number next time")

srv.refuse = true
local refused = c.run(function() return c.gts:deposit({ where = "party", index = 1 }, WANT) end)
same({ refused.what, refused.refusal, owned(c), #c.save.party }, { "returned", "bad_record", "c1,c2", 2 }, "a refusal")
srv.refuse = nil

c.run(function() return c.gts:deposit({ where = "party", index = 1 }, WANT) end)
for _ = 1, 5 do table.insert(c.save.party, mon("x")) end
local listing = srv.listings[#srv.listings]
listing.buyer, listing.buyerOp, listing.offered = "z", "z", { species = 2, name = "z1" }
eq(c.run(function() return c.gts:settle() end).what, "full", "no room")
check(c.gts:holding(), "so nothing changes")
table.remove(c.save.party)
eq(c.run(function() return c.gts:settle() end).mon.name, "z1", "room at last")

for _, broken in ipairs({
  { player = "x" }, { player = ("0"):rep(16) }, { gts = {} }, { gts = { op = ("0"):rep(32), kind = "deposit", mon = mon("q") } },
  { gts = { op = "1", kind = "exchange", mon = mon("q") } }, { owed = { "x" } }, { owed = { a = ("0"):rep(32) } },
}) do
  check(not State.valid(broken, member), "a damaged save is noticed")
end
T.finish()
