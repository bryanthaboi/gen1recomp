-- Pictures of the Dress-Up Shop, the Trainer Card, the signature and the
-- Pokégear's backgrounds, both screens on top of each other. Use a fresh,
-- imported test identity.
--   HG_FASHION_OUT=/out hg-driver tests/drivers/heartgold_fashion.lua
-- HG_FASHION_ONLY names some of dress, wall, card, sign and gear.
-- HG_FASHION_SINGLE shows one screen.
return function(game)
  assert((os.getenv("POKEPORT_IDENTITY") or ""):match("^heartgold%-test%-"))
  local out=assert(os.getenv("HG_FASHION_OUT"),"set HG_FASHION_OUT")
  local only=os.getenv("HG_FASHION_ONLY")
  local Profile=require("src.core.game4.Profile")
  local Roster=require("src.core.game4.battle.Roster")
  game.strict,game.title=true,nil
  local p=Profile.new(0,"Ethan")
  p.map,p.x,p.z,p.dir=33,665,404,"up"
  p.starter,p.trainerId=155,4242
  p.party={{species=155,level=20,moves={33,52},isStarter=true},{species=25,level=20,moves={33},pid=7,gender=0}}
  Roster.prepare(game.cart,p)
  p.accessories={}
  for id=0,99 do p.accessories[tostring(id)]=id<61 and 1+id%3 or 1 end
  Profile.get(p,"fashion").backdrops={0,4,9,13,17,2,3,5,6,7}
  game.player=p
  game:place()
  game.fade,game.areaTimer=nil,0
  if game.events then game.events.thread=nil end
  game.dualScreen=os.getenv("HG_FASHION_SINGLE")==nil
  game.stylus=true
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
    print("FASHION",name)
  end
  local function run(n)
    for _=1,n do
      if game.menu then game.menu:update(1/60) end
      if game.pc then game.pc:update(1/60) end
      if game.audio then game.audio:update(1/60) end
    end
  end
  local rest
  local function key(k,n) game.pc:action(k); run(n or 60) end
  local function down(x,y) game.pc:pointer(x,y); rest={x,y}; run(1) end
  local function up(n) rest=nil; run(n or 10) end
  local function watch() game.pc.touching=function() if rest then return rest[1],rest[2] end end end
  local function wanted(name) return not only or only:find(name,1,true) end

  if wanted("dress") then
    local DressUp=require("src.core.game4.DressUp")
    local e=DressUp.open(game,p.party[2],true)
    watch()
    run(9) picture("dress-01-in") run(150) picture("dress-02-explained")
    if game.dualScreen then
      while e.above do key("z",200) end
    else
      while e.above do key("z",200) end
    end
    picture("dress-03-tray")
    local function put(x,y,still)
      local item=e.pages[0][e.at[0]][1]
      for i=0,item.w*item.h-1 do
        local dx,dy=i%item.w,math.floor(i/item.w)
        if dx>=item.w/2 and dy>=item.h/2 and item.picture:solid(dx,dy) then
          down(item.x+dx,item.y+dy)
          item=e.carry.item
          rest={x-item.w/2+dx,y-item.h/2+dy}
          run(2)
          if still then picture(still) end
          return up()
        end
      end
    end
    put(192,40,"dress-04-dragged") put(170,70) put(220,110)
    picture("dress-05-put")
    down(60,160) run(1) picture("dress-06-page") run(2) picture("dress-07-falling") run(3) picture("dress-08-falling")
    up(20) picture("dress-09-next")
    key("down",20) put(192,20) key("down",20) put(200,80) picture("dress-10-more")
    down(150,170) up() picture("dress-11-backdrops")
    down(56,40) picture("dress-12-backdrop") up()
    key("z",18) picture("dress-13-done") run(20) picture("dress-14-slides") run(60) picture("dress-15-question")
    run(17) picture("dress-16-waves")
    key("z",14) picture("dress-17-save") key("z",60)
    p.fashion.pictures["1"].word=25
    DressUp.show(game,0) run(12) picture("wall-1") key("z",30)
    game.stylus=false
    DressUp.open(game,p.party[1],false)
    watch() run(14) key("r",2) picture("dress-20-hand") key("z",2) picture("dress-21-held")
    game.pc=nil
    game.stylus=true
  end

  local Card=require("src.core.game4.TrainerCard")
  if wanted("card") then
    p.money,p.playtime,p.dex,p.flags=48210,37*3600+300,true,p.flags or {}
    p.badgeSet={}
    for id=0,4 do p.badgeSet[tostring(id)]=true end
    p.records={["2"]=5321}
    Card.open(game)
    run(5) picture("card-01-opens") run(20) picture("card-02-front")
    game.pc:action("right") run(6) picture("card-03-turns") run(30) picture("card-04-back")
    key("x",20)
    for id=0,7 do p.badgeSet[tostring(id)]=true end
    Card.open(game) run(20) picture("card-05-johto") key("x",20)
    p.sprite,p.flags["2404"],p.flags["241"],p.debut=97,true,true,"2026-12-24 18:05"
    for id=0,15 do p.badgeSet[tostring(id)]=true end
    Card.open(game) run(45) picture("card-06-kanto") key("right",30) picture("card-07-debut") key("x",20)
    p.sprite=0
  end
  if wanted("sign") then
    p.flags=p.flags or {}
    Card.open(game) run(20) key("right",30)
    down(50,180) up(100) picture("sign-01-question")
    key("z",60) watch()
    down(60,90)
    for i=0,60 do rest={60+2*i,100+math.floor(18*math.sin(i/4))}; run(1) end
    up() picture("sign-02-written")
    down(230,180) up(2) picture("sign-03-pressed") run(100) picture("sign-04-question")
    key("z",80) picture("sign-05-signed")
    key("z",200) key("z",200) picture("sign-06-again") key("x",12)
    if game.dualScreen then key("x",20) else key("left",3) picture("card-08-case") key("x",20) end
  end
  if wanted("gear") then
    p.gear,p.mapCard,p.radioCard,p.contacts=true,true,true,{["0"]=true,["1"]=true}
    p.flags,p.map=p.flags or {},60
    local Menu=require("src.core.game4.FieldMenu")
    game.menu=Menu.new(game)
    game.menu.cursor=4
    game.menu:action(game,"z")
    local gear=assert(game.menu.panel,"The Pokégear didn't open")
    local Strip=require("tests.gen4.support.gear")
    local function press(k,n) gear:keypressed(k); run(n or 30) end
    picture("gear-01-phone")
    Strip.to(gear,"settings") picture("gear-02-settings")
    press("right") press("down") picture("gear-03-cursor")
    press("z") picture("gear-04-menu")
    press("z",15) picture("gear-05-closes") run(30) picture("gear-06-changed")
    Strip.to(gear,"radio") picture("gear-07-radio")
    Strip.to(gear,"map") picture("gear-08-map")
    -- Only once the Map Card can be walked on.
    if type(gear.map)=="table" then
      local map=gear.map
      local here=tostring(map:place().map)
      press("z",3) picture("marks-01-dims") run(30) picture("marks-02-page")
      press("z") press("right") press("z") picture("marks-03-icon") press("x")
      press("right") press("z",60) picture("marks-04-words")
      -- Out again without a word.
      key("x",30) key("up",5) key("z",60)
      p.mapMarks[here]={icons={["1"]=1,["2"]=4,["4"]=7},words={["1"]=25,["4"]=600}}
      press("z") picture("marks-05-bin") press("x")
      local marks=map.marks
      marks.touching=function() if rest then return rest[1],rest[2] end end
      rest={136,32} marks:pointer(136,32) run(2)
      rest={72,82} run(2) picture("marks-06-carried")
      rest={136,34} run(2) rest=nil run(3)
      press("x") press("x",60) press("up",10) press("down",10) picture("marks-07-map")
      press("select",20) picture("marks-08-large")
    end
    game.menu=nil
  end
end
