local U = require("tests.drivers.util")
local Avatars = require("src.online.union.Avatars")
local FakeRelay = require("tests.support.fake_relay")
local GameVersion = require("src.core.GameVersion")
local Input = require("src.core.Input")
local Protocol2 = require("src.online.Protocol2")

local FP = { red = "1111111111111111", crystal = "4444444444444444", firered = "5555555555555555",
             ruby = "7777777777777777", emerald = "6666666666666666" }

local HOST = {}

HOST.heartgold = {
  start = function(game)
    local p = require("src.core.game4.Profile").new(0, "Ethan")
    p.starter, p.spawn = 155, 7
    p.map, p.x, p.z, p.dir = 2, 8, 8, "down"
    p.dynamicWarp = { map = 81, warp = 0, x = 7, z = 2, dir = "down" }
    p.party = { { species = 155, level = 20, moves = { 33, 43 }, isStarter = true },
      { species = 16, level = 20, moves = { 33 } }, { species = 74, level = 20, moves = { 33 } } }
    p.dex, p.bag, p.gear, p.trainerCard, p.canSave, p.optionsButton = true, true, true, true, true, true
    require("src.core.game4.battle.Roster").prepare(game.cart, p)
    game.title, game.player = nil, p
    game.world:setPlayer(p)
    game:place()
  end,
  put = function(game, x, y, dir)
    local p = game.player
    p.x, p.z, p.dir, p.y = x, y, dir, nil
  end,
  leave = function(game)
    game.player.map, game.player.x, game.player.z = 81, 8, 12
    game:place()
  end,
}

