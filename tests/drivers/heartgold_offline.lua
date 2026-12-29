-- Pictures of the closed online desks, from the real scripts: the Colosseum's
-- lists and Cup rules, saving at a desk, the empty Union Room with its menu and
-- log, the Wi-Fi Club's search, and Geonet with a home. First on two screens,
-- then on one. Needs the region open. Use a fresh, imported test identity.
--   HG_OUT=/out/offline hg-driver tests/drivers/heartgold_offline.lua
return function(game)
  assert((os.getenv("POKEPORT_IDENTITY") or ""):match("^heartgold%-test%-"))
  local out=assert(os.getenv("HG_OUT"),"set HG_OUT")
  assert(require("src.core.game4.Maps")[2],"The Union Room isn't open yet")
  local UnionRoom=require("src.core.game4.field.UnionRoom")
  local p=require("src.core.game4.Profile").new(0,"Ethan")
  p.starter,p.spawn=155,7
  p.map,p.x,p.z,p.dir=81,8,12,"up"
  p.party={{species=155,level=20,moves={33,43},isStarter=true},{species=16,level=20,moves={33}},
    {species=74,level=20,moves={33}}}
  p.dex,p.bag,p.gear,p.trainerCard,p.canSave,p.optionsButton=true,true,true,true,true,true
  require("src.core.game4.battle.Roster").prepare(game.cart,p)
  game.title,game.player=nil,p
  game.world:setPlayer(p)
  local prefix,n
  local function shot(name)
    game:draw()
    n=n+1
    local data=game.canvas:newImageData()
    if game.dualScreen then
      local both,lower=love.image.newImageData(512,768),game.bottom:newImageData()
      both:paste(data,0,0,0,0,512,384)
      both:paste(lower,0,384,0,0,512,384)
      data=both
    end
    local f=assert(io.open(("%s/%s%02d-%s.png"):format(out,prefix,n,name),"wb"))
    f:write(data:encode("png"):getString())
    f:close()
  end
  local Boxes=require("src.core.game4.field.Boxes")
  local plan
  -- Plays until found() or the end of the scene. A goes through messages, and
  -- plan holds the lines to choose from lists.
  local function play(found,seconds)
    for _=1,(seconds or 90)*30 do
      if found and found() then return true end
      if game.dialog and not game:isPrinting() then game:action("z")
      elseif game.list then
        local at=table.remove(plan,1)
        if at then game.list.cursor=at end
        game:action(at and "z" or "x")
      end
      game:update(1/30)
      if not found and not game.events.thread and not game.motion and not game.dialog
        and not game.menu and not game.fade and not game.shade then return true end
    end
    error(("The scene did not end after %s%02d: script %s, dialog %s, list %s, menu %s, map %d %d,%d"):format(prefix,n,
      tostring(game.events.thread and game.events.id),tostring(game.dialog),tostring(game.list),tostring(game.menu),p.map,p.x,p.z))
  end
  local function pass(ticks) for _=1,ticks do game:update(1/30) end end
  local function visit(map,x,z,dir,choices)
    plan=choices or {}
    p.map,p.x,p.z,p.dir,p.y=map,x,z,dir,nil
    game:place()
    pass(3)
    game:talk()
  end
  -- Bill is in the way on the first visit.
  prefix,n,plan="start",0,{}
  game:place()
  play()
  local function menu() return game.menu end
  local function press(key) game:action(key) end

  for _,dual in ipairs({true,false}) do
    game.options.dualScreen=dual
    game:applyOptions()
    prefix,n=dual and "two" or "one",0
    p.geonet=nil

    -- The Colosseum.
    visit(81,11,6,"up",{1,1,2,2})
    play(menu)
    pass(3) shot("rules")
    press("z")
    play()
    visit(81,11,6,"up",{1,1,1,1})
    play(function() local v=Boxes.get(game,"view") return v and v.text and v.shown>=#v.text end)
    pass(2) shot("saving")
    play(menu)
    shot("join-opening")
    play(function() return game.menu:ready() end)
    shot("join")
    press("down") press("down") pass(2) shot("join-down")
    plan={2}
    press("x")
    play(function() return game.menu and game.menu.hosting and game.menu:ready() end)
    shot("lead")
    press("x")
    play()

    -- The Union Room.
    visit(81,6,6,"up",{1})
    play(function() return p.map==UnionRoom.map and p.jump and p.jump<30 and p.jump>4 end)
    shot("landing")
    play()
    shot("union")
    press("escape")
    if not game.menu then game:action("menu") end
    pass(8)
    shot("union-menu")
    if game.menu then game.menu=nil end
    UnionRoom.open(game,"log")
    pass(4) shot("log")
    for i=1,5 do game.menu.entries[i]=game.menu.entries[1] end
    press("down") pass(1) shot("log-pressed")
    press("x")
    p.x,p.z,p.dir=3,4,"up"
    game:place()
    pass(3)
    plan={2}
    game:talk()
    play(function() return game.dialog and not game:isPrinting() end)
    shot("attendant")
    play()

    -- The Wi-Fi Club, down in the basement.
    p.vars[tostring(0x4000)]=nil
    visit(131,12,6,"up",{2})
    play()
    visit(131,8,6,"up",{1})
    play(menu)
    play(function() return not game.menu.shading end)
    shot("wifi-save")
    press("z")
    play(function() return game.menu.searching and game.menu.searching>1 end)
    shot("wifi-searching")
    play(function() return game.menu.window and not game.menu.pause end)
    shot("wifi-error")
    press("z")
    play(function() return game.menu.question end)
    pass(2) shot("wifi-again")
    press("x")
    play()
    shot("wifi-out")

    -- Geonet.
    p.map,p.x,p.z,p.dir,p.y=207,12,12,"up",nil
    game:place()
    pass(5) shot("terminal")
    game.events:begin(2015)
    local function geo(what) play(function() return game.menu and (game.menu.waiting and what=="waiting"
      or game.menu.list and what=="list" or game.menu.globe and what=="globe") end) end
    geo("waiting") shot("geonet-hello") press("z") pass(2)
    geo("list") shot("geonet-menu") press("z") pass(2)
    geo("globe") pass(4) shot("globe")
    press("z") pass(40) shot("globe-close")
    press("x") pass(3)
    geo("list") press("down") pass(2) press("z") pass(3)
    for _=1,8 do
      play(function() return game.menu.waiting or game.menu.list end)
      if game.menu.list then break end
      press("z") pass(2)
    end
    press("z") pass(3)
    geo("list") press("down") pass(2) shot("countries")
    press("z") pass(3)
    for _=1,8 do
      play(function() return game.menu.waiting or game.menu.list end)
      if game.menu.list and #game.menu.list.items==2 then break end
      press("z") pass(2)
    end
    shot("sure")
    press("z") pass(3)
    geo("globe") pass(4) shot("home")
    press("escape") pass(3) shot("home-name")
    press("x")
    play()

    -- Pal Park.
    visit(479,7,12,"up",{})
    play(function() return game.list end)
    pass(3) shot("palpark")
    play()
  end
  love.event.quit(0)
end
