-- Pictures of Waterfall in the Tohjo Falls, up and down, of Rock Climb in
-- Cherrygrove City and on Route 38, and of the places between New Bark Town
-- and the League. Needs the region open. Use a fresh, imported test identity.
--   HG_WATERFALL_OUT=/out hg-driver tests/drivers/heartgold_waterfall.lua
return function(game)
  assert((os.getenv("POKEPORT_IDENTITY") or ""):match("^heartgold%-test%-"))
  local out=assert(os.getenv("HG_WATERFALL_OUT"),"set HG_WATERFALL_OUT")
  local Profile=require("src.core.game4.Profile")
  local Waterfall=require("src.core.game4.field.tiles.Waterfall")
  local Climb=require("src.core.game4.field.tiles.Climb")
  assert(game.world.names[126],"The Tohjo Falls are not open")
  game.strict,game.title=true,nil
  game.world.random=function() return 100 end
  -- Pictures take longer than sounds do, so nothing waits for one.
  function game.audio.effectPlaying() return false end
  function game.audio.cryPlaying() return false end
  local at=game.scene.lighting.at
  function game.scene.lighting:at(kind) return at(self,kind,12*3600) end
  local function place(map,x,z,dir,travel)
    local p=Profile.new(0,"Ethan")
    p.map,p.x,p.z,p.dir=map,x,z,dir
    p.starter,p.level,p.dex,p.delivered,p.eggReturned,p.towerCleared=155,50,true,true,true,true
    p.party,p.box={{species=160,level=50,hp=150,maxHp=150,friendship=70,moves={57,127,431},isStarter=true}},{}
    Profile.prepare(p)
    for i=0,15 do Profile.giveBadge(p,i) end
    p.vars[tostring(0x408A)],p.vars[tostring(0x4110)]=1,1
    p.trainers=setmetatable({},{__index=function() return true end})
    game.player=p
    game:place()
    game.events.thread,game.events.checkFrame,game.dialog,game.pages=nil,nil,nil,{}
    game.fade,game.areaTimer,game.toastTimer=nil,0,0
    game.follower,game.motion=nil,nil
    p.map,p.x,p.z,p.dir,p.travel=map,x,z,dir,travel
    p.y=game.world:height(map,x,z)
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
  -- One update at a time, with a picture after every so many.
  local function film(name,every)
    for n=0,600 do
      if not game.motion then return n end
      time=time+1/30
      game:updateMotion(1/30)
      if n%every==0 then shot(("%s-%03d"):format(name,n)) end
    end
    error("Endless "..name)
  end
  place(31,736,402,"right");shot("route-27")
  place(31,755,396,"down");shot("route-27-east")
  place(126,30,20,"up");shot("tohjo")
  local p=place(126,27,14,"up","surf")
  shot("below")
  Waterfall.ride(game);film("up",8)
  assert(p.z==12 and p.y==152,"On the water above")
  shot("above")
  game:walk("left");film("edge",2)
  p.dir="down"
  game:walk("down");film("down",8)
  assert(p.z==14 and p.y==8 and not game.world.effect,"Down again")
  shot("landed")
  p=place(126,24,12,"right")
  p.dir="right"
  p.y=64
  shot("ledge")
  game:walk("right");film("behind",4)
  shot("behind")
  Waterfall.ride(place(126,27,14,"up","surf") and game,game.player.party[1]);film("banner",12)
  -- The partner hops first, then the rock carries the player.
  p=place(67,525,392,"up")
  game.follower={x=525,z=393,y=p.y,dir="up"}
  shot("wall")
  Climb.go(game,1);film("climb-up",4)
  assert(p.z==389,"Up the wall")
  shot("climbed")
  p.dir="down"
  Climb.go(game,1);film("climb-down",6)
  p=place(42,297,180,"left")
  Climb.go(game,1);film("climb-left",6)
  place(30,913,392,"up");shot("route-26")
  place(30,910,297,"up");shot("league")
  place(299,11,9,"up");shot("gate")
  place(322,5,6,"up");shot("house-27")
  place(297,7,11,"up");shot("house-26")
  print("HeartGold waterfall: pictures of the falls, of Rock Climb and of the way to the League")
end
