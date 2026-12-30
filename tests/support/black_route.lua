-- Drive Black and White through the ordinary input handlers. Pathfinding sees
-- only the current tile grid. No script flags, coordinates or party edits.
local function path(g, target)
  local p = g.player
  local q,seen={{x=p.x,y=p.y,keys={}}},{}
  local head=1
  while q[head] do
    local entry=q[head]
    head=head+1
    for _,step in ipairs({{"up",0,-1},{"left",-1,0},{"down",0,1},{"right",1,0}}) do
      local x,y=entry.x+step[2],entry.y+step[3]
      local key=y*65536+x
      if not seen[key] then
        seen[key]=true
        local tile=g.field:tile(p,x,y)
        local match=type(tile)=="table" and tile.map==target or tile==target
        if match or tile=="floor" or tile=="grass" then
          local route={unpack(entry.keys)}
          route[#route+1]=step[1]
          if match then return route end
          q[#q+1]={x=x,y=y,keys=route}
        end
      end
    end
  end
  error(("no path from %s (%d,%d) to %s"):format(p.map,p.x,p.y,target))
end

return function(g, choice, shot, turn)
  turn=turn or require("tests.support.black_turn")
  math.randomseed(132)
  local seen={}
  local function capture(name)
    if not seen[name] then
      if g.mode=="menu" then for _=1,4 do g:update(1/60) end end
      if g.mode=="name" or g.mode=="party" or g.mode=="bag" or g.mode=="dex" or g.mode=="options" then
        for _=1,14 do g:update(1/60) end
      end
      if g.mode=="dialogue" then
        for _=1,16 do g:update(0.1) end
      end
      shot(name)
    end
    seen[name]=true
  end
  local function settle()
    for _=1,420 do
      if g.mode=="encounter" then
        local t=math.floor((g.time-g.encounter.started)*60+0.5)
        if t==8 or t==32 or t==40 or t==56 or t==64 or t==80 then
          capture((g.encounter.cutin and "trainer-" or "grass-")..t)
        end
        if g.encounter.cutin and (t==90 or t==130 or t==190 or t==278 or t==340) then
          capture("vs-"..g.encounter.opening.."-"..t)
        end
      elseif g.mode=="fade" then
        if g.cover and math.abs(g.time-g.since-g.cover.fade/2)<0.001 then capture("fade-"..g.cover.view) end
      elseif g.mode=="closeText" then
        if math.abs(g.time-g.since-1/60)<0.001 then capture("closing") end
      elseif g.mode~="startrow" and g.walkScene~="enterDoor" and g.walkScene~="exitDoor" then
        return
      elseif g.walkScene and math.abs(g.field:pose(g.player).time-14)<0.1 then
        capture(g.walkScene)
      end
      g:update(1/60)
    end
    error("stalled transition "..g.mode)
  end
  local function key(button)
    local k=({a="z",b="x",start="escape"})[button] or button
    turn(g,k)
    g:keypressed(k)
    g:keyreleased(k)
    g:update(1/60)
    for _=1,16 do
      if not g.motion then break end
      g:update(1/60)
    end
    assert(not g.motion)
    settle()
  end
  local function tap(x,y,lower)
    local left,top,s=require("src.core.game4.Preferences").viewport(g.dualScreen)
    g:mousepressed(left+2*s*x,top+2*s*(y+(lower and 192 or 0)),1,false)
  end
  local function menu(choice)
    -- Reach the footer, then Down wraps to the first icon.
    assert(g.mode=="menu" and not g.menu.card)
    for _=1,4 do
      if g.menu.choice==8 then break end
      key("down")
    end
    assert(g.menu.choice==8)
    key("down")
    local slot=({1,3,2,5,6,[7]=4})[choice]
    for _=1,math.floor((slot-1)/2) do key("down") end
    if slot%2==0 then key("right") end
    assert(g.menu.choice==choice)
  end
  local function walk(target)
    for _,dir in ipairs(path(g,target)) do
      assert(g.mode=="field",g.mode)
      key(dir)
      if g.mode~="field" then break end
    end
  end
  local function advance(goal)
    for _=1,340 do
      if g.mode==goal then return end
      if g.mode=="dialogue" then
        local name=g.minccino and "minccino" or g.friend or (g.background=="selector" and "selector") or (g.background=="field" and
          (g.field.messy and "mess" or g.player.map.."-talk") or "juniper")
        capture(name)
        if g.speaker=="juniper" and g.player.map=="route" then capture("route-juniper") end
        if g.minccino and g.page[2]=="called Pokémon!" then capture("minccino-scroll") end
        if g.speaker=="system" and g.player.map=="bedroom" then capture("opened-present") end
        if g.speaker=="bianca" and g.player.map=="town" and g.player.townMap then capture("group") end
      elseif require("src.core.game5.Scenes").active(g.mode) then
        local mode=g.mode
        local name=g.walkScene or (g.receiving and "receive-"..g.receiving) or mode
        local frames={release=35,gift=10,aerial=20,season=12,receive=11}
        if name=="smoke" then
          for i=1,14 do
            g:update(0.1)
            if i==3 or i==10 then capture("clouds-"..i) end
          end
        end
        for _=1,frames[mode] or 3 do
          if g.mode~=mode then break end
          g:update(0.1)
        end
        if g.mode==mode then capture(name) end
        if mode=="aerial" then
          for _,offset in ipairs({6,8,11,14,16}) do
            while g.time-g.since<offset-0.01 do g:update(0.1) end
            capture("aerial-"..offset)
          end
        end
      elseif g.mode=="battle" then
        if g.battle.mode=="message" then
          local b=g.battle
          local e=b.effect
          for i=1,720 do
            if g.mode~="battle" or b.mode~="message" or b.effect~=e then break end
            g:update(1/60)
            if b.effect==e and g.mode=="battle" then
              local tick=math.floor(b.elapsed*60+0.5)
              if i==48 then capture(b.kind.."-message") end
              if e and e.firstThrow and tick==90 then capture(b.kind.."-throw") end
              if e and e.kind=="hit" and tick==36 then capture(b.kind.."-hit") end
              if b.kind=="tutorial" and e then
                if e.firstThrow and tick==242 then capture("demo-hero") end
                if e.kind=="tutorialFight" and tick==40 then capture("demo-fight") end
                if e.kind=="tutorialFight" and tick==110 then capture("demo-move") end
                if e.kind=="tutorialBag" and tick==260 then capture("demo-pockets") end
                if e.kind=="tutorialBag" and tick==350 then capture("demo-balls") end
                if e.kind=="tutorialBag" and tick==440 then capture("demo-bag") end
                if e.kind=="throw" and tick==198 then capture("demo-capture") end
              end
              if b.duration==0 and tick>=90 then break end
            end
          end
          if g.mode=="fade" then settle() end
        end
        if g.mode=="battle" and (g.battle.mode=="commands" or g.battle.mode=="moves") then
          for _=1,12 do g:update(1/60) end
        end
        if g.mode=="battle" then capture(g.battle.kind.."-"..g.battle.mode) end
      elseif g.mode=="name" then
        capture("name")
        key("start")
      elseif g.mode=="confirm" then
        if g.background=="name" then
          for _=1,12 do g:update(0.1) end
        end
        capture("confirm")
      else error("unexpected "..g.mode.." before "..goal) end
      if g.mode~="name" and g.mode~=goal and not (g.mode=="battle" and
          g.battle.mode=="message" and g.battle.duration>0) then key("a") end
    end
    error("timed out before "..goal)
  end
  assert(g.mode=="opening")
  for _=1,10 do g:update(0.1) end
  capture("splash")
  if g.canvas then
    -- Sample all three opening archives on the same display ticks as
    -- the matched movie images.
    for _,tick in ipairs({490,1454,4419}) do
      while g.time<tick/60-1e-6 do g:update(math.min(0.1,tick/60-g.time)) end
      capture("movie-"..tick)
    end
  else
    for _=1,60 do g:update(0.1) end
  end
  key("a")
  for _=1,20 do
    if g.mode=="title" then break end
    g:update(0.1)
  end
  assert(g.mode=="title")
  for _=1,24 do g:update(0.1) end
  capture("title")
  key("a")
  for _=1,2 do g:update(1/60) end
  assert(g.mode=="cry")
  for _=1,10 do g:update(0.1) end
  capture("cry")
  for _=1,math.ceil(g.opening.cryDuration*10)-7 do g:update(0.1) end
  assert(g.mode=="titlesave" and not g.continue)
  capture("newgame")
  if g.canvas then
    tap(100,29,true)
    tap(100,72)
    assert(g.mode=="titlesave","ignore the blank LCD and disabled rows")
    tap(100,29)
    assert(g.mode=="startrow")
    capture("newgame-blink")
    settle()
  else key("a") end
  assert(g.mode=="dialogue" and g.page[1]=="Hi there!")
  advance("gender")
  if choice==2 then key("right") end
  for _=1,10 do g:update(0.1) end
  capture("gender")
  if g.canvas then tap(choice==2 and 174 or 54,54) else key("a") end
  advance("field")
  local p=g.player
  assert(p.stage==0 and p.map=="bedroom" and p.name==(choice==2 and "Hilda" or "Hilbert"))
  capture("bedroom")
  assert(p.x==5 and p.y==6)
  key("start")
  capture("bedroom-menu")
  key("b")
  if g.canvas then
    local u,v=require("src.core.game5.field.Route").project(g,5,8,14)
    tap(u,v)
    for _=1,80 do
      if g.mode~="field" then break end
      g:update(1/60)
    end
    assert(g.mode=="dialogue" and p.y==7,"one tap to walk to and open the gift")
  else key("down") key("a") end
  advance("starter")
  for _=1,20 do g:update(1/60) end
  capture("starter-ready")
  -- White Forest draws daily items during the first map visit. Start the
  -- battle sequence at the same point in both editions, after the ID draw.
  math.randomseed(132)
  math.random(0,65535)
  for _=2,choice do key("right") end
  if choice==1 then key("a") end
  for i=1,48 do
    g:update(1/60)
    if i==1 or i==6 or i==13 then capture("hop-"..i) end
  end
  capture("starter")
  key("a")
  for _=1,4 do g:update(0.1) end
  capture("starter-yes")
  key("b")
  assert(g.mode=="starter" and not p.starter)
  if g.canvas then
    for _=1,19 do g:update(1/60) end
    tap(66+(choice-1)*62,choice==2 and 70 or 102,true)
    assert(g.mode=="starter" and g.choice==choice and g.touchChoice)
    capture("pick-partner")
    tap(128,179,true)
    assert(g.mode=="confirm")
    tap(210,98,true)
    assert(g.mode=="confirm","ignore Yes while the camera is still moving")
    for _=1,19 do g:update(1/60) end
    tap(210,98,true)
  else key("a") key("a") end
  assert(g.mode=="takeball")
  for i=1,82 do
    if g.mode~="takeball" then break end
    g:update(1/60)
    if i==31 or i==68 then capture("takeball-"..i) end
  end
  advance("field")
  assert(p.starter==492+choice*3 and p.stage==1 and #p.party==1)
  assert(seen["bianca-commands"] and seen["cheren-commands"])
  local route=require("src.core.game5.field.Route")
  local u,v=route.project(g,9,2)
  assert(route.pick(g,u,v).warp,"tap on the sloped bedroom stairs")
  if g.canvas then
    tap(u,v)
    assert(g.route and g.route.goal.warp,"upper tap on stairs")
    capture("stairs")
    for _=1,240 do
      if p.map=="home" then break end
      g:update(1/60)
    end
    assert(p.map=="home","walk to stairs from one tap")
  else walk("home") end
  advance("field")
  assert(p.map=="home" and p.stage==2)
  capture("home")
  walk("town")
  assert(p.map=="town")
  capture("town")
  walk("cheren")
  key("a")
  advance("field")
  assert(p.map=="town" and p.stage==2)
  walk("bianca")
  advance("field")
  assert(p.stage==3)
  walk("town")
  walk("cheren")
  key("a")
  advance("field")
  assert(p.stage==4 and p.map=="lab" and seen["lab-talk"])
  capture("lab")
  walk("town")
  advance("field")
  assert(p.townMap and p.map=="town")
  walk("route")
  advance("field")
  assert(p.stage==5 and p.map=="route" and p.balls==5 and #p.party==1 and seen["tutorial-message"])
  assert(not p.seen["504"] and p.seen["495"] and p.seen["498"] and p.seen["501"])
  capture("route")
  key("start")
  capture("route-menu")
  key("b")
  for _=1,180 do
    if g.mode=="battle" then break end
    walk("grass")
  end
  assert(g.mode=="battle" and g.battle.kind=="wild")
  for _=1,80 do
    if g.mode~="battle" then break end
    if g.battle.mode=="commands" then
      for _=1,12 do g:update(1/60) end
      capture("wild")
      if not g.battle.showCursor then key("left") end
      key("left")
      key("a")
      if g.battle.sack.cursor~=3 then key("right") end -- Poké Balls
    end
    if g.battle.mode=="message" and g.battle.duration>0 then
      for _=1,120 do
        g:update(0.1)
        if g.mode~="battle" or g.battle.mode~="message" or g.battle.duration==0 then break end
      end
      settle()
    else key("a") end
  end
  assert(#p.party==2 and p.balls<5 and g.mode=="field","catch failed")
  key("start")
  capture("menu")
  for id,mode in ipairs({"party","bag","dex"}) do
    menu(id)
    key("a")
    if mode=="party" or mode=="dex" then
      local screen=mode=="party" and "src.core.game5.menu.Member" or "src.core.game5.Dex"
      assert(g.mode=="services" and g.service.screen==require(screen))
    else assert(g.mode==mode) end
    capture(mode)
    if mode=="bag" and g.dualScreen then
      key("a")
      assert(g.bagDetail)
      capture("bag-info")
      key("b")
      assert(g.mode=="bag" and not g.bagDetail)
    end
    key("down")
    key("b")
    for _=1,60 do if g.mode~="menu" then g:update(1/60) end end
    assert(g.mode=="menu",g.mode)
  end
  menu(7)
  key("a")
  capture("trainer")
  key("b")
  menu(5)
  key("a")
  capture("options")
  key("a")
  key("right")
  key("b")
  key("b")
  assert(g.mode=="menu" and p.speed==3)
  key("b")
  key("start")
  menu(4)
  key("a")
  assert(g.mode=="confirm")
  capture("save-prompt")
  if g.canvas then tap(219,61,true) else key("a") end
  advance("field")
  local restored=require("src.core.game5.Persistence").read(g)
  assert(restored and restored.stage==5 and #restored.party==2)
  assert(require("src.core.game5.Profile").valid(restored,g.field,g.battle))
  print("PASS "..g.cart.soundProfile.name..", starter "..p.starter..", Route 1 catch "..p.party[2].id.." and save")
end
