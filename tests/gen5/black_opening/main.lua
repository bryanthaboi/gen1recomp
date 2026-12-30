-- Run with BLACK_ROM, or with WHITE_ROM and the "white" argument.
-- Optional OPENING_FRAMES is an existing private directory for captures.
local function checkMenus(cart,canvas,naming)
  local View = require("src.core.game5.View")
  local font,small = naming.font,naming.small
  local p = {name="Test",gender="girl",map="town",stage=5,playtime=910,
    party={{id=495}},seen={["495"]=true},badges={true},speed=2}
  local g = {canvas=canvas,cart=cart,player=p,font=font,small=small,text=naming.text,
    menu=require("src.core.game5.Menu").new(cart,font,small),
    options=require("src.core.game5.Options").new(cart,font,small),
    host=require("src.core.SaveData").defaultOptions(),field={view=function() return {} end,draw=function() end},
    time=1,cursor=1,background="titlesave"}
  local function render(mode)
    g.mode=mode
    View.draw(g)
    local panel=g.dualScreen and mode~="titlesave" and g.bottom or g.canvas
    local data=panel:newImageData()
    local digest=love.data.hash("sha256",data:getString())
    data:release()
    return digest
  end
  local fresh=render("titlesave")
  g.continue,g.hasFile=p,true
  local single=render("titlesave")
  assert(single~=fresh,"Continue must add a trainer card")
  g.dualScreen=true
  assert(render("titlesave")==single,"both layouts share the title menu")
  g.background,g.menu.game="field",g
  g.menu:begin(p,true)
  local menu=render("menu")
  g.menu:focus(7)
  g.menu:press("a")
  assert(render("menu")~=menu,"Trainer Card replaces the lower menu")
  g.menu:press("b")
  g.options:begin(p)
  local options=render("options")
  g.menu.recomp=require("src.core.game5.Recomp").new(g)
  assert(render("options")~=options,"RECOMP replaces cartridge settings")
  g.menu.recomp=nil
  g.saveWindow,g.page=true,{g.text:get(39,3)}
  local report=render("confirm")
  g.dualScreen=false
  assert(render("confirm")==report,"both layouts share the save panel")
  assert(not package.loaded["src.core.game5.native.Client"])
end

