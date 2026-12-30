-- Pictures of people on the move in Violet City: one walk from tile to tile,
-- every other update. HEARTGOLD_WANDER_FRAMES names a folder for them.
return function(game)
  assert((os.getenv("POKEPORT_IDENTITY") or ""):match("^heartgold%-test%-"))
  local Profile=require("src.core.game4.Profile")
  local Wander=require("src.core.game4.field.Wander")
  local p=Profile.new(0,"ETHAN")
  p.map,p.x,p.z,p.dir=73,1,1,"down"
  p.starter,p.level,p.delivered,p.eggReturned=155,5,true,true
  game.strict,game.title,game.player,game.speedOverride=true,nil,p,1
  game.options.heartgoldZoom,game.options.dualScreen=0,false
  -- Stand three tiles below somebody who walks.
  local someone
  for _,o in ipairs(game.world:allObjects(73)) do
    if o.movement==3 and game.world:canStand(73,o.x,o.z+3) then someone=o.id;p.x,p.z=o.x,o.z+3;break end
  end
  assert(someone,"Nobody walks in Violet City")
  game:applyOptions()
  game:place()
  game.fade,game.areaTimer=nil,0
  game.events.checkFrame=nil
  local path=os.getenv("HEARTGOLD_WANDER_FRAMES")
  local shots=0
  local function render()
    game:draw()
    local image=game.canvas:newImageData()
    if path then
      local f=assert(io.open(("%s/%02d.png"):format(path,shots),"wb"))
      f:write(image:encode("png"):getString())
      f:close()
    end
    shots=shots+1
    local pixels=image:getString()
    image:release()
    return pixels
  end
  local o=game.world:object(73,someone)
  local seen,before={},nil
  for i=1,3000 do
    game:step(1/30)
    if game.events.thread then error("A scene began: "..tostring(game.events.id)) end
    if o.from and i%2==0 then
      local now=render()
      assert(now~=before,"the picture moves")
      before=now
      seen[o.dir]=(seen[o.dir] or 0)+1
      if shots>=16 then break end
    end
  end
  assert(shots>=16,"Nobody moved")
  -- In a scene they stop on the spot, also between two tiles.
  while not o.from do game:step(1/30) end
  game:step(1/30);game:step(1/30)
  local x=o.walk and o.walk.x+o.walk.z*100
  game.events.thread=coroutine.create(function() while true do coroutine.yield("wait",9) end end)
  for _=1,20 do game:step(1/30) end
  assert(x and o.walk and o.walk.x+o.walk.z*100==x,"stopped in the scene")
  render()
  assert(Wander.random==math.random)
  print("HeartGold: people walk in Violet City, "..shots.." pictures")
  love.event.quit(0)
end
