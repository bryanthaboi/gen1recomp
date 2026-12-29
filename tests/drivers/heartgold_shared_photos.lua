-- Dress-Up photos and PC Boxes at the Global Terminal: sending one's own and
-- looking at those of others. Run in an isolated heartgold-test-* identity with
-- a shot folder. PHOTOS_URL=1 uses the server of POKEPORT_SYNC_URL, else the one
-- of the tests answers. PHOTOS_ONE=1 shows one screen.
return function(game)
  assert((os.getenv("POKEPORT_IDENTITY") or ""):match("^heartgold%-test%-"),
    "heartgold_shared_photos must run in a heartgold-test-* profile")
  package.path=package.path..";./?.lua"
  local App=require("src.core.game4.recorder.App")
  local Link=require("src.core.game4.global.Link")
  local Profile=require("src.core.game4.Profile")
  local Roster=require("src.core.game4.battle.Roster")
  local dir,online,one=os.getenv("POKEPORT_SHOT_DIR"),os.getenv("PHOTOS_URL"),os.getenv("PHOTOS_ONE")
  local g,failed=love.graphics,false
  local function check(ok,what)
    print((ok and "PASS " or "FAIL ")..what)
    failed=failed or not ok
  end

  game.strict,game.title=true,nil
  local p=Profile.new(0,"Ethan") Profile.prepare(p)
  p.map,p.x,p.z,p.dir,p.starter,p.bag=413,8,8,"up",155,true
  p.party={{species=155,level=30}}
  for i=1,493 do p.seen[tostring(i)]=true end
  p.favourite={species=250,form=0}
  p.box={}
  for i,species in ipairs({25,1,4,7,133,201,172,327,150,490}) do
    p.box[i]={species=species,level=5,pcSlot=i*2,form=species==201 and 4 or nil,egg=species==490 or nil}
  end
  p.boxNames,p.boxWallpapers={["1"]="FRIENDS"},{["1"]=11,["18"]=2}
  local stamp=online and os.time()%100 or 0
  Profile.get(p,"fashion").pictures["1"]={species=25,form=0,pid=77,otId=1,gender=1,trainer="Ethan",x=90,y=108,backdrop=3,word=30+stamp,
    items={{id=4,x=100,y=70},{id=60,x=130,y=110}},rank=1}
  Roster.prepare(game.cart,p)
  game.player=p
  game:place()
  game.fade,game.areaTimer=nil,0
  if game.events then game.events.thread=nil end
  game.write=function() return true end
  if (game.dualScreen or false)~=not one then game:keypressed("f6") game:keyreleased("f6") end

  local server=require("tests.gen4.support.photos").new()
  server.wait=3
  if not online then
    Link.transport=server.transport
    for i,name in ipairs({"KAZ","Lyra","RIN"}) do
      server.put("dressup",{photo={species=25,form=0,gender=i%2,x=100-i*8,y=100+i*4,backdrop=i*4,word=40+i,rank=i%2,
        items={{id=i*7,x=90+i*8,y=70},{id=i*20,x=120,y=100+i*4}}},profile={favourite={species=150+i,form=0}}},name,i%2)
    end
    for i,name in ipairs({"KAZ","Lyra","RIN","Zoé","MAX","ANNA","TOM"}) do
      local mons={}
      for k=1,4*i do mons[k]={slot=31-k,species=(i*37+k*11)%493+1,form=0,gender=k%2,shiny=k==4 or nil,egg=k==5 or nil} end
      server.put("boxes",{box={category=0,wallpaper=(i*5)%24,name=i~=3 and "BOX "..i or nil,mons=mons},
        profile={favourite={species=150+i,form=0}}},name,i%2)
    end
  end

  local function shot(name)
    if not dir then return end
    game:draw()
    local both=g.newCanvas(256,game.dualScreen and 384 or 192,{dpiscale=1})
    g.push("all") g.reset() g.setCanvas(both)
    g.draw(game.canvas,0,0,0,.5,.5)
    if game.dualScreen then g.draw(game.bottom,0,192,0,.5,.5) end
    g.pop()
    local f=assert(io.open(dir.."/"..(one and "one_" or "two_")..name..".png","wb"))
    f:write(both:newImageData():encode("png"):getString())
    f:close()
  end

  local closed,app
  local function step(n) for _=1,n or 1 do if not closed then app:update(1/30) end end end
  local function till(test,what)
    local since=love.timer.getTime()
    repeat
      step()
      if test() then return true end
      if online then coroutine.yield() end
    until love.timer.getTime()-since>6
    check(false,what)
    shot("stuck")
    love.event.quit(1)
    while true do coroutine.yield() end
  end
  local function key(k,test,what)
    app:action(k)
    step(3)
    if test then till(test,what or k) end
  end
  local function tap(x,y,test,what)
    app:pointer(x,y)
    step(3)
    if test then till(test,what) end
  end
  local function row(i,test,what)
    local one=app.choices[i]
    tap(math.floor(one.x)+60,math.floor(one.y),test,what)
  end
  local function idle() return app.idle and app.choices end
  local function shown() return app.main.shown and app.sub.shown end
  local function notice() return app.main.notice or app.sub.notice end
  local function letters() return app.sub.shown and app.sub.panel==60 end
  local function open(mode)
    closed=false
    app=App.open(game,function() closed=true end,mode)
    step(120)
    app:action("z")
    till(idle,"the menu")
  end
  local function leave()
    row(3,idle,"CANCEL")
    row(1)
    till(function() return closed end,"closed")
    check(true,"the screen closes")
  end

  open(5)
  step(10)
  shot("01_photo_menu")
  row(2,shown,"SEND PHOTO")
  step(10)
  shot("02_send_photo")
  if one then tap(220,127) else tap(160,168) end
  step(6)
  shot("03_sending")
  till(idle,"sent")
  if not online then
    local sent=server.bodies[#server.bodies].data
    check(sent.photo.species==25 and sent.photo.pid==nil and sent.photo.trainer==nil and #sent.photo.items==2,"the photo goes without its Trainer")
  end
  row(2,shown,"SEND PHOTO again")
  if one then tap(220,127) else tap(160,168) end
  till(function() return (notice() or ""):find("same data",1,true) end,"the same")
  check(true,"the same photo isn't sent twice")
  shot("04_same")
  key("z",idle,"back")
  row(1,letters,"the letters")
  shot("05_letters")
  local function group(i) local x,y=40+72*((i-1)%3)+8,24+32*math.floor((i-1)/3)+8 tap(x,y) end
  group(6)
  till(function() return app.sub.shown and app.sub.panel==58 end,"the species")
  shot("06_species")
  key("x",letters,"the letters again")
  local Search=require("src.core.game4.recorder.Search")
  local real=Search.letters
  local asked=0
  Search.letters=function(...) asked=asked+1 if asked==1 then return 25 end return real(...) end
  key("x",idle,"the menu")
  row(1,function() return shown() and app.main.panel==35 end,"the photos")
  step(8)
  shot("07_photo")
  key("right")
  till(function() return shown() and app.main.panel==35 end,"the next")
  shot("08_next")
  if one then tap(220,39) else tap(132,32) end
  till(function() return shown() and app.main.panel==80 end,"a profile")
  shot("09_profile")
  if one then tap(100,100) else tap(132,32) end
  till(function() return shown() and app.main.panel==35 end,"the photo")
  key("x",letters,"out of the photos")
  key("x",idle,"the menu")
  Search.letters=real
  leave()

  open(6)
  shot("11_box_menu")
  row(2,shown,"SEND BOX DATA")
  step(10)
  shot("12_send_box")
  key("left")
  till(function() return shown() and app.box.number==17 end,"Box 18")
  shot("13_empty")
  if one then tap(212,176) else tap(160,168) end
  shot("14_empty_send")
  if one then key("z") end
  key("right")
  till(function() return shown() and app.box.number==0 end,"Box 1")
  if one then tap(212,176) else tap(160,168) end
  till(function() return app.sub.shown and app.sub.panel==79 end,"the categories")
  shot("15_categories")
  tap(40,30)
  step(6)
  shot("16_sending")
  till(idle,"sent")
  if not online then
    local sent=server.bodies[#server.bodies].data
    check(sent.box.category==0 and sent.box.name=="FRIENDS" and #sent.box.mons==10 and sent.box.mons[10].egg==true
      and sent.box.mons[1].pid==nil,"the Box goes with its ten Pokemon")
  end
  row(2)
  check((notice() or ""):find("Only one",1,true)~=nil,"only one Box at a time")
  row(1,function() return app.sub.shown and app.sub.panel==79 end,"VIEW BOX DATA")
  shot("17_view")
  tap(40,30,function() return shown() and app.main.panel==3 end,"the list")
  step(8)
  shot("18_list")
  key("down") key("down") key("down") key("down")
  step(20)
  shot("19_list_down")
  if one then tap(130,30) else tap(132,32) end
  till(function() return shown() and app.main.panel==80 end,"a profile")
  shot("20_profile")
  if one then tap(100,100) else tap(132,32) end
  till(function() return shown() and app.main.panel==3 end,"the list again")
  key("z",function() return shown() and app.main.paper end,"a Box")
  step(20)
  shot("21_box")
  local before=app.box.chosen
  key("z") step(10)
  check(app.box.chosen~=before,"another Pokemon")
  shot("22_box_next")
  key("x",function() return shown() and app.main.panel==3 end,"back in the list")
  key("x",function() return app.sub.shown and app.sub.panel==79 end,"the categories")
  tap(150,110)
  till(function() return notice() and notice():find("matching",1,true) end,"none of that kind")
  shot("23_none")
  key("z",function() return app.sub.shown and app.sub.panel==79 end,"the categories")
  key("x",idle,"the menu")
  leave()
  love.event.quit(failed and 1 or 0)
end
