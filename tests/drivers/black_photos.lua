-- Musical Photos at the Global Terminal in Black, from the counter's script. Run
-- in an isolated black-test-* identity with a shot folder. PHOTOS_URL=1 uses the
-- server of POKEPORT_SYNC_URL, else the one of the tests answers. PHOTOS_ONE=1
-- shows one screen.
return function(game)
  assert((os.getenv("POKEPORT_IDENTITY") or ""):match("^%a+%-test%-"),"black_photos must run in a test profile")
  local Link=require("src.core.game5.global.Link")
  local Stage=require("tests.gen5._black_photos")
  local dir,online,one=os.getenv("POKEPORT_SHOT_DIR"),os.getenv("PHOTOS_URL"),os.getenv("PHOTOS_ONE")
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
  for _,item in ipairs({465,578}) do require("src.core.game5.Inventory").add(p,item) end
  local server=require("tests.gen4.support.photos").new()
  server.wait=20
  if not online then
    Link.transport=server.transport
    for i,name in ipairs({"KAZ","RIN","MAX"}) do server.put("musicals",{photo=Stage.make(i)},name) end
  end
  require("src.core.game5.activities.MusicalRecords").state(p).photo=Stage.make(online and os.time()%1000 or 9)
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
  local s
  for _=1,8 do
    s=list("the counter")
    if s.rows[1]=="VIEW PHOTOS" then break end
    local wanted
    for _,row in ipairs(s.rows) do
      if row=="Yes" or row=="Musical Photos" or row=="View or upload" then wanted=row end
    end
    if not wanted then break end
    pick(wanted)
  end
  check(s.rows[1]=="VIEW PHOTOS","the counter opens the Musical Photos")
  if s.rows[1]~="VIEW PHOTOS" then print(table.concat(s.rows,", ")) over() end
  shot("02_menu")
  local function photo(name)
    local since=love.timer.getTime()
    repeat step() until game.mode=="services" and game.service and game.service.cast or love.timer.getTime()-since>6
    check(game.service and game.service.cast~=nil,name)
    step(10)
    shot(name:gsub(" ","_"))
    game:press("a")
  end
  pick("SEND PHOTO") photo("03 my photo")
  list("SEND") shot("04_send") pick("SEND")
  step(3) shot("05_sending")
  list("the menu")
  check(online or #server.posts.musicals==4 and server.posts.musicals[1].head.photo.cast[1].id==495,"my photo is there")
  pick("SEND PHOTO") photo("06 again") list("SEND") pick("SEND")
  list("the menu") check(said("can't be sent again"),"only once")
  pick("VIEW PHOTOS") pick("NEWEST") s=list("the newest") shot("07_newest")
  check(#s.rows>=1,"others have some")
  pick(online and "." or "RIN") photo("08 of someone")
  list("the newest") back()
  pick("POK") list("letters") shot("09_letters") pick("STU") pick("Snivy") list("with Snivy") shot("10_found")
  back() back() pick("QUIT")
  local since=love.timer.getTime()
  repeat
    if game.mode=="dialogue" then game:press("a") elseif game.mode=="services" or game.mode=="confirm" then game:press("b") end
    step()
  until not game.script or love.timer.getTime()-since>6
  check(not game.script,"the counter lets the player go")
  over()
end
