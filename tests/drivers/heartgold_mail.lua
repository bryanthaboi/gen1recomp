-- Pictures of letters, the word picker, the mailbox and the Berry Pots, both
-- screens on top of each other. Use a fresh, imported test identity.
--   HG_MAIL_OUT=/out hg-driver tests/drivers/heartgold_mail.lua
-- HG_MAIL_ONLY names some of letter, write, two, mailbox, party and pots.
-- HG_MAIL_SINGLE shows one screen.
return function(game)
  assert((os.getenv("POKEPORT_IDENTITY") or ""):match("^heartgold%-test%-"))
  local out=assert(os.getenv("HG_MAIL_OUT"),"set HG_MAIL_OUT")
  local only=os.getenv("HG_MAIL_ONLY")
  local Letter=require("src.core.game4.mail.Letter")
  local Mail=require("src.core.game4.Mail")
  local Profile=require("src.core.game4.Profile")
  local Roster=require("src.core.game4.battle.Roster")
  game.strict,game.title=true,nil
  local p=Profile.new(0,"Ethan")
  p.map,p.x,p.z,p.dir=33,665,404,"up"
  p.starter=155
  p.party={{species=155,level=20,moves={33,52},isStarter=true},{species=16,level=20,moves={33,16}},
    {species=201,level=20,moves={237},form=3}}
  Roster.prepare(game.cart,p)
  p.seen=p.seen or {}
  for i=1,60 do p.seen[tostring(i)]=true end
  game.player=p
  game:place()
  game.fade,game.areaTimer=nil,0
  if game.events then game.events.thread=nil end
  game.dualScreen=os.getenv("HG_MAIL_SINGLE")==nil
  local canvas=love.graphics.newCanvas(512,game.dualScreen and 768 or 384,{dpiscale=1})
  local function picture(name)
    game:draw()
    love.graphics.push("all")
    love.graphics.setCanvas(canvas)
    love.graphics.clear(0,0,0,1)
    love.graphics.setBlendMode("alpha","premultiplied")
    love.graphics.draw(game.canvas)
    if game.dualScreen then love.graphics.draw(game.bottom,0,384) end
    love.graphics.pop()
    local image=canvas:newImageData()
    local f=assert(io.open(out.."/"..name..".png","wb"))
    f:write(image:encode("png"):getString())
    f:close()
    image:release()
    print("MAIL",name)
  end
  local function run(n)
    for _=1,n do
      if game.menu then game.menu:update(1/60) end
      if game.pc then game.pc:update(1/60) end
      if game.audio then game.audio:update(1/60) end
    end
  end
  local function key(k,n) game.pc:action(k); run(n or 60) end
  local function wanted(name) return not only or only:find(name,1,true) end

  if wanted("letter") then
    for kind=0,11 do
      local letter=Mail.new(p,kind,1)
      letter.messages=Mail.kenya(game.cart).messages
      Letter.read(game,letter)
      run(30)
      picture("letter-"..kind)
      key("z")
    end
  end
  if wanted("write") then
    Letter.write(game,137,1,function() end)
    run(20) picture("write-1")
    key("down",10) key("down",10) key("down",16) picture("write-2-button")
    key("z",10) picture("write-3-empty") key("z",5)
    key("x",10) picture("write-4-typing") run(120) picture("write-5-quit") key("x",30)
    game.pc:pointer(100,40) run(40) picture("chat-1")
    key("right",10) picture("chat-2-next")
    key("z",12) picture("chat-3-opening") run(40) picture("chat-4-subjects")
    key("select",8) picture("chat-5-turning") run(30) picture("chat-6-letters")
    key("select",40) key("z",40) picture("chat-7-words")
    key("r",5) picture("chat-8-scroll") run(20) picture("chat-9-scrolled")
    key("z",80) picture("chat-10-word") key("down",10) picture("chat-11-finish") key("z",10) picture("chat-12-answer")
    key("z",60) picture("write-6-line")
    key("escape",10) key("z",60)
  end
  if wanted("two") then
    require("src.core.game4.mail.EasyChat").pick(game,{},2,function() end)
    run(20) picture("two-1") key("z",60) key("down",10) key("z",60) key("z",80) picture("two-2")
    game.pc=nil
  end
  local function letters(count)
    p.mailbox=nil
    for i=1,count do
      local letter=Mail.new(p,(i-1)%12,1)
      letter.messages=Mail.kenya(game.cart).messages
      letter.author,letter.gender=i%2==0 and "Lyra" or "Ethan",i%2==0 and 1 or 0
      Mail.file(game.cart,p,letter)
    end
  end
  -- From here on Bag.lua and Party.lua have to know about letters.
  local Inventory=require("src.core.game4.Inventory")
  if wanted("mailbox") then
    letters(12)
    require("src.core.game4.mail.Mailbox").open(game)
    run(20) picture("box-1")
    key("right",12) key("right",2) picture("box-2-turning") run(12) picture("box-3-second")
    key("left",12) key("left",12) key("down",12) key("z",150) picture("box-4-menu")
    key("z",30) picture("box-5-reading") key("x",20)
    key("z",150) key("down",4) key("z",100) picture("box-6-wipe") key("x",30)
    key("z",150) key("down",4) key("down",4) key("z",40) picture("box-7-party")
    key("z",100) picture("box-8-given") key("z",30) picture("box-9-less")
    key("x",30)
  end
  if wanted("party") then
    letters(0)
    local Party=require("src.core.game4.Party")
    local letter=Mail.new(p,3,1)
    letter.messages=Mail.kenya(game.cart).messages
    Mail.give(p.party[1],letter)
    game.menu=Party.new(game.cart,p,function() game.menu=nil end)
    game.menu.game,game.menu.audio=game,game.audio
    local function press(k,n) if game.pc then game.pc:action(k) else game.menu:keypressed(k) end; run(n or 10) end
    picture("party-1") press("z") picture("party-2-menu")
    press("down") press("down") press("z") picture("party-3-mail")
    press("z",30) picture("party-4-read") press("z",30)
    press("z") press("down") press("down") press("z") press("down") press("z",100) picture("party-5-pc")
    press("x",100) picture("party-6-bag") press("z",100) picture("party-7-taken") press("z")
    -- Now through the Bag: the writer comes first.
    Inventory.add(p,141,2)
    game.menu=require("src.core.game4.Bag").new(game.cart,p,function() game.menu=nil end)
    game.menu.game,game.menu.audio=game,game.audio
    game.menu:select(6) run(20) picture("bag-1") press("z") picture("bag-2-menu")
    press("z",30) picture("bag-3-paper") press("z",30)
    press("z") press("down") press("z",10) picture("bag-4-party") press("z",40) picture("bag-5-writer")
    game.menu=nil; game.pc=nil
  end
  if wanted("pots") then
    local BerryPots=require("src.core.game4.BerryPots")
    local now=1800000000
    BerryPots.clock=function() return now end
    p.berryPots=nil
    BerryPots.pass(game.cart,p)
    BerryPots.plant(game.cart,p,1,149)
    BerryPots.plant(game.cart,p,2,155) BerryPots.pot(p,2).stage=3
    BerryPots.plant(game.cart,p,3,160)
    local ripe=BerryPots.pot(p,3) ripe.stage,ripe.yield,ripe.minutes=5,6,900
    BerryPots.pot(p,1).water=0
    for _,id in ipairs({95,98,50,4}) do Inventory.add(p,id) end
    for id=149,156 do Inventory.add(p,id,3) end
    require("src.core.game4.mail.Pots").open(game)
    run(20) picture("pots-1")
    key("z",20) picture("pots-2-menu") key("z",30) picture("pots-3-water") run(5) key("right",10) picture("pots-4-on")
    run(100) picture("pots-5-done") key("z",10)
    key("right",10) picture("pots-6-third") key("z",10) picture("pots-7-ripe") key("z",25) picture("pots-8-picking")
    run(400) picture("pots-9-stored") key("z",10)
    key("right",10) key("z",10) picture("pots-10-empty") key("z",30) picture("pots-11-bag")
    key("right",10) key("z",10) picture("pots-12-use") key("z",30) picture("pots-13-mulch")
    key("z",10) key("z",10) key("z",30) picture("pots-14-berries")
    key("z",10) key("z",30) picture("pots-15-planted") key("z",10)
    now=now+86400 run(8) picture("pots-16-sparkle") run(40) picture("pots-17-grown")
    now=now+86400 run(48) picture("pots-18-later")
    key("x",30)
  end
  print("MAIL done")
  love.event.quit(0)
end
