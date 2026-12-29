-- Pictures of Mahogany Gym: its three rooms, and a block of ice on its way
-- from the knock until it freezes to another. Needs the region open. Use a
-- fresh, imported test identity.
--   HG_ICE_OUT=/out hg-driver tests/drivers/heartgold_ice.lua
return function(game)
  assert((os.getenv("POKEPORT_IDENTITY") or ""):match("^heartgold%-test%-"))
  local out=assert(os.getenv("HG_ICE_OUT"),"set HG_ICE_OUT")
  local Profile=require("src.core.game4.Profile")
  local Gym=require("src.core.game4.MahoganyGym")
  assert(game.world.names[397],"Mahogany is not open")
  game.strict,game.title=true,nil
  game.world.random=function() return 100 end
  local at=game.scene.lighting.at
  function game.scene.lighting:at(kind) return at(self,kind,12*3600) end
  local function place(map,x,z,dir)
    local p=Profile.new(0,"Ethan")
    p.map,p.x,p.z,p.dir=map,x,z,dir
    p.starter,p.level,p.dex,p.delivered,p.eggReturned,p.towerCleared=155,20,true,true,true,true
    p.party,p.box={{species=157,level=40,hp=120,maxHp=120,friendship=70,moves={33,43},isStarter=true}},{}
    Profile.prepare(p)
    p.trainers=setmetatable({},{__index=function() return true end})
    game.player=p
    game:place()
    game.events.thread,game.events.checkFrame,game.dialog,game.pages=nil,nil,nil,{}
    game.fade,game.areaTimer,game.toastTimer=nil,0,0
    game.follower,game.motion,game.slide,game.ice=nil,nil,nil,nil
    p.map,p.x,p.z,p.dir=map,x,z,dir
    return p
  end
  local time=4
  local function shot(name)
    game.time=time
    game:draw()
    local image=game.canvas:newImageData()
    local f=assert(io.open(out.."/"..name..".png","wb"))
    f:write(image:encode("png"):getString())
    f:close()
    return image:getString()
  end
  -- Plays what a press sets off, one update at a time.
  local function press(dir,each)
    game:walk(dir)
    for n=1,400 do
      if game.motion then time=time+1/30;game:updateMotion(1/30)
      elseif game.slide then game:slideOn()
      else break end
      if each then each(n) end
    end
  end
  place(397,4,18,"up");shot("room-1")
  place(396,6,14,"up");shot("room-2")
  place(140,5,18,"up");shot("room-3")
  place(140,7,5,"up");shot("pryce")
  local p=place(397,4,18,"up")
  press("up");press("up")
  local pushed
  press("up",function(n)
    local m=game.motion
    if not m then return end
    if not m.block then
      if n%8==0 then shot(("slide-%03d"):format(n)) end
    else
      pushed=pushed or n
      if (n-pushed)%6==0 then shot(("push-%03d"):format(n)) end
    end
  end)
  assert(pushed,"Nothing was pushed")
  shot("frozen")
  local frozen=0
  for _,o in ipairs(game.world:allObjects(p.map)) do
    if o.sprite==Gym.sprite and not Gym.loose(o) then frozen=frozen+1 end
  end
  assert(frozen==2,"Two blocks freeze together")
  print("HeartGold ice: pictures of the Gym and of a push")
end
