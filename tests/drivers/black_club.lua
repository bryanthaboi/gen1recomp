-- The Pal Pad and the Wi-Fi Club with a friend who plays along unseen. Both
-- talk to the server of POKEPORT_SYNC_URL. CLUB_ONE=1 shows one screen,
-- CLUB_RULE is the rule of the battle, 0 to 7.
return function(game)
  assert((os.getenv("POKEPORT_IDENTITY") or ""):match("^%a+%-test%-"),"black_club must run in a test profile")
  assert((os.getenv("POKEPORT_SYNC_URL") or ""):match("^http://127%.0%.0%.1"),"black_club needs a server on this computer")
  local Cast=require("tests.gen5._black_matchup")
  local Cargo=require("src.online.global.Cargo")
  local Friends=require("src.online.global.Friends")
  local Gts=require("src.online.global.Gts")
  local Link=require("src.core.game5.global.Link")
  local Matchup=require("src.core.game5.global.Matchup")
  local State=require("src.online.global.State")
  local TalkClient=require("src.online.global.Talks")
  local Train=require("src.core.game5.activities.WifiTrain")
  local dir,one,rule=os.getenv("POKEPORT_SHOT_DIR"),os.getenv("CLUB_ONE"),tonumber(os.getenv("CLUB_RULE") or 0)
  local g,failed=love.graphics,false
  local function check(ok,what)
    print((ok and "PASS " or "FAIL ")..what)
    failed=failed or not ok
  end
  local function over()
    love.event.quit(failed and 1 or 0)
    while true do coroutine.yield() end
  end
  if (game.dualScreen or false)~=not one then game:keypressed("f6") game:keyreleased("f6") end
  local p=require("src.core.game5.Profile").new(game.version)
  p.name,p.stage,p.starter,p.postgame="Hilbert",65,495,true
  p.map,p.x,p.y,p.dir="zone:41",10,5,"up"
  p.flags[0x73]=true
  p.trainerId=3
  p.party={}
  for i,id in ipairs({497,500,503,508}) do p.party[i]=game.battle:mon(id,90+i) end
  p.party[2].nickname="ROCKY"
  game.player,game.continue=p,nil
  require("src.core.game5.Lifecycle").write=function() return true end
  game:scene("field")
  game.audio.fanfarePlaying=function() return false end

  local other=Cast.game(game.cart,"KAZ",{525,532,535,495,498,501},function(_,what,b)
    if what=="ask" then return false end
    return what=="party" and math.random(b.count) or 1
  end)
  other.font=game.font
  other.player.party[1].nickname="STONY"
  local terminal,own,sent=Link.terminal,{},0
  local place=love.filesystem.getSaveDirectory().."/club-"
  function own:begin(req)
    sent=sent+1
    local base=place..sent
    local f=assert(io.open(base..".body","wb"))
    f:write(req.body or "") f:close()
    os.execute(("(curl -s -m 15 -X %s -H 'Content-Type: application/json' --data-binary @'%s.body' -w '\\n%%{http_code}' '%s' > '%s.part'; mv '%s.part' '%s.done') &")
      :format(req.method,base,req.url,base,base,base))
    return base
  end
  function own:poll(base)
    local f=io.open(base..".done","rb")
    if not f then return {status="pending"} end
    local body,code=f:read("*a"):match("^(.*)\n(%d+)$")
    f:close()
    return {status="ok",body=body,code=tonumber(code)}
  end
  function own:release(base) os.remove(base..".body") os.remove(base..".done") end
  Link.terminal=function(who)
    local out=terminal(who)
    if who==other then out.transport,out.write=own,function() return true end end
    return out
  end
  local n=0
  other.pick=function(_,s) n=n%#s.rows+1 return n end
  local friends=Friends.new(Link.terminal(other),5,other)
  local look,line=Train.look(other.player),Train.line(other.player,1)
  local function step(link,body)
    link:post(body)
    while true do
      local value,over_=link:take()
      if value~=nil or over_ then return value,over_ end
      coroutine.yield()
    end
  end

  local thread
  local function plays(run) thread=coroutine.create(run) end
  local count=0
  local function shot(name)
    if not dir then return end
    count=count+1
    game:draw()
    local both=g.newCanvas(256,game.dualScreen and 384 or 192,{dpiscale=1})
    g.push("all") g.reset() g.setCanvas(both)
    g.draw(game.canvas,0,0,0,.5,.5)
    if game.dualScreen then g.draw(game.bottom,0,192,0,.5,.5) end
    g.pop()
    local f=assert(io.open(("%s/%s_%02d_%s.png"):format(dir,one and "one" or "two",count,name),"wb"))
    f:write(both:newImageData():encode("png"):getString())
    f:close()
  end
  local function run(times)
    for _=1,times or 1 do
      if thread and coroutine.status(thread)~="dead" then
        local ok,why=coroutine.resume(thread)
        if not ok then check(false,"the other player: "..debug.traceback(thread,why)) over() end
      end
      game:step(1/60)
      coroutine.yield()
    end
  end
  local app
  local function settled() return app.closed or app.dark==0 and (app.question or app.menu or not app.words or app.words.waits or app.shown>=#app.words.text and not app.busy) end
  local function calm(name)
    local since,still=love.timer.getTime(),0
    repeat run() still=settled() and still+1 or 0 until still==6 or love.timer.getTime()-since>20
    if name then shot(name) end
  end
  local function press(...)
    for _,key in ipairs({...}) do app:keypressed(key) calm() end
  end
  local function till(what,test,seconds)
    local since=love.timer.getTime()
    repeat run() app=game.global or app until test() or love.timer.getTime()-since>(seconds or 25)
    if not test() then
      check(false,what..": "..tostring(app and app.words and app.words.text).." in "..tostring(game.mode))
      shot("stuck") over()
    end
    if game.global then calm() end
  end
  local function says(text) return function() return app.words and app.words.text:gsub("%s+"," "):find(text,1,true)~=nil end end
  local function page(name) return function() return game.global and app.scene and app.scene.lower==app[name] end end

  -- ------- the Pal Pad
  check(require("src.core.game5.Inventory").usable(game.cart,437),"the Pal Pad can be used")
  local mine
  plays(function() assert(friends:list()) end)
  game:event(function() require("src.core.game5.Apps").useItem(game,437) end)
  till("the Pal Pad",page("menuPage")) shot("pad")
  press("down","down","z") till("the own code",page("codePage")) shot("own_code")
  mine=State.of(p).friends.code
  check(Friends.code(mine),"the player has a Friend Code")
  press("x")
  till("the other's code",function() return coroutine.status(thread)=="dead" end)
  local theirs=State.of(other.player).friends.code
  press("up","z","z") till("the digits",page("enterPage")) shot("digits")
  for d in theirs:gmatch("%d") do
    app.scene.at=d=="0" and 10 or tonumber(d)
    press("z")
  end
  shot("typed") press("z") till("the friend",says("has been registered")) shot("registered")
  press("z") calm()
  plays(function() assert(friends:add(mine)) end)
  till("the other adds this one",function() return coroutine.status(thread)=="dead" end)
  press("up","z") till("the roster",page("rosterPage"))
  shot("roster")
  check(State.of(p).friends.list[1].name=="KAZ","the friend's name is known")
  press("z") shot("friend_menu") press("z") till("the card",page("cardPage")) shot("card")
  press("x","x","x")
  till("the pad closes",function() return not game.global end)

  -- ------- the Club
  local result
  plays(function()
    assert(friends:list(look,line))
    local cargo=Cargo.new(5,other)
    local client=TalkClient.new(friends.terminal,5,other)
    local desk=Gts.new(friends.terminal,cargo,"talk")
    local got=assert(client:seek({look=look,line=line,pairs={State.of(other.player).friends.list[1].pair}}))
    local link=client:link(got.match)
    local party=other.player.party
    assert(step(link,{records={cargo:pack(party[1])}}))
    local pick=assert(step(link,{pick=1}))
    if step(link,{agree=true}) then result=desk:talk({where="party",index=pick},got.match) end
    assert(friends:list(look,line))
  end)
  game:event(function() require("src.core.game5.club.Club").open(game) end)
  till("the friend asks",says("contacted")) shot("contacted")
  press("z") till("the question",function() return app.question end) shot("join")
  press("z") till("trade with them",says("Trade with")) shot("trade_ask")
  press("z") till("the friend has come",says("wants to join")) shot("joined")
  press("z") till("the trade",says("partner has been found"))
  press("z","z") till("the offer",page("grid")) shot("offer")
  app.scene.at=2
  press("z","down","z") till("one is offered",function() return app.question end)
  app:keypressed("z")
  till("their Pokémon",page("rowsPage")) shot("theirs")
  press("z","down","z") till("the question",function() return app.question end)
  press("z")
  local since=love.timer.getTime()
  repeat
    app=game.global or app
    if app.words and app.words.waits then app:keypressed("z") end
    run()
  until page("roomPage")() or love.timer.getTime()-since>60
  calm("room")
  check(result and result.what=="received" and result.mon.nickname=="ROCKY","the other has the one from here: "..tostring(result and (result.what or result.why)))
  check(#p.party==4 and p.party[4].id==526,"the Pokémon came and evolved")
  check(State.of(p).friends.list[1].trades==1,"the trade is counted")

  -- ------- a battle
  press("up","up","z") till("what to seek",function() return app.menu end) shot("seek")
  press("z") till("the formats",function() return app.menu and #app.menu==5 end) shot("formats")
  for _=1,rule%4 do press("down") end
  press("z") till("the rules",function() return app.menu and #app.menu==3 end) shot("rules")
  if rule>3 then press("down") end
  app:keypressed("z")
  local seen,meeting={},false
  local function once(name) if not seen[name] then seen[name]=true shot(name) end end
  since=love.timer.getTime()
  local outcome
  while love.timer.getTime()-since<120 and not (seen.battle and page("roomPage")()) do
    app=game.global or app
    if game.global and app.scene and app.scene.leave and app.dark==0 and not meeting then
      once("waiting")
      meeting=true
      plays(function()
        local list=assert(friends:list(look,line))
        while not (list[1].doing and list[1].doing.act=="battle") do list=assert(friends:list(look,line)) coroutine.yield() end
        assert(list[1].doing.rule==rule,"the wrong rule")
        local reg,team,built=Matchup.gather(other,rule)
        assert(reg,table.concat(other.lines,"|"))
        local got=assert(friends:seek({mode="friend",rule=rule,look=look,line=line,team=team,pairs={list[1].pair}}))
        outcome=Matchup.friend(other,reg,friends,got,built)
        assert(friends:list(look,line))
      end)
    end
    if game.global and app.words and app.words.waits then
      once("words")
      app:keypressed("z")
    end
    if game.mode=="dialogue" or game.mode=="confirm" then game:press("a")
    elseif game.mode=="battle" and game.battle.duel then
      local b=game.battle
      once("battle")
      if b.mode=="commands" or b.mode=="moves" or b.mode=="target" or b.mode=="party" or b.mode=="ask" or b.mode=="message" then game:press("a") end
    elseif game.mode~="global" and game.mode~="field" and not seen[game.mode] then once(game.mode) end
    if game.mode=="services" and not game.service.job or game.mode=="party" or game.mode=="entry" then
      if game.mode=="services" then once("list_"..tostring(game.service.line or game.service.title or "")) end
      local s=game.mode=="services" and game.service
      if s and s.order and not s.menu and not s.message and #s.order<s.count then s.index=#s.order+1 end
      game:press("a")
    end
    run()
  end
  if not page("roomPage")() then shot("stuck") print(game.mode,app.words and app.words.text) end
  calm("after")
  check(seen.battle,"there is a battle")
  check(outcome~=nil and outcome~="void","and it ends for the other: "..tostring(outcome))
  local kept=State.of(p).friends.list[1]
  check(kept.wins+kept.losses==1,"and is counted: "..kept.wins.."-"..kept.losses)
  press("down") shot("friend_row")
  press("x")
  till("the Club closes",function() return not game.global and not game.script end)
  shot("field")
  check(State.valid(p.globalTerminal,function() return true end),"what is kept is sound")
  over()
end
