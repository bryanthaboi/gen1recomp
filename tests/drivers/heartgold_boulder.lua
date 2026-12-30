-- Pictures of Route 44 and the Ice Path: every floor, a boulder on its way,
-- how it goes down its hole, and where it lies afterwards. Needs the region
-- open. Use a fresh, imported test identity.
--   HG_BOULDER_OUT=/out hg-driver tests/drivers/heartgold_boulder.lua
return function(game)
  assert((os.getenv("POKEPORT_IDENTITY") or ""):match("^heartgold%-test%-"))
  local out=assert(os.getenv("HG_BOULDER_OUT"),"set HG_BOULDER_OUT")
  local Profile=require("src.core.game4.Profile")
  assert(game.world.names[237],"The Ice Path is not open")
  game.strict,game.title=true,nil
  game.world.random=function() return 100 end
  -- Pictures take longer than sounds do, so nothing waits for one.
  function game.audio.effectPlaying() return false end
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
      if each and game.motion then each(n) end
    end
  end
  place(46,600,170,"right");shot("route-44")
  place(120,11,57,"up");shot("1f-entrance")
  place(120,46,10,"right");shot("1f-hm07")
  place(120,55,27,"down");shot("1f-kimono")
  place(237,18,14,"up");shot("b1f")
  place(238,12,15,"up");shot("b2f-before")
  place(239,5,12,"down");shot("b3f")
  local after=place(238,12,15,"up")
  after.flags["490"],after.flags["494"]=true,false
  game.world:resetObjects(238)
  shot("b2f-after")
  local p=place(237,10,14,"up")
  p.flags["2402"]=true
  game.follower={x=10,z=15,y=p.y,dir="up"}
  press("up",function(n) if n%4==0 then shot(("push-%03d"):format(n)) end end)
  local boulder=game.world:object(237,0)
  assert(boulder.x==10 and boulder.z==12,"Pushed one tile")
  -- The last push, and the scene of the fall.
  boulder.x,boulder.z=11,9
  p.x,p.z,p.dir,game.follower=11,8,"down",nil
  press("down",function(n) if n%8==0 then shot(("last-%03d"):format(n)) end end)
  assert(boulder.hidden and p.flags["490"] and p.flags["494"]==false,"Down the hole")
  for n=1,240 do
    time=time+1/30
    game.time=time
    game.events:update(1/30)
    if n%8==1 and n<60 then shot(("fall-%03d"):format(n)) end
    if game.dialog then break end
  end
  assert(game.dialog,"The boulder fell down")
  game.textTime=1e7
  shot("fell")
  print("HeartGold boulder: pictures of the Ice Path and of a push")
end
