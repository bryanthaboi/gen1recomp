-- Pictures of Viridian City, Pallet Town and the routes around them, of Oak's
-- call, his Lab with HM08, the three Balls and the rating, and of the Trainer
-- House with a whole battle, from the real scripts. The maps are opened for
-- this even while their region file is shut. Use a fresh, imported test
-- identity. HG_ONLY picks parts by name, HG_DUAL=1 adds the lower screen.
--   HG_OUT=/out/viridian hg-driver tests/drivers/heartgold_viridian.lua
return function(game)
  assert((os.getenv("POKEPORT_IDENTITY") or ""):match("^heartgold%-test%-"))
  local out=assert(os.getenv("HG_OUT"),"set HG_OUT")
  local only=os.getenv("HG_ONLY")
  require("tests.gen4.support.viridian")
  -- World lists the open maps when it is loaded.
  package.loaded["src.core.game4.World"]=nil
  local World,Scene=require("src.core.game4.World"),require("src.core.game4.Scene")
  local Profile=require("src.core.game4.Profile")
  local date,wday,hour=os.date,4,12
  os.date=function(format,time)
    local now=date(format,time)
    if format=="*t" and not time then now.wday,now.hour,now.min=wday,hour,0 end
    return now
  end
  game.dualScreen=os.getenv("HG_DUAL")=="1"
  local p
  local function begin(girl)
    p=Profile.new(girl and 97 or 0,girl and "Lyra" or "Ethan")
    p.map,p.x,p.z,p.dir=50,1032,263,"down"
    p.starter,p.money,p.rivalName=157,20000,"Silver"
    p.party={{species=157,level=60,moves={53,89,157,9}}}
    p.badges,p.flags,p.vars=0,{},{}
    p.seen,p.caught,p.inventory=p.seen or {},p.caught or {},p.inventory or {}
    for i=0,15 do Profile.giveBadge(p,i) end
    for _,id in ipairs({0x12A,0x185,2404,0x9B5}) do p.flags[tostring(id)]=true end
    require("src.core.game4.battle.Roster").prepare(game.cart,p)
    game.title,game.player=nil,p
    game.world=World.new(game.cart)
    game.scene=Scene.new(game.cart,game.world)
    game.world.random=function() return 100 end
    game.world:setPlayer(p)
    game:place()
  end
  -- The clock here runs ahead of the sound.
  game.audio.fanfarePlaying=function() return false end
  game.audio.effectPlaying=function() return false end
  local n=0
  local function shot(name)
    game:draw()
    n=n+1
    for i,canvas in ipairs({game.canvas,game.dualScreen and game.bottom or nil}) do
      local f=assert(io.open(("%s/%02d-%s%s.png"):format(out,n,name,i==2 and "-lower" or ""),"wb"))
      f:write(canvas:newImageData():encode("png"):getString())
      f:close()
    end
  end
  local function speak() return game.dialog and not game:isPrinting() end
  local function quiet()
    return not game.events.thread and not game.motion and not game.dialog and not game.battle
      and not game.fade and not game.shade and not game.pc and not game.list
  end
  -- Plays on until nothing is left to do, with a picture of each new message.
  local function play(name,pick,most)
    local seen,count={},0
    local function picture(key)
      if not name or seen[key] then return end
      seen[key],count=true,count+1
      if count<=(most or 6) then shot(name..count) end
    end
    for i=1,60*240 do
      if game.list then
        picture(game.list)
        for _=2,pick and pick(game.list) or #game.list.items do game:action("down") end
        game:action("z")
      elseif game.namingScreen then game:keypressed("escape");game:update(1/30);game:keypressed("z")
      elseif speak() then picture(game.dialog);game:action("z") end
      game:update(1/30)
      if i>20 and quiet() then return end
    end
    local e=game.events
    error(("The scene did not end: map %d %d,%d event %s message %s"):format(p.map,p.x,p.z,tostring(e.thread and e.id),tostring(game.dialog)))
  end
  local function go(map,x,z,dir,name,pick,most)
    p.map,p.x,p.z,p.dir,p.y=map,x,z,dir,nil
    game:place()
    -- As after a step: things on a table are not on this floor.
    p.y=game.world:height(map,x,z)
    play(name,pick,most)
    game.areaTimer=0
  end
  local function talk(name,pick,most) game:action("z");play(name,pick,most) end
  local function var(id,value) p.vars[tostring(id)]=value end
  local parts={}

  function parts.towns()
    begin()
    for _,at in ipairs({{50,1036,256},{50,1045,243},{49,1037,372},{49,1033,364},{9,1036,318},{27,950,268},{527,5,7}}) do
      go(at[1],at[2],at[3],"down");shot("map"..at[1])
    end
    hour=21;go(50,1036,256,"down");shot("night");hour=12
    for _,at in ipairs({{497,5,7},{498,8,12},{499,8,12},{501,8,14},{503,6,8},{504,5,8},{505,8,11},{506,7,6},{507,5,6}}) do
      go(at[1],at[2],at[3],"up");shot("room"..at[1])
    end
    p.surf=true;go(93,1040,420,"down");shot("sea");p.surf=nil
  end
  function parts.oak()
    begin()
    var(0x4096,1)
    p.flags[tostring(0x185)],p.flags[tostring(0x12A)]=nil,nil
    go(50,1032,263,"down","call")
    go(505,8,7,"up")
    talk("hm08",nil,3)
    go(49,1037,378,"down")
    p.flags[tostring(0x12A)]=true
    go(505,8,7,"up")
    for id=1,300 do p.seen[tostring(id)]=true;if id<=240 then p.caught[tostring(id)]=true end end
    local asked
    talk("rating",function(list)
      local pick=asked and #list.items or 1
      asked=true
      return pick
    end)
  end
  function parts.balls()
    begin(true)
    var(0x4131,1)
    for i=0x2FE,0x300 do p.flags[tostring(i)]=false end
    go(505,8,12,"up","balls")
    go(505,8,4,"up");shot("table")
    talk("squirtle")
    shot("taken")
  end
  function parts.house()
    begin()
    p.party={{species=150,level=50,moves={94,58,126,85}}}
    require("src.core.game4.battle.Roster").prepare(game.cart,p)
    go(499,11,4,"down")
    local fight=require("src.core.game4.TrainerHouse").fight
    local over
    local b=fight(game,function(result) over=result end)
    local seen,turn={},0
    for _=1,60*600 do
      if over then break end
      game:update(1/30)
      if b.message and b.message~=seen.last then seen.last=b.message;seen.wait=50 end
      if seen.wait then
        seen.wait=seen.wait-1
        if seen.wait==0 then
          seen.wait,turn=nil,turn+1
          if turn<=8 or b.visitor then shot("battle"..turn) end
        end
      elseif b.phase=="choose" then
        b.foe.hp=math.min(b.foe.hp,1)
        b:keypressed("z")
      else b:keypressed("z") end
    end
    assert(over,"The battle did not end")
    shot("after")
  end

  for _,name in ipairs({"towns","oak","balls","house"}) do
    if not only or only:find(name,1,true) then parts[name]() end
  end
  print("HeartGold Viridian City: "..n.." pictures")
end
