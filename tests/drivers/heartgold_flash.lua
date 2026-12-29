-- Pictures of Flash in the Dark Cave, on one screen and on two, and of Mt.
-- Mortar and Routes 45 and 46. The maps are opened for this, whatever the
-- region file says. Use a fresh, imported test identity.
--   HG_FLASH_OUT=/out hg-driver tests/drivers/heartgold_flash.lua
return function(game)
  assert((os.getenv("POKEPORT_IDENTITY") or ""):match("^heartgold%-test%-"))
  local out=assert(os.getenv("HG_FLASH_OUT"),"set HG_FLASH_OUT")
  local Maps=require("src.core.game4.Maps")
  local Profile=require("src.core.game4.Profile")
  for id,row in pairs(Maps.all) do if Maps.region[id]=="johtoextra" then Maps[id]=row end end
  package.loaded["src.core.game4.World"]=nil
  game.world=require("src.core.game4.World").new(game.cart)
  game.scene=require("src.core.game4.Scene").new(game.cart,game.world)
  game.strict,game.title=true,nil
  game.world.random=function() return 100 end
  function game.audio.effectPlaying() return false end
  local at=game.scene.lighting.at
  function game.scene.lighting:at(kind) return at(self,kind,12*3600) end
  local function place(map,x,z,dir,behind)
    local p=Profile.new(0,"Ethan")
    p.map,p.x,p.z,p.dir=map,x,z,dir
    p.starter,p.level,p.dex,p.delivered,p.eggReturned,p.towerCleared=155,20,true,true,true,true
    p.party,p.box={{species=157,level=40,hp=120,maxHp=120,friendship=70,moves={33,148},isStarter=true}},{}
    Profile.prepare(p)
    p.trainers=setmetatable({},{__index=function() return true end})
    game.player=p
    game.world:setPlayer(p)
    game:place()
    game.events.thread,game.events.checkFrame,game.dialog,game.pages=nil,nil,nil,{}
    game.fade,game.areaTimer,game.toastTimer=nil,0,0
    game.motion,game.slide=nil,nil
    p.map,p.x,p.z,p.dir=map,x,z,dir
    game.follower=behind and {x=behind[1],z=behind[2],y=p.y,dir=dir} or nil
    game.world.flashing=nil
    return p
  end
  local function save(canvas,name)
    local f=assert(io.open(out.."/"..name..".png","wb"))
    f:write(canvas:newImageData():encode("png"):getString())
    f:close()
  end
  local function shot(name) game:draw();save(game.canvas,name) end
  -- One screen, and then the upper and the lower one of two.
  local function both(name)
    shot(name)
    game.dualScreen=true
    game:draw()
    save(game.canvas,name.."-upper")
    save(game.bottom,name.."-lower")
    game.dualScreen=nil
  end
  -- The whole script, one field update at a time. The partner stands behind.
  local function flash(name,behind)
    local p=place(176,8,12,"right",behind)
    game.time=4
    both(name.."-dark")
    game.events:begin(10013)
    local glow,text=0,false
    local want={[4]=true,[7]=true,[11]=true,[16]=true,[24]=true,[32]=true}
    for _=1,2000 do
      if game.dialog then
        game.textTime=1e7
        if not text then text=true;shot(name.."-text") end
        game:advance("z")
      end
      game:step(1/60)
      local show=game.motion
      if show and show.pictures and show.pictures[1] and glow<30 then glow=glow+1;shot((name.."-glow-%02d"):format(glow)) end
      local since=game.world.flashing and math.floor((game.time-game.world.flashing)*30+0.5)
      if want[since] then want[since]=nil;both((name.."-%02d"):format(since)) end
      if not game.events.thread then break end
    end
    assert(p.flags["2419"] and not game.events.thread,"Flash was used")
    both(name.."-lit")
  end
  flash("partner",{7,12})
  flash("banner")
  for _,q in ipairs({{176,27,20,"right"},{176,55,55,"up"},{123,16,13,"up"},{123,59,4,"left"},{47,650,199,"down"},
      {47,656,300,"down"},{48,620,345,"down"},{48,628,330,"down"},{119,45,49,"up"},{119,45,23,"up"},{250,50,72,"right"},
      {251,27,54,"up"},{252,41,19,"up"},{252,26,39,"up"}}) do
    local p=place(q[1],q[2],q[3],q[4])
    if q[1]==176 or q[1]==123 then p.flags["2419"]=true end
    shot(("map-%d-%d-%d"):format(q[1],q[2],q[3]))
  end
  print("HeartGold Flash: pictures of the Dark Cave, Mt. Mortar and Routes 45 and 46")
end
