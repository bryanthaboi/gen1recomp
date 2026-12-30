-- The Wi-Fi Plaza with a visitor who plays along unseen. Both talk to the
-- server of POKEPORT_SYNC_URL. PLAZA_ONE=1 shows one screen, PLAZA_PART is
-- "talk" or "events".
return function(game)
  assert((os.getenv("POKEPORT_IDENTITY") or ""):match("^heartgold%-test%-"), "heartgold_plaza must run in a heartgold-test-* profile")
  assert((os.getenv("POKEPORT_SYNC_URL") or ""):match("^http://127%.0%.0%.1"), "heartgold_plaza needs a server on this computer")
  local Client = require("src.online.global.Plaza")
  local Identity = require("src.core.game4.Identity")
  local Link = require("src.core.game4.global.Link")
  local Profile = require("src.core.game4.Profile")
  local Roster = require("src.core.game4.battle.Roster")
  local Show = require("src.core.game4.plaza.Show")
  local dir, one, part = os.getenv("POKEPORT_SHOT_DIR"), os.getenv("PLAZA_ONE"), os.getenv("PLAZA_PART") or "talk"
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
  p.map, p.x, p.z, p.dir, p.starter = 516, 20, 11, "up", 155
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
  local place = love.filesystem.getSaveDirectory() .. "/plaza-"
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
  local guest = Client.new(Link.terminal(other), 4, other)

  local thread
  local function plays(run) thread = coroutine.create(run) end
  local count = 0
  local function shot(name)
    if not dir then return end
    count = count + 1
    game:draw()
    local both = g.newCanvas(512, game.dualScreen and 768 or 384, {dpiscale=1})
    g.push("all") g.reset() g.setCanvas(both)
    g.draw(game.canvas)
    if game.dualScreen then g.draw(game.bottom, 0, 384) end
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

  local app = require("src.core.game4.plaza.App").open(game, function() end)
  app = game.pc
  local function waits() return app.words and (app.words.waits or words():find("received a", 1, true)) or app.list end
  local function onward(test)
    till("the next words", function()
      if test() then return true end
      if waits() then press("z") end
      return false
    end, 60)
  end
  local room
  if part == "talk" then
    till("the visit", function() return app.hall ~= nil end)
    plays(function()
      room = assert(guest:enter(5, 9, 4321))
      room = assert(guest:types(room.room, {10, 11}))
    end)
    run(20)
    shot("drop")
    till("the welcome", says("Welcome to the"))
    run(60)
    shot("welcome")
    press("z")
    till("the rest", says("Every guest"))
    run(60)
    press("z")
    till("the toy", says("received a"))
    run(60)
    shot("toy")
    press("z")
    onward(says("first type"))
    run(60)
    shot("types")
    press("down", "down", "z", "z", "z")
    onward(function() return not app.words and not app.list end)
    check(#app.own.types == 1, "the first type counts")
    till("the visitor", function() return room and app.guests[room.slot] and app.people:of(room.slot) and not app.people:of(room.slot):busy() end)
    local who = app.people:of(room.slot)
    who:wander(false)
    local function beside()
      for i, way in ipairs({{0, 1, 0}, {-1, 0, 3}, {1, 0, 2}, {0, -1, 1}}) do
        local x, y = who.cx+way[1], who.cy+way[2]
        if not app.data.map:blocked(x, y) and not app.people:at(x, y) then return x, y, way[3], i end
      end
    end
    local x, y, facing = beside()
    app.me.cx, app.me.cy, app.me.fx, app.me.fy, app.me.dir = x, y, x, y, facing
    run(10)
    shot("beside")
    app:hold(app.guests[room.slot])
    run(10)
    shot("card")
    local id
    local function hear(n)
      while true do
        local seen = 0
        for _, turn in ipairs(room.talk and room.talk.turns or {}) do
          if not turn[1] then
            seen = seen + 1
            if seen == n then return turn[2] end
          end
        end
        assert(room.talk, "the talk is over")
        room = guest:wait(room.room, room.rev) or room
      end
    end
    plays(function()
      repeat room = guest:wait(room.room, room.rev) or room until room.talk
      id = room.talk.id
      room = assert(guest:answer(room.room, id, true))
      assert(hear(1) == 0)
      room = assert(guest:turn(room.room, id, 0))
      assert(hear(2) == 3)
      room = assert(guest:turn(room.room, id, 2))
      assert(hear(3) == 5)
      room = assert(guest:turn(room.room, id, 1))
      local answer = hear(4)
      room = assert(guest:turn(room.room, id, answer))
      repeat room = guest:wait(room.room, room.rev) or room until not room.talk
      room = assert(guest:play(room.room))
    end)
    press("z")
    till("the greeting", function() return app.words ~= nil end)
    run(60)
    shot("greeting")
    onward(function() return app.list end)
    shot("talk")
    press("z")
    onward(says("Would you like"))
    run(60)
    shot("share")
    onward(function() return app.list end)
    press("z")
    onward(says("Received a"))
    run(90)
    check(app.own.toy == 9, "the toy is the visitor's")
    onward(function() return app.list and #app.list.rows == 3 end)
    press("down", "z")
    onward(function() return app.list and #app.list.rows == 4 end)
    shot("question")
    press("z")
    onward(function() return app.list and #app.list.rows == 3 end)
    press("x")
    onward(function() return not app.words and not app.list end)
    till("the visitor plays", ready)
    till("the toy", function() return next(app.playing) ~= nil end)
    shot("plays")
    plays(function() room = assert(guest:invite(room.room, app.own.slot)) end)
    app:hold(nil)
    till("the visitor asks", ready)
    plays(function()
      repeat room = guest:wait(room.room, room.rev) or room until room.talk.stage == "talk"
      id = room.talk.id
      room = assert(guest:turn(room.room, id, 0))
      hear(1)
      room = assert(guest:turn(room.room, id, 4))
      hear(2)
      room = assert(guest:stop(room.room))
    end)
    till("the talk", function() return app.words ~= nil end)
    onward(function() return coroutine.status(thread) == "dead" and not app.words end)
    shot("after")
    app:post(function() return app.plaza:play(app.hall.room) end)
    app.board = {at=1, lines=app:headlines()}
    check(#app.board.lines >= 2, "the news has the talk and the toy")
    shot("news")
    app.board = nil
    x, y = app.data.map:find(3)
    app.me.cx, app.me.cy, app.me.fx, app.me.fy = 18, 39, 18, 39
    till("the way out", says("Exit the"))
    run(60)
    press("z")
    till("the last question", function() return app.list end)
    shot("exit")
    press("up", "z")
    till("the end", function() return game.pc ~= app end)
  else
    local schedule, jump = Show.schedule, 0
    function Show:schedule(plan, ms)
      schedule(self, plan, ms + jump)
    end
    till("the visit", function() return app.show ~= nil end)
    till("the welcome", says("Welcome to the"))
    onward(function() return app.chosen and not app.words and not app.list end)
    local function to(ms, name)
      jump = jump + ms - app.show.ms
      app.show.ms = ms
      run(name == "parade" and 300 or 150)
      shot(name)
    end
    app.me.cx, app.me.cy, app.me.fx, app.me.fy, app.me.dir = 18, 26, 18, 26, 0
    run(10)
    shot("middle")
    to(app.show.at.NEON_A1 + 3000, "neon1")
    to(app.show.at.NEON_A3 + 3000, "neon3")
    to(app.show.at.NEON_A5 + 12000, "neon5")
    to(app.show.at.FIREWORKS_START + 15000, "sky1")
    to(app.show.at.FIREWORKS_START + 60000, "sky2")
    to(app.show.at.FIREWORKS_END + 11000, "finale")
    app.me.cx, app.me.cy, app.me.fx, app.me.fy, app.me.dir = 20, 8, 20, 8, 0
    to(app.show.at.PARADE + 26000, "parade")
    app.me.cx, app.me.cy, app.me.fx, app.me.fy = 27, 5, 27, 5
    run(4)
    till("a float", function() return app.me.ride end, 40)
    shot("jump")
    run(200)
    shot("ride")
    till("the end", function() return game.pc ~= app end, 60)
  end
  check(true, "the visit is over")
  over()
end
