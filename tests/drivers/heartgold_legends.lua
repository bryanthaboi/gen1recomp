-- Pictures of the Whirl Islands down to Lugia and of Cerulean Cave down to
-- Mewtwo, on one screen and on two. The maps are opened for this, whatever the
-- region files say. Use a fresh, imported test identity.
--   HG_LEGENDS_OUT=/out hg-driver tests/drivers/heartgold_legends.lua
return function(game)
  assert((os.getenv("POKEPORT_IDENTITY") or ""):match("^heartgold%-test%-"))
  local out=assert(os.getenv("HG_LEGENDS_OUT"),"set HG_LEGENDS_OUT")
  local Maps=require("src.core.game4.Maps")
  local Profile=require("src.core.game4.Profile")
  for id,row in pairs(Maps.all) do Maps[id]=row end
  package.loaded["src.core.game4.World"]=nil
  game.world=require("src.core.game4.World").new(game.cart)
  game.scene=require("src.core.game4.Scene").new(game.cart,game.world)
  game.strict,game.title=true,nil
  game.world.random=function() return 100 end
  function game.audio.effectPlaying() return false end
  local at=game.scene.lighting.at
  function game.scene.lighting:at(kind) return at(self,kind,12*3600) end
  local function save(canvas,name)
    local f=assert(io.open(out.."/"..name..".png","wb"))
    f:write(canvas:newImageData():encode("png"):getString())
    f:close()
  end
  local function shot(name) game:draw();save(game.canvas,name) end
  local function both(name)
    shot(name)
    game.dualScreen=true
    game:draw()
    save(game.canvas,name.."-upper")
    save(game.bottom,name.."-lower")
    game.dualScreen=nil
  end
  local function place(map,x,z,dir,flags,surf)
    local p=Profile.new(0,"Ethan")
    p.map,p.x,p.z,p.dir=map,x,z,dir
    p.starter,p.level,p.dex,p.delivered,p.eggReturned,p.towerCleared=155,60,true,true,true,true
    p.party,p.box={{species=157,level=60,hp=180,maxHp=180,friendship=70,moves={33,57},isStarter=true}},{}
    Profile.prepare(p)
    game.player=p
    game.world:setPlayer(p)
    -- The first visit fills in the flags of a new adventure. The second one
    -- does what the map's own scripts do on arrival, such as moving the monk.
    for _=1,2 do
      game:place()
      for _=1,60 do if game.events.thread or game.events.checkFrame then game:step(1/60) end end
      for id,on in pairs(flags or {}) do p.flags[tostring(id)]=on end
    end
    game.fade,game.areaTimer,game.toastTimer=nil,0,0
    game.motion,game.slide=nil,nil
    if surf then p.travel="surf";game.follower=nil end
    return p
  end
  -- Presses A and draws each step of the script that is asked for.
  local function talk(name,done)
    game:talk()
    local n,texts=0,0
    for tick=1,3000 do
      if game.battle or done and done() then break end
      if game.dialog and game.textTime and tick%4==0 then
        game.textTime=1e7
        texts=texts+1
        shot((name.."-text-%d"):format(texts))
        game:advance("z")
      end
      game:step(1/60)
      if game.world.legend and tick%24==0 and n<14 then n=n+1;shot((name.."-%02d"):format(n)) end
      if not (game.events.thread or game.dialog) then break end
    end
  end
  local only=os.getenv("HG_ONLY")
  for _,q in ipairs({
    {"sea",95,230,342,"down",nil,true},{"island",95,237,342,"up"},{"whirl-1f",121,37,24,"down"},{"whirl-1f-lit",121,37,24,"down",{[2419]=true}},
    {"whirl-b1f-lit",242,42,48,"down",{[2419]=true}},{"whirl-b2f",243,33,30,"right"},{"whirl-b2f-falls",243,25,21,"up"},
    {"whirl-b3f",486,16,28,"up"},{"basin",244,16,33,"up",{[579]=false}},
    {"lugia",244,16,18,"up",{[579]=false},true},{"lugia-west",244,13,18,"right",{[579]=false},true},{"lugia-gone",244,16,18,"up",{[579]=true},true},{"lugia-gone-down",244,16,19,"down",{[579]=true},true},
    {"cave-door",52,1290,109,"up",{[783]=true}},{"cave-1f",145,49,41,"up"},{"cave-1f-lit",145,49,41,"up",{[2419]=true}},
    {"cave-bridge",145,30,18,"up",{[2419]=true}},{"cave-2f-lit",450,56,18,"up",{[2419]=true}},
    {"cave-b1f",451,56,26,"up"},{"mewtwo",451,56,25,"up",{[2419]=true}},
  }) do if not only or q[1]:find(only) then
    place(q[2],q[3],q[4],q[5],q[6],q[7])
    game.time=4
    both(q[1])
  end end
  if only and not ("monk"):find(only) then return end
  place(243,36,29,"down",{[0x94]=true})
  game.time=4
  talk("monk")
  both("monk-aside")
  print("HeartGold legends: pictures of the Whirl Islands and Cerulean Cave")
end
