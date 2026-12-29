-- Battle Videos at the Global Terminal: sending, the newest, one by its number,
-- a search, saving and the top lists. Run in an isolated heartgold-test-* identity
-- with a shot folder. VIDEOS_URL=1 uses the server of POKEPORT_SYNC_URL, else the
-- one of the tests answers. VIDEOS_ONE=1 shows one screen.
return function(game)
  assert((os.getenv("POKEPORT_IDENTITY") or ""):match("^heartgold%-test%-"),
    "heartgold_videos must run in a heartgold-test-* profile")
  package.path=package.path..";./?.lua"
  local App=require("src.core.game4.recorder.App")
  local Link=require("src.core.game4.global.Link")
  local Profile=require("src.core.game4.Profile")
  local Recording=require("src.core.game4.battle.Recording")
  local Roster=require("src.core.game4.battle.Roster")
  local Save=require("src.core.game4.recorder.Save")
  local Video=require("tests.gen4.support.video")
  local dir,online=os.getenv("POKEPORT_SHOT_DIR"),os.getenv("VIDEOS_URL")
  local one=os.getenv("VIDEOS_ONE")
  local g,failed=love.graphics,false
  local function check(ok,what)
    print((ok and "PASS " or "FAIL ")..what)
    failed=failed or not ok
  end

  game.strict,game.title=true,nil
  local p=Profile.new(0,"Ethan") Profile.prepare(p)
  p.map,p.x,p.z,p.dir,p.starter,p.bag=413,8,8,"up",155,true
  p.party={{species=155,level=30}}
  p.flags["2507"]=true
  for i=1,493 do p.seen[tostring(i)]=true end
  p.favourite={species=250,form=0}
  Roster.prepare(game.cart,p)
  game.player=p
  game:place()
  game.fade,game.areaTimer=nil,0
  if game.events then game.events.thread=nil end
  game.write=function() return true end
  if game.audio then game.audio.fanfarePlaying=function() return false end end
  if (game.dualScreen or false)~=not one then game:keypressed("f6") game:keyreleased("f6") end

  local server=require("tests.gen4.support.videos").new(Recording.cast)
  server.wait=3
  local names={"KAZ","Lyra","RIN","Zoé","MAX","ANNA","TOM"}
  for i,name in ipairs(names) do
    local video=Video.fight(game.cart,i+3)
    video.type,video.streak=({[0]=15,16,17,15})[(i+3)%4],7*i
    if not online then server.put(video,name,{favourite={species=150+i,form=0}}) end
  end
  if not online then Link.transport=server.transport end
  local mine=Video.fight(game.cart,20+(online and os.time()%1000*4 or 0))
  mine.type,mine.streak=15,21
  Profile.get(p,"recorder").video=mine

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
  local function step(n) for _=1,n or 1 do
    if app and not closed then app:update(1/30) end
    if game.battle then game.battle:update(1/30) end
  end end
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
  local function idle() return app.idle and app.choices end
  local function key(k,test,what)
    app:action(k)
    step(3)
    if test then till(test,what or k) end
  end
  local function shown() return app.main.shown and app.sub.shown and not app.main.notice end
  local function notice() return (app.main.notice or app.sub.notice) end
  local function open(mode)
    closed=false
    app=App.open(game,function() closed=true end,mode)
    step(120)
    app:action("z")
    till(idle,"the menu")
  end

  open(2)
  shot("01_menu")
  key("down") key("z",idle,"SEND")
  shot("02_ask")
  app:action("z") step(20)
  shot("03_sending")
  till(function() return (notice() or ""):find("04-",1,true) end,"the number")
  shot("04_sent")
  local number=((notice() or ""):match("04%-%d+%-%d+") or ""):gsub("%-","")
  check(#number==12,"My Video has the number "..number)
  key("z",idle,"back in the menu")
  shot("05_back")

  key("z",idle,"VIEW BATTLE VIDEOS")
  shot("06_view")
  key("z",shown,"the newest 30")
  step(20)
  shot("07_list")
  for _=1,4 do key("down") end
  step(20)
  shot("08_list_down")
  key("z",shown,"details")
  step(10)
  shot("09_details")
  key("up") key("z",shown,"the profile")
  step(6)
  shot("10_profile")
  key("x",shown,"the details again")
  if not app.subject then key("down",shown) end
  if app.subject and app.shownProfile then key("up") key("z",shown,"closed") end
  while app.subject and app.at~=3 do key("down") end
  key("z",function() return app.sub.buttons and #app.sub.buttons==4 and app.main.notice end,"the places")
  step(20)
  shot("11_places")
  key("up") key("up") key("up") key("up") key("z",function() return (notice() or ""):find("ompleted") end,"saved")
  shot("12_saved")
  key("z",idle,"in the menu again")
  local kept
  for i=1,3 do kept=kept or Save.subject(p,i) end
  check(kept and Recording.check(game.cart,kept.video),"the video of "..tostring(kept and kept.name).." is in the save and plays")

  key("down") key("down") key("z",function() return app.pad end,"the number pad")
  step(20)
  shot("13_pad")
  local wanted=number
  for i=1,12 do
    local digit=tonumber(wanted:sub(i,i))
    app:pointer(32+48*(digit%5),80+48*math.floor(digit/5))
    step(4)
    if i==5 then shot("14_pad_half") end
  end
  shot("15_pad_full")
  app:pointer(176,168)
  till(shown,"found by its number")
  step(6)
  shot("16_found")
  check(app.subject and app.subject.number==number,"it is the one that was sent")
  while app.subject and app.at~=2 do key("down") end
  key("z")
  till(function() return game.battle and app.child and app.child.ready end,"it plays")
  step(60)
  shot("17_plays")
  app:action("escape")
  till(function() return not app.child end,"and stops")
  step(30)
  key("x",idle,"the menu once more")

  key("down") key("z",function() return app.main.panel==56 and app.sub.shown end,"the search")
  step(20)
  shot("18_search")
  key("z",function() return app.sub.panel==61 and app.sub.shown end,"places")
  shot("19_places")
  for _=1,6 do key("down") end
  shot("20_places_down")
  key("z",function() return app.sub.panel==59 and app.sub.shown end,"conditions")
  while app.at~=2 do key("down") end
  key("z",function() return app.sub.panel==60 and app.sub.shown end,"letters")
  shot("21_letters")
  key("down") key("z",function() return app.sub.panel==58 and app.sub.shown end,"a list of Pokemon")
  step(4)
  shot("22_species")
  key("x",function() return app.sub.panel==60 and app.sub.shown end,"letters again")
  key("x",function() return app.sub.panel==59 and app.sub.shown end,"conditions again")
  shot("23_conditions")
  while app.at~=3 do key("down") end
  key("z",function() return app.main.panel==4 and shown() or notice() and not app.main.cursor.seen end,"results")
  step(10)
  shot("24_results")
  if app.main.panel==4 then key("x",function() return app.main.panel==56 and app.sub.shown end,"conditions after the results") else key("z") end
  key("x",idle,"out of the search")
  key("x",idle,"up")
  key("x",idle,"leaving")
  shot("25_leave")
  key("z",function() return closed end,"closed")

  open(3)
  shot("26_top_menu")
  key("down") key("z",shown,"the top list of the Frontier")
  step(10)
  shot("27_top")
  key("x",idle,"top menu")
  love.event.quit(failed and 1 or 0)
end
