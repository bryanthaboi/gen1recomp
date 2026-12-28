-- Pictures of the Apricorn Box, a glass of Aprijuice, the Performance page of
-- the summary, a shaken Apricorn tree, the track suit and the juice stand,
-- both screens on top of each other. Use a fresh, imported test identity.
--   HG_JUICE_OUT=/out hg-driver tests/drivers/heartgold_juice.lua
-- HG_JUICE_ONLY names some of box, kurt, drink, party, summary, tree, suit,
-- maximo and stand. HG_JUICE_SINGLE shows one screen.
return function(game)
  assert((os.getenv("POKEPORT_IDENTITY") or ""):match("^heartgold%-test%-"))
  local out=assert(os.getenv("HG_JUICE_OUT"),"set HG_JUICE_OUT")
  local only=os.getenv("HG_JUICE_ONLY")
  local Aprijuice=require("src.core.game4.Aprijuice")
  local Maps=require("src.core.game4.Maps")
  local Profile=require("src.core.game4.Profile")
  local Roster=require("src.core.game4.battle.Roster")
  for id=280,287 do Maps[id]=Maps.all[id] end
  -- World noted what was open when it was loaded.
  local World=require("src.core.game4.World")
  for i=1,20 do
    local name,maps=debug.getupvalue(World.cell,i)
    if name=="maps" then for id=280,287 do maps[id]=Maps.all[id] end end
  end
  -- Files that no open region needs aren't in the cache.
  local whole
  local read=game.cart.read
  function game.cart.read(path)
    local ok,bytes=pcall(read,path)
    if ok and bytes then return bytes end
    if not whole then
      local file=assert(io.open(os.getenv("HEARTGOLD_ROM") or "/rom/heartgold.nds","rb"))
      whole=require("src.import.gen4.Cart").open(file:read("*a"))
      file:close()
    end
    return whole.read(path)
  end
  local date=os.date
  os.date=function(format,time)
    local now=date(format,time)
    if format=="*t" and not time then now.hour=12 end
    return now
  end
  game.strict,game.title=true,nil
  local p
  local function player(map,x,z,dir)
    game.menu,game.dialog,game.fade,game.pages=nil,nil,nil,{}
    p=Profile.new(0,"Ethan")
    p.map,p.x,p.z,p.dir=map,x,z,dir
    p.starter,p.level,p.dex,p.delivered,p.eggReturned,p.towerCleared=155,20,true,true,true,true
    p.party={{species=155,level=20,moves={33,52},isStarter=true,pid=1234567},{species=16,level=20,moves={33,16},pid=99},
      {species=201,level=20,moves={237},form=3,pid=7}}
    Roster.prepare(game.cart,p)
    p.apricorns,p.money={["0"]=12,["1"]=3,["2"]=1,["4"]=99,["5"]=7,["6"]=2},50000
    p.inventory=p.inventory or {}
    p.inventory["468"]=1
    game.player=p
    game:place()
    p.flags["2455"],p.flags["2434"]=true,true
    game.fade,game.areaTimer,game.toastTimer=nil,0,0
    if game.events then game.events.thread=nil end
  end
  player(33,665,404,"up")
  game.dualScreen=os.getenv("HG_JUICE_SINGLE")==nil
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
    print("JUICE",name)
  end
  local function run(n) for _=1,n do if game.pc then game.pc:update(1/60) end end end
  local function key(k,n) game.pc:action(k); run(n or 60) end
  local function wanted(name) return not only or only:find(name,1,true) end
  local function state(v) p.aprijuice=v end
  local function made(news,queue,...)
    state({servings=3,queue=queue or {},since=0,aged=0,progress=60,news=news,mildness=112,flavors={...}})
  end

  if wanted("box") then
    Aprijuice.open(game) run(20) picture("box-01-how") run(200) picture("box-02-more") key("z",200) key("z",200) key("z",30)
    picture("box-03-empty")
    key("z",3) picture("box-04-grip") run(12) picture("box-05-lifted") run(30) picture("box-06-over")
    key("z",12) picture("box-07-in") run(30) picture("box-08-one") key("x",30)
    made(2,{0},24,10,0,4,0)
    Aprijuice.open(game) run(20) picture("box-09-taste") picture("box-10-improving") key("x",20) run(1)
    game.pc=nil
    made(3,{},24,10,0,4,0)
    Aprijuice.open(game) run(30) picture("box-11-changed") key("z",30)
    game.pc:pointer(190,120) run(30) picture("box-12-menu") key("down",10) key("z",40) picture("box-13-tasted") key("z",20)
    picture("box-14-juice")
    if not game.dualScreen then key("select",5) picture("box-15-above") end
    game.pc=nil
  end
  if wanted("kurt") then
    state(nil)
    Aprijuice.kurt(game) run(20) picture("kurt-1") key("z",10) key("right",3) picture("kurt-2-many")
    key("z",3) picture("kurt-3-ok") run(20) picture("kurt-4-sure")
    game.pc=nil
  end
  if wanted("party") then
    made(1,{},40,20,0,0,0)
    Aprijuice.pour(game,Aprijuice.own(p)) run(20) picture("party-1")
    game.pc=nil
  end
  if wanted("drink") then
    made(1,{},63,37,0,0,0)
    Aprijuice.pour(game,Aprijuice.own(p)) run(20) key("z",20) picture("drink-01")
    key("z",25) picture("drink-02-glass")
    for i=3,16 do run(22) picture(("drink-%02d"):format(i)) end
    for i=17,28 do run(16) picture(("drink-%02d"):format(i)); if game.pc and game.pc.more then key("z",1) end end
    game.pc=nil
  end
  if wanted("summary") then
    p.party[1].juice={70,30,0,0,-60}
    local s=require("src.core.game4.Summary").new(game.cart,p,p.party,1,function() game.menu=nil end)
    s.game,s.audio,game.menu,game.fieldPanel=game,game.audio,s,true
    for _=1,60 do s:update(1/60) end
    s.page,s.view=2,1
    for _=1,20 do s:update(1/60) end
    picture("summary-1")
    p.flags["2434"]=nil
    picture("summary-2-before")
    p.flags["2434"]=true
    game.menu,game.fieldPanel=nil,nil
  end
  if wanted("tree") then
    local Trees=require("src.core.game4.field.Trees")
    local tree
    for _,o in ipairs(game.world:allObjects(33)) do if o.sprite==Trees.bare then tree=o end end
    p.x,p.z,p.dir,p.y=tree.x,tree.z+1,"up",nil
    game.follower=nil
    picture("tree-1")
    local task=Trees.shake(game,tree)
    local function ticks(n) for _=1,n do task:update(1/30+1e-9);game.time=game.time+1/30 end end
    ticks(8) picture("tree-2-hero") ticks(24) picture("tree-3-shaken") ticks(4) picture("tree-4-shaken")
    ticks(36) picture("tree-5-out") ticks(5) picture("tree-6-falls") ticks(6) picture("tree-7-lands") ticks(20) picture("tree-8-bare")
    p.trees=nil
  end
  if wanted("suit") then
    player(281,22,12,"down")
    game.world.pose={sprite=407,suit=true}
    game.scene.zoom=nil
    picture("suit-1")
    p.dir,p.frame="left",1
    picture("suit-2")
    p.frame,game.world.pose=nil,nil
  end
  local function talk(name,count)
    for i=1,count do
      if game.dialog and not game.menu then game:action("z") end
      for _=1,70 do game:step(1/60) end
      picture(name..i)
      if game.pc then break end
    end
  end
  if wanted("maximo") then
    player(280,42,28,"up")
    p.flags["2434"]=nil
    p.z=game.events:mapData(280).tiles[1].z
    picture("maximo-0")
    game.events:begin(1)
    for _=1,40 do game:step(1/60) end
    talk("maximo-",10)
  end
  -- Last, for it stops in the middle of a talk.
  if wanted("stand") then
    player(280,22,25,"up")
    picture("stand-0")
    game.events:begin(16)
    for _=1,40 do game:step(1/60) end
    talk("stand-",6)
  end
  love.event.quit(0)
end