HOST.black = {
  start = function(game)
    local p = require("src.core.game5.Profile").new(require("src.core.GameVersion").get())
    p.name, p.stage, p.starter, p.gender = "Hilbert", 65, 495, "boy"
    p.townMap, p.postgame, p.credits, p.season = true, true, 1, 1
    p.map, p.x, p.y, p.dir = "zone:41", 4, 5, "up"
    for _, id in ipairs({ 495, 506, 504 }) do
      p.party[#p.party + 1] = game.battle.data:mon(id, 20)
      p.seen[tostring(id)], p.caught[tostring(id)] = true, true
    end
    game.player = p
    game:scene("field")
  end,
  put = function(game, x, y, dir)
    local p = game.player
    p.x, p.y, p.dir = x, y, dir
  end,
}
HOST.soulsilver, HOST.white = HOST.heartgold, HOST.black

return function(game)
  local fails = 0
  local function ok(cond, line)
    if not cond then fails = fails + 1 end
    print((cond and "PASS " or "FAIL ") .. line)
    return cond
  end
  local function done()
    print(fails == 0 and "ALL PASS" or (fails .. " FAILURES"))
    love.event.quit(fails == 0 and 0 or 1)
    coroutine.yield()
  end
  local v = GameVersion.get()
  local host = assert(HOST[v])
  local dir = assert(os.getenv("POKEPORT_SHOT_DIR"))
  local home = os.getenv("HOME") .. "/Library/Application Support/LOVE/"
  Protocol2.XGEN = 2
  U.wait(30)
  Avatars.setReader(Avatars.directoryReader({
    red = home .. "g1r-red", crystal = home .. "g1r-crystal", firered = home .. "g1r-firered", ruby = home .. "g1r-ruby",
    [v] = home .. assert(os.getenv("POKEPORT_IDENTITY")),
  }))

  local relay = FakeRelay.new({ clock = function() return love.timer.getTime() end })
  local mine = relay:seat("00000001", "ME")
  local Client = require("src.online.Client")
  Client.reset()
  Client.configure({ relayAddress = "fake:3", connect = function() return mine.transport end })

  local function step(n)
    for _ = 1, n or 1 do
      relay:pump()
      Client.update(0)
      coroutine.yield()
    end
  end
  local function waitFor(cond, n)
    for _ = 1, n or 600 do
      if cond() then return true end
      step(1)
    end
    return cond()
  end
  local function waitReal(cond, seconds)
    local stop = love.timer.getTime() + seconds
    while love.timer.getTime() < stop do
      if cond() then return true end
      step(1)
    end
    return cond()
  end
  local function tap(btn)
    table.insert(Input.pressQueue, btn)
    step(2)
    Input.state[btn] = false
    step(2)
  end
  local function shot(name)
    step(4)
    U.shot(game, ("%s/%s_%s.png"):format(dir, v, name))
  end
  local function top() return game.unionUi and game.unionUi:top() end
  local function settled()
    local t = top()
    return t and t.pages and t:shownFully()
  end
  local function mash(btn, cond, n)
    for _ = 1, n or 200 do
      if cond() then return true end
      tap(btn)
    end
    return cond()
  end

  local seats = {}
  local function fake(n, version, name, gender, style)
    local id = ("%08x"):format(n)
    local seat = relay:seat(id, name)
    local gen = GameVersion.generation(version)
    local profile = { engine = gen, version = version, engineVersion = "0.0.0-dev", apiVersion = 2,
      fingerprint = FP[version], rulesetId = gen == 3 and "g3_single" or "union", kind = "vanilla" }
    relay:handle(seat, Protocol2.lobbyHello({ name = name, profiles = { profile }, xgen = 2 }))
    relay:handle(seat, Protocol2.plazaJoin("union", profile,
      { name = name, trainerId = n, gender = gender, version = version, style = style }, 40,
      { xgen = 2, caps = { proto = 1, policy = 1,
        gens = { [tostring(gen)] = { { version = version, fp = FP[version] } } } } }))
    seats[name] = { seat = seat, id = id, profile = profile }
  end
  fake(2, "red", "RED", 0, "player")
  fake(3, "crystal", "KRIS", 1, "player")
  fake(4, "firered", "LEAF", 0, "g3:3")
  fake(5, "ruby", "MAY", 1, "player")
  fake(6, "emerald", "WALLY", 0, "g3:5")

  host.start(game)
  if (v == "black" or v == "white") then
    step(20)
    tap("a")
    mash("a", function() return game.mode == "services" end, 60)
    ok(game.mode == "services", "the receptionist offers the room")
    shot("00_reception")
    mash("a", function() return game.player.map == "zone:422" end, 60)
    ok(game.player.map == "zone:422", "she lets the player in")
    ok(waitFor(function() return game.mode == "field" and not game.script and not game.reveal end, 200), "the player stands in the room")
  end
  ok(waitFor(function()
    local s = game.unionRoom
    return s and s.state == "joined" and next(s.bySlot) ~= nil
  end, 1200), "the room connects")
  local s = game.unionRoom
  if not s then return done() end
  local byName, count = {}, 0
  waitFor(function() return s.bySlot[6] ~= nil or s.bySlot[5] ~= nil end, 200)
  mash("a", function() return s.open == nil end, 60)
  for _, e in pairs(s.bySlot) do byName[e.participant.name], count = e, count + 1 end
  ok(count == 5, "five members are shown")
  ok(byName.RED.avatar.gen == 1 and not byName.RED.avatar.standin and not byName.RED.avatar.hostStandin, "RED wears the Gen 1 sprite")
  ok(byName.KRIS.avatar.family == "gb2f", "KRIS wears Kris")
  ok(byName.LEAF.avatar.h == 32 and not byName.LEAF.avatar.hostStandin, "LEAF wears the FRLG class sprite")
  ok(byName.MAY.avatar.family == "rse:player", "MAY wears the R/S player")
  ok(byName.WALLY.avatar.hostStandin and byName.WALLY.avatar.hostVersion == v, "WALLY wears a host-game trainer")
  local R = byName.RED
  host.put(game, R.x, R.y + 1, "up")
  step(30)
  ok(s.tagged == R, "the faced member shows its name tag")
  shot("01_room")

  tap("a")
  ok(waitFor(function() return s.open == "talk" end, 120), "talking to RED opens the talk flow")
  ok(R.dir == "down", "RED turns to face the player")
  ok(waitFor(function() local t = top() return t and t.labels end, 400), "the Battle / Trade / Cancel menu is up")
  shot("02_talk_menu")
  tap("a")
  local inv
  ok(waitFor(function()
    for _, i in pairs(relay.invites) do if i.to == seats.RED.id then inv = i end end
    return inv ~= nil
  end, 240), "a battle invite reaches RED")
  waitFor(settled, 200)
  shot("03_waiting")
  relay:handle(seats.RED.seat, { type = "invite_reply", id = inv.id, accept = false })
  ok(waitFor(function() local t = top() return t and t.pages[1]:find("said no") end, 300), "RED saying no is told")
  mash("a", function() return s.open == nil end, 60)

  relay:handle(seats.KRIS.seat, { type = "invite", to = "00000001", activity = "xg_trade",
    profile = seats.KRIS.profile, detail = {} })
  ok(waitFor(function() return s.open == "prompt" end, 600), "KRIS's trade request opens a prompt")
  ok(waitFor(function() local t = top() return t and t.asking and t:asking() end, 300), "the yes / no question is up")
  shot("04_incoming_trade")
  tap("down")
  tap("a")
  ok(waitFor(function() return s.open == nil end, 240), "No declines")

  local W = byName.WALLY
  host.put(game, W.x, W.y + 1, "up")
  step(4)
  tap("a")
  ok(waitFor(function() return s.open == "talk" end, 120), "talking to the stand-in opens the talk flow")
  waitFor(function() return not top():printing() end, 200)
  shot("05_standin_line")
  mash("a", function() local t = top() return t and t.labels end, 60)
  tap("b")
  waitFor(function() return s.open == nil end, 60)

  relay:handle(seats.MAY.seat, { type = "presence", status = "busy" })
  waitFor(function() return byName.MAY.participant.status == "busy" end, 240)
  host.put(game, byName.MAY.x, byName.MAY.y + 1, "up")
  step(4)
  tap("a")
  ok(waitFor(function() local t = top() return t and t.pages[1]:find("busy") end, 200), "a busy member says so")
  waitFor(settled, 200)
  shot("06_busy")
  mash("a", function() return s.open == nil end, 60)

  local at = s.host.ATTENDANT
  host.put(game, at.x, at.y + 1, "up")
  step(4)
  tap("a")
  ok(waitFor(function() return s.open == "board" end, 120), "the attendant answers")
  mash("a", function() local t = top() return t and t.labels end, 60)
  shot("07_attendant")
  tap("a")
  ok(mash("a", function() return top() == nil and s.open == "board" end, 60), "Register opens the party")
  shot("08_register_party")
  tap("a")
  ok(mash("a", function() local t = top() return t and t.items end, 60), "the type list opens")
  shot("09_type_list")
  tap("a")
  ok(waitFor(function() return s.boardEntry ~= nil end, 60), "the Pokémon is registered")
  mash("a", function() return s.open == nil end, 60)
  ok(waitFor(function() return mine.presence and mine.presence.board or s.boardEntry.board.species end, 60), "the offer is posted")

  relay:handle(seats.LEAF.seat, { type = "presence", status = "idle", board = { species = 25, level = 12, wantType = 10 } })
  local b = s.host.BOARD
  host.put(game, b.x, b.y + 1, "up")
  waitFor(function() return byName.LEAF.participant.board ~= nil end, 240)
  tap("a")
  ok(mash("a", function() local t = top() return t and t.items end, 60), "the board lists offers")
  ok(top() and #top().items == 2, "LEAF's offer is on the board")
  shot("10_board")
  tap("a")
  ok(waitFor(function() local t = top() return t and t.pages end, 60), "picking an offer asks or explains")
  mash("b", function() return s.open == nil end, 60)

  local function page(kind)
    local t = top()
    return t and t.kind == kind and t.model or nil
  end
  local function away(model, line)
    for _ = 1, 40 do
      if s.activity == nil and s.open == nil then break end
      tap(model.step == "closed" and "a" or "b")
    end
    ok(s.activity == nil and s.open == nil, line)
    ok(waitFor(function() return Client.room() == nil end, 600), "the prep room is left")
  end
  local function invited(name, activity)
    local out
    waitFor(function()
      for _, i in pairs(relay.invites) do if i.to == seats[name].id then out = i end end
      return out ~= nil
    end, 240)
    return out
  end
  host.put(game, R.x, R.y + 1, "up")
  step(4)
  tap("a")
  mash("a", function() local t = top() return t and t.labels end, 60)
  tap("a")
  inv = invited("RED")
  relay:handle(seats.RED.seat, { type = "invite_reply", id = inv.id, accept = true })
  ok(waitFor(function() return page("battle") ~= nil end, 900), "RED accepting opens the battle prep")
  local model = page("battle")
  if model then
    ok(waitFor(function() return model:rules() ~= nil end, 300) and model:rules().ruleset == "g3u", "the pair fights by the Union rules")
    shot("13_battle_rules")
    tap("a")
    shot("14_battle_problems")
    tap("a")
    step(20)
    shot("15_battle_next")
    away(model, "backing out of the battle prep closes cleanly")
  end
  relay:handle(seats.KRIS.seat, { type = "invite", to = "00000001", activity = "xg_trade",
    profile = seats.KRIS.profile, detail = {} })
  waitFor(function() local t = top() return t and t.asking and t:asking() end, 600)
  tap("a")
  ok(waitFor(function() return page("trade") ~= nil end, 900), "Yes to KRIS opens the trade prep")
  model = page("trade")
  if model then
    waitFor(function() return model.prep.state ~= "rules_wait" end, 300)
    shot("16_trade_pick")
    tap("a")
    step(10)
    shot("17_trade_offer")
    tap("b")
    tap("up")
    tap("a")
    away(model, "backing out of the trade prep closes cleanly")
  end

  relay:drop(mine)
  ok(waitFor(function() return s.lost end, 240), "a dropped link is noticed")
  ok(waitFor(function() return s.open == "notice" end, 240), "the reconnecting line shows")
  waitFor(settled, 200)
  shot("11_reconnecting")
  relay:reconnect(mine)
  ok(waitReal(function() return not s.lost end, 10), "the link comes back")
  ok(waitFor(function() return s.open == nil end, 240), "the reconnecting line closes")
  step(30)

  for i = 7, 41 do
    local version = ({ "red", "crystal", "firered", "ruby", v })[i % 5 + 1]
    if FP[version] then fake(i, version, "P" .. i, i % 2, "player") else fake(i, "emerald", "P" .. i, i % 2, "player") end
  end
  ok(waitFor(function()
    local n = 0
    for _ in pairs(s.bySlot) do n = n + 1 end
    return n >= 38
  end, 1200), "a full room is shown")
  host.put(game, 8, 9, "down")
  step(60)
  shot("12_full")

  if (v == "black" or v == "white") then
    host.put(game, 4, 3, "up")
    step(5)
    tap("a")
    step(60)
    ok(game.mode == "dialogue" and not game.scriptError, "the room's own attendant answers")
    shot("19_native")
    mash("b", function() return game.mode == "field" and not game.script end, 60)
    host.put(game, 10, 15, "right")
    step(4)
    U.hold(game, "right", 8)
    ok(waitFor(function() return game.player.map == "zone:41" and not game.script end, 300), "the warp pad leads back to the Pokémon Center")
    ok(game.player.x == 4 and game.player.y == 5, "the player is back at the counter")
    shot("18_back")
  else
    host.leave(game)
  end
  ok(waitFor(function() return game.unionRoom == nil end, 240), "leaving the map ends the visit")
  ok(waitFor(function()
    for _, inst in ipairs(relay.plazas.union) do if inst.slots["00000001"] then return false end end
    return true
  end, 240), "leaving the room leaves the plaza")
  done()
end
