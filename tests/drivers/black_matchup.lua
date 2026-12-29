-- Random Matchup against a second game that plays along unseen. Both talk to
-- the server of POKEPORT_SYNC_URL. MATCHUP_ONE=1 shows one screen,
-- MATCHUP_KIND is the rule, 15 to 18.
return function(game)
  assert((os.getenv("POKEPORT_IDENTITY") or ""):match("^%a+%-test%-"),"black_matchup must run in a test profile")
  assert((os.getenv("POKEPORT_SYNC_URL") or ""):match("^http://127%.0%.0%.1"),"black_matchup needs a server on this computer")
  local Cast=require("tests.gen5._black_matchup")
  local Matchup=require("src.core.game5.global.Matchup")
  local dir,one,kind=os.getenv("POKEPORT_SHOT_DIR"),os.getenv("MATCHUP_ONE"),tonumber(os.getenv("MATCHUP_KIND") or 15)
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
  p.party={}
  for i,id in ipairs({497,500,503,508,530,553}) do p.party[i]=game.battle:mon(id,40+i*5) end
  p.party[1].nickname="ROCKY"
  game.player,game.continue=p,nil
  require("src.core.game5.Lifecycle").write=function() return true end
  game:scene("field")
  game.audio.fanfarePlaying=function() return false end

  local other=Cast.game(game.cart,"KAZ",{495,498,501,504,506,509},function(_,what,b)
    if what=="ask" then return false end
    return what=="party" and math.random(b.count) or 1
  end)
  -- One process sends one request at a time, so the other game has its own way out.
  local Link=require("src.core.game5.global.Link")
  local terminal,own,sent=Link.terminal,{},0
  local place=love.filesystem.getSaveDirectory().."/matchup-"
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
    if who==other then out.transport=own end
    return out
  end
  local n=0
  other.pick=function(_,s) n=n%#s.rows+1 return s.plain and #s.rows==3 and 2 or n end
  local thread=coroutine.create(function() Matchup.open(other,kind,false) end)
  local meeting=false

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
  local heard,seen,turns={},{},0
  local function once(name) if not seen[name] then seen[name]=true shot(name) end end
  game:event(function() Matchup.open(game,kind,false) end)
  local since=love.timer.getTime()
  while game.script and love.timer.getTime()-since<100 do
    if meeting and coroutine.status(thread)~="dead" then
      local ok,why=coroutine.resume(thread)
      if not ok then check(false,"the other game: "..debug.traceback(thread,why)) over() end
    end
    local s=game.mode=="services" and game.service
    if game.mode=="dialogue" or game.mode=="confirm" then
      local line=table.concat(game.page," "):gsub("%s+"," ")
      heard[#heard+1]=line
      if line:find("continue battling",1,true) then once("again") game:press("b") else game:press("a") end
    elseif s and s.job then
      for _=1,3 do game:step(1/60) end
      if s.line:find("Searching",1,true) then once("search") meeting=true else once("wait") end
    elseif s and s.till then
      game:step(1/60)
      local first=not seen.rival
      once(first and "rival" or "choose_"..s.taken+1)
      if not first then s.index=s.taken+1 end
      game:press("a")
    elseif s then
      game:step(1/60)
      if #s.rows==3 then once("modes") s.index=2 else once(seen.again and "record_after" or seen.result and "record_after" or "record") end
      game:press("a")
    elseif game.mode=="battle" and game.battle.duel then
      local b=game.battle
      seen.result=true
      if b.turn>turns and b.mode=="commands" then turns=b.turn once("turn_"..math.min(turns,2)) end
      if b.mode=="wait" then once("waiting_for_the_other") end
      if b.mode=="commands" or b.mode=="moves" or b.mode=="target" or b.mode=="party" or b.mode=="ask" then game:press("a") end
      if b.mode=="message" then once("names") game:press("a") end
    end
    game:step(1/60)
    coroutine.yield()
  end
  check(not game.script,"the counter comes to an end, in "..tostring(game.mode))
  if game.script then shot("stuck") print(game.battle.mode,game.battle.turn,heard[#heard]) end
  local all=table.concat(heard,"|")
  if not seen.result then print(all) end
  check(all:find("An opponent has been found!",1,true)~=nil,"an opponent is found")
  check(seen.result==true,"and there is a battle")
  check(seen.record_after==true,"the record comes up again")
  check(p.party[1].nickname=="ROCKY" and p.party[6].level==70,"the party is as before")
  check(other.fought~=nil and other.fought.name=="Hilbert","the other game met this one")
  over()
end
