-- Pictures of the Hall of Fame: the registration, the save, the credits, the
-- PC's list, the record boards and the machine. Use a fresh, imported test
-- identity.
--   HG_CLEAR_OUT=/out/clear hg-driver tests/drivers/heartgold_credits.lua
-- HG_CLEAR=register,party,save,credits,list,boards,machine picks parts and
-- HG_DUAL=1 shows both screens, one below the other.
return function(game)
  assert((os.getenv("POKEPORT_IDENTITY") or ""):match("^heartgold%-test%-"))
  local out = assert(os.getenv("HG_CLEAR_OUT"),"set HG_CLEAR_OUT")
  local want = os.getenv("HG_CLEAR") or "register,party,save,credits,list,boards,machine"
  local function part(name) return (","..want..","):find(","..name..",",1,true) end
  local Maps = require("src.core.game4.Maps")
  for id,row in pairs(Maps.all) do Maps[id] = row end
  package.loaded["src.core.game4.World"] = nil
  local World,Scene = require("src.core.game4.World"),require("src.core.game4.Scene")
  local Credits = require("src.core.game4.Credits")
  local HallOfFame = require("src.core.game4.HallOfFame")
  local Identity = require("src.core.game4.Identity")
  local Roster = require("src.core.game4.battle.Roster")
  -- The boards' pictures aren't in older caches. They come from the cartridge.
  local rom,member,whole = os.getenv("HEARTGOLD_ROM"),game.cart.member
  function game.cart.member(self,path,n)
    if path ~= "a/2/6/0" or os.getenv("HG_PLAIN") then return member(self,path,n) end
    if not whole then
      local f = assert(io.open(rom,"rb"))
      whole = require("src.import.gen4.Cart").open(f:read("*a"))
      f:close()
    end
    return whole:member(path,n)
  end
  game.dualScreen = os.getenv("HG_DUAL") == "1"
  game.title,game.touchControls = nil,nil
  game.world = World.new(game.cart)
  game.scene = Scene.new(game.cart,game.world)
  game.world.random = function() return 100 end
  local p = require("src.core.game4.Profile").new(os.getenv("HG_GIRL") and 97 or 0,"Lyra")
  p.map,p.x,p.z,p.dir,p.playtime = 306,6,10,"up",3600*31+60*7
  p.starter = 154
  p.party = {}
  local function add(species,level,more)
    local mon = Identity.new(game.cart,species)
    mon.species,mon.level,mon.metLocation = species,level,177
    for k,v in pairs(more or {}) do mon[k] = v end
    p.party[#p.party+1] = mon
  end
  add(154,58,{isStarter=true,nickname="LEAFY",metLocation=126})
  add(99,44)
  add(250,70,{pid=p.trainerId}) -- in its other colours
  add(29,30,{otId=1,ot="KIM"})
  add(130,41,{eggLocation=2000})
  add(208,45,{fateful=true})
  game.player = p
  game.world:setPlayer(p)
  Roster.prepare(game.cart,p)
  game:place()
  game.events.thread,game.events.checkFrame = nil,nil
  local dir = out..(game.dualScreen and "/dual-" or "/")
  local function shot(name)
    game:draw()
    local image = game.canvas:newImageData()
    if game.dualScreen then
      local both = love.image.newImageData(512,768)
      both:paste(image,0,0,0,0,512,384)
      both:paste(game.bottom:newImageData(),0,384,0,0,512,384)
      image = both
    end
    local f = assert(io.open(dir..name..".png","wb"))
    f:write(image:encode("png"):getString())
    f:close()
    coroutine.yield()
  end
  local function run(ticks,untilThis)
    for i=1,ticks do
      game.pc:update(1/60)
      if untilThis and untilThis() then return i end
    end
    assert(not untilThis,"Waited too long")
  end
  function game.write() return true end
  function game.restart(g) g.pc = nil end

  local pc = HallOfFame.new(game,false)
  game.pc = pc
  run(2)
  local seen = 0
  if part("register") then
    for i=1,3 do
      run(700,function() local m = pc.scene.mon; return m and m ~= seen and m end)
      seen = pc.scene.mon
      local at = 0
      for _,t in ipairs(i == 3 and {60,200,380} or {8,40,92,100,190,197,230,280,330,500,505,511}) do
        run(t-at);at = t
        shot(("register%d-%03d"):format(i,t))
      end
    end
  end
  run(6000,function() return pc.scene.mons end)
  if part("party") then
    run(20);shot("party-000")
    for i=1,3 do run(12);shot("party-fly"..i) end
    run(300,function() return pc.scene.shown end)
    shot("party-flash")
    for i,t in ipairs({12,40,40,60,200}) do run(t);shot("party-"..i) end
    pc:action("z")
    run(4);shot("party-again1")
    run(30);shot("party-again2")
    run(30);shot("party-again3")
  end
  run(3000,function() pc:action("z");return pc.window end)
  if part("save") then
    run(40);shot("save-1")
    run(40);shot("save-2")
  end
  if part("credits") then
    pc.scene = nil
    local c = Credits.new(game,{girl=os.getenv("HG_GIRL") ~= nil})
    pc.scene = c
    local at = 0
    for _,t in ipairs({10,60,250,500,700,885,893,905,1000,1300,1600,1900,2300,2700,3100,3400,3700,4000,4400,4800}) do
      for _=at+1,t do c:tick() end
      at = t
      shot(("credits-%04d"):format(t))
    end
    repeat c:tick() until c.state == "theEnd"
    for _=1,20 do c:tick() end
    shot("credits-end")
  end
  game.pc = nil
  if part("list") then
    HallOfFame.add(p,true)
    p.party[1].level = 77
    HallOfFame.add(p)
    game.pc = require("src.core.game4.hall.Showcase").new(game,function() game.pc = nil end)
    run(30);shot("list-1")
    game.pc:action("right");game.pc:action("right")
    run(10);shot("list-2")
    game.pc:action("down");game.pc:action("down")
    run(4);shot("list-exit")
    game.pc:action("up");game.pc:action("right")
    run(6);shot("list-press")
    run(40);shot("list-3")
  end
  if part("boards") then
    p.records = {["10"]=321,["42"]=45678}
    game.pc = require("src.core.game4.hall.Rankings").new(game,1,1,function() game.pc = nil end)
    run(30);shot("boards-1")
    game.pc:action("select")
    run(4);shot("boards-2")
    game.pc:action("z")
    run(4);shot("boards-3")
  end
  game.pc = nil
  if part("machine") then
    local ops = require("src.core.game4.field.ops.League").ops
    local co = coroutine.create(function()
      ops[514].run({game=game,flush=function() end,get=function() return 6 end},0)
    end)
    local _,_,task = coroutine.resume(co)
    p.x,p.z = 6,6
    for i,t in ipairs({40,80,130,20,20}) do
      for _=1,t do if game.world.heal then task:update(1/60) end end
      shot("machine-"..i)
    end
  end
  love.event.quit()
end
