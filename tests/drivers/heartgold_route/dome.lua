-- Phases: domefirst domespeed domepower domeskill domestamina domejump domeshop domejuice domerooms domefriend domesupreme
-- The Pokéathlon Dome from a finished adventure: Magnus at the gate, Whitney
-- with the jersey, the desk, and each of the five courses until the medal is
-- won. Every course is played with a finger on the touch screen, see
-- athlete.lua.
local DOME,HALL,ROOM,GATE,CENTER=280,281,284,102,185
local Save=require("src.core.game4.pokeathlon.Save")

return function(game,P)
  local p,walk=P.player,P.walk
  local S=require("tests.drivers.heartgold_route.side")(game,P)
  local A=require("tests.drivers.heartgold_route.athlete")(game,P)
  local flag,var,told,hush=S.flag,S.var,S.told,S.hush
  local phases={}

  phases.domefirst={needs=function() assert(var(0x40DB)==0 and var(0x40E2)==0,"Never in the Dome") end,run=function()
    hush()
    walk(DOME,42,40)
    told("137/0","137/6","137/2","137/3","137/4")
    assert(var(0x40DB)==1 and flag(0x982),"Magnus has gone in")
    walk(HALL,23,10)
    told("138/80","138/81","138/82","138/83","138/84")
    assert(var(0x40E2)==1,"The jersey")
    -- The desk explains itself, and lets a player go who changes his mind.
    S.screen,A.team,A.cancel=A.screen,{1,2,3},true
    S.rows={2,1,2,3,4,5,6,7,1,1}
    S.greet(0)
    S.rows=nil
    told("312/0","312/11","312/12","312/14","312/15","312/18","312/16","312/17","312/2","312/3","312/4","312/5","312/8","312/6")
    assert(p.map==HALL and not game.menu and Save.count(p,"joined")==0,"Nothing was played")
    S.screen,A.cancel=nil,nil
    -- The next room is for those with five medals.
    walk(ROOM,3,4)
    hush()
    S.greet(2)
    told("140/1")
    walk(HALL,23,12)
  end}

  -- One course from the desk to the points. desk is who stands there.
  local function play(row,desk)
    A.team=A.team or {1,2,3}
    local points,joined=Save.points(p),Save.count(p,"joined")
    walk(HALL,desk and 21 or 23,10)
    S.screen,S.rows=A.screen,{1,row}
    hush()
    S.greet(desk or 0)
    S.screen,S.rows=nil,nil
    assert(S.heard("312/4","312/5","312/8","312/6","312/19","312/46","312/20"),"The whole course")
    assert(Save.points(p)>points and Save.count(p,"joined")==joined+1,"Points for it")
    return Save.points(p)-points
  end
  -- Row in the desk's list and number of each course.
  local courses={speed={1,0},power={2,1},skill={3,2},stamina={4,3},jump={5,4}}
  for name,course in pairs(courses) do
    phases["dome"..name]={needs=function() assert(var(0x40E2)>0,"The jersey") end,run=function()
      local tries=0
      repeat
        tries=tries+1
        assert(tries<7,"No medal")
        local got,record=play(course[1]),Save.course(p,course[2])
        print("HeartGold: course "..name.." try "..tries,got,record and record.total)
      until record
      for _,i in ipairs(A.team) do assert(Save.hasMedal(p,p.party[i].species,course[2]),"A medal each") end
      walk(HALL,23,12)
    end}
  end

  local function key(name) P.tap(name);for _=1,4 do P.tick() end end
  local function tree(i) return (p.apricorns or {})[tostring(i)] or 0 end

  phases.domeshop={needs=function() assert(Save.points(p)>=1000,"Athlete Points") end,run=function()
    -- Buys the first thing and leaves.
    local bought
    S.screen=function()
      local m=game.menu
      if not (m and m.goods) then return false end
      if m.notice then bought=m.notice;key("z")
      elseif bought then key("x")
      else key("z") end
      return true
    end
    local points=Save.points(p)
    walk(HALL,36,10)
    S.rows={2,1}
    hush()
    S.greet(3)
    told("138/48","138/52","138/51")
    assert(bought and Save.points(p)<points and Save.bought(p,0),"A prize of the day")
    points,bought=Save.points(p),nil
    S.rows={2,1}
    S.greet(4)
    told("138/53","138/55","138/56","138/58","138/51")
    assert(bought and Save.points(p)<points,"A Data Card")
    -- What the card shows on the machine beside her.
    local windows=0
    S.screen=function()
      if game.dialog or game.list or not game.menu then return false end
      windows=windows+1
      for _=1,30 do P.tick() end
      key("x")
      return true
    end
    S.rows={1,2,3,4}
    walk(HALL,26,10,"up")
    told("138/92","138/93","138/98","138/99","138/93","138/101")
    assert(windows>=3,"The three pages of data")
    S.screen=nil
    -- The machine takes money or points.
    local water,cash=S.count(30),p.money
    points=Save.points(p)
    S.rows={1,1,4}
    walk(HALL,5,8,"up")
    told("138/85","138/86","138/87","138/86","138/91")
    assert(S.count(30)>water and p.money==cash-200,"Water for money")
    water=S.count(32)
    S.rows={2,3,4}
    walk(HALL,5,8,"up")
    assert(S.count(32)>water and Save.points(p)==points-100,"Lemonade for points")
    S.rows=nil
    walk(HALL,23,12)
  end}

  phases.domejuice={needs=function() assert(not flag(0x997),"No Apriblender") end,run=function()
    local Aprijuice=require("src.core.game4.Aprijuice")
    -- The shelf sends whoever has no Apriblender to Maximo.
    S.member=1
    S.screen=function()
      local m=game.pc
      if not m then return false end
      if m.party then P.card(m.party,1);key("z")
      elseif m.juice and m.slots then key("z") end
      for _=1,10 do P.tick() end
      return true
    end
    hush()
    walk(DOME,20,25,"up")
    told("137/39","137/26","137/27","137/28","137/29")
    assert(flag(0x997),"The Apriblender")
    local cash=p.money
    S.rows={2,1}
    walk(DOME,20,25,"up")
    told("137/33","137/40","137/38","137/34","137/35")
    assert(p.money<cash and Aprijuice.effect(p,1),"A glass from the shelf")
    -- Four Apricorns from the trees nearby. Each has one a day.
    local before=0
    for i=0,6 do before=before+tree(i) end
    for _,at in ipairs({{40,7},{41,4},{41,5},{41,6}}) do
      hush()
      P.meet(at[1],at[2])
      told("23/0","23/1","23/3","23/4")
    end
    hush()
    P.meet(41,6)
    told("23/2")
    local now=0
    for i=0,6 do now=now+tree(i) end
    assert(now==before+4,"Four Apricorns")
    -- Into the Apriblender by keys: along the columns, then down.
    local function box(done)
      P.openBag(468)
      for _=1,4 do if game.pc then break end;P.tap("z");for _=1,20 do P.tick() end end
      local m=assert(game.pc,"The Apricorn Box")
      for _=1,40 do P.tick() end
      for _=1,90 do if not m.message then break end;key("z");for _=1,20 do P.tick() end end
      done(m)
    end
    box(function(m)
      local put=0
      for i=0,6 do
        for _=1,math.min(tree(i),4-put) do
          for _=1,8 do if m.area==0 then break end;key("left") end
          for _=1,4 do if m.row==0 then break end;key("up") end
          for _=1,math.floor(i/2) do key("down") end
          if i%2==1 then key("right") end
          assert(m.area==i%2 and m.row==math.floor(i/2),"On Apricorn "..i)
          key("z")
          for _=1,60 do P.tick() end
          key("z")
          for _=1,120 do P.tick() end
          put=put+1
        end
      end
      assert(#Aprijuice.state(p).queue==4,"Four in the Apriblender")
      key("x")
      for _=1,30 do P.tick() end
    end)
    P.closeMenu()
    walk(GATE,10,11)
    walk(DOME,27,40)
    for _=1,3 do if Aprijuice.state(p).servings>0 then break end;walk(DOME,42,30);walk(DOME,27,40) end
    assert(Aprijuice.state(p).servings==3,"Three glasses after 100 steps")
    box(function(m)
      for _=1,8 do if m.area==2 then break end;key("right") end
      key("z")
      key("z")
      for _=1,60 do P.tick() end
      m=game.pc
      assert(m.party,"Who drinks it")
      P.card(m.party,1)
      key("z")
      for _=1,60 do P.tick() end
      for _=1,60 do
        if game.pc and game.pc.party then break end
        key("z")
        for _=1,20 do P.tick() end
        if Aprijuice.state(p).servings==2 then break end
      end
      assert(Aprijuice.state(p).servings==2,"A glass is gone")
      for _=1,20 do if not game.pc then break end;key("x");for _=1,30 do P.tick() end end
    end)
    P.closeMenu()
    S.screen,S.member,S.rows=nil,nil,nil
    walk(HALL,23,12)
  end}

  phases.domerooms={needs=function() assert(flag(0xEF) and flag(0xF0),"Medals of all five courses") end,run=function()
    for event=0,9 do print("HeartGold: event "..event,Save.record(p,event)) end
    S.screen=function()
      if game.dialog or game.list or not (game.menu and game.menu.flow) then return false end
      for _=1,30 do P.tick() end
      key("right")
      for _=1,30 do P.tick() end
      key("x")
      return true
    end
    hush()
    walk(ROOM,8,10)
    S.greet(2)
    told("140/2")
    walk(285,4,8)
    S.greet(1)
    told("141/2")
    walk(286,7,7)
    S.greet(0)
    told(flag(0xF1) and "142/2" or "142/1")
    walk(HALL,23,12)
  end}

  phases.domefriend={needs=function() assert(flag(0xEF) and flag(0xF0),"Medals of all five courses") end,run=function()
    -- Every event has a goal of its own. The courses are played again for
    -- those that were missed.
    local Data=require("src.core.game4.pokeathlon.Data")
    local function missed()
      for event=0,9 do
        local record=Save.record(p,event)
        if not Save.beats(event,Data.target(game.cart,event),record) then return event end
      end
    end
    local tries=0
    while not flag(0xF1) do
      local event=assert(missed(),"All goals reached, but no way to the last room")
      tries=tries+1
      assert(tries<20,"Never reached the goal of event "..event)
      for _,course in pairs(courses) do
        if not course.events then course.events=Data.course(game.cart,course[2]) end
      end
      local row
      for _,name in ipairs({"skill","speed","power","stamina","jump"}) do
        for _,one in ipairs(courses[name].events) do if one==event then row=row or courses[name][1] end end
      end
      A.load=({7,5,8,6})[(tries-1)%4+1]
      play(row)
      print("HeartGold: goal of event "..event,Save.record(p,event),"try "..tries)
    end
    if S.heard("312/25") then assert(var(0x40E2)==4) end
    -- The guards only make way once their room is entered.
    walk(ROOM,8,10);walk(285,4,8);walk(286,7,7)
    hush()
    P.trigger(287,7,14)
    P.settle()
    told("143/0","143/1","143/2","143/3","143/4","143/5")
    assert(var(0x40D3)==1,"Magnus is there")
    walk(HALL,23,12)
  end}

  phases.domesupreme={needs=function() assert(var(0x40D3)==1,"The last room") end,run=function()
    if not p.nationalDex then return print("HeartGold: no National Pokédex, so no Supreme Cup") end
    local tries=0
    local won=Save.count(p,"first")
    repeat
      tries=tries+1
      assert(tries<8,"The Supreme Cup is too hard")
      print("HeartGold: Supreme Cup try "..tries,play(1,10))
    until Save.count(p,"first")>won
    walk(HALL,23,12)
  end}

  for name,phase in pairs(phases) do
    phase.after=phase.after or function() assert(not game.menu and p.map==HALL,name.." is over") end
  end
  return phases
end
