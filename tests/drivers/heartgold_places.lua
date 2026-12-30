-- One picture of every place between Goldenrod and Morty, with pixel checks
-- on the dark room in Ecruteak Gym. Use a fresh, imported test identity.
--   HG_PLACES_OUT=/out/places hg-driver tests/drivers/heartgold_places.lua
return function(game)
  assert((os.getenv("POKEPORT_IDENTITY") or ""):match("^heartgold%-test%-"))
  local out=assert(os.getenv("HG_PLACES_OUT"),"set HG_PLACES_OUT")
  local Profile=require("src.core.game4.Profile")
  local Gym=require("src.core.game4.EcruteakGym")
  game.strict=true
  game.title=nil
  game.world.random=function() return 100 end -- no wild battles
  local hour,at=12,game.scene.lighting.at
  function game.scene.lighting:at(kind) return at(self,kind,hour*3600) end
  local function place(map,x,z,dir)
    local p=Profile.new(0,"Ethan")
    p.map,p.x,p.z,p.dir=map,x,z,dir
    p.starter,p.level,p.dex,p.delivered,p.eggReturned,p.towerCleared=155,20,true,true,true,true
    p.trainers=setmetatable({},{__index=function() return true end})
    game.player=p
    game:place()
    -- These pictures are of places. Leave out any scene that starts there.
    game.events.thread,game.events.checkFrame,game.dialog,game.pages=nil,nil,nil,{}
    p.map,p.x,p.z,p.dir=map,x,z,dir
    game.fade,game.areaTimer,game.toastTimer=nil,0,0
    -- The nearest free tile, so nobody stands in a wall.
    local best
    for dz=-3,3 do for dx=-3,3 do
      local d=math.abs(dx)+math.abs(dz)
      if (not best or d<best[1]) and game.world:canStand(map,x+dx,z+dz) then best={d,x+dx,z+dz} end
    end end
    assert(best,("no floor near %d/%d/%d"):format(map,x,z))
    p.x,p.z=best[2],best[3]
    return p
  end
  local function shot(name,time)
    game.time=time or 4
    game:draw()
    local image=game.canvas:newImageData()
    if name then
      local f=assert(io.open(out.."/"..name..".png","wb"))
      f:write(image:encode("png"):getString())
      f:close()
    end
    return image
  end
  local count=0
  local function view(name,map,x,z,dir,time)
    place(map,x,z,dir or "down")
    shot(name,time)
    count=count+1
  end

  -- The dark room first. It has the only new shader code.
  -- game.canvas may hold both screens, so count over the whole picture.
  local function lit(image)
    local n=0
    image:mapPixel(function(_,_,r,g,b,a) if r+g+b>0.06 then n=n+1 end return r,g,b,a end)
    return n
  end
  local p=place(80,17,41,"up")
  local on=lit(shot("80-gym-light",4))
  for tick=1,3 do
    game.world.snuff={id=2,size=tick+1}
    shot(tick==2 and "80-gym-light-shrinking" or nil,4)
  end
  game.world.snuff=nil
  Gym.state(p).out[1]=true
  local off=lit(shot("80-gym-light-out",4))
  place(135,15,10,"up")
  local other=lit(shot(nil,4))
  print("lit pixels: gym with light, light out, Violet Gym",on,off,other)
  assert(on>off+2000,"putting a light out must darken the room")
  assert(other>2*on,"other rooms stay bright")
  view("80-gym-entrance",80,16,51,"up")
  view("80-gym-second",80,18,33,"up",7)
  view("80-gym-third",80,10,31,"up",11)
  view("80-gym-fourth",80,11,22,"up",15)
  view("80-gym-morty",80,10,11,"up")

  local places={
    {"41-route37-south",41,390,221},{"41-route37-mid",41,390,205},{"41-route37-north",41,390,195},
    {"40-route36-north-edge",40,390,226,"up"},{"78-ecruteak-south",78,386,186},
    {"78-ecruteak-gym",78,376,186,"up"},{"78-ecruteak-center",78,397,186,"up"},
    {"78-ecruteak-theater",78,397,176,"up"},{"78-ecruteak-mart",78,406,176,"up"},
    {"78-ecruteak-tower",78,376,152,"up"},{"78-ecruteak-barrier",78,392,156,"up"},
    {"78-ecruteak-west-gate",78,361,167,"left"},{"78-ecruteak-east-gate",78,412,176,"right"},
    {"79-mart",79,5,9,"up"},{"81-center",81,8,14,"up"},{"131-center-lower",131,11,10},
    {"83-barrier",83,9,8,"up"},{"84-house",84,5,6,"up"},{"85-house",85,5,6,"up"},
    {"86-theater-door",86,7,15,"up"},{"86-theater-stage",86,7,9,"up"},
    {"7-tower-door",7,15,24,"up"},{"7-tower-mid",7,15,14,"up"},{"7-tower-stairs",7,21,15,"right"},
    {"217-tower-stairs",217,22,17,"left"},{"217-tower-middle",217,14,16,"up"},{"217-tower-west",217,7,8,"up"},
    {"112-radio-tower",112,8,10,"up"},{"182-bike-shop",182,6,8,"up"},{"101-gate",101,5,8,"up"},
    {"102-gate",102,14,7,"up"},{"104-gate",104,5,7,"right"},{"96-park-tall-grass",96,30,40},
  }
  for _,v in ipairs(places) do view(unpack(v)) end
  hour=22
  view("78-ecruteak-night",78,386,176)
  view("41-route37-night",41,390,205)
  -- Two ground polygons meet here on a line that runs through the middle of
  -- one pixel. It used to stay black.
  hour=12
  local azalea=place(74,406,462,"up")
  assert(azalea.x==406 and azalea.z==462,"someone stands on the Azalea tile")
  local r,green,b=shot("74-azalea-seam",4):getPixel(239,152)
  assert(r+green+b>0.1,"a pinhole in the ground of Azalea Town")
  count=count+1

  -- Surfing: on open sea, a clear pond and a cave lake, then getting on.
  hour=12
  local swims={{"73-surf-down",73,476,236,"down"},{"73-surf-up",73,476,236,"up"},{"36-surf-left",36,471,357,"left"},
    {"38-surf-right",38,357,410,"right"},{"99-surf-down",99,7,53,"down"}}
  for i,v in ipairs(swims) do
    local map,x,z,dir=unpack(v,2)
    local p=place(73,471,232,dir)
    p.map,p.x,p.z,p.travel,p.y=map,x,z,"surf",nil
    assert(game.world:canStand(map,x,z,nil,{travel="surf"}),v[1].." is not on water")
    shot(v[1],4+(i%3)*0.2)
    count=count+1
  end
  local p=place(73,471,232,"right")
  game.world.mount={x=472,z=232,dir="right"}
  shot("73-surf-boarding",4)
  game.world.mount=nil
  count=count+1
  print("HeartGold places: "..count.." pictures and the dark room passed")
end
