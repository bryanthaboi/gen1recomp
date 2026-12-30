-- Pictures of any map, open or not. Use a fresh, imported test identity.
--   HG_MAPS_OUT=/out/maps HG_MAPS=221,225:8:5,340 HG_HOUR=12 hg-driver tests/drivers/heartgold_maps.lua
-- A map can name a tile and a direction (225:8:5:up). Without one the pictures
-- show its first three doors. HG_TIME is the field clock, for things that move.
return function(game)
  assert((os.getenv("POKEPORT_IDENTITY") or ""):match("^heartgold%-test%-"))
  local out = assert(os.getenv("HG_MAPS_OUT"),"set HG_MAPS_OUT")
  local hour, clock = tonumber(os.getenv("HG_HOUR") or 12), tonumber(os.getenv("HG_TIME") or 4)
  local Maps = require("src.core.game4.Maps")
  for id, row in pairs(Maps.all) do Maps[id] = row end
  package.loaded["src.core.game4.World"] = nil
  local World, Scene = require("src.core.game4.World"), require("src.core.game4.Scene")
  -- Files that the cache doesn't have yet come from the cartridge itself.
  local rom, whole = os.getenv("HEARTGOLD_ROM")
  local function cartridge()
    if not whole then
      local f = assert(io.open(rom,"rb"))
      whole = require("src.import.gen4.Cart").open(f:read("*a"))
      f:close()
    end
    return whole
  end
  local read = game.cart.read
  function game.cart.read(path)
    local ok, bytes = pcall(read,path)
    return ok and bytes or cartridge().read(path)
  end
  game.title = nil
  game.world = World.new(game.cart)
  game.scene = Scene.new(game.cart,game.world)
  game.world.random = function() return 100 end
  local lighting = game.scene.lighting
  if not pcall(lighting.at,lighting,2) then
    lighting.tables[2] = require("src.core.game4.field.Lighting").parse(cartridge().read("data/dun20_01light.txt"))
  end
  local at, date = lighting.at, os.date
  function lighting:at(kind) return at(self,kind,hour*3600) end
  os.date = function(format,...)
    local d = date(format,...)
    if format=="*t" then d.hour = hour end
    return d
  end
  local p = require("src.core.game4.Profile").new(0,"Ethan")
  p.map, p.x, p.z, p.dir = 74, 419, 470, "down"
  game.player = p
  game.world:setPlayer(p)
  game:place()
  local function shot(name)
    game:draw()
    local f = assert(io.open(out.."/"..name..".png","wb"))
    f:write(game.canvas:newImageData():encode("png"):getString())
    f:close()
  end
  local function stand(map, x, z, dir)
    local best
    for dz = -4, 4 do for dx = -4, 4 do
      local d = math.abs(dx)+math.abs(dz)
      if (not best or d<best[1]) and game.world:canStand(map,x+dx,z+dz) then best = {d,x+dx,z+dz} end
    end end
    p.map, p.x, p.z, p.dir, p.y = map, best and best[2] or x, best and best[3] or z, dir or "down", nil
    game.events.thread, game.events.checkFrame, game.dialog, game.pages = nil, nil, nil, {}
    game.motion, game.follower, game.fade, game.areaTimer, game.toastTimer = nil, nil, nil, 0, 0
    game.time = clock
  end
  local count = 0
  for item in (os.getenv("HG_MAPS") or "221,225,340,139,365,402,465"):gmatch("[^,]+") do
    local id, x, z, dir = item:match("^(%d+):?(%d*):?(%d*):?(%a*)$")
    id = assert(tonumber(id),"bad map "..item)
    game.world:allObjects(id)
    local spots = {{x=tonumber(x),z=tonumber(z)}}
    if not spots[1].x then
      spots = {}
      for i = 1, math.min(3,#game.world.events[id].warps) do spots[i] = game.world.events[id].warps[i] end
    end
    for _, spot in ipairs(spots) do
      stand(id,spot.x,spot.z,dir~="" and dir or nil)
      shot(("%03d-%d-%d-%02dh"):format(id,p.x,p.z,hour))
      count = count+1
    end
  end
  os.date = date
  print("HeartGold maps: "..count.." pictures")
end
