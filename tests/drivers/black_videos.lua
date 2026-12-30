-- Battle Videos at the Global Terminal in Black, from the counter's script. Run
-- in an isolated black-test-* identity with a shot folder. VIDEOS_URL=1 uses the
-- server of POKEPORT_SYNC_URL, else the one of the tests answers. VIDEOS_ONE=1
-- shows one screen.
return function(game)
  assert((os.getenv("POKEPORT_IDENTITY") or ""):match("^%a+%-test%-"),"black_videos must run in a test profile")
  local Link=require("src.core.game5.global.Link")
  local Stage=require("tests.gen5._black_videos")
  local dir,online,one=os.getenv("POKEPORT_SHOT_DIR"),os.getenv("VIDEOS_URL"),os.getenv("VIDEOS_ONE")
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
  p.party={game.battle:mon(495,20),game.battle:mon(16,20)}
  for id=1,649 do p.seen[tostring(id)]=true end
  game.player,game.continue=p,nil
  require("src.core.game5.Inventory").add(p,465)
  local server=require("tests.gen4.support.videos").new(Stage.cast,"05")
  server.wait=20
  if not online then
    Link.transport=server.transport
    for i,name in ipairs({"KAZ","RIN","Zoé","MAX","ANNA","TOM","LEA"}) do
      server.put(Stage.make(game,i,({67,69,71})[i%3+1],3*i,name),name)
    end
  end
  require("src.core.game5.activities.MusicalRecords").state(p).video=Stage.make(game,online and os.time()%100000 or 9,67,14)
  game:scene("field")
  game.audio.fanfarePlaying=function() return false end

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
  local function step(n) for _=1,n or 1 do game:step(1/60) end end
  -- Until a list or the number is up; every message goes by.
  local heard={}
  local function list(what)
    local since=love.timer.getTime()
    repeat
      if game.mode=="services" and not game.service.job then return game.service end
      if not game.script then return end
      if game.mode=="dialogue" or game.mode=="confirm" then
        heard[#heard+1]=table.concat(game.page," ")
        if #heard<200 and heard[#heard]:find("sent",1,true) then shot("sent") end
        game:press("a")
      end
      step()
      if online and game.service and game.service.job then coroutine.yield() end
    until love.timer.getTime()-since>6
    shot("stuck")
    check(false,what.." comes up")
    over()
  end
  local function pick(row)
    local s=list(row)
    if not s then check(false,"no list for "..row) over() end
    for i,text in ipairs(s.rows) do
      if text==row or row~="SEARCH" and text:find(row,1,true) then
        s.index=i
        game:press("a")
        return
      end
    end
    check(false,row.." is in "..table.concat(s.rows,", "))
    over()
  end
  local function back() list("a list") game:press("b") end
  local function said(words)
    for _,line in ipairs(heard) do if line:find(words,1,true) then return true end end
    return false
  end

  game:event(function() require("src.core.game5.script.Script").run(game,game.field:zone("zone:41"),10105,{script=10105,id=3}) end)
  local s=list("the counter")
  local at=0
  repeat
    at=at+1
    s=list("the counter")
    if s.rows[1]=="NEWEST 30" then break end
    local wanted
    for _,row in ipairs(s.rows) do
      if row=="Yes" or row=="Battle Videos" or row=="View or upload" then wanted=row end
    end
    if not wanted then break end
    pick(wanted)
    if at==3 then step() shot("01_wait") end
  until at>8
  check(s.rows[1]=="NEWEST 30","the counter opens the Battle Videos")
  if s.rows[1]~="NEWEST 30" then print(table.concat(s.rows,", ")) over() end
  shot("02_menu")
  pick("SEND")
  list("the menu")
  check(said("was sent"),"My Video is sent")
  local number
  for _,line in ipairs(heard) do
    local a,b,c=line:match("(05)%-(%d+)%-(%d+)")
    if a then number=a..b..c end
  end
  check(number and #number==12,"and has the number "..tostring(number))
  pick("NEWEST") list("the newest") shot("03_newest")
  pick("Hilbert") list("one of them") shot("04_one")
  pick("PROFILE") list("the profile") shot("05_profile")
  back() back() back()
  pick("BY NO") s=list("the number") step(3) shot("06_pad")
  for i=1,#number do
    local d=tonumber(number:sub(i,i))
    require("src.core.game5.menu.Services").tap(game,8+48*(d%5)+8,72+32*math.floor(d/5)+8)
  end
  step(3) shot("07_pad_full")
  game:press("a")
  list("the one with that number") shot("08_found")
  pick("SAVE") list("the places") shot("09_places")
  pick("EMPTY") list("the menu again")
  check(said("Save completed") and p.services.activities.others["1"].number==number,"it is saved")
  pick("SEARCH") list("the conditions") shot("10_search")
  pick("FACILITY") list("the trains") shot("11_trains") pick("Double")
  pick("MON") list("letters") shot("12_letters") back()
  shot("13_conditions")
  back()
  pick("NEWEST") pick("Hilbert") pick("VIEW BATTLE VIDEO")
  local since=love.timer.getTime()
  repeat step() until game.mode=="battle" or love.timer.getTime()-since>8
  step(300)
  check(game.mode=="battle","it plays")
  shot("14_plays")
  since=love.timer.getTime()
  repeat game:press("b") step() until game.mode~="battle" or love.timer.getTime()-since>5
  list("the list after the battle") step(60) shot("15_after")
  back() back() pick("QUIT")
  since=love.timer.getTime()
  repeat
    if game.mode=="dialogue" then game:press("a") elseif game.mode=="services" or game.mode=="confirm" then game:press("b") end
    step()
  until not game.script or love.timer.getTime()-since>6
  check(not game.script,"the counter lets the player go")
  shot("16_out")
  over()
end
