local U = require("tests.drivers.util")
local Client = require("src.online.Client")
local GameVersion = require("src.core.GameVersion")
local Protocol2 = require("src.online.Protocol2")
local Txn = require("src.online.union.TradeTxn")

local ROLE = os.getenv("UE_ROLE") or "host"
local MODE = os.getenv("UE_MODE") or "battle"
local NAME = os.getenv("UE_NAME") or (ROLE == "host" and "HOST" or "GUEST")
local PEER = os.getenv("UE_PEER") or (ROLE == "host" and "GUEST" or "HOST")
local LIMIT = tonumber(os.getenv("UE_SECONDS") or "") or 200
local TAG = os.getenv("UE_TAG") or "run"

local HOST = {}

HOST.heartgold = {
  start = function(game)
    local p = require("src.core.game4.Profile").new(0, NAME)
    p.starter, p.spawn = 155, 7
    p.map, p.x, p.z, p.dir = 2, 8, 8, "down"
    p.dynamicWarp = { map = 69, warp = 0, x = 7, z = 2, dir = "down" }
    p.party = { { species = 16, level = 20, moves = { 33, 98 } },
      { species = 157, level = 50, moves = { 53, 19, 108, 156 }, isStarter = true } }
    p.dex, p.bag, p.gear, p.trainerCard, p.canSave, p.optionsButton = true, true, true, true, true, true
    require("src.core.game4.battle.Roster").prepare(game.cart, p)
    game.title, game.player = nil, p
    game.world:setPlayer(p)
    game:place()
  end,
  species = function(mon) return mon.species end,
  battle = function(game) return game.battle end,
  disk = function(game) return game:openSlot() end,
  act = function(b, me)
    if b.phase ~= "choose" or b.anim or b.options then return end
    if me.phase == "choose" and not b.panel then
      for _, a in ipairs(me:legal()) do
        if a.kind == "move" then b:_act(b.moves[a.slot == 0 and 1 or a.slot]) return true end
      end
    elseif me.phase == "replace" and b.panel then
      b:switch(me:legal()[1].index, true)
      return true
    end
  end,
}

HOST.black = {
  start = function(game)
    local p = require("src.core.game5.Profile").new(require("src.core.GameVersion").get())
    p.name, p.stage, p.starter, p.postgame = NAME, 65, 495, true
    p.map, p.x, p.y, p.dir = "zone:422", 9, 12, "up"
    p.unionReturn = { map = "zone:41", x = 4, y = 5, dir = "down" }
    p.party = {}
    for i, row in ipairs({ { 19, 20, 33, 98 }, { 160, 50, 55, 44, 163, 57 } }) do
      local mon = game.battle:mon(row[1], row[2])
      mon.moves = {}
      for at = 3, #row do mon.moves[at - 2] = { id = row[at], pp = game.battle:move(row[at]).pp } end
      p.party[i] = mon
    end
    game.player, game.continue = p, nil
    game:scene("field")
  end,
  species = function(mon) return mon.id end,
  battle = function(game) return game.mode == "battle" and game.battle.union and game.battle or nil end,
  disk = function(game) return (require("src.core.game5.Persistence").read(game)) end,
  act = function(b, me)
    if b.mode == "commands" and me.phase == "choose" and b.elapsed > 0.3 then
      b.cursor = 1
      b:press("a")
      return true
    elseif b.mode == "moves" and me.phase == "choose" then
      for _, a in ipairs(me:legal()) do
        if a.kind == "move" then b.cursor = math.max(1, a.slot) b:press("a") return true end
      end
    elseif b.mode == "party" and me.phase == "replace" then
      b.cursor = me:legal()[1].index
      b:press("a")
      if b.mode == "party" then b:press("a") end
      return true
    end
  end,
}
HOST.soulsilver, HOST.white = HOST.heartgold, HOST.black

local function pick(items, id)
  for i, item in ipairs(items or {}) do
    if item.id == id and not item.disabled then return i end
  end
end

local STEPS = {
  battle = { rules = { "continue" }, problems = { "continue" }, size = { "continue" }, confirm = { "ready" },
    closed = { "ok" }, moves = { "move", "empty" }, substitute = { "swap_owned", "swap_rental" } },
  trade = { pick = { "mon" }, offer = { "offer", "moves" }, moves = { "remove", "move" }, confirm = { "trade" },
    closed = { "leave" }, done = { "stop" } },
}

