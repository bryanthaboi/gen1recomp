-- Phases: safaritest safarilast safariwait safarisand safariobjects safaridays
-- The Safari Zone from a finished adventure: Baoba's two tests, visits that end
-- by RETIRE, by the door and with the last Ball, his calls after hours of play,
-- and the areas and objects of one's own. Ends in the Center beside it.
local Zone=require("src.core.game4.safari.Zone")
local ROOM,ZONE,TOWN,CENTER=173,357,174,534
local STAGE,SCENE=0x4057,0x40E3
local GEODUDE,SANDSHREW,BAOBA=74,27,24
local BALL,BAIT,RUN,MUD=1,2,3,4
local MEADOW,FOUNTAIN=1,10
local ways={[BALL]="up",[BAIT]="left",[RUN]="down",[MUD]="right"}

return function(game,P)
  local p,walk=P.player,P.walk
  local S=require("tests.drivers.heartgold_route.side")(game,P)
  local var,flag,told,hush=S.var,S.flag,S.told,S.hush
  local phases={}
  local function rest() walk(CENTER,8,13,"up") end
  -- The last one of a full party goes into the Box.
  local function room()
    if #p.party<6 then return end
    P.stow,P.storage=6,1
    walk(CENTER,11,13,"up")
    assert(#p.party==5,"Room for one more")
  end
  -- Plays the choices of a visit's battle in turn, the last one for as long as
  -- it takes. roll answers the dice of the battle.
  local function plan(list,roll)
    local at=0
    S.fight=function(b)
      at=at+1
      local want=list[math.min(at,#list)]
      b.random=function(n,m) if m then return math.random(n,m) end return roll(n) end
      if b.menu=="field" then P.tap("z") end
      if want~=BALL then P.tap("up") end
      P.tap(ways[want])
      assert(b.cursor==want,"Safari button "..want.." but "..tostring(b.cursor))
      P.tap("z")
    end
  end
  -- Any Ball holds, and nothing runs away. 1 of 100 would be a flight.
  local function kind(n) return n==65536 and 1 or n end
  local function wary(n) return n end
  local function enter()
    hush()
    local money=p.money
    walk(ROOM,4,6,"up")
    assert(p.map==ZONE and Zone.active(p) and Zone.balls(p)==30 and p.money==money-500,"Into the Safari Zone")
    told("135/2","135/4","135/5","135/6")
  end
  local function outside()
    assert(p.map==ROOM and not Zone.active(p) and Zone.balls(p)==0 and var(SCENE)==0,"Out at the gate")
  end
  local function retire()
    hush()
    P.openMenu(1)
    P.settle()
    told("427/3","135/9")
    outside()
  end
  -- The place and slot where a species lives now.
  local function lives(species)
    local hour=os.date("*t").hour
    local period=(hour<4 or hour>=20) and 2 or hour<10 and 0 or 1
    for _,i in ipairs({5,2,4,6,1,3}) do
      for slot,mon in ipairs(Zone.encounters(game.cart,p.safari,p.safari.sets[1][i],0,period,true)) do
        if mon.species==species then return i,slot end
      end
    end
  end
  local function graze(i)
    local x,z=32+(i-1)%3*32,32+math.floor((i-1)/3)*32
    S.graze(ZONE,x,z,x+31,z+31)
  end
  local function catch(species)
    local place,slot=lives(species)
    assert(place,"No "..species.." in these areas")
    graze(place)
    local n,balls=#p.party,Zone.balls(p)
    S.meet(slot,10)
    assert(#p.party==n+1 and p.party[n+1].species==species and p.party[n+1].ball==5,"Caught "..species)
    return balls-Zone.balls(p)
  end
  local function owned()
    local n=#p.party
    for _,box in pairs(p.box or {}) do n=n+(type(box)=="table" and 1 or 0) end
    return n
  end

  phases.safaritest={needs=function()
    assert(var(STAGE)==1 and p.contacts[tostring(BAOBA)],"Baoba has called")
  end,run=function()
    rest()
    room()
    P.trigger(ROOM,5,14)
    told("135/29","135/30")
    assert(var(STAGE)==2,"The first test")
    P.meet(ROOM,5)
    told("135/33")
    enter()
    -- Bait and mud first, and then a Ball that holds.
    plan({BAIT,MUD,BAIT,BALL},kind)
    assert(catch(GEODUDE)==1,"One Ball")
    -- A Ball that doesn't hold, and away.
    plan({BALL,RUN},wary)
    S.meet(1,10)
    assert(Zone.balls(p)==28 and p.map==ZONE,"Two Balls less")
    retire()
  end,after=function()
    outside()
    assert(p.party[#p.party].species==GEODUDE and var(STAGE)==2,"With Geodude")
  end}

  phases.safarilast={needs=phases.safaritest.after,run=function()
    P.meet(ROOM,5)
    told("135/32")
    assert(var(STAGE)==3 and p.safari.told,"Baoba thinks of something new")
    enter()
    -- Thirty Balls that don't hold.
    plan({BALL},wary)
    local n=owned()
    graze(5)
    hush()
    while Zone.active(p) do S.meet(1,10) end
    told("135/9")
    outside()
    assert(owned()==n,"Nothing caught")
    -- One holds with the last Ball, and the Pokémon comes along.
    enter()
    graze(5)
    plan({BALL},function(k) return k==65536 and Zone.balls(p)==0 and 1 or k end)
    hush()
    while Zone.active(p) do S.meet(1,10) end
    told("427/1","135/9")
    outside()
    assert(owned()==n+1,"Caught with the last Ball")
    rest()
  end,after=function()
    assert(var(STAGE)==3 and p.map==CENTER,"Waiting for the next test")
  end}
  -- What it shows is on the screen, and the keys go to it.
  local function screen(name) return game.menu and game.menu.safari and game.menu or error("No "..name.." screen") end
  local function wait(done,what)
    for _=1,600 do if done() then return end;P.tick() end
    error("Waited for "..what)
  end
  -- A key takes two frames to arrive.
  local function key(name) P.tap(name);for _=1,4 do P.tick() end end
  -- Puts an area into one of the six places with the machine, and swaps two.
  local function arrange(place,area,with)
    local step=0
    S.screen=function()
      local m=game.menu
      if not (m and m.safari and m.set) then return false end
      if step==0 then
        wait(function() return m.black==0 end,"the machine")
        for _=1,3 do P.tick() end
        while m.slot~=place-1 do key(m.slot%3<(place-1)%3 and "right" or m.slot%3>(place-1)%3 and "left" or "down") end
        key("z")
        wait(function() return m.menu end,"its menu")
        key("z")
        wait(function() return m.mode=="cards" and not m.moving end,"the areas")
        while m.page*6+m.cursor~=area do
          if m.page*6+m.cursor<area and m.cursor<3 and m.cursor%3==area%3 and math.floor(area/6)==m.page then key("down")
          else key("right") end
          wait(function() return not m.turning end,"the page")
          for _=1,4 do P.tick() end
        end
        key("z")
        for _=1,10 do P.tick() end
        if m.question then key("z") end
        wait(function() return m.mode=="places" and not m.moving end,"the places")
        assert(m.set[place].area==area,"Area "..area.." is in its place")
        step=1
      elseif step==1 and with then
        key("z")
        wait(function() return m.menu end,"its menu")
        key("down");key("z")
        wait(function() return m.mode=="move" end,"somewhere to put it")
        while m.cursor~=with-1 do
          key(m.cursor%3<(with-1)%3 and "right" or m.cursor%3>(with-1)%3 and "left" or "down")
        end
        key("z")
        wait(function() return m.mode=="places" and not m.swapping end,"the exchange")
        assert(m.set[with].area==area,"Area "..area.." has moved")
        step=2
      else key("x") end
      return true
    end
    hush()
    walk(ROOM,9,7,"up")
    S.screen=nil
    told("135/27","135/91")
    assert(p.map==ROOM,"Still at the machine")
  end
  local function period()
    local hour=os.date("*t").hour
    return (hour<4 or hour>=20) and 2 or hour<10 and 0 or 1
  end
  local function home(species)
    for area=0,11 do
      for _,mon in ipairs(Zone.encounters(game.cart,p.safari,{area=area,objects={}},0,period(),true)) do
        if mon.species==species then return area end
      end
    end
  end

  -- Three hours of play later he calls, wherever the player is, and also when
  -- the game was switched off in between.
  phases.safariwait={needs=phases.safarilast.after,run=function()
    walk(ROOM,9,7,"up")
    told("135/28")
    rest()
    local before=p.playtime
    P.idle(170)
    assert(p.playtime-before>10199 and var(STAGE)==3,"Nothing for not quite three hours")
  end,after=function() assert(var(STAGE)==3 and p.map==CENTER,"Still waiting") end}
  phases.safarisand={needs=phases.safariwait.after,run=function()
    room()
    walk(TOWN,88,296)
    P.idle(10)
    for _=1,12 do if var(STAGE)==3 then P.idle(10) end end
    assert(var(STAGE)==4,"Baoba has called about the next test")
    P.trigger(ROOM,5,14)
    told("135/34","135/35","135/36")
    assert(var(STAGE)==5,"The second test")
    -- Not one of the first areas may have a Sandshrew. The machine brings it.
    arrange(5,assert(home(SANDSHREW),"Sandshrew lives somewhere"),2)
    P.meet(ROOM,5)
    told("135/41")
    enter()
    plan({BALL},kind)
    catch(SANDSHREW)
    -- By the door, once by mistake.
    walk(ZONE,79,99)
    S.no["135/7"]=true
    hush()
    P.press("down")
    if p.map==ZONE and not S.heard("135/7") then P.press("down") end
    told("135/7")
    assert(p.map==ZONE and Zone.balls(p)==29,"In again")
    S.no["135/7"]=nil
    walk(ZONE,79,99)
    P.press("down")
    if p.map==ZONE then P.press("down") end
    told("135/7","135/8","135/9")
    outside()
    P.meet(ROOM,5)
    told("135/37","135/38","135/39")
    rest()
  end,after=function()
    assert(var(STAGE)==6 and p.map==CENTER,"Both tests are passed")
  end}

  -- Places the first object that fits and answers with its kind, or takes the
  -- one ahead away.
  local function place(dir,want)
    local chosen
    S.screen=function()
      local m=game.menu
      if not (m and m.safari and m.spots) then return false end
      if chosen then P.tick() return true end
      wait(function() return m.black==0 end,"the objects")
      for _=1,3 do P.tick() end
      local at
      for i,id in ipairs(m.list) do if id==want then at=i-1 end end
      assert(at,"Object "..want.." can be used")
      while m.page*6+m.at~=at do
        local row,col=math.floor(at%6/2),at%2
        if m.page<math.floor(at/6) then key("right")
        elseif m.page>math.floor(at/6) then key("left")
        elseif math.floor(m.at/2)~=row then key("down")
        else key(m.at%2<col and "right" or "left") end
        wait(function() return not m.turning end,"the page")
      end
      key("z")
      for _=1,6 do P.tick() end
      assert(not m.error,"Object "..want.." has room")
      assert(m.question,"Place it?")
      key("z")
      chosen=true
      return true
    end
    hush()
    assert(p.dir==dir,"Looking at free ground")
    P.tap("z");P.settle()
    S.screen=nil
    told("427/4","427/5")
  end
  local function objects(i) return #p.safari.sets[1][i].objects end
  -- To the nearest open ground with room for the widest, looking up at it.
  local plain={[0]=true,[33]=true,[164]=true}
  local function open(only)
    for z=94,36,-1 do for x=33,126 do
      local area,fits=Zone.index(x,z)+1,true
      for dz=-3,1 do for dx=-1,1 do
        fits=fits and plain[game.world:tile(ZONE,x+dx,z+dz) or -1] and Zone.index(x+dx,z+dz)+1==area
          and game.world:height(ZONE,x+dx,z+dz,0)==game.world:height(ZONE,x,z,0)
      end end
      if fits and (not only or area==only) and P.path(ZONE,x,z+1) then
        walk(ZONE,x,z+1)
        P.press("up")
        if P.at(ZONE,x,z+1) then P.press("up") end
        return area,x,z
      end
    end end
    error("No open ground")
  end
  -- How many objects of a kind an area needs after some days for something new
  -- to appear in its mornings.
  local samples={0,3,6,9}
  local function needs(area,kind,days)
    local state={levels={[tostring(area)]=days}}
    local list={}
    local function first(slot) return Zone.encounters(game.cart,state,{area=area,objects=list},0,0)[slot] end
    local before={}
    for slot=1,10 do before[slot]=first(slot).species end
    for n=1,30 do
      list[n]={id=samples[kind]}
      for slot=1,10 do if first(slot).species~=before[slot] then return n end end
    end
  end
  local function placed()
    local n=0
    for i=1,6 do n=n+objects(i) end
    return n
  end
  -- Three more hours, and what he says then. Mom may ring first, and the phone
  -- tries only every ten minutes.
  local function hours(message,level)
    hush()
    P.idle(180)
    for _=1,12 do if not S.heard(message) then P.idle(10) end end
    told(message)
    assert(p.safari.unlock==level,"Objects of group "..level)
  end
  phases.safariobjects={needs=phases.safarisand.after,run=function()
    walk(TOWN,88,296)
    hours("667/6",1)
    assert(var(STAGE)==7,"Objects can be placed")
    walk(ROOM,4,6,"up")
    assert(p.map==ROOM and S.heard("135/18"),"Baoba explains them first")
    S.no["135/45"]=true
    P.meet(ROOM,5)
    told("135/43","135/44","135/45","135/53")
    S.no["135/45"]=nil
    local row=0
    S.pick["135/45"]=function() row=row+1 return row end
    for i=47,52 do S.pick["135/"..i]=S.pick["135/45"] end
    P.meet(ROOM,5)
    told("135/45","135/47","135/48","135/49","135/50","135/51","135/52","135/53")
    enter()
    -- The Fountain belongs on the water.
    local list={}
    for _,id in ipairs(Zone.available(game.cart,p)) do
      if not Zone.object(game.cart,id).animated then list[#list+1]=id end
    end
    local area,x,z=open()
    place("up",list[1])
    assert(objects(area)==1,"One object")
    P.press("up")
    assert(P.at(ZONE,x,z),"It stands in the way")
    hush()
    P.talk("up")
    told("427/6","427/7")
    assert(objects(area)==0,"And is gone")
    for i=1,#list do place("up",list[i]);P.talk("up") end
    place("up",list[2])
    hush()
    retire()
    rest()
  end,after=function()
    assert(var(STAGE)==7 and placed()==1 and p.map==CENTER,"With an object of one's own")
  end}
  -- Days with an object laid out bring other Pokémon, about which he calls. The
  -- rest of the objects takes six more hours,

  phases.safaridays={needs=phases.safariobjects.after,run=function()
    walk(TOWN,88,296)
    hours("667/8",2)
    hours("667/8",3)
    hours("667/10",4)
    assert(#Zone.available(game.cart,p)==24,"Every object")
    P.idle(200)
    assert(p.safari.unlock==4,"And that is all")
    -- What is out there counts for more from day to day, until he calls about
    -- the Pokémon it brings.
    P.meet(ROOM,1)
    enter()
    local i=open()
    local area,kind,n=p.safari.sets[1][i].area,nil,nil
    for k=1,4 do
      local now,later=needs(area,k,0),needs(area,k,60)
      if later and (not now or later<now) and (not n or later<n) then kind,n=k,later end
    end
    place("up",samples[kind])
    for _=2,n do
      open(i)
      place("up",samples[kind])
    end
    retire()
    rest()
    hush()
    local days=0
    local function news()
      local call=P.called[#P.called]
      return call and call.contact==BAOBA and call.trigger==6
    end
    repeat
      days=days+1
      P.later(86400)
      P.idle(1)
    until news() or p.calls["6"] or days==80
    for _=1,12 do if not news() then P.idle(10) end end
    assert(news(),"Something new has come")
    assert(p.safari.levels[tostring(area)]>=days,"The days in the areas")
    print("HeartGold: new Safari Pokémon after "..days.." days, areas "..table.concat(p.phone.areas," "))
    -- A Fountain in the pond of the Meadow, from where the player surfs.
    local pond
    for i,set in ipairs(p.safari.sets[1]) do if set.area==MEADOW then pond=i end end
    if not pond then
      pond=objects(5)==0 and 5 or 4
      arrange(pond,MEADOW)
    end
    enter()
    local x0,z0,spot=32+(pond-1)%3*32,32+math.floor((pond-1)/3)*32,nil
    for z=z0+2,z0+30 do for x=x0,x0+30 do
      local fits=not spot
      for dz=-1,0 do for dx=0,3 do
        local k=game.world:tile(ZONE,x+dx,z+dz) or 0x8000
        fits=fits and k<0x8000 and k%256==16
      end end
      if fits then spot={x=x,z=z} end
    end end
    walk(ZONE,assert(spot,"A pond").x,spot.z)
    P.press("right")
    if p.x==spot.x then P.press("right") end
    assert(p.travel=="surf","On the water")
    local n=objects(pond)
    place("right",FOUNTAIN)
    assert(objects(pond)==n+1,"A Fountain on the water")
    retire()
    assert(not p.travel,"On foot at the gate")
    rest()
  end,after=function()
    assert(p.safari.unlock==4 and p.map==CENTER,"Everything can be used")
  end}
  return phases
end
