-- The Pal Pad and the Wi-Fi Club with a friend who plays along unseen. Both
-- talk to the server of POKEPORT_SYNC_URL. CLUB_ONE=1 shows one screen,
-- CLUB_RULE is the rule of the battle, 0 to 5, and CLUB_PART=pad stops after
-- the Pal Pad.
return function(game)
  assert((os.getenv("POKEPORT_IDENTITY") or ""):match("^heartgold%-test%-"), "heartgold_club must run in a heartgold-test-* profile")
  assert((os.getenv("POKEPORT_SYNC_URL") or ""):match("^http://127%.0%.0%.1"), "heartgold_club needs a server on this computer")
  local Friends = require("src.online.global.Friends")
  local Identity = require("src.core.game4.Identity")
  local Link = require("src.core.game4.global.Link")
  local Profile = require("src.core.game4.Profile")
  local Roster = require("src.core.game4.battle.Roster")
  local State = require("src.online.global.State")
  local dir, one, rule = os.getenv("POKEPORT_SHOT_DIR"), os.getenv("CLUB_ONE"), tonumber(os.getenv("CLUB_RULE") or 0)
  local g, failed = love.graphics, false
  local function check(ok, what)
    print((ok and "PASS " or "FAIL ") .. what)
    failed = failed or not ok
  end
  local function over()
    love.event.quit(failed and 1 or 0)
    while true do coroutine.yield() end
  end
  local function mon(species, more)
    local out = {species=species, level=50, moves={33, 45}, ivs={9, 9, 9, 9, 9, 9}, pid=species*7919}
    for k, v in pairs(more or {}) do out[k] = v end
    return out
  end
  local function player(sprite, name, party)
    local p = Profile.new(sprite, name)
    Profile.prepare(p)
    p.party, p.box = party, {}
    Roster.prepare(game.cart, p)
    for _, each in ipairs(p.party) do Identity.prepare(game.cart, each) end
    return p
  end
  game.strict, game.title = true, nil
  local p = player(0, "Ethan", {mon(157, {moves={53, 98}}), mon(64, {nickname="SPOONS", moves={94, 60}}), mon(25, {moves={85, 98}})})
  p.map, p.x, p.z, p.dir, p.starter = 207, 8, 5, "up", 155
  game.player = p
  game:place()
  game.fade, game.areaTimer = nil, 0
  if game.events then game.events.thread = nil end
  game.write = function() return true end
  if (game.dualScreen or false) ~= not one then game:keypressed("f6") game:keyreleased("f6") end
  if game.audio then game.audio.fanfarePlaying = function() return false end end

  local other = setmetatable({player=player(97, "KAZ", {mon(95, {nickname="ROCKY", moves={88, 33}}), mon(75, {moves={88, 33}}),
    mon(130, {moves={57, 44}})})}, {__index=game})
  local terminal, own, sent = Link.terminal, {}, 0
  local place = love.filesystem.getSaveDirectory() .. "/club-"
  function own:begin(req)
    sent = sent + 1
    local base = place .. sent
    local f = assert(io.open(base .. ".body", "wb"))
    f:write(req.body or "") f:close()
    os.execute(("(curl -s -m 15 -X %s -H 'Content-Type: application/json' --data-binary @'%s.body' -w '\\n%%{http_code}' '%s' > '%s.part'; mv '%s.part' '%s.done') &")
      :format(req.method, base, req.url, base, base, base))
    return base
  end
  function own:poll(base)
    local f = io.open(base .. ".done", "rb")
    if not f then return {status="pending"} end
    local body, code = f:read("*a"):match("^(.*)\n(%d+)$")
    f:close()
    return {status="ok", body=body, code=tonumber(code)}
  end
  function own:release(base) os.remove(base .. ".body") os.remove(base .. ".done") end
  Link.terminal = function(who)
    local out = terminal(who)
    if who == other then out.transport, out.write = own, function() return true end end
    return out
  end
  local friends = Friends.new(Link.terminal(other), 4, other)

  local thread
  local function plays(run) thread = coroutine.create(run) end
  local count = 0
  local function shot(name)
    if not dir then return end
    count = count + 1
    game:draw()
    local both = g.newCanvas(256, game.dualScreen and 384 or 192, {dpiscale=1})
    g.push("all") g.reset() g.setCanvas(both)
    g.draw(game.canvas, 0, 0, 0, .5, .5)
    if game.dualScreen then g.draw(game.bottom, 0, 192, 0, .5, .5) end
    g.pop()
    local f = assert(io.open(("%s/%s_%02d_%s.png"):format(dir, one and "one" or "two", count, name), "wb"))
    f:write(both:newImageData():encode("png"):getString())
    f:close()
  end
  local function run(times)
    for _ = 1, times or 1 do
      if thread and coroutine.status(thread) ~= "dead" then
        local ok, why = coroutine.resume(thread)
        if not ok then check(false, "the other player: " .. debug.traceback(thread, why)) over() end
      end
      game:update(1/60)
      coroutine.yield()
    end
  end
  local function top() return game.namingScreen or game.pc end
  local function words()
    local app = game.pc
    local said = app and (app.words or app.message)
    return said and said.text:gsub("%s+", " ") or ""
  end
  local function till(what, test, seconds)
    local since = love.timer.getTime()
    repeat run() until test() or love.timer.getTime() - since > (seconds or 25)
    if not test() then
      check(false, what .. ": " .. words())
      shot("stuck") over()
    end
    run(12)
  end
  local function says(text) return function() return words():find(text, 1, true) ~= nil end end
  local function press(...)
    for _, key in ipairs({...}) do top():action(key) run(16) end
  end
  local function ready() return coroutine.status(thread) == "dead" end

  -- ------- the Pal Pad
  local mine
  plays(function() assert(friends:list()) end)
  till("the other's code", ready)
  local theirs = State.of(other.player).friends.code
  check(theirs:sub(1, 1) ~= nil and Friends.code(theirs), "the other has a Friend Code")
  require("src.core.game4.PalPad").open(game, function() end)
  local pad = game.pc
  run(20) shot("pad")
  press("down", "down", "z")
  till("the own code", function() return pad.panel == "code" and not pad.message end) shot("own_code")
  mine = (State.of(p).friends or {}).code
  check(Friends.code(mine), "the player has a Friend Code")
  press("z") till("the menu", function() return pad.panel == "menu" end)
  press("up", "z") till("the name", function() return game.namingScreen end) shot("name")
  for _, letter in ipairs({"K", "A", "Z"}) do table.insert(game.namingScreen.name, letter) end
  press("return") till("the digits", function() return game.pc and game.pc.digits end)
  run(20) shot("digits")
  local entry = game.pc
  for d in theirs:gmatch("%d") do
    entry.on, game.stylus = tonumber(d), false
    press("z")
    if entry.at == 7 then shot("half") end
  end
  shot("typed")
  press("z") till("the question", function() return game.pc == pad and pad.prompt end) shot("register")
  press("z") till("the friend", function() return State.of(p).friends.list[1] and pad.panel == "menu" and not pad.message end)
  press("up", "z") till("the roster", function() return pad.panel == "roster" end) shot("roster_unknown")
  press("z") till("what to do", function() return pad.list end) shot("unknown_menu")
  press("x") run(10) press("x") till("the menu", function() return pad.panel == "menu" end)
  plays(function() assert(friends:add(mine)) end)
  till("the other adds this one", ready)
  local at = pad.at
  for _ = 1, (2 - at) % 4 do press("down") end
  press("z") till("the own code", function() return pad.panel == "code" and not pad.message end)
  press("z") till("the menu", function() return pad.panel == "menu" end)
  local kept = State.of(p).friends.list[1]
  check(kept.pair and kept.name == "KAZ", "the friend is known on both sides")
  press("up", "up", "z") till("the roster", function() return pad.panel == "roster" end) shot("roster")
  kept.last, kept.wins, kept.trades = {2009, 9, 13}, 12, 3
  press("z") till("what to do", function() return pad.list end) shot("friend_menu")
  press("z") till("the details", function() return pad.panel == "details" end) shot("details")
  kept.last, kept.wins, kept.trades = nil, 0, 0
  press("x") till("the roster", function() return pad.panel == "roster" end)
  press("x") till("the menu", function() return pad.panel == "menu" end)
  press("x") till("the pad closes", function() return not game.pc end)
  if os.getenv("CLUB_PART") == "pad" then over() end

  -- ------- the Club
  local Cargo = require("src.online.global.Cargo")
  local Gts = require("src.online.global.Gts")
  local Match = require("src.core.game4.club.Match")
  local TalkClient = require("src.online.global.Talks")
  local Video = require("tests.gen4.support.video")
  local line = {bank=0, number=0, words={}}
  local pair = State.of(other.player).friends.list[1].pair
  local function step(link, body)
    link:post(body)
    while true do
      local value, gone = link:take()
      if value ~= nil or gone then return value, gone end
      coroutine.yield()
    end
  end
  local result
  plays(function()
    assert(friends:list(1, line))
    local cargo = Cargo.new(4, other)
    local desk = Gts.new(friends.terminal, cargo, "talk")
    local client = TalkClient.new(friends.terminal, 4, other)
    local got = assert(client:seek({look=1, line=line, pairs={pair}}))
    local link = client:link(got.match)
    assert(step(link, {records={cargo:pack(other.player.party[1])}}))
    local pick = assert(step(link, {pick=1}))
    if step(link, {agree=true}) then result = desk:talk({where="party", index=pick}, got.match) end
    assert(friends:list(1, line))
  end)
  local closed
  require("src.core.game4.club.Club").open(game, function() closed = true end)
  local club = game.pc
  local function waits() return club.words and club.words.waits end
  till("the friend asks", says("wants to join")) till("the words", waits) shot("invited")
  press("z") till("what to do", function() return club.menu end) shot("join")
  press("x") till("the room", function() return not club.menu end) shot("room")
  press("down") run(20) shot("profile")
  press("z") till("what to do", function() return club.menu end)
  press("z") till("the friend comes", says("contacted")) till("the words", waits) shot("met")
  press("z") till("the Pokémon", function() return club.scene.box end) run(20)
  press("right") shot("pick")
  press("z") till("what to do", function() return club.menu end)
  press("down", "z")
  till("theirs", function() return club.question end) shot("theirs")
  press("z")
  local since = love.timer.getTime()
  repeat
    if waits() then club:action("z") end
    run()
  until club.scene and club.scene.rows and not club.words or love.timer.getTime() - since > 60
  run(20) shot("after_trade")
  check(result and result.what == "received" and result.mon.nickname == "SPOONS", "the other has the one from here: "
    .. tostring(result and (result.what .. " " .. tostring(result.refusal))))
  check(#p.party == 3 and p.party[3].nickname == "ROCKY", "and theirs came: " .. tostring(p.party[3].species))
  check(kept.trades == 1 and kept.last ~= nil, "the trade is counted")

  -- ------- a battle
  press("up") press("z") till("what to seek", function() return club.menu end) shot("seek")
  if rule > 2 then press("down") end
  press("z") till("the levels", function() return club.menu and club.menu[1]:find("FREE") end) shot("levels")
  for _ = 1, rule % 3 do press("down") end
  press("z") till("it waits", says("Seeking")) shot("waiting")
  press("x") till("the question", function() return club.question end) shot("suspend")
  press("x") till("it goes on", says("Seeking"))
  local theirsWay
  plays(function()
    local list = assert(friends:list(1, line))
    while not list[1].doing do list = assert(friends:list(1, line)) coroutine.yield() end
    assert(list[1].doing.act == "battle" and list[1].doing.rule == rule, "the wrong rule")
    local team, built = Match.gather(other, rule)
    local got = assert(friends:seek({mode="friend", rule=rule, look=1, line=line, team=team, pairs={pair}}))
    local fake = setmetatable({}, {__index=other})
    local b = Match.start(fake, friends, rule, got, built, function() return "" end, function(how) theirsWay = how end)
    b.audio, b.hud = nil, nil
    while not theirsWay do
      if b.phase == "choose" then Video.step(b, 1) else b:update(.2) end
      coroutine.yield()
    end
    friends:finish(got.match, ({won="win", lost="lose", draw="draw", gone="win"})[theirsWay] or "void")
  end)
  local shots, last = {}, 0
  since = love.timer.getTime()
  while love.timer.getTime() - since < 200 do
    local b = game.battle
    if b then
      if not shots.battle then shots.battle = 0 end
      shots.battle = shots.battle + 1
      if shots.battle == 600 or shots.battle == 2000 then shot("battle") end
      if b.phase == "choose" then
        if shots.battle - last > 20 then
          if not shots.choose then shots.choose = true shot("choose") end
          last = shots.battle
          Video.step(b, 0)
        end
      end
    elseif game.pc == club then
      if waits() then club:action("z") end
      if shots.battle and club.scene and club.scene.rows and not club.words then break end
    end
    run()
  end
  run(20) shot("after_battle")
  check(shots.battle and not game.battle, "there is a battle and it ends")
  check(theirsWay == "won" or theirsWay == "lost" or theirsWay == "draw", "and for the other too: " .. tostring(theirsWay))
  check(kept.wins + kept.losses == 1 or theirsWay == "draw", "and is counted: " .. kept.wins .. "-" .. kept.losses)
  if os.getenv("CLUB_DEBUG") then print(words()) end
  press("x") till("the question", function() return club.question end)
  press("z") till("the Club closes", function() return closed end)
  check(State.valid(p.globalTerminal, function() return true end), "what is kept is sound")
  over()
end
