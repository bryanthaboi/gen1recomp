-- Phases: alphpanels alphletters alphrope alphrooms alphend
-- The Ruins of Alph from a finished adventure. The four stone panels are put
-- together with keys and with a finger on the touch screen, and each leads
-- into the hall under the ruins.
local CENTER,B1F,HALL,LAB,OUTSIDE=185,153,315,321,113
local LEVEL,PANELS,STRENGTH=0x403E,0x40EC,423
local BALL,ROPE,STONE=4,78,84
local Panel=require("src.core.game4.AlphPuzzle")
-- Map, what the hall is entered at, and the var of its hole.
local chambers={[0]={312,25,6,0x40DD},{314,25,42,0x40DE},{316,5,42,0x40DF},{318,5,24,0x40E0}}

return function(game,P)
  local p,walk=P.player,P.walk
  local S=require("tests.drivers.heartgold_route.side")(game,P)
  local A=require("tests.drivers.heartgold_route.athlete")(game,P)
  local flag,var,count,told,hush=S.flag,S.var,S.count,S.told,S.hush
  local phases={}
  local function key(name) P.tap(name);for _=1,3 do P.tick() end end

  -- The Omanyte chamber lies behind a boulder of Union Cave.
  local function cave()
    P.equip(STRENGTH)
    walk(B1F,7,13)
    P.talk("left")
    assert(flag(2402),"Strength is in use")
    P.keys("WWNW")
    assert(P.at(B1F,5,12),"Past the boulder")
  end

  -- A screen of a stone panel: every tile goes to its square and is turned
  -- until it stands upright. touch says how.
  local function solve(m,touch)
    local function corner(x,y) return (x==0 or x==5) and (y==0 or y==5) end
    local function on(x,y) for i,t in ipairs(m.tiles) do if t.x==x and t.y==y then return i,t end end end
    -- With keys the cursor goes round the corners.
    local function go(x,y)
      for _=1,30 do
        local c=m.cursor
        if c.x==x and c.y==y then return end
        local dx,dy=x>c.x and 1 or x<c.x and -1 or 0,y>c.y and 1 or y<c.y and -1 or 0
        if dx~=0 and not corner(c.x+dx,c.y) then key(dx>0 and "right" or "left")
        else key(dy>0 and "down" or "up") end
      end
      error("The cursor never came to "..x.."/"..y)
    end
    local function place(x,y) return x*32+48,y*32+16 end
    local function carry(t,x,y)
      if touch then
        A.finger(place(t.x,t.y))
        for _=1,12 do P.tick() end
        A.finger(place(x,y))
        for _=1,4 do P.tick() end
        A.finger()
        for _=1,6 do P.tick() end
      else go(t.x,t.y);key("z");go(x,y);key("z") end
      assert(t.x==x and t.y==y,"The tile lies there")
    end
    local function turn(t)
      if touch then
        A.finger(place(t.x,t.y));P.tick();P.tick();A.finger()
      else go(t.x,t.y);key("z");key("z") end
      for _=1,24 do P.tick() end
    end
    for _=1,20 do P.tick() end
    if not game.dualScreen then key("z") end
    if not touch then key("z") end
    for i,t in ipairs(m.tiles) do
      local x,y=(i-1)%4+1,math.floor((i-1)/4)+1
      local other,there=on(x,y)
      if other and other~=i then
        assert(not there.stuck,"A stuck tile in the way")
        for z=0,5 do for a=0,5 do
          if there and not corner(a,z) and not on(a,z) and (a==0 or a==5 or z==0 or z==5) then carry(there,a,z);there=nil end
        end end
      end
      if t.x~=x or t.y~=y then carry(t,x,y) end
      for _=1,4 do if t.turns==0 then break end;turn(t) end
      assert(t.turns==0,"Tile "..i.." is upright")
    end
    A.finger()
    for _=1,200 do if game.menu~=m then break end;P.tick() end
    assert(game.menu~=m,"The panel is complete")
  end

  phases.alphpanels={needs=function() assert(var(PANELS)==0 and var(LEVEL)==0,"The ruins are untouched") end,run=function()
    walk(LAB,8,8)
    hush()
    S.greet(2)
    told("73/4")
    for i=0,3 do
      local map,x,z,hole=unpack(chambers[i])
      -- Looking at it and leaving it changes nothing.
      local gave=i>0
      S.screen=function()
        local m=game.menu
        if getmetatable(m)~=Panel then return false end
        if gave then A.large=not game.dualScreen;solve(m,i%2==1);A.large=nil;return true end
        gave=true
        for _=1,20 do P.tick() end
        key("z");key("x")
        for _=1,60 do P.tick() end
        key("z");key("up");key("z")
        for _=1,60 do P.tick() end
        return true
      end
      hush()
      if i==2 then cave() end
      if i==0 then
        walk(map,6,7,"up")
        assert(p.map==map and not flag(0x977),"Left unsolved")
      end
      walk(map,6,7,"up")
      S.screen=nil
      assert(p.map==HALL and p.x==x and p.z>=z and flag(0x977+i) and var(hole)==1 and var(PANELS)==i+1,"Down into the hall")
      if i==0 then
        told("76/0","76/1")
        assert(count(469)==1 and flag(0x110),"The Unown Report")
      end
      -- Out by the stairs, and back into the chamber: the hole is still there.
      walk(LAB,8,8)
      hush()
      S.greet(2)
    end
    walk(CENTER,8,13,"up")
  end,after=function() assert(var(PANELS)==4,"Four panels") end}

  -- What the researcher says now, and the level of the Report after it.
  local function report(level,...)
    walk(LAB,8,8)
    hush()
    S.greet(2)
    told(...)
    assert(var(LEVEL)==level,"The Report at "..level.." and not "..var(LEVEL))
  end
  local function caught() return #(p.caughtForms and p.caughtForms["201"] or {}) end
  -- Catches the letter at this place of the list that may appear.
  local function catch(at,of)
    local had=caught()
    for _=1,3 do
      P.catching,P.ball=true,BALL
      S.meet(at,of)
      P.catching,P.ball=nil,nil
      if caught()>had then return end
    end
    error("Letter "..at.." was not caught")
  end
  phases.alphletters={needs=phases.alphpanels.after,run=function()
    P.shopping,P.few=BALL,30
    walk(192,21,5,"right")
    P.shopping,P.few=nil,nil
    assert(count(BALL)>=28,"Enough Balls")
    local balls=count(BALL)
    walk(HALL,25,4)
    catch(1,26)
    -- One letter and four panels: the Report goes up by one with every talk.
    report(1,"73/6","73/16");report(2,"73/7","73/16");report(3,"73/8","73/16");report(3,"73/15")
    walk(HALL,25,4)
    for at=2,26 do catch(at,26) end
    assert(caught()==26 and count(BALL)==balls-26,"The whole alphabet")
    report(4,"73/10","73/11","73/16");report(4,"73/15")
    hush();S.greet(1);told("73/20")
    -- The Report itself, from the Bag.
    P.openBag(469);P.tap("z");P.tap("z")
    local screen=game.menu
    assert(getmetatable(screen)==require("src.core.game4.UnownReport"),"The UNOWN Report")
    for _=1,3 do key("right") end
    for _=1,40 do if game.menu~=screen then break end;key("x") end
    P.closeMenu()
    walk(CENTER,8,13,"up")
  end,after=function() assert(var(LEVEL)==4 and caught()==26,"Level 4") end}

  -- An Escape Rope is for sale. A Water Stone lies on Seafoam Islands. Flash
  -- was the Sprout Tower's, and Ho-Oh is in the Box.
  phases.alphrope={needs=phases.alphletters.after,run=function()
    P.shopping,P.few=ROPE,1
    walk(192,21,5,"right")
    P.shopping,P.few=nil,nil
    -- A boulder is in the way in the caves, going and coming back.
    P.equip(STRENGTH)
    for _,way in ipairs({{10,"right","EEEES"},{12,"left","WWWWS"}}) do
      walk(453,way[1],13)
      P.talk(way[2])
      assert(flag(2402),"Strength is in use")
      P.keys(way[3])
      assert(p.map==453 and p.z==14,"Past the boulder")
      if way[1]==10 then walk(454,18,25,"right") end
    end
    assert(count(ROPE)==1 and count(STONE)==1,"A rope and a stone")
    S.swap(#p.party,250,CENTER)
    P.equip(397)
    walk(CENTER,8,13,"up")
  end,after=function() assert(count(ROPE)>0 and count(STONE)>0 and P.knower(148),"All four keys") end}

  -- The writing in each chamber: what opens the slab, the room behind it, the
  -- hall below that, the flag, and the way out of the hall.
  local rooms={[0]={324,313,0x21B,20,11},{325,320,0x21D,19,11},{327,317,0x21F,20,13},{326,319,0x221,20,21}}
  local function open(i)
    if i==1 then
      local party=assert(P.openMenu(2).panel,"Party")
      P.card(party,P.knower(148))
      P.tap("z")
      for _=1,#party.buttons do
        local at=party.buttons[party.choice]
        if at.field and at.field.move==148 then break end
        P.tap(at.field and "down" or "right")
      end
      P.tap("z")
    elseif i<3 then P.openBag(i==0 and ROPE or STONE);P.tap("z");P.tap("z")
    else P.tap("z") end
    P.settle()
  end
  phases.alphrooms={needs=phases.alphrope.after,run=function()
    local word
    S.screen=function()
      local m=game.menu
      if not m or type(rawget(m,"text"))~="string" then return false end
      word=m.text
      P.tap("z")
      return true
    end
    for i=0,3 do
      local map,hole=chambers[i][1],chambers[i][4]
      local room,below,opened,x,z=unpack(rooms[i])
      if i==2 then cave() end
      -- The writing is only a word at first.
      walk(map,6,3,i<3 and "up" or nil)
      if i==3 then P.press("up") end
      assert(p.map==map and p.z==3 and not flag(opened),"The slab is closed")
      assert(i==3 or word,"The writing says something")
      word=nil
      open(i)
      assert(flag(opened),"The slab of chamber "..i.." is open")
      if i<3 then open(i);assert(p.map==map and (i==1 or count(i==0 and ROPE or STONE)==1),"Nothing is used up") end
      walk(room,6,10)
      for id=0,3 do
        local had
        for _,o in ipairs(game.world:objects(room)) do if o.id==id then had=o.item end end
        local before=count(had)
        S.greet(id)
        assert(count(had)==before+1,"Item "..had)
      end
      walk(room,6,4)
      P.press("up");P.settle()
      assert(p.map==below and var(0x40F1)==i+1,"A hidden hall")
      for dir,d in pairs({up={0,1},down={0,-1},left={1,0},right={-1,0}}) do
        if p.map==below and P.path(below,x+d[1],z+d[2]) then
          walk(below,x+d[1],z+d[2]);P.press(dir);P.settle()
        end
      end
      assert(p.map==HALL,"Down into the great hall")
      if i==0 then report(5,"73/12","73/16");report(5,"73/15") end
    end
    S.screen=nil
    report(6,"73/13","73/16");report(6,"73/15")
    walk(CENTER,8,13,"up")
  end,after=function() assert(var(LEVEL)==6 and var(0x40F1)==4,"Level 6") end}

  -- New writing in the entrance. After it "!" and "?" are there as well.
  phases.alphend={needs=phases.alphrooms.after,run=function()
    -- Which door is there only shows outside the ruins.
    walk(OUTSIDE,430,286)
    walk(323,25,20)
    hush()
    P.press("up");P.settle()
    if var(LEVEL)==6 then P.tap("z");P.settle() end
    told("79/1","79/2","79/3","79/4","79/5","79/6")
    assert(p.map==LAB and var(LEVEL)==7,"The Report at 7")
    report(7,"73/15")
    walk(OUTSIDE,430,286)
    walk(491,25,27)
    catch(1,2);catch(2,2)
    assert(caught()==28,"All of them")
    walk(492,18,26)
    report(8,"73/14","73/16");report(8,"73/17")
    hush();S.greet(0);told("73/3")
    walk(OUTSIDE,430,286)
    walk(492,18,26)
    walk(CENTER,8,13,"up")
  end,after=function() assert(var(LEVEL)==8 and caught()==28,"The Report is complete") end}

  return phases
end
