-- The Battle Subway's Wi-Fi Train: the attendant, the connection with its
-- number pad, a car, the stop after seven wins and the Performance Monitor.
-- Run in an isolated black-test-* identity with a shot folder. TRAIN_URL=1 uses
-- the server of POKEPORT_SYNC_URL, else the one of the tests answers.
-- TRAIN_ONE=1 shows one screen.
return function(game)
  assert((os.getenv("POKEPORT_IDENTITY") or ""):match("^black%-test%-"),"black_wifi_train must run in a black-test-* profile")
  local Cast=require("tests.gen5._black_rooms")
  local Desk=require("src.core.game5.activities.Desk")
  local Link=require("src.core.game5.global.Link")
  local Records=require("src.core.game5.activities.MusicalRecords")
  local WifiDesk=require("src.core.game5.activities.WifiDesk")
  local dir,online,one=os.getenv("POKEPORT_SHOT_DIR"),os.getenv("TRAIN_URL"),os.getenv("TRAIN_ONE")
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
  local p=require("src.core.game5.Profile").new()
  p.name,p.stage,p.starter,p.postgame="Hilbert",65,495,true
  p.map,p.x,p.y,p.dir="zone:73",12,16,"up"
  p.flags[0x960]=true
  p.party={}
  for i,id in ipairs({497,500,503,508}) do p.party[i]=game.battle:mon(id,60) end
  game.player,game.continue=p,nil
  local state=Records.state(p)
  require("src.core.game5.Lifecycle").write=function() return true end
  local server=require("tests.gen4.support.rooms").new()
  server.wait=20
  server.rooms=12
  server.trainers={Cast.trainer("KAZ",{lines={{bank=1,number=2,words={499}},{bank=2,number=0,words={1423}},{bank=3,number=2,words={499}}}}),
    Cast.trainer("MAY",{gender=1,look=9})}
  for i=1,14 do
    server.leaders[i]={name="Player"..i,gender=i%2,look=i,version="black",line={bank=2,number=13,words={499}}}
  end
  if not online then Link.transport=server.transport end
  game:scene("field")
  game.audio.fanfarePlaying=function() return false end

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
  local function step(n) for _=1,n or 1 do game:step(1/60) end end
  local heard={}
  -- Goes on until test answers; messages go by, questions get a yes.
  local function till(what,test)
    local since=love.timer.getTime()
    repeat
      local got=test()
      if got then return got end
      if game.mode=="dialogue" or game.mode=="confirm" then
        heard[#heard+1]=table.concat(game.page," ")
        game:press("a")
      end
      step()
      if online and game.service and game.service.job then coroutine.yield() end
    until love.timer.getTime()-since>12
    shot("stuck")
    check(false,what.." comes up")
    over()
  end
  local function said(words)
    for _,line in ipairs(heard) do if line:gsub("%s+"," "):find(words,1,true) then return true end end
    return false
  end
  local function list(what,row)
    return till(what,function()
      local s=game.mode=="services" and game.service
      return s and s.rows and (not row or table.concat(s.rows,"|"):find(row,1,true)) and s
    end)
  end
  local function pick(row)
    local s=list(row,row)
    for i,text in ipairs(s.rows) do if text:find(row,1,true) then s.index=i game:press("a") return end end
  end
  local function pad() return till("the number pad",function() return game.service and game.service.digits and game.service end) end
  local function keys(digits)
    pad()
    for d in digits:gmatch("%d") do game.service.at=d+1 game:press("a") step(2) end
  end

  game:event(function() Desk.interact(game,nil,73,{script=10333}) end)
  list("the menu","Board")
  shot("menu")
  pick("Board")
  for i=1,3 do
    local s=till("choice "..i,function()
      local now=game.service
      return now and now.title and now.title:find("Choose "..i,1,true) and now
    end)
    s.index=i
    game:press("a")
  end
  till("the wait",function() return game.service and game.service.job and game.service end)
  step(3)
  shot("wait")
  pad()
  shot("pad")
  keys("01")
  shot("pad_full")
  local fights,real=0,game.fight
  game.fight=function(self,kind,options)
    fights=fights+1
    if fights<7 then self.battle.turn=3 return "win" end
    return real(self,kind,options)
  end
  game:press("a")
  for car=1,6 do
    till("car "..car,function()
      if car==1 and game.mode=="dialogue" and p.map=="zone:75" and not (game.cover or game.reveal) and count<5 then step(30) shot("greeting") end
      return game.mode=="services" and game.service.rows and fights==car and game.service
    end)
    if car==1 then shot("between") end
    game.service.index=1
    game:press("a")
  end
  local b=till("the last battle",function() return game.mode=="battle" and game.battle.opponent and game.battle end)
  if not online then check(b.opponent.name=="KAZ","a player's team in the last car: "..tostring(b.opponent.name)) end
  local t=0
  till("the trainer",function() t=t+1 return t>150 end)
  shot("opponent")
  b:halt("win")
  till("the stop",function() return p.map=="zone:76" and state.stop end)
  till("the end of the script",function() return not game.script end)
  shot("stop")
  check(said("promoted to Rank 2"),"promoted")
  check(said("Your data has been sent"),"the results are sent")
  check(state.wifi.rank==2 and not state.wifi.result,"and the rank is kept")

  state.stop=nil
  p.map,p.x,p.y,p.dir="zone:73",12,16,"up"
  game:scene("field")
  heard={}
  game:event(function() Desk.interact(game,nil,73,{script=10333}) end)
  list("the menu","Earlier train")
  shot("menu_earlier")
  pick("Successive records")
  pad()
  shot("rank")
  keys("01")
  game:press("a")
  till("the train",function() return game.service and game.service.title:find("Train",1,true) and game.service.digits=="" end)
  keys("01")
  game:press("a")
  till("the end",function() return not game.script end)
  check(state.wifi.leaders~=nil,"the leaders are here")
  if state.wifi.leaders and #state.wifi.leaders.list>0 then
    game:event(function() WifiDesk.monitor(game,state.wifi.leaders) end)
    list("the monitor")
    shot("monitor")
    game:press("a")
    till("what one says",function() return game.mode=="dialogue" end)
    game:press("start")
    step(2)
    game:press("a")
    step(60)
    shot("quote")
  end
  over()
end
