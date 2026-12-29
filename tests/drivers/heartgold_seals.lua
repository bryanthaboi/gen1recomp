-- Pictures of the Ball Capsule editor, the party, the seal shop and seals in
-- battle. Pairs of screens lie over each other: edit-2.png,
-- preview-2.png, editor-2.png and shop-2.png with two screens, -1 with one.
--   HG_SEALS_OUT=/out hg-driver tests/drivers/heartgold_seals.lua
return function(game)
  assert((os.getenv("POKEPORT_IDENTITY") or ""):match("^heartgold%-test%-"))
  local out=assert(os.getenv("HG_SEALS_OUT"),"set HG_SEALS_OUT")
  local Capsules=require("src.core.game4.BallCapsules")
  local Editor=require("src.core.game4.BallCapsuleEditor")
  local Preferences=require("src.core.game4.Preferences")
  local Profile=require("src.core.game4.Profile")
  local Roster=require("src.core.game4.battle.Roster")
  local SealMart=require("src.core.game4.SealMart")
  local g,floor=love.graphics,math.floor
  game.strict,game.title=true,nil
  local two=false
  local function dual(on)
    if (game.dualScreen or false)~=on then game:keypressed("f6");game:keyreleased("f6") end
    two=on
  end
  dual(false)
  local p=Profile.new(0,"Ethan")
  Profile.prepare(p)
  p.map,p.x,p.z,p.dir,p.starter,p.money=33,665,404,"up",155,5000
  p.party={}
  for i,species in ipairs({157,25,130,16}) do
    p.party[i]={species=species,level=40,moves={33},ivs={9,9,9,9,9,9},pid=0x12345678+i}
  end
  Roster.prepare(game.cart,p)
  game.player=p
  game:place()
  game.fade,game.areaTimer=nil,0
  if game.events then game.events.thread=nil end
  local function reset()
    p.seals=nil
    for id=1,80 do Capsules.change(p,id,id%7+3) end
    Capsules.store(p,1,{{id=1,x=190,y=40},{id=0x32,x=170,y=70},{id=0x33,x=190,y=72},{id=0x34,x=210,y=70},{id=22,x=190,y=110}})
    Capsules.store(p,6,{{id=8,x=150,y=70}})
    Capsules.store(p,7,{{id=29,x=190,y=70}})
    p.party[2].capsule=6
    p.party[1].capsule=nil
  end

  local sheet,count
  local columns=6
  local function open(n)
    sheet,count=g.newCanvas(columns*256,math.ceil(n/columns)*(two and 384 or 192),{dpiscale=1}),0
    sheet:setFilter("nearest","nearest")
  end
  local function take()
    game:draw()
    g.push("all")
    g.reset()
    g.setCanvas(sheet)
    local x,y=count%columns*256,floor(count/columns)*(two and 384 or 192)
    g.draw(game.canvas,x,y,0,.5,.5)
    if two then g.draw(game.bottom,x,y+192,0,.5,.5) end
    g.pop()
    count=count+1
  end
  local function save(name)
    local data=sheet:newImageData()
    local f=assert(io.open(out.."/"..name..".png","wb"))
    f:write(data:encode("png"):getString())
    f:close()
    data:release()
  end

  -- The stylus as the port sees it: the mouse on the window.
  local pen
  local isDown,getPosition=love.mouse.isDown,love.mouse.getPosition
  love.mouse.isDown=function(...) if pen then return true end return isDown(...) end
  love.mouse.getPosition=function() if pen then return pen[1],pen[2] end return getPosition() end
  local function window(x,y)
    local w,h=love.graphics.getDimensions()
    for v=0,h-1,1 do
      local _,q=Preferences.touch(w/2,v,game.dualScreen)
      if q and floor(q/2)==y then
        for u=0,w-1 do
          local r=Preferences.touch(u,v,game.dualScreen)
          if r and floor(r/2)==x then return u,v end
        end
      end
    end
    error("no such point on the touch screen")
  end

  local function editor(name)
    local e
    local function ticks(n) for _=1,n or 1 do e:update(1/30) end end
    local function key(...) for _,k in ipairs({...}) do e:action(k);ticks() end end
    game.pc=Editor.new(game,function() game.pc=nil end)
    e=game.pc
    open(24)
    ticks(9);take()
    key("z");take()
    key("down");take()
    key("z");ticks(26);take()
    e:pointer(75,48)
    pen={window(200,95)}
    ticks(2)
    local seal=assert(e.slots[e.held],"nothing in the hand")
    assert(math.abs(seal.x-200)<=1 and math.abs(seal.y-95)<=1,"the stylus is at "..seal.x..","..seal.y)
    take()
    pen={window(120,150)}
    ticks(2);take()
    pen={window(205,95)}
    ticks();pen=nil;ticks();take()
    key("down","down","right");take()
    e.focus={button=2}
    key("z");take()
    ticks(3);take()
    ticks(4)
    e.focus=nil
    key("x");ticks(7);take()
    key("down","z");ticks(16)
    save("edit-"..name)
    open(24)
    key("select")
    for _=1,24 do ticks(8);if e.show then take() end end
    save("preview-"..name)
    for _=1,60 do if e.show or not e.active then ticks() end end
    assert(e.active,"decorating goes on")
    open(24)
    key("z");take()
    ticks(40);take()
    e:pointer(208,136);ticks(2);take()
    key("x")
    e:pointer(96,80);ticks();take()
    key("x")
    key("left","left","left","left","left","z","down","down","z");ticks(10)
    key("right");take()
    key("z");take()
    key("z")
    ticks(3)
    key("z","z");ticks(24)
    take()
    if e.party then
      key("z");take()
      key("z");take()
      key("z");ticks(16);take()
    end
    key("x");ticks(10)
    assert(not game.pc,"out of the editor")
    save("editor-"..name)
  end
  local function shop(name)
    open(6)
    game.menu=SealMart.new(game,function() game.menu=nil end,0)
    game.fieldPanel=true
    local m=game.menu
    local function press(key) m:keypressed(key);for _=1,400 do if not m.closed then m:update(1/60) end end end
    take();press("z");press("up");take()
    press("z");take()
    press("z");take()
    press("z");press("x")
    game.fieldPanel=nil
    save("shop-"..name)
  end
  for _,n in ipairs({2,1}) do
    dual(n==2)
    reset()
    editor(tostring(n))
    shop(tostring(n))
  end

  -- One's own capsule, then the one trainer in the game who has them.
  for name,start in pairs({own=function() game:startBattle(16,5,function() end) end,
    trainer=function() game:challenge("trainer",728,function() end) end}) do
    reset()
    p.party[1].capsule=name=="own" and 1 or nil
    open(30)
    start()
    local last
    for _=1,4000 do
      game:update(1/60)
      local b=game.battle
      local a=b and b.anim
      if a and a.seals and count<24 and a.frame>=a.open-4 and floor(a.frame/4)~=last then
        last=floor(a.frame/4)
        take()
      end
      if b and b.phase=="choose" then break end
    end
    assert(count>0,name)
    if name=="own" then
      -- The marks on the battle's own party screens.
      local b=game.battle
      b.panel=require("src.core.game4.battle.Panels").new(game.cart,p,"party",nil,b)
      for i,page in ipairs({"party","shift","summary","moves"}) do
        b.panel.page,b.panel.selected,b.panel.mon=page,i==2 and 2 or 1,b.panel.mons[i==2 and 2 or 1]
        take()
      end
    end
    save("battle-"..name)
    game.battle=nil
  end
  print("heartgold_seals: ok")
end