return function(game)
  io.stdout:setvbuf("line")
  local version = GameVersion.get()
  local host = assert(HOST[version])
  local dir = assert(os.getenv("POKEPORT_SHOT_DIR"))
  local now, fails = love.timer.getTime, 0
  local function ok(cond, line)
    if not cond then fails = fails + 1 end
    print((cond and "PASS " or "FAIL ") .. "[" .. ROLE .. "/" .. version .. "] " .. line)
    return cond
  end
  local function finish()
    print((fails == 0 and "PASS" or "FAIL") .. " union_ds_relay role=" .. ROLE .. " mode=" .. MODE .. " fails=" .. fails)
    love.event.quit(fails == 0 and 0 or 1)
    coroutine.yield()
  end
  local taken = {}
  local function shot(name)
    if taken[name] then return end
    taken[name] = true
    U.still(game, ("%s/%s_%s_%s_%s.png"):format(dir, TAG, ROLE, version, name))
  end
  local function waitFor(cond, seconds, each)
    local stop = now() + seconds
    while now() < stop do
      if cond() then return true end
      if each then each() end
      U.wait(1)
    end
    return cond()
  end
  local function top() return game.unionUi and game.unionUi:top() end

  Protocol2.XGEN = 2
  U.wait(30)
  host.start(game)
  local s
  if not ok(waitFor(function() s = game.unionRoom return s and s.state == "joined" end, 40), "joined the room on the live relay") then
    return finish()
  end
  local peer
  local function find()
    for _, e in pairs(s.bySlot) do if e.participant.name == PEER then peer = e return true end end
  end
  if not ok(waitFor(find, 60), PEER .. " shows in the room") then return finish() end
  ok(not peer.avatar.standin, "with a picture from " .. tostring(peer.participant.game))
  waitFor(function() return s:idle() end, 20, function() if top() then top():key("a") end end)
  U.wait(60)
  shot("01_room")

  if ROLE == "host" then
    U.wait(60)
    s:talk(peer)
    if not ok(waitFor(function() return top() and top().labels end, 20, function()
      if top() and top().after then top():key("a") U.wait(4) end
    end), "the talk menu opens") then return finish() end
    top():choose(MODE == "trade" and 2 or 1)
  else
    if not ok(waitFor(function() return top() and top().choice and top():asking() end, 60, function()
      if top() and not top().choice and top().after then top():key("a") U.wait(4) end
    end), "the invitation asks yes or no") then return finish() end
    shot("02_invite")
    top():key("a")
  end
  if not ok(waitFor(function() return s.activity ~= nil end, 40), "the activity opened") then return finish() end
  local act = s.activity
  local before = host.species(game.player.party[1])
  local steps, seen = STEPS[MODE], {}
  local prepared = waitFor(function() return act.launched or act.done end, LIMIT, function()
    local page = top()
    local model = page and page.model
    if not model then
      if page and page.after then page:key("a") U.wait(4) end
      return
    end
    local step = model.step
    if not seen[step] then
      seen[step] = true
      print("[ue] step " .. step)
      U.wait(10)
      shot("03_" .. step)
    end
    if step == "rules" and not (model.prep and model.prep.rules) then return end
    local pg = model:page()
    for _, id in ipairs(steps[step] or {}) do
      local at = pick(pg.items, id)
      if at then
        model.cursor = at
        page:key("a")
        U.wait(4)
        return
      end
    end
  end)
  ok(prepared, "the screens were worked through")

  if MODE == "battle" and ok(act.launched, "the battle launched (" .. tostring(act.why) .. ")") then
    local bs = act.battle.bs
    local at = now()
    local ended = waitFor(function() return act.done end, LIMIT, function()
      local b = host.battle(game)
      if not b then
        if top() and top().after then top():key("a") U.wait(4) end
        return
      end
      if now() - at > 1 then shot("05_start") end
      if bs.match and bs.match.turn >= 2 then shot("06_turn2") end
      if bs.phase == "choose" and host.act(b, bs) then U.wait(6) end
      if bs.phase == "replace" then host.act(b, bs) end
    end)
    ok(ended, "the battle came to an end")
    local r = bs.result
    print("RESULT " .. tostring(r and r.outcome) .. " " .. tostring(r and r.why))
    ok(r and r.why == "faint", "by a last faint")
    ok(host.battle(game) == nil, "the battle screen is gone")
    ok(host.species(game.player.party[1]) == before, "the party is untouched")
  elseif MODE == "trade" then
    local got = host.species(game.player.party[1])
    ok(got ~= before, "a different Pokemon is in the first slot: " .. before .. " to " .. tostring(got))
    ok(#Txn.pending(version) == 0, "no trade is left open")
    local disk = host.disk(game)
    ok(disk and host.species(disk.party[1]) == got, "the save on disk holds it too")
  end
  ok(waitFor(function() return s.state == "joined" and s:idle() end, 40, function()
    if top() then top():key("a") U.wait(4) end
  end), "back in the room")
  U.wait(30)
  ok(Client.room() == nil, "the match room was left")
  shot("07_back")
  finish()
end
