-- Pictures of Blackthorn City and its Gym: the three platforms, and one of
-- them while it is pushed, turned, and stopped by a wall. Needs the region
-- open. Use a fresh, imported test identity.
--   HG_BLACKTHORN_OUT=/out hg-driver tests/drivers/heartgold_blackthorn.lua
return function(game)
  assert((os.getenv("POKEPORT_IDENTITY") or ""):match("^heartgold%-test%-"))
  local out=assert(os.getenv("HG_BLACKTHORN_OUT"),"set HG_BLACKTHORN_OUT")
  local Profile=require("src.core.game4.Profile")
  local Gym=require("src.core.game4.BlackthornGym")
  assert(game.world.names[141],"Blackthorn is not open")
  game.strict,game.title=true,nil
  game.world.random=function() return 100 end
  local at=game.scene.lighting.at
  function game.scene.lighting:at(kind) return at(self,kind,12*3600) end
  local function place(map,x,z,dir,poses)
    local p=Profile.new(0,"Ethan")
    p.map,p.x,p.z,p.dir=map,x,z,dir
    p.starter,p.level,p.dex,p.delivered,p.eggReturned,p.towerCleared=155,20,true,true,true,true
    p.party,p.box={{species=157,level=40,hp=120,maxHp=120,friendship=70,moves={33,43},isStarter=true}},{}
    Profile.prepare(p)
    p.trainers=setmetatable({},{__index=function() return true end})
    p.flags["512"]=true
    game.player=p
    game:place()
    game.events.thread,game.events.checkFrame,game.dialog,game.pages=nil,nil,nil,{}
    game.fade,game.areaTimer,game.toastTimer=nil,0,0
    game.follower,game.motion,game.slide=nil,nil,nil
    p.map,p.x,p.z,p.dir=map,x,z,dir
    p.recalled=map==Gym.map or nil
    for i,pose in pairs(poses or {}) do p.blackthornGym[i]={x=pose[1],z=pose[2],turn=pose[3]} end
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
  end
  -- One step onto a button, and a picture every so many updates of the ride.
  local function press(name,dir,every)
    game:walk(dir)
    local rides=0
    for _=1,200 do
      if game.motion then game:updateMotion(1/30) else game.events:update(1/30) end
      time=time+1/30
      if game.world.ride then
        if rides%every==0 then shot(("%s-%02d"):format(name,rides)) end
        rides=rides+1
      elseif not game.motion and not game.events.thread then break end
    end
    assert(rides>0 and not game.events.thread,"No ride: "..name)
    shot(name.."-end")
  end
  place(89,668,153,"up");shot("city")
  place(89,674,140,"up");shot("lake")
  place(Gym.map,13,84,"up");shot("entrance")
  place(Gym.map,13,77,"up");shot("platform-1")
  place(Gym.map,8,62,"up");shot("platform-2")
  place(Gym.map,14,37,"up");shot("platform-3")
  place(Gym.map,12,4,"up");shot("clair")
  for turn=0,3 do
    place(Gym.map,13,75,"up",{{13,75,turn}});shot("turn-"..turn)
  end
  place(Gym.map,12,76,"up");press("push","up",4)
  place(Gym.map,8,76,"up",{{8,75,0}});press("quarter","up",4)
  place(Gym.map,14,76,"up");press("knock","up",3)
  print("HeartGold Blackthorn: pictures of the city, the Gym and three rides")
end
