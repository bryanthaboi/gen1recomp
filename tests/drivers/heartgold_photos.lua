-- Pictures of Cameron's photos and the album, both screens on top of each
-- other. Use a fresh, imported test identity.
--   HG_PHOTOS_OUT=/out hg-driver tests/drivers/heartgold_photos.lua
-- HG_PHOTOS_ONLY names some of scene, take, album, view, single and all. scene
-- is Cameron's own script on Route 45, from the talk to the end. The last one
-- draws every place of an open map, small and on a few sheets.
-- HG_OPEN=1 opens the closed maps for it.
return function(game)
  assert((os.getenv("POKEPORT_IDENTITY") or ""):match("^heartgold%-test%-"))
  local out=assert(os.getenv("HG_PHOTOS_OUT"),"set HG_PHOTOS_OUT")
  local only=os.getenv("HG_PHOTOS_ONLY") or "take album view single"
  local Actors=require("src.core.game4.Actors")
  local Maps=require("src.core.game4.Maps")
  local PhotoAlbum=require("src.core.game4.PhotoAlbum")
  local Profile=require("src.core.game4.Profile")
  local Roster=require("src.core.game4.battle.Roster")
  local g=love.graphics
  game.strict,game.title=true,nil
  local p=Profile.new(tonumber(os.getenv("HG_SPRITE")) or Actors.male,"Ethan")
  p.map,p.x,p.z,p.dir=60,695,398,"down"
  p.starter=155
  p.party={{species=155,level=20,moves={33,52},isStarter=true,nickname="Blaze"},{species=25,level=20,moves={33},shiny=true},
    {species=130,level=20,moves={33}},{species=201,level=20,moves={237},form=3},{species=175,level=1,moves={33},egg=true},
    {species=249,level=50,moves={33}}}
  Roster.prepare(game.cart,p)
  game.player=p
  game:place()
  game.fade,game.areaTimer=nil,0
  if game.events then game.events.thread=nil end
  game.dualScreen=true
  local function shot(name,canvas)
    local image=canvas:newImageData()
    local f=assert(io.open(out.."/"..name..".png","wb"))
    f:write(image:encode("png"):getString())
    f:close()
    image:release()
    print("PHOTO",name)
  end
  local canvas=g.newCanvas(512,768,{dpiscale=1})
  local function picture(name)
    game:draw()
    g.push("all")
    g.setCanvas(canvas)
    g.clear(0,0,0,1)
    g.setBlendMode("alpha","premultiplied")
    g.draw(game.canvas)
    if game.dualScreen then g.draw(game.bottom,0,384) end
    g.pop()
    shot(name,canvas)
  end
  local function run(n) for _=1,n do if game.pc then game.pc:update(1/60+1e-9) end end end
  local function key(k,n) game.pc:action(k);run(n or 4) end
  local function wanted(name) return (" "..only.." "):find(" "..name.." ",1,true)~=nil end

  if wanted("scene") then
    local before={p.map,p.x,p.z,p.dir}
    p.map,p.x,p.z,p.dir,p.y=47,649,258,"left",nil
    -- He is there on Wednesdays and Saturdays only.
    local date=os.date
    os.date=function(format,time)
      local now=date(format,time)
      if format=="*t" then now.wday=4 end
      return now
    end
    game:place()
    for _=1,120 do game:update(1/60) end
    p.x,p.z,p.dir=649,258,"left"
    game.follower={x=650,z=258,dir="left"}
    assert(game.events:talk(),"nobody to talk to")
    for i=1,2400 do
      game:update(1/60)
      if i%8==0 and (game.dialog or game.prompt) and not game.pc then game:action("z") end
      if i%60==0 and i<=1200 then picture(("scene-%02d"):format(i/60)) end
      if not game.events.thread then picture("scene-end") break end
    end
    os.date=date
    p.map,p.x,p.z,p.dir=unpack(before)
    p.y,p.photos=nil,nil
    game:place()
    game.fade,game.areaTimer=nil,0
    if game.events then game.events.thread=nil end
  end
  if wanted("take") then
    for _,id in ipairs({0,19,24,44}) do
      assert(PhotoAlbum.take(game,id))
      repeat run(1) until game.pc.dark==0
      picture("take-"..id)
      if id==0 then
        repeat run(1) until game.pc.closing==0.5
        picture("take-"..id.."-shutter")
      end
      repeat run(1) until not game.pc
    end
  end
  local function fill(count)
    p.photos={}
    for i=1,count do
      p.photos[i]=PhotoAlbum.record(game,({0,1,5,7,8,9,12,19,21,24,44})[(i-1)%11+1])
      p.photos[i].icon=(i-1)%10
      p.photos[i].hour=(6+i*3)%24
    end
  end
  if wanted("album") then
    fill(30)
    PhotoAlbum.open(game)
    run(12) picture("album-1")
    key("z",4) picture("album-2-menu")
    key("down") key("z",16) picture("album-3-delete")
    key("z",16)
    key("z",4) key("down") key("down") key("z",16) picture("album-4-move")
    key("down") key("z",30) picture("album-5-moving") run(120) picture("album-6-moved") run(60)
    key("right") key("right") key("right") key("right",3) picture("album-7-leaf") run(4) picture("album-8-leaf") run(10)
    picture("album-9-second") key("up") picture("album-10-exit")
    key("z",3) picture("album-11-exit") run(20)
  end
  if wanted("view") then
    fill(8)
    PhotoAlbum.open(game)
    run(12) key("z",4) key("z",40)
    for i=1,8 do picture("view-"..i) if i<8 then key("right",20) end end
    game.pc=nil
  end
  if wanted("single") then
    fill(8)
    game.dualScreen=false
    PhotoAlbum.open(game)
    run(12) key("z",4) picture("single-1") key("x",10) key("down") key("z",4) picture("single-2") key("z",40) picture("single-3")
    game.pc=nil
    game.dualScreen=true
  end
  if wanted("all") then
    if os.getenv("HG_OPEN") then
      local _,rows=debug.getupvalue(game.world.weather,1)
      for id,row in pairs(Maps.all) do Maps[id],rows[id]=row,row end
    end
    local sheet,at,page=g.newCanvas(1024,1152,{dpiscale=1}),0,1
    local hour=tonumber(os.getenv("HG_HOUR"))
    for id=0,92 do
      local photo=PhotoAlbum.record(game,id)
      photo.hour=hour or photo.hour
      if Maps[photo.map] then
        p.photos={photo}
        PhotoAlbum.open(game)
        run(12) key("z",4) key("z",40)
        game:draw()
        g.push("all")
        g.setCanvas(sheet)
        if at==0 then g.clear(0,0,0,1) end
        g.setBlendMode("alpha","premultiplied")
        g.draw(game.canvas,at%4*256,math.floor(at/4)*192,0,0.5)
        g.setBlendMode("alpha")
        g.print(id,at%4*256+6,math.floor(at/4)*192+4)
        g.pop()
        game.pc=nil
        at=at+1
        if at==24 then shot("all-"..page,sheet);at,page=0,page+1 end
      end
    end
    if at>0 then shot("all-"..page,sheet) end
  end
  love.event.quit()
end
