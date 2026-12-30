-- The Battle Competition against a second game that plays along unseen. Both
-- talk to the server of POKEPORT_SYNC_URL, where a competition must be open.
-- COMPETITION_ONE=1 shows one screen.
return function(game)
  assert((os.getenv("POKEPORT_IDENTITY") or ""):match("^%a+%-test%-"),"black_competition must run in a test profile")
  assert((os.getenv("POKEPORT_SYNC_URL") or ""):match("^http://127%.0%.0%.1"),"black_competition needs a server on this computer")
  local Cast=require("tests.gen5._black_matchup")
  local Competition=require("src.core.game5.global.Competition")
  local dir,one=os.getenv("POKEPORT_SHOT_DIR"),os.getenv("COMPETITION_ONE")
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
  p.battleBox={mons={}}
  for i=1,6 do p.battleBox.mons[i]=table.remove(p.party) end
  p.party={game.battle:mon(504,9)}
  while game.background~="title" and game.background~="titlesave" and not game.battle do coroutine.yield() end
  game.script,game.motion=nil,nil
  game.player,game.continue,game.hasFile,game.refused=p,p,true,nil
  local Persistence=require("src.core.game5.Persistence")
  local saved,why=Persistence.write(game)
  check(saved,"the test save, "..tostring(why))
  p=assert(Persistence.read(game))
  local before=require("src.core.SaveSerializer").encode({p.map,p.x,p.y,p.dir,p.playtime,p.party,p.money,p.flags,p.vars})
  game.player,game.continue=p,p
  game.weather={map=p.map,id=2}
  game:scene("titlesave")
  game.cursor=1
  game.audio.fanfarePlaying=function() return false end

  local other=Cast.game(game.cart,"KAZ",{495,498,501,504,506,509},function(_,what,b)
    if what=="ask" then return not b:find("ontinue",1,true) end
    return what=="party" and math.random(b.count) or 1
  end)
  -- One process sends one request at a time, so the other game has its own way out.
  local Link=require("src.core.game5.global.Link")
  local terminal,own,sent=Link.terminal,{},0
  local write=Link.write
  Link.write=function(who) return who==other or write(who) end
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
  local Scenes=require("src.core.game5.Scenes")
  local cover,reveal=Scenes.cover,Scenes.reveal
  Scenes.cover=function(who,...) if who~=other then return cover(who,...) end end
  Scenes.reveal=function(who,...) if who~=other then return reveal(who,...) end end
  function other:scene(to) self.background=to end
  other.version,other.continue=game.version,other.player
  other.font.width=function(_,text) return #text*6 end
  other.player.battleBox={mons=other.player.party}
  local function text(bank,id) return (game.text:get(bank,id):gsub("{.-}",""):gsub("%s*\n%s*"," ")) end
  local visit,participate,fight,back,info,own=text(4,2),text(4,7),text(210,75),text(4,6),text(4,5),text(4,4)
  local function follow(plan)
    local n=0
    return function(_,s)
      if not s.plain then n=n%#s.rows+1 return n end
      for i,row in ipairs(s.rows) do if row==plan[1] then table.remove(plan,1) return i end end
    end
  end
  other.pick=follow({visit,participate,visit,fight})
  local thread=coroutine.create(function() Competition.run(other) end)
  local meeting=true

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
  once("menu")
  for _=1,3 do game:press("down") game:step(1/60) end
  once("menu_row")
  check(game.cursor==4,"the fourth row")
  game:press("a")
  local plan=follow({visit,participate,own,info,visit,fight,own,back})
  local since=love.timer.getTime()
  while game.script and love.timer.getTime()-since<140 do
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
      once("list_"..tostring(s.rows[1]):gsub("%W","")..(seen.result and "_after" or ""))
      local at=plan(nil,{plain=true,rows=s.rows})
      s.index=at or s.index
      game:press(at and "a" or "b")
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
  check(all:find("Your opponent has been found!",1,true)~=nil,"an opponent is found")
  check(seen.result==true,"and there is a battle")
  check(p.battleBox.locked==true and #p.battleBox.mons==6 and #p.party==1,"the Battle Box stays closed, the party is as before")
  check(game.background=="title","and it returns to the title")
  check(game.battle.weather==nil and game.battle.fieldWeather==nil,"the weather at the save doesn't matter")
  local kept=Persistence.read(game)
  check(kept.battleBox.locked==true,"the save knows that the Battle Box is closed")
  local State=require("src.online.global.State")
  check(State.of(kept).player~=nil and State.of(kept).player==State.of(p).player,"and who entered")
  check(require("src.core.SaveSerializer").encode({kept.map,kept.x,kept.y,kept.dir,kept.playtime,kept.party,kept.money,kept.flags,kept.vars})==before,
    "and nothing else has changed")
  check(other.fought~=nil and other.fought.name=="Hilbert","the other game met this one")
  over()
end