local function verify(version)
  local Opening = require("src.core.game5.Opening")
  local Cart = require("src.import.gen5.Cart")
  require("src.core.GameVersion").set(version)
  local file = assert(io.open(assert(os.getenv(version:upper().."_ROM")), "rb"))
  local cart = Cart.open(file:read("*a"),version)
  local opening = Opening.new(cart)
  local Arrival = require("src.core.game5.Arrival")
  local arrival = {cart=cart}
  local Font = require("src.core.game5.Font")
  local naming = require("src.core.game5.Naming").new(cart,Font.new(cart),Font.new(cart,1))
  file:close()
  local output = os.getenv("OPENING_FRAMES")
  local canvas = love.graphics.newCanvas(512,384,{dpiscale=1})
  local function check(label,...)
    love.graphics.push("all")
    love.graphics.setCanvas(canvas)
    love.graphics.scale(2,2)
    if label:match("^season") then Arrival.season(arrival,...)
    elseif label:match("^caption") then
      love.graphics.clear(0,0,0,1)
      Arrival.caption(arrival,...)
    elseif label=="keyboard-grid" then naming:drawBackdrop()
    elseif label:match("^keyboard") then naming:draw(...)
    else opening:draw(...) end
    love.graphics.pop()
    local data = canvas:newImageData()
    if output then
      local png = assert(io.open(output.."/"..label..".png","wb"))
      png:write(data:encode("png"):getString())
      png:close()
    end
    local low,high,white,dark = 3,0,0,0
    for y=0,191,2 do
      for x=0,255,2 do
        local r,g,b = data:getPixel(x*2,y*2)
        low,high = math.min(low,r+g+b), math.max(high,r+g+b)
        if x > 136 and y < 170 and r+g+b > 2 then white = white+1 end
        if x > 136 and y < 170 and r+g+b < 1 then dark = dark+1 end
      end
    end
    local digest=love.data.hash("sha256",data:getString())
    data:release()
    if label:match("^backdrop") then
      assert(high-low<0.01, "Unexpected lower LCD content in "..label)
      if label:match("^backdrop%-flash") then assert(low>2.99,"both LCDs must flash white") end
    else
      assert(high-low > (label=="keyboard-grid" and 0.1 or 1), "Blank "..label)
    end
    if label:match("^title") or label:match("^dual%-dragon") then
      if version=="white" then assert(dark>100,"Missing Zekrom in "..label)
      else assert(white > 100, "Missing Reshiram in "..label) end
    end
    return digest
  end
  assert(Opening.music(360/60) == nil and Opening.music(361/60) == 1173)
  assert(Opening.music(22) == 1003 and Opening.music(68) == 1004)
  assert(Opening.music(Opening.duration) == nil)
  for _,s in ipairs{1,4,8,12,23,31,45,61,66,71} do
    check("opening"..s,"opening",s)
  end
  for _,s in ipairs{1,2,4,6,9,11,14,18,24,30,39,48,57,65,72,78} do
    check(("title%02d"):format(s),"title",s)
  end
  for _,s in ipairs{1,4,8,31,71} do
    check("dual-card"..s,"opening",s,nil,nil,nil,nil,nil,1)
    check("backdrop-card"..s,"opening",s,nil,nil,nil,nil,nil,2)
  end
  check("backdrop-title","title",0,nil,nil,nil,nil,nil,1)
  for _,s in ipairs{0.35,1,3,6,11,12,23,48,76} do
    local top = s<691/60
    check("dual-logo"..s,"title",s,nil,nil,nil,nil,nil,top and 1 or 2)
    check("dual-dragon"..s,"title",s,nil,nil,nil,nil,nil,top and 2 or 1)
  end
  assert(not opening:resumeTitle(11,"a"))
  assert(not opening:resumeTitle(12,"down"))
  assert(opening:resumeTitle(12,"a"))
  assert(not opening:resumeTitle(13,"a"),"next press must start the game")
  local period=version=="white" and 479 or 318
  local idle=check("dual-dragon-idle","title",12+2/60,nil,nil,nil,nil,nil,2)
  assert(idle==check("dual-dragon-loop","title",12+(period+2)/60,nil,nil,nil,nil,nil,2))
  assert(idle~=check("dual-dragon-flap","title",12+(period+3)/60,nil,nil,nil,nil,nil,2))
  check("backdrop-timeout","title",Opening.titleDuration,nil,nil,nil,nil,nil,2)
  for _,s in ipairs{0.5,1.5} do
    check("cry-logo"..s,"cry",s,nil,nil,nil,nil,nil,1)
    check("dual-dragon-cry"..s,"cry",s,nil,nil,nil,nil,nil,2)
  end
  check("backdrop-cry","cry",opening.cryDuration,nil,nil,nil,nil,nil,2)
  check("backdrop-intro","intro",1,"boy",false,nil,nil,nil,2)
  check("backdrop-choice","gender",1,"girl",false,nil,nil,nil,2)
  local rest=check("juniper","intro",0,"boy")
  local speech={mode="dialogue",time=0.1,printRate=60,printTime=0.1,pageLength=10}
  assert(rest~=check("juniper-speaking","intro",0.1,"boy",nil,nil,nil,nil,1,speech))
  speech.printTime=0.3
  assert(rest==check("juniper-idle","intro",0.3,"boy",nil,nil,nil,nil,1,speech))
  check("presenting","intro",0.3,"boy",false,nil,nil,nil,1,{mode="wipe",presenting=true})
  local art = require("src.core.game5.battle.Art").new(cart)
  local height
  local function minccino(x,y,scale,t)
    height=y
    art:sprite(572,x,y,scale,t,false,true)
  end
  for _,tick in ipairs{0,42,50,53,60,78,95,107,112,125,137,167,186,197,203,209,224,276} do
    check("release"..tick,"intro",tick/60,"girl",true,nil,tick/60,minccino)
    if tick==197 then assert(height==103,"held above the floor") end
    if tick==203 then assert(height>103 and height<144,"falling") end
    if tick==209 then assert(height==144,"landing") end
  end
  local flash=check("backdrop-flash","intro",2.3,"girl",true,nil,2.3,minccino,1)
  assert(flash==check("backdrop-flash-lower","intro",2.3,"girl",true,nil,2.3,minccino,2))
  check("juniper2","intro",2,"girl",true,nil,nil,minccino)
  local recall={mode="wipe",recalling=true}
  check("return-start","intro",0.1,"girl",false,nil,nil,minccino,1,recall)
  check("return-end","intro",0.9,"girl",false,nil,nil,minccino,1,recall)
  check("fade-juniper","intro",0.12,"girl",false,"cheren")
  check("portrait-strip","intro",18/60,"girl",false,"cheren")
  check("cheren","intro",1,"girl",false,"cheren")
  check("bianca","intro",2,"boy",false,"bianca")
  check("trio-boy","intro",1,"boy",false,"trio")
  check("trio-girl","intro",1,"girl",false,"trio")
  check("wipe","intro",16/60,"girl",false,"hide")
  check("reveal","selector",0.4,"boy")
  check("selector","selector",0.75,"boy")
  check("boy","gender",1,"boy")
  check("between","gender",1.17,"girl")
  check("girl","gender",2,"girl")
  check("name","name",3,"girl")
  check("name-again","name",0,"girl")
  assert(opening.intro.trainers.frame==120)
  check("rewind","gender",0.5,"girl")
  assert(opening.intro.trainers.frame==90)
  check("rewind-end","gender",1,"girl")
  assert(opening.intro.trainers.frame==60)
  check("highlight","gender",1.25,"girl")
  assert(opening.intro.trainers.frame==70)
  check("tap-boy","name",0.5,"boy")
  assert(opening.intro.trainers.frame==20)
  for season=1,4 do
    arrival.season=season
    check("season"..season,1)
  end
  check("caption-presenter",2)
  assert(arrival.captionMap==1)
  check("caption-version",7)
  assert(arrival.captionMap==(version=="white" and 3 or 2))
  naming:begin({gender="boy"})
  check("keyboard-grid")
  check("keyboard-dual",0.5,true)
  check("keyboard-upper",0.5)
  naming:press("a")
  check("keyboard-press",0.56)
  naming:press("select")
  check("keyboard-slide",0.62)
  naming:press("down")
  naming:press("left")
  naming:press("a")
  check("keyboard-lower",0.8)
  naming:tap(84,170)
  naming:tap(32,120)
  check("keyboard-others",1)
  naming:press("b")
  naming:tap(106,170)
  naming:tap(48,74)
  check("keyboard-qwerty",1.3)
  naming:tap(32,139)
  naming:tap(48,74)
  check("keyboard-shift",1.8)
  local ok,name = naming:tap(202,108)
  assert(ok and name=="AbqQ")
  naming:begin({gender="girl"})
  check("keyboard-girl",1)
  assert(not naming:tap(200,170) and naming.error)
  ok,name = naming:press("start")
  assert(ok and name=="Hilda")
  for _=1,5 do naming:tap(32,150) end
  assert(not naming:press("start") and naming.error)
  check("keyboard-error",1.3)
  naming:press("b")
  ok,name = naming:press("start")
  assert(ok and name=="0000")
  for _,id in ipairs{495,498,501} do
    naming:begin({starter=id},id)
    ok,name = naming:press("start")
    assert(ok and name==nil)
    naming:tap(28,16)
    check("keyboard"..id,0.5)
    ok,name = naming:press("start")
    assert(ok and name==naming.text:get(70,id))
  end
  checkMenus(cart,canvas,naming)
end

function love.load(args)
  local version=args[1]=="white" and "white" or "black"
  local ok,err = xpcall(function() verify(version) end,debug.traceback)
  if not ok then
    love.graphics.setCanvas()
    print(err)
    love.event.quit(1)
  else
    print(version.." opening, title and introduction passed")
    love.event.quit()
  end
end
