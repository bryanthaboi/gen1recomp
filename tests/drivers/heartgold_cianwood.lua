-- Pictures of Cianwood City, the sea and the winch in the Gym, and pixel
-- checks that the falls run, run dry and run again on the next visit. Needs
-- the region open. Use a fresh, imported test identity.
--   HG_CIANWOOD_OUT=/out hg-driver tests/drivers/heartgold_cianwood.lua
return function(game)
  assert((os.getenv("POKEPORT_IDENTITY") or ""):match("^heartgold%-test%-"))
  local out=assert(os.getenv("HG_CIANWOOD_OUT"),"set HG_CIANWOOD_OUT")
  local Profile=require("src.core.game4.Profile")
  local Gym=require("src.core.game4.CianwoodGym")
  assert(game.world.names[Gym.map],"Cianwood is not open")
  game.strict,game.title=true,nil
  game.world.random=function() return 100 end -- no wild battles
  local at=game.scene.lighting.at
  function game.scene.lighting:at(kind) return at(self,kind,12*3600) end
  local function place(map,x,z,dir,travel)
    local p=Profile.new(0,"Ethan")
    p.map,p.x,p.z,p.dir=map,x,z,dir
    p.starter,p.level,p.dex,p.delivered,p.eggReturned,p.towerCleared=155,20,true,true,true,true
    p.trainers=setmetatable({},{__index=function() return true end})
    game.player=p
    game:place()
    game.events.thread,game.events.checkFrame,game.dialog,game.pages=nil,nil,nil,{}
    p.map,p.x,p.z,p.dir,p.travel=map,x,z,dir,travel
    game.fade,game.areaTimer,game.toastTimer=nil,0,0
    return p
  end
  local function shot(name,time)
    game.time=time
    game:draw()
    local image=game.canvas:newImageData()
    local f=assert(io.open(out.."/"..name..".png","wb"))
    f:write(image:encode("png"):getString())
    f:close()
    return image:getString()
  end
  place(75,176,334,"up");shot("beach",4)
  place(75,172,359,"up");shot("gym",4)
  place(94,252,268,"down");shot("route40",4)
  place(95,244,352,"right","surf");shot("route41",4.4)
  local p=place(139,10,3,"up")
  local running=shot("winch-running",4)
  assert(shot("winch-running",5)~=running,"the water stands still")
  local turn,tick=Gym.turn(game),0
  for _,n in ipairs({24,60,100,144}) do
    turn:update((n-tick)/30)
    tick=n
    shot(("winch-%03d"):format(n),4+n/30)
  end
  while not turn:update(1/30) do end
  p.vars[tostring(Gym.winch)]=1
  local dry=shot("winch-dry",4)
  assert(dry~=running,"the water still runs")
  place(139,10,3,"up")
  assert(shot("winch-again",4)==running,"the next visit looks different")
  print("HeartGold Cianwood: pictures, and the falls run, stop and run again")
end
