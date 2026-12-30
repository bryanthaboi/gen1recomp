-- A Musical with a friend who plays along unseen. Both talk to the server of
-- POKEPORT_SYNC_URL. SHOW_ONE=1 shows one screen, and SHOW_ROLE=join lets the
-- friend lead.
return function(game)
  assert((os.getenv("POKEPORT_IDENTITY") or ""):match("^%a+%-test%-"),"black_musical_friends must run in a test profile")
  assert((os.getenv("POKEPORT_SYNC_URL") or ""):match("^http://127%.0%.0%.1"),"black_musical_friends needs a server on this computer")
  local Cast=require("tests.gen5._black_matchup")
  local Friends=require("src.online.global.Friends")
  local Link=require("src.core.game5.global.Link")
  local Musical=require("src.core.game5.activities.Musical")
  local Shows=require("src.online.global.Shows")
  local State=require("src.online.global.State")
  local dir,one,joins=os.getenv("POKEPORT_SHOT_DIR"),os.getenv("SHOW_ONE"),os.getenv("SHOW_ROLE")=="join"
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
  p.map,p.x,p.y,p.dir="zone:77",14,12,"up"
  p.vars[0x4089],p.vars[0x40b3]=2,1
  p.party={}
  for i,id in ipairs({495,504,508}) do p.party[i]=game.battle:mon(id,20+i) end
  p.party[1].nickname="LEAFY"
  game.player,game.continue=p,nil
  require("src.core.game5.Lifecycle").write=function() return true end
  game:scene("field")
  game.audio.fanfarePlaying=function() return false end

  local other=Cast.game(game.cart,"KAZ",{525,532},function() return 1 end)
  other.player.gender="girl"
  local terminal,own,sent=Link.terminal,{},0
  local place=love.filesystem.getSaveDirectory().."/show-"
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
  local friends=Friends.new(Link.terminal(other),5,other)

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
      if game.company then game.company:beat() end
      coroutine.yield()
    end
  end
  local function till(what,test,seconds,keep)
    local since,last=love.timer.getTime(),0
    repeat
      run()
      last=last+1
      if not keep and last%20==0 and not test() and (game.mode=="talk" or game.mode=="message" or game.page) then game:press("a") end
    until test() or love.timer.getTime()-since>(seconds or 25)
    if not test() then
      check(false,what..": "..tostring(game.mode).." "..tostring(game.page and game.page.text or game.message))
      shot("stuck") over()
    end
    run(8)
  end
  local function service(test) return function() return game.service and test(game.service) end end
  local function rows(n) return service(function(s) return type(s.rows)=="table" and #s.rows==n end) end
  local Dressing=require("src.core.game5.activities.Dressing")

  -- ------- they know each other
  plays(function()
    assert(friends:list())
    local mine=Friends.new(Link.terminal(game),5,game)
    local list=Link.job(function() assert(mine:list()) assert(mine:add(State.of(other.player).friends.code)) end)
    while not list() do coroutine.yield() end
    assert(friends:add(State.of(p).friends.code))
  end)
  till("they are friends",function() return coroutine.status(thread)=="dead" end,25,true)
  local known={State.of(other.player).friends.list[1].pair}

  local ended,mon
  local shows=Shows.new(friends.terminal,5,other)
  local function follow(group)
    while group.stage=="open" do group=shows:wait(group.group,group.rev) or group coroutine.yield() end
    mon=group.members[2-group.seat]
    group=assert(shows:dress(group.group,{{7,28,900},{8,63,0},{0,48,0}}))
    while group.stage=="dress" do group=shows:wait(group.group,group.rev) or group coroutine.yield() end
    while not (game.musical and game.musical.tick>game.musical.timeline.openTick+100) do coroutine.yield() end
    local first={game.musical.tick,7}
    assert(shows:play(group.group,0,{first})~=nil)
    while not (game.musical and game.musical.tick>first[1]+400) do coroutine.yield() end
    group=shows:play(group.group,0,{first,{first[1]+400,8}},true) or group
    while group.stage=="play" do group=shows:wait(group.group,group.rev) or group coroutine.yield() end
    ended=group
  end
  plays(function()
    if joins then
      local group=assert(shows:lead(known,{id=495,gender=1},2,900))
      while #group.members<2 do group=shows:wait(group.group,group.rev) or group coroutine.yield() end
      follow(assert(shows:start(group.group)))
    else
      local found
      repeat found=shows:find(known) coroutine.yield() until found and found[1]
      follow(assert(shows:join(found[1].group,known,{id=495,gender=1})))
    end
  end)

  -- ------- the counter
  local done
  game:event(function() Musical.together(game) done=true end)
  till("the question",rows(3)) run(90) shot("welcome")
  game:press("a")
  till("the Pokémon",service(function(s) return s.banned end)) shot("member")
  game:press("a") run(20) game:press("a")
  till("the role",function() return rows(3)() and game.service.rows[1]~="Yes" end) run(90) shot("role")
  if joins then
    run(90) game:press("down") run(4) game:press("a")
    till("the group",service(function(s) return s.pick and s.ready() end)) shot("groups")
    game:press("a")
  else
    game:press("a")
    till("the shows",rows(5)) run(90) shot("shows")
    run(90) game:press("down") run(4) game:press("a")
    till("the friend comes",service(function(s) return s.ready and s.ready() end)) shot("group")
    game:press("a")
  end
  till("the Prop Case",service(function(s) return s.screen==Dressing end),40) shot("dressing")
  local dressed=game.service.outfit
  local case=game.service
  run(120)
  for _=1,8 do game:press("a") run(20) game:press("a") run(60) game:press("right") run(40) end
  shot("dressed")
  game:press("b")
  till("the mirror",function() return case.mode=="check" end)
  run(60) game:press("right") run(4) for _=1,4 do game:press("up") run(2) end shot("mirror")
  game:press("a")
  till("the show",function() return game.musical end,40)
  local stage=game.musical
  check(stage.title==Musical.title(game,2),"it is the show the leader picked: "..stage.title)
  local names={}
  for i=0,3 do names[i+1]=(stage.trainers[i] or "me").." "..stage.names[i] end
  check(table.concat(names,","):find("KAZ",1,true)~=nil,"the friend is on the stage: "..table.concat(names,", "))
  local kaz
  for i=0,3 do if stage.trainers[i]=="KAZ" then kaz=stage.actors[i] end end
  check(kaz.props[7] and kaz.props[7].id==28 and kaz.props[7].tip and not kaz.props[8].tip,"with their Props as they hung them")
  while game.musical and stage.tick<stage.timeline.openTick+150 do run() end shot("show")
  game.musicalTap={x=32,y=160} run(30) shot("appeal")
  while game.musical and stage.tick<stage.timeline.openTick+900 do run() end shot("later")
  check(kaz.props[7].spent,"the friend's Appeal is seen")
  while game.musical and stage.tick<stage.timeline.closeTick-100 do run() end
  if dressed.placed[15] then game.musicalTap={x=224,y=160} run(30) end
  till("the photo",service(function(s) return s.cast end),60) shot("photo")
  local state=require("src.core.game5.activities.MusicalRecords").state(p)
  till("the friend's game",function() return ended end,25,true)
  local tilted
  for _,one in ipairs(ended.members[2-ended.seat].outfit) do tilted=tilted or one[3]~=0 end
  check(tilted,"it has the angle of this one's Prop")
  check(ended.stage=="done","the friend's game knows that it is over")
  check(#ended.members[2-ended.seat].appeals==#stage.made,"and how often this one appealed: "..#stage.made)
  local Records=require("src.core.game5.activities.MusicalRecords")
  check(state.stagings==1 and state.score,"the show counts: "..tostring(state.score))
  game:press("a")
  for _=1,20000 do
    if done then break end
    run()
    if game.mode~="field" and _%20==0 then game:press("a") end
    if _==600 then shot("results") end
  end
  check(done and not game.company and p.map=="zone:77","the player is back in the lobby")
  check(p.flags[0x147] and not Records.owns(state,67),"the owner has heard of it")
  local talked
  game:event(function()
    assert(require("src.core.game5.script.Script").run(game,game.field:zone("zone:77"),1))
    talked=true
  end)
  for i=1,6000 do
    if talked then break end
    run()
    if game.mode~="field" and i%20==0 then game:press("a") end
  end
  check(talked and Records.owns(state,67),"and gives a Prop for it")
  over()
end
