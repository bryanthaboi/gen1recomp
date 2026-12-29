-- Trainer Rankings at the Global Terminal: this week's and last week's, by
-- Trainer type and by favorite Pokemon. Run in an isolated heartgold-test-*
-- identity with a shot folder. RANKINGS_URL=1 uses the server of
-- POKEPORT_SYNC_URL, else the one of the tests answers. RANKINGS_ONE=1 shows
-- one screen.
return function(game)
  assert((os.getenv("POKEPORT_IDENTITY") or ""):match("^heartgold%-test%-"),
    "heartgold_rankings must run in a heartgold-test-* profile")
  package.path=package.path..";./?.lua"
  local App=require("src.core.game4.recorder.App")
  local Link=require("src.core.game4.global.Link")
  local Profile=require("src.core.game4.Profile")
  local Records=require("src.core.game4.Records")
  local Roster=require("src.core.game4.battle.Roster")
  local dir,online,one=os.getenv("POKEPORT_SHOT_DIR"),os.getenv("RANKINGS_URL"),os.getenv("RANKINGS_ONE")
  local g,failed=love.graphics,false
  local function check(ok,what)
    print((ok and "PASS " or "FAIL ")..what)
    failed=failed or not ok
  end

  game.strict,game.title=true,nil
  local p=Profile.new(0,"Ethan") Profile.prepare(p)
  p.map,p.x,p.z,p.dir,p.starter,p.bag=413,8,8,"up",155,true
  p.party={{species=155,level=30}}
  p.favourite={species=250,form=0}
  p.flags["2507"]=true
  Records.add(p,10,12)
  Roster.prepare(game.cart,p)
  game.player=p
  game:place()
  game.fade,game.areaTimer=nil,0
  if game.events then game.events.thread=nil end
  game.write=function() return true end
  if (game.dualScreen or false)~=not one then game:keypressed("f6") game:keyreleased("f6") end

  local server=require("tests.gen4.support.rankings").new()
  server.wait=3
  if not online then Link.transport=server.transport end

  local function shot(name)
    if not dir then return end
    game:draw()
    local both=g.newCanvas(256,game.dualScreen and 384 or 192,{dpiscale=1})
    g.push("all") g.reset() g.setCanvas(both)
    g.draw(game.canvas,0,0,0,.5,.5)
    if game.dualScreen then g.draw(game.bottom,0,192,0,.5,.5) end
    g.pop()
    local f=assert(io.open(dir.."/"..(one and "one_" or "two_")..name..".png","wb"))
    f:write(both:newImageData():encode("png"):getString())
    f:close()
  end

  local closed,app
  local function step(n) for _=1,n or 1 do if not closed then app:update(1/30) end end end
  local function till(test,what)
    local since=love.timer.getTime()
    repeat
      step()
      if test() then return true end
      if online then coroutine.yield() end
    until love.timer.getTime()-since>6
    check(false,what)
    shot("stuck")
    love.event.quit(1)
    while true do coroutine.yield() end
  end
  local function key(k,test,what)
    app:action(k)
    step(3)
    if test then till(test,what or k) end
  end
  local function tap(x,y,test,what)
    app:pointer(x,y)
    step(3)
    if test then till(test,what) end
  end
  local function row(i,test,what)
    local one=app.choices[i]
    tap(math.floor(one.x)+60,math.floor(one.y),test,what)
  end
  local function idle() return app.idle and app.choices end
  local function shown() return app.main.shown and app.sub.shown end
  local function notice() return app.main.notice or app.sub.notice end
  local function open(mode)
    closed=false
    app=App.open(game,function() closed=true end,mode)
    step(120)
    app:action("z")
    till(idle,"the menu")
  end
  local function leave()
    row(3,idle,"CANCEL")
    row(1)
    till(function() return closed end,"closed")
    check(true,"the screen closes")
  end

  local function ranking() if one then tap(150,40) else tap(128,40) end step(20) end
  local function team() if one then tap(150,88) else tap(128,96) end step(20) end
  local function bye() if one then tap(211,12) else tap(128,168) end till(idle,"the menu again") end

  open(4)
  step(10)
  shot("01_menu")
  row(1,nil)
  shot("02_waiting")
  till(function() return shown() and app.ranks end,"this week")
  step(20)
  shot("03_this_week")
  if not online then
    local sent=server.bodies[#server.bodies]
    check(sent.species==250 and sent.stats["29"]==12 and sent.name==nil,"the team and the counts go")
    key("down") key("down") key("down")
    step(4)
    check(app.ranks.at==3,"further down")
    shot("04_scrolled")
    team()
    check(app.ranks.kind==2 and app.ranks.at==0,"by favorite")
    shot("05_favorite")
    ranking()
    check(app.ranks.ranking==2 and app.ranks.kind==1,"a ranking without favorites is by type")
    shot("06_second")
    ranking() ranking()
    check(app.ranks.ranking==1,"round to the first")
  end
  bye()
  row(2,nil)
  if online then
    till(function() return notice() and notice():find("no ranking data",1,true) end,"no results yet")
    check(true,"no results yet")
    shot("07_no_results")
    key("z",idle,"the menu")
  else
    till(function() return shown() and app.ranks end,"last week")
    step(20)
    shot("07_last_week")
    key("down") step(4)
    shot("08_last_week_down")
    ranking()
    shot("09_same_place")
    bye()
    p.flags["2507"]=nil
    row(1,nil)
    till(function() return shown() and app.ranks end,"this week")
    check(#app.ranks.list==2,"no Frontier ranking before one was there")
    bye()
    server.answer.last={}
    row(2,nil)
    till(function() return notice() and notice():find("no ranking data",1,true) end,"no results")
    check(true,"a week without results")
    shot("10_no_results")
    key("z",idle,"the menu")
    server.away=true
    row(1,nil)
    till(function() return notice() and app.ranks==nil and not notice():find("wait",1,true) end,"no line")
    shot("11_no_line")
    key("z") key("z")
    till(function() return closed or idle() end,"out of it")
    server.away=false
  end
  if not closed then leave() end
  love.event.quit(failed and 1 or 0)
end
