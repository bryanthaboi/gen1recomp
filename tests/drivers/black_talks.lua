-- GTS Negotiations with a second player who plays along unseen. Both talk to
-- the server of POKEPORT_SYNC_URL. TALKS_ONE=1 shows one screen.
return function(game)
  assert((os.getenv("POKEPORT_IDENTITY") or ""):match("^%a+%-test%-"),"black_talks must run in a test profile")
  assert((os.getenv("POKEPORT_SYNC_URL") or ""):match("^http://127%.0%.0%.1"),"black_talks needs a server on this computer")
  local Cargo=require("src.online.global.Cargo")
  local Client=require("src.online.global.Talks")
  local Gts=require("src.online.global.Gts")
  local Link=require("src.core.game5.global.Link")
  local Train=require("src.core.game5.activities.WifiTrain")
  local dir,one=os.getenv("POKEPORT_SHOT_DIR"),os.getenv("TALKS_ONE")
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
  local function player(name,ids)
    local p=require("src.core.game5.Profile").new(game.version)
    p.name,p.stage,p.starter,p.postgame=name,65,495,true
    p.map,p.x,p.y,p.dir="zone:41",10,5,"up"
    p.flags[0x73]=true
    p.party={}
    for i,id in ipairs(ids) do p.party[i]=game.battle:mon(id,10+i*5) end
    return p
  end
  local p=player("Hilbert",{497,500,503,508})
  p.party[2].nickname="ROCKY"
  p.trainerId=3
  game.player,game.continue=p,nil
  require("src.core.game5.Lifecycle").write=function() return true end
  game:scene("field")
  game.audio.fanfarePlaying=function() return false end

  local other=setmetatable({player=player("KAZ",{525,532,535})},{__index=game})
  other.player.party[1].nickname="STONY"
  local own,sent={},0
  local place=love.filesystem.getSaveDirectory().."/talks-"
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
  local cargo=Cargo.new(5,other)
  local terminal=Link.terminal(other)
  terminal.transport=own
  local client=Client.new(terminal,5,other)
  local desk=Gts.new(terminal,cargo,"talk")
  local wish={look=9,line=Train.line(other.player,1),level=0,want=0,have=2}
  local function step(link,body)
    link:post(body)
    while true do
      local value,over_=link:take()
      if value~=nil or over_ then return value,over_ end
      coroutine.yield()
    end
  end
  local result
  local function plays()
    local got=assert(client:seek(wish))
    wish.pair=got.pair
    local link=client:link(got.match)
    for round=1,2 do
      local party=other.player.party
      local offered,why=step(link,{records={cargo:pack(party[1]),cargo:pack(party[2]),cargo:pack(party[3])}})
      if why=="gone" then return end
      assert(offered,why)
      local pick=assert(step(link,{pick=1}))
      local agreed=step(link,{agree=round==2})
      if round==2 and agreed then result=desk:talk({where="party",index=pick},got.match) end
    end
    client:met(got)
  end
  local thread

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
  game:event(function()

    require("src.core.game5.gts.Talks").open(game)

  end)

  local function run(n)
    for _=1,n or 1 do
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
    local since=love.timer.getTime()
    local still=0
    repeat run() still=settled() and still+1 or 0 until still==6 or love.timer.getTime()-since>20
    if name then shot(name) end
  end
  local function press(...)
    for _,key in ipairs({...}) do app:keypressed(key) calm() end
  end
  local function till(what,test,seconds)
    local since=love.timer.getTime()
    repeat run() until test() or love.timer.getTime()-since>(seconds or 25)
    if not test() then
      check(false,what..": "..tostring(app.words and app.words.text))
      shot("stuck") over()
    end
    calm()
  end
  local function says(text) return function() return app.words and app.words.text:gsub("%s+"," "):find(text,1,true)~=nil end end
  repeat run() until game.global
  app=game.global
  till("the first page",function() return app.scene and app.scene.lower==app.waysPage end)
  shot("ways")
  press("down","z") till("nobody is known",says("no one to Rendezvous"))
  shot("nobody")
  press("z") calm()
  press("up","z") till("the wishes",function() return app.scene.lower==app.wishPage end)
  press("down","right","right") shot("wishes")
  check(app.wish.want==2,"a kind is chosen")
  press("down","down","z") till("the search",function() return app.scene.code end)
  shot("search")
  thread=coroutine.create(plays)
  till("a partner",says("partner has been found"))
  shot("partner")
  press("z","z")
  for round=1,2 do
    till("the offer",function() return app.scene.lower==app.grid end)
    shot("offer_"..round)
    app.picked={box=0,at=1}
    app.scene.at=2
    press("z") shot("menu_"..round)
    press("down","z") till("one is offered",function() return app.question end)
    shot("offered_"..round)
    if round==1 then
      press("down","z") till("a second one",function() return app.scene.lower==app.grid end)
      app.scene.at=3
      press("z","down","z") till("two are offered",function() return app.question end)
    end
    app:keypressed("z")
    till("their Pokémon",function() return app.scene.lower==app.rowsPage end)
    shot("theirs_"..round)
    press("z") shot("theirs_menu_"..round)
    if round==1 then
      press("z") till("the sheet",function() return app.scene.lower==app.detail4 end)
      shot("sheet") press("z","z")
    end
    press("down","z")
    till("the question",function() return app.question end)
    shot("deal_"..round)
    press("z")
    if round==1 then
      till("the other says no",says("canceled the trade"))
      shot("refused") press("z")
    end
  end
  till("the film",function() return app.scene and app.scene.mon and app.scene.size==1 end)
  shot("film")
  local since=love.timer.getTime()
  repeat
    if app.words and app.words.waits then app:keypressed("z") end
    run()
  until app.scene and app.scene.lower==app.waysPage or love.timer.getTime()-since>40
  calm("after")
  check(#p.party==4 and p.party[4].id==526 and p.party[4].nickname=="STONY","the Pokémon came and evolved: "..tostring(p.party[#p.party].id))
  check(result and result.what=="received" and result.mon.nickname=="ROCKY","and the other has the one from here: "..tostring(result and (result.what or result.why)))
  local kept=p.globalTerminal
  check(kept.talk==nil and kept.partners and kept.partners[1].name=="KAZ","the partner is remembered")
  wish={look=9,line=wish.line,pairs={wish.pair}}
  app.scene.at=2
  press("z") till("people met before",function() return app.scene.lower==app.rowsPage end)
  shot("known")
  press("down","z") till("the question",function() return app.question end)
  shot("known_ask")
  thread=coroutine.create(plays)
  press("z") till("the partner again",says("partner has been found"))
  check(app.got.trades==1,"with one trade so far")
  shot("again")
  press("z","z") till("the offer",function() return app.scene.lower==app.grid end)
  press("x") till("the end",function() return app.question end)
  shot("quit")
  press("z") till("it has ended",says("The trade has ended"))
  press("z") till("the first page",function() return app.scene.lower==app.waysPage end)
  press("x")
  since=love.timer.getTime()
  repeat run() until not game.global or love.timer.getTime()-since>10
  check(not game.global,"and the player leaves")
  check(require("src.online.global.State").valid(p.globalTerminal,function() return true end),"what is kept is sound")
  over()
end
