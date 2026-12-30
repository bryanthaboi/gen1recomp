-- Pictures of the Vs. Recorder: title, menu, My Video, profile, playback,
-- deleting and the Frontier record, on both screens and on one.
--   HG_RECORDER_OUT=/out hg-driver tests/drivers/heartgold_recorder.lua
-- HG_RECORDER_ONLY names the scenes to take.
return function(game)
  assert((os.getenv("POKEPORT_IDENTITY") or ""):match("^heartgold%-test%-"))
  local out=assert(os.getenv("HG_RECORDER_OUT"),"set HG_RECORDER_OUT")
  local only=(os.getenv("HG_RECORDER_ONLY") or ""):match(".+")
  package.path=package.path..";./?.lua"
  local App=require("src.core.game4.recorder.App")
  local Profile=require("src.core.game4.Profile")
  local Roster=require("src.core.game4.battle.Roster")
  local Video=require("tests.gen4.support.video")
  game.strict,game.title=true,nil

  local videos={}
  local function player(seed)
    local p=Profile.new(0,"Ethan") Profile.prepare(p)
    p.map,p.x,p.z,p.dir,p.starter,p.level,p.bag=60,693,397,"down",155,60,true
    p.party={{species=157,level=60}}
    p.flags["2507"]=true
    p.vars["16461"],p.vars["16462"],p.vars["16463"],p.vars["16464"],p.vars["16465"]=4,3,1,4,2
    Profile.get(p,"frontier").points=1207
    if seed then
      videos[seed]=videos[seed] or Video.fight(game.cart,seed)
      videos[seed].streak=21
      Profile.get(p,"recorder").video=videos[seed]
    end
    p.favourite,p.geonet={species=250,form=0},{country=219,region=3}
    game.player,game.menu,game.fieldPanel,game.pc,game.battle,game.frontier=p,nil,nil,nil,nil,nil
    Roster.prepare(game.cart,p)
    game:place()
    game.events.thread,game.events.checkFrame,game.dialog,game.list,game.pages=nil,nil,nil,nil,{}
    game.fade,game.areaTimer,game.toastTimer=nil,0,0
    return p
  end
  local function picture()
    game:draw()
    local top=game.canvas:newImageData()
    if not game.dualScreen then return top end
    local image=love.image.newImageData(512,768)
    image:paste(top,0,0,0,0,512,384)
    image:paste(game.bottom:newImageData(),0,384,0,0,512,384)
    return image
  end
  local list={}
  local function shot() list[#list+1]=picture() end
  local function sheet(name,columns)
    local w,h=0,0
    for _,one in ipairs(list) do local a,b=one:getDimensions();w,h=math.max(w,a),math.max(h,b) end
    local image=love.image.newImageData(w*columns,h*math.ceil(#list/columns))
    for i,one in ipairs(list) do
      image:paste(one,(i-1)%columns*w,math.floor((i-1)/columns)*h,0,0,one:getWidth(),one:getHeight())
    end
    local f=assert(io.open(out.."/"..name..".png","wb"))
    f:write(image:encode("png"):getString())
    f:close()
    list={}
  end
  local function wait(n) for _=1,n or 1 do game:step(1/30) end end
  local function every(n,times) for _=1,times do wait(n) shot() end end
  local function key(...) for _,k in ipairs({...}) do game.pc:action(k) wait(2) end end
  local function idle() for _=1,300 do if game.pc.idle then return end wait() end error("no menu") end
  local function open(seed)
    local p=player(seed)
    App.open(game)
    return p
  end
  local function menu(seed) open(seed) wait(120) key("z") idle() end
  local function page() for _=1,200 do if game.pc.main.shown and game.pc.sub.shown then break end wait() end wait(4) end
  local function video(seed) menu(seed) key("z") idle() key("z") page() end
  local function scene(name,run,columns)
    if only and not only:find(name,1,true) then return end
    for i,dual in ipairs({true,false}) do
      game.dualScreen=dual or nil
      run()
      sheet(name.."-"..i,columns or 5)
    end
  end

  scene("title",function()
    open()
    for _,n in ipairs({3,8,12,10,14,12,20}) do wait(n) shot() end
    key("z")
    for _,n in ipairs({5,12,12,14,8,10,16}) do wait(n) shot() end
    idle() shot()
  end)
  scene("menu",function()
    menu()
    game.pc:action("z") every(5,4) idle() wait(6) shot()
    key("z") wait(3) shot()
    key("down") key("z") idle() shot()
    game.pc:action("x") every(5,4)
    idle() key("r") every(5,3) wait(20) shot()
  end)
  scene("colors",function()
    menu() key("z") idle()
    for _=1,7 do shot() key("r") wait(24) idle() end
  end,4)
  scene("video",function()
    menu(4) key("z") idle()
    game.pc:action("z") every(6,5) page() shot()
    key("up") key("z") wait(16) shot() page() shot()
    key("x") page() shot()
    key("x") every(8,4) idle() shot()
    video(5) shot()
    video(6) shot()
  end)
  scene("play",function()
    video(4) key("z") wait(20)
    every(45,6)
    for _=1,4000 do if game.pc.child.ready then break end wait() end
    every(20,4)
    game.pc:action("escape") wait(10) shot() every(8,4) wait(30) shot()
    Profile.get(game.player,"recorder").video.version=0
    key("z") wait(20) shot()
    Profile.get(game.player,"recorder").video.version=1
  end)
  scene("delete",function()
    menu(4) key("z") idle() key("down") key("down") key("z") idle()
    game.pc:action("z") every(7,4) wait(20) shot()
    key("up") shot() key("z") wait(4) shot()
    key("up") key("z") wait(30) shot() key("z") wait(20) shot() idle() shot()
  end)
  scene("prints",function()
    menu() key("down") game.pc:action("z")
    every(8,5) wait(20) shot() key("z") every(5,3) idle() shot()
  end)
  love.event.quit()
end
