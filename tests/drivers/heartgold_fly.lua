-- Pictures of the party menu's field moves: the menu, the Fly map, the flight
-- and the landing with and without the partner, Dig, Teleport, Sweet Scent and
-- the banner. Each sheet shows one scene from left to right.
--   HG_FLY_OUT=/out hg-driver tests/drivers/heartgold_fly.lua
return function(game)
  assert((os.getenv("POKEPORT_IDENTITY") or ""):match("^heartgold%-test%-"))
  local out=assert(os.getenv("HG_FLY_OUT"),"set HG_FLY_OUT")
  local only=os.getenv("HG_FLY_ONLY")
  local Menu=require("src.core.game4.FieldMenu")
  local Party=require("src.core.game4.Party")
  local Profile=require("src.core.game4.Profile")
  local Roster=require("src.core.game4.battle.Roster")
  game.strict,game.title=true,nil
  game.world.random=function() return 100 end
  local function place(map,x,z,dir,first,moves,lyra)
    local p=Profile.new(lyra and 97 or 0,lyra and "Lyra" or "Ethan")
    p.map,p.x,p.z,p.dir=map,x,z,dir
    p.starter,p.level,p.dex,p.delivered,p.eggReturned,p.towerCleared=155,30,true,true,true,true
    p.trainers=setmetatable({},{__index=function() return true end})
    p.badgeSet,p.badges={["0"]=true,["1"]=true,["2"]=true,["3"]=true,["4"]=true},5
    game.player=p
    game:place()
    game.events.thread,game.events.checkFrame,game.dialog,game.pages=nil,nil,nil,{}
    p.map,p.x,p.z,p.dir,p.y=map,x,z,dir,nil
    Roster.prepare(game.cart,p)
    local lead=p.party[1]
    lead.species,lead.moves=first,moves
    for _,town in ipairs({11,12,13,14,16,18}) do p.flags[tostring(0x9B0+town)]=true end
    game.fade,game.areaTimer,game.toastTimer=nil,0,0
    return p
  end
  local function picture()
    game:draw()
    return game.canvas:newImageData()
  end
  local function save(image,name)
    local f=assert(io.open(out.."/"..name..".png","wb"))
    f:write(image:encode("png"):getString())
    f:close()
  end
  -- A sheet of up to 20 pictures.
  local sheets={}
  local function sheet(name)
    sheets[#sheets+1]={name=name,list={}}
    return function() local list=sheets[#sheets].list;list[#list+1]=picture() end
  end
  local function flush()
    local s=table.remove(sheets)
    local w,h=s.list[1]:getDimensions()
    for page=1,math.ceil(#s.list/20) do
      local count=math.min(20,#s.list-20*(page-1))
      local image=love.image.newImageData(w*4,h*math.ceil(count/4))
      for i=1,count do image:paste(s.list[20*(page-1)+i],(i-1)%4*w,math.floor((i-1)/4)*h,0,0,w,h) end
      save(image,s.name..(page>1 and "-"..page or ""))
    end
  end
  local function choose(slot)
    local menu=Menu.new(game)
    game.menu=menu
    local party=Party.new(game.cart,game.player,function() menu.panel=nil end)
    party.audio,party.game,menu.panel=game.audio,game,party
    party.cursor=slot or 1
    party:keypressed("z")
    return party
  end
  local function use(n) local party=choose();party.choice=4+n;party:keypressed("z") end
  -- Plays on, with a picture every so many field updates.
  local function watch(name,every)
    local shot=sheet(name)
    local n=0
    while (game.motion or game.events.thread) and n<2400 do
      if n%(2*every)==0 then shot() end
      if game.dialog then game.textTime=1e7;game:advance("z") end
      game:step(1/60)
      n=n+1
    end
    shot()
    flush()
    print(name,n/2 .. " field updates")
  end
  local function scene(name,run) if not only or only:find(name,1,true) then run() end end
  local function choice(map)
    local screen=game.menu
    for _=1,12 do game:step(1/60) end
    for _,town in ipairs(screen.towns) do if town.map==map then screen.x,screen.y=town.x,town.y+2 end end
    return screen
  end

  scene("menu",function()
    place(73,497,272,"down",16,{19,57,91,230})
    choose().choice=6
    save(picture(),"menu-party")
    game.menu.panel:keypressed("z")
    save(picture(),"menu-refused")
    game.menu=nil
  end)
  scene("map",function()
    place(73,497,272,"down",16,{19})
    use(1)
    for _=1,20 do game:step(1/60) end
    save(picture(),"map-open")
    local screen=choice(76)
    for _=1,20 do game:step(1/60) end
    save(picture(),"map-goldenrod")
    screen:keypressed("z")
    save(picture(),"map-ask")
    game.dualScreen=true
    save(picture(),"map-dual")
    game.dualScreen=nil
    game.menu=nil
  end)
  -- The partner comes out with the first step.
  local function step(dir)
    game:walk(dir)
    for _=1,40 do game:step(1/60) end
  end
  local function flight(name,lyra,partner)
    scene(name,function()
      place(73,497,272,"down",16,{19},lyra)
      if partner then step("down") end
      use(1)
      local screen=choice(74)
      screen:keypressed("z");screen:keypressed("z")
      while game.menu do game:step(1/60) end
      watch(name,5)
    end)
  end
  flight("fly-alone",false,false)
  flight("fly-partner",true,true)
  scene("dig",function()
    local p=place(99,26,41,"right",50,{91})
    p.ropeExit={map=60,x=695,z=397}
    step("right")
    use(1)
    watch("dig",8)
  end)
  scene("teleport",function()
    local p=place(33,650,397,"down",63,{100})
    p.spawn=2
    step("down")
    use(1)
    watch("teleport",6)
  end)
  scene("scent",function()
    place(60,695,397,"down",43,{230})
    step("down")
    use(1)
    watch("scent",4)
  end)
  love.event.quit()
end
