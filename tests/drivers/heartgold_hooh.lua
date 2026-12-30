-- Pictures of the Kimono Girls' dance in Bell Tower or the Whirl Islands:
-- the bells, the camera, the film, the bird and the monks with the wings, from
-- the real scripts. The maps are opened for this even while their region files
-- are shut. Use a fresh, imported test identity.
--   HG_OUT=/out/hooh hg-driver tests/drivers/heartgold_hooh.lua
-- For SoulSilver use POKEPORT_VERSION=soulsilver and a soulsilver-test-* identity.
-- HG_PART plays only one part: dance, film, hours, wings or lugia. HG_FRAMES=2
-- also writes every second tick of the dance to HG_OUT/frames, for a video.
return function(game)
  local silver=game.cart.version=="soulsilver"
  assert((os.getenv("POKEPORT_IDENTITY") or ""):match("^"..game.cart.version.."%-test%-"))
  local out=assert(os.getenv("HG_OUT"),"set HG_OUT")
  local only,every=os.getenv("HG_PART") or "",tonumber(os.getenv("HG_FRAMES") or "")
  local Maps=require("src.core.game4.Maps")
  for id,row in pairs(Maps.all) do
    if Maps.region[id]=="belltower" or Maps.region[id]=="whirl" then Maps[id]=row end
  end
  -- World lists the open maps when it is loaded.
  package.loaded["src.core.game4.World"]=nil
  local World,Scene=require("src.core.game4.World"),require("src.core.game4.Scene")
  local Actors,Profile=require("src.core.game4.Actors"),require("src.core.game4.Profile")
  local Film=require("src.core.game4.field.Legend.Film")
  local ROOF,LOWER,FALLS,BASIN=340,111,243,244
  local p
  local date,hour=os.date,12
  os.date=function(format,time)
    local now=date(format,time)
    if format=="*t" and not time then now.hour=hour end
    return now
  end
  local function person(sprite,map,x,z,dir,beforeDance)
    p=Profile.new(sprite,sprite==Actors.female and "Lyra" or "Ethan")
    p.map,p.x,p.z,p.dir=map,x,z,dir
    p.starter,p.spawn,p.money,p.rivalName,p.delivered,p.eggReturned=155,6,20000,"Silver",true,true
    p.party={{species=157,level=60,moves={33},pp={["33"]=35}}}
    require("src.core.game4.battle.Roster").prepare(game.cart,p)
    p.vars,p.flags=p.vars or {},p.flags or {}
    game.title,game.player,game.pc,game.shade=nil,p,nil,nil
    game.world=World.new(game.cart)
    game.scene=Scene.new(game.cart,game.world)
    game.world.random=function() return 100 end
    game.world:setPlayer(p)
    -- The first visit fills in the flags of a new adventure.
    game:place()
    p.vars[tostring(0x410C)],p.vars[tostring(0x40FA)]=6,1
    for id,on in pairs({[0x103]=not silver,[0x104]=silver,[0x93]=true,[0x94]=true,
        [578]=true,[579]=beforeDance or false,[580]=silver,[581]=not silver}) do
      p.flags[tostring(id)]=on
    end
    if silver then p.inventory["503"]=1 end
    game.world=World.new(game.cart)
    game.scene=Scene.new(game.cart,game.world)
    game.world.random=function() return 100 end
    game.world:setPlayer(p)
    game:place()
    game.fade,game.areaTimer=nil,0
  end
  local n,ticks=0,0
  local function write(canvas,name)
    local f=assert(io.open(("%s/%s.png"):format(out,name),"wb"))
    f:write(canvas:newImageData():encode("png"):getString())
    f:close()
  end
  local function shot(name)
    game:draw()
    n=n+1
    write(game.canvas,("%02d-%s"):format(n,name))
  end
  local function step()
    if game.dialog and not game:isPrinting() then game:action("z") end
    game:update(1/30)
    ticks=ticks+1
    if every and ticks%every==0 then
      game:draw()
      write(game.canvas,("frames/%05d"):format(ticks/every))
    end
  end
  -- Until found says so, with pictures at some of the ticks counted from here.
  local function play(found,at,name)
    for i=1,3600 do
      if found and found() then return end
      step()
      if at and at[i] then shot(name.."-"..i) end
      if not found and not game.events.thread and not game.motion and not game.dialog and not game.shade then return end
    end
    error("The scene did not end at message "..tostring(game.dialog))
  end
  local function set(...) local t={} for _,v in ipairs({...}) do t[v]=true end return t end
  local function part(name) return only=="" or only==name end
  if every then os.execute("mkdir -p '"..out.."/frames'") end

  if part("dance") then
    if silver then person(Actors.male,BASIN,16,37,"up",true)
    else person(Actors.male,ROOF,15,21,"up") end
    play();shot(silver and "cave" or "roof")
    game:walk("up")
    play(function() return game.world.legend end)
    play(function() return game.pc end,
      set(20,50,64,90,225,232,240,300,380,420,480,700,770,800,860,900,1000,1110,1120,1130,1180,1300,1360,1400,1460,1500,1560,1600,1650),"dance")
    play(function() return not game.pc end,every and {} or set(4,30,100,150,190,230),"film")
    play(function() return game.dialog end,set(10,40,80,140,190,215,235,245,255,270,290,310,350,380,395),"arrival")
    play();shot("after")
    assert(p.vars[tostring(0x40FA)]==2 and not game.world.legend and not game.world.effect)
  end
  if part("film") or part("hours") then
    for _,h in ipairs(part("film") and {12} or {18,23}) do
      hour=h
      if silver then person(Actors.male,BASIN,16,37,"up",true)
      else person(Actors.male,ROOF,15,21,"up") end
      play();game:draw()
      assert(Film.start(game,silver and 1 or 0))
      play(function() return not game.pc end,h==12 and set(1,4,8,20,40,55,70,80,90,100,110,120,134,136,139,145,160,180,200,220,240,260,280,300,320,334,340,346)
        or set(60,90,100,180,240,300),"hour"..h)
    end
    hour=12
  end
  if part("wings") then
    for _,at in ipairs({{LOWER,Actors.male},{FALLS,Actors.female}}) do
      if at[1]==LOWER then
        person(at[2],LOWER,8,11,"up")
        play()
        local tile
        for _,t in ipairs(game.events.data.tiles) do if t.var==0x40F3 then tile=t end end
        p.x,p.z,p.y=tile.x,tile.z+1,nil
        game:place();play();game.areaTimer=0
        game:walk("up")
      else
        person(at[2],FALLS,36,31,"up")
        play();game:talk()
      end
      play(function() return game.world.legend end)
      play(function() return not game.world.legend end,set(1,8,15,24,31,40,60,90,150),"wing"..at[1])
      play()
    end
  end
  if part("lugia") then
    person(Actors.male,BASIN,16,28,"up")
    play();shot("lugia-far")
    p.x,p.z,p.y=16,18,nil
    game:place()
    p.travel="surf"
    play();shot("lugia")
  end
  print(silver and "PASS soulsilver_lugia" or "PASS heartgold_hooh")
end
