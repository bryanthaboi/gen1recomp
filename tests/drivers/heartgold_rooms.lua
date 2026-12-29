-- The Battle Tower's Wi-Fi Battle Rooms: the connection with its number pad,
-- the results board and the leaders. Run in an isolated heartgold-test-*
-- identity with a shot folder. ROOMS_URL=1 uses the server of
-- POKEPORT_SYNC_URL, else the one of the tests answers. ROOMS_ONE=1 shows one
-- screen.
return function(game)
  assert((os.getenv("POKEPORT_IDENTITY") or ""):match("^heartgold%-test%-"),
    "heartgold_rooms must run in a heartgold-test-* profile")
  package.path=package.path..";./?.lua"
  local Board=require("src.core.game4.frontier.Board")
  local Link=require("src.core.game4.global.Link")
  local Profile=require("src.core.game4.Profile")
  local Roster=require("src.core.game4.battle.Roster")
  local Save=require("src.core.game4.frontier.Save")
  local Server=require("tests.gen4.support.rooms")
  local Wifi=require("src.core.game4.frontier.Wifi")
  local WifiDesk=require("src.core.game4.frontier.WifiDesk")
  local dir,online,one=os.getenv("POKEPORT_SHOT_DIR"),os.getenv("ROOMS_URL"),os.getenv("ROOMS_ONE")
  local g,failed=love.graphics,false
  local function check(ok,what)
    print((ok and "PASS " or "FAIL ")..what)
    failed=failed or not ok
  end

  game.strict,game.title=true,nil
  local p=Profile.new(0,"Ethan") Profile.prepare(p)
  p.map,p.x,p.z,p.dir,p.starter,p.bag=265,19,6,"up",155,true
  p.party={}
  for i,row in ipairs({{157,126,53},{130,57,242},{65,94,247}}) do
    p.party[i]={species=row[1],level=60,moves={unpack(row,2)},pid=1000*i,ot="Ethan",otId=p.trainerId}
  end
  Roster.prepare(game.cart,p)
  game.player=p
  game:place()
  game.fade,game.areaTimer=nil,0
  if game.events then game.events.thread=nil end
  game.write=function() return true end
  if (game.dualScreen or false)~=not one then game:keypressed("f6") game:keyreleased("f6") end

  local server=Server.new()
  server.wait=4
  server.trainers={Server.trainer("KAZ"),Server.trainer("MAY",{gender=1,look=9})}
  for i=1,14 do server.leaders[i]={name="Player"..i,gender=i%2,look=i,version="heartgold",line={bank=1,number=4,words={1200}}} end
  if not online then Link.transport=server.transport end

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

  local page,result,closed
  local function step(n) for _=1,n or 1 do if not closed then page:update(1/30) end end end
  local function till(test,what)
    local since=love.timer.getTime()
    repeat
      step()
      if test() then return end
      if online then coroutine.yield() end
    until love.timer.getTime()-since>8
    check(false,what)
    shot("stuck")
    love.event.quit(1)
    while true do coroutine.yield() end
  end
  local function key(k) page:action(k) step(2) end
  local function tap(x,y) page:pointer(x,y) step(2) end
  local function open(kind)
    closed,result=false,nil
    page=WifiDesk.open(game,kind,function(value) closed,result=true,value end)
  end
  local function said(words)
    till(function() return page.words and page.words:gsub("%s+"," "):find(words,1,true) and page.shown>=#page.words end,words)
  end
  local function ready() till(function() return page.input and (page.dark or 0)==0 end,"the number pad") step(2) end
  local function gone(value,what)
    till(function() if page.arrow then page:action("z") end return closed end,what)
    check(result==value,what)
  end

  open(WifiDesk.ENTER)
  said("Enter Battle Room Number")
  ready()
  shot("prompt")
  if one then key("right") end
  shot("pad")
  key("right") key("down")
  shot("pad_moved")
  tap(174,81) step(1)
  shot("digit_lit")
  step(10)
  shot("digit")
  key("x") step(8)
  key("right")
  tap(220,175)
  till(function() return page.ask end,"cancel?")
  step(4)
  shot("cancel")
  key("x")
  till(function() return not page.ask end,"no")
  ready()
  if page.other then key("right") end
  tap(174,81) step(10)
  tap(128,175)
  said("Receiving data")
  shot("receiving")
  said("has been received")
  step(3)
  shot("received")
  page:action("z")
  said("disconnected")
  gone(0,"a room is there")
  local own=Wifi.of(p)
  check(own.room and own.room.room==3 and #own.room.trainers==7,"room 3 with seven trainers")
  if not online then check(own.room.trainers[7].name=="KAZ","the best of the players last") end
  check(Wifi.marked(p,1,3),"and marked for today")

  Wifi.record(game.cart,p,{0,1,2},8,{turns=20,fainted=1,damage=300})
  Save.setFlag(p,5,true)
  open(WifiDesk.SEND)
  said("has been sent")
  shot("sent")
  gone(0,"the result is sent")
  check(not Save.flag(p,5) and not own.result,"and doesn't wait any longer")

  open(WifiDesk.LEADERS)
  said("Enter the Rank")
  ready()
  if page.other then key("up") end
  key("z") step(8)
  if not online then tap(80,81) step(8) else tap(80,81) step(8) end
  shot("rank")
  tap(128,175)
  said("Enter the Battle Room")
  ready()
  if page.other then key("up") end
  tap(174,81) step(10)
  tap(128,175)
  gone(0,"the leaders are there")
  check(own.leaders and own.leaders.rank==1 and own.leaders.room==3,"of rank 1, room 3")

  if online then
    own.marks=nil
    open(WifiDesk.ENTER)
    ready()
    if page.other then key("up") end
    tap(174,81) step(10)
    tap(128,175)
    said("until the next update")
    check(true,"the server knows too that a room is open once a day")
  else
    server.away=true
    open(WifiDesk.LEADERS)
    ready()
    if page.other then key("up") end
    tap(80,81) step(8)
    tap(128,175)
    said("Unable to connect")
    shot("no_line")
    gone(1,"without a line it ends")
    server.away=false
  end

  closed=false
  Save.setStat(p,9,4) Save.setStat(p,8,16) own.rank=4
  page=Board.results(game,function() closed=true end)
  step(20)
  shot("results")
  key("z")
  till(function() return closed end,"results close")
  closed=false
  page=Board.leaders(game,function() closed=true end)
  step(20)
  shot("leaders")
  if one then page:action("select") shot("leader_info") end
  if not online then
    key("right") key("right") key("right") step(8)
    shot("leaders_second_page")
    tap(30,175) step(8)
    key("down") key("down")
    shot("leaders_moved")
  end
  key("x")
  till(function() return closed end,"leaders close")
  check(true,"both boards close")
  love.event.quit(failed and 1 or 0)
end
