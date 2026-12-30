-- Pictures of the Safari Zone on both screens: an area with objects, the lower
-- menu, a battle, the machine at the gate and the list of objects. Use a
-- fresh, imported test identity.
--   HG_SAFARI_OUT=/out hg-driver tests/drivers/heartgold_safari.lua
-- HG_SAFARI_DUAL=0 shows a single screen. HG_SAFARI_ONLY names one part.
return function(game)
  assert((os.getenv("POKEPORT_IDENTITY") or ""):match("^heartgold%-test%-"))
  local out=assert(os.getenv("HG_SAFARI_OUT"),"set HG_SAFARI_OUT")
  local only=os.getenv("HG_SAFARI_ONLY")
  -- The region may still be closed. World made its list when it was loaded.
  local Maps=require("src.core.game4.Maps")
  local World=require("src.core.game4.World")
  for id,name in pairs(Maps.region) do
    if name=="safari" and not Maps[id] then
      Maps[id]=Maps.all[id]
      for i=1,20 do
        local key,value=debug.getupvalue(World.info or World.camera,i)
        if key=="maps" then value[id]=Maps[id] end
      end
    end
  end
  local Profile=require("src.core.game4.Profile")
  local Roster=require("src.core.game4.battle.Roster")
  local Place=require("src.core.game4.safari.Place")
  local Zone=require("src.core.game4.safari.Zone")
  game.strict,game.title=true,nil
  game.options.dualScreen=os.getenv("HG_SAFARI_DUAL")~="0"
  game:applyOptions()
  local p=Profile.new(tonumber(os.getenv("HG_SAFARI_SPRITE") or "0"),"Ethan")
  p.map,p.x,p.z,p.dir=357,80,91,"up"
  p.starter,p.dex,p.gear,p.bag,p.trainerCard,p.canSave,p.optionsButton=155,true,true,true,true,true,true
  p.party={{species=155,level=18,moves={33,43,108,52},isStarter=true}}
  Roster.prepare(game.cart,p)
  Profile.prepare(p)
  p.clock=os.time()
  p.settings[1]=2
  p.vars[tostring(0x4057)]=7
  -- One of each object in rows, to compare the models with what they cover.
  p.safari={unlock=4,levels={},sets={{}}}
  for i,area in ipairs({0,8,6,3,1,11}) do p.safari.sets[1][i]={area=area,objects={}} end
  local x,z=9,18
  for id=0,23 do
    local o=Zone.object(game.cart,id)
    if x+o.width>27 then x,z=9,z+3 end
    if not o.animated then
      Zone.add(p.safari.sets[1][5],id,x,0,z)
      x=x+o.width+1
    end
  end
  Zone.enter(game.cart,p,0)
  game.player=p
  Zone.arrange(game.world,p)
  for _,o in ipairs(p.safari.sets[1][5].objects) do o.y=math.floor(game.world:height(357,64+o.x,64+o.z)) end
  Zone.arrange(game.world,p)
  game:place()
  game.fade,game.areaTimer=nil,0
  local function picture(name)
    game:draw()
    for i,canvas in ipairs({game.canvas,game.dualScreen and game.bottom or nil}) do
      local image=canvas:newImageData()
      local f=assert(io.open(out.."/"..name..(i==2 and "-lower" or "")..".png","wb"))
      f:write(image:encode("png"):getString())
      f:close()
      image:release()
    end
  end
  local function steps(n) for _=1,n do game:step(1/30) end end
  local function part(name) return not only or only==name end
  steps(20)
  if part("field") then
    picture("field")
    p.z=80
    game:place()
    steps(4)
    picture("field-2")
    game:action("escape")
    steps(5)
    picture("menu")
    game.menu=nil
  end

  if part("battle") then
    game:startBattle(74,16)
    local b=game.battle
    local function commands()
      for i=1,900 do
        if game.battle~=b then return end
        if b.phase=="choose" then return true end
        if i%10==0 then b:keypressed("z") end
        game:step(1/30)
      end
      error("never: the commands")
    end
    steps(50)
    picture("battle-intro")
    commands()
    steps(20)
    picture("battle")
    local function choose(cursor,name,at)
      b.random=function(low,high) return not low and 0.999 or high or low end
      if b.menu=="field" then b:_select() end
      b.cursor=cursor
      b:_select()
      local tick=0
      for _,n in ipairs(at) do
        while tick<n do
          tick=tick+1
          if b.phase=="action" and not b.anim and tick%8==0 then b:keypressed("z") end
          game:step(1/30)
        end
        picture(("%s-%03d"):format(name,n))
      end
      commands()
      steps(3)
    end
    choose(2,"bait",{30,40,46,52,60,75,100})
    choose(4,"mud",{30,40,46,52,60,75,100})
    choose(1,"ball",{30,40,48,54,60,80,120})
    picture("battle-29")
    game.battle=nil
  end

  local function screen(name,...)
    game.menu=require("src.core.game4.safari."..name).new(game,function() game.menu=nil end,...)
    game.fieldPanel=true
    steps(8)
  end
  local function press(...)
    for _,key in ipairs({...}) do
      if type(key)=="table" then game.menu:mousepressed(key[1]*2,key[2]*2,1) else game.menu:keypressed(key) end
      steps(16)
    end
  end
  if part("editor") then
    screen("Customizer")
    press("right","down")
    picture("editor")
    press("z")
    picture("editor-menu")
    game.menu:keypressed("z")
    steps(14)
    picture("editor-scroll")
    steps(16)
    picture("editor-cards")
    game.menu:mousepressed(352,32,1)
    steps(5)
    picture("editor-turn")
    steps(14)
    press({128,56})
    picture("editor-ask")
    if not game.dualScreen then press("select");picture("editor-peek");press("z") end
    press("z","z","x")
    press("z","down","z")
    press("up","left")
    picture("editor-sort")
    game.menu:keypressed("z")
    steps(6)
    picture("editor-swap")
    steps(20)
    press("x")
  end

  if part("objects") then
    p.x,p.z,p.dir=80,91,"up"
    local spots=Place.spots(game.world,p)
    for _,size in ipairs({"1x1","1x2","2x1","2x2"}) do spots[size]=spots[size] or {x=80,z=90} end
    game.safariCursor=0
    screen("Decoration",spots)
    for i=0,23 do
      game.menu.page,game.menu.at,game.menu.since=math.floor(i/6),i%6,game.menu.ticks
      steps(2)
      if i%6==0 then picture("objects-"..i)
      elseif game.dualScreen then
        game:draw()
        local image=game.canvas:newImageData()
        local f=assert(io.open(out.."/object-"..i..".png","wb"))
        f:write(image:encode("png"):getString())
        f:close()
        image:release()
      else
        game.menu.peek=true
        if i%6==3 then picture("object-"..i) end
        game.menu.peek=false
      end
    end
    game.menu.page,game.menu.at=1,4
    press("z")
    picture("objects-error")
    press("z",{20,60})
    picture("objects-ask")
    press("z","z") -- the first only shows the cursor again
    steps(20)
    picture("field-placed")
    -- As in the scripts, A looks at what is there now.
    assert(Place.script(game.world,p)==8801,"it was placed")
  end
  print("Safari pictures done")
  love.event.quit()
end
