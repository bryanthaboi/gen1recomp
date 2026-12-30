-- Exercise movement, depth and the encounter handoff on Route 29.
return function(game)
  assert((os.getenv("POKEPORT_IDENTITY") or ""):match("^heartgold%-test%-"))
  local Profile=require("src.core.game4.Profile")
  local p=Profile.new(0,"ETHAN")
  p.map,p.x,p.z,p.dir=33,661,403,"left"
  p.starter,p.level,p.delivered,p.eggReturned=155,5,true,true
  game.strict,game.title,game.player,game.speedOverride=true,nil,p,1
  game.options.heartgoldZoom,game.options.dualScreen=0,false
  game:applyOptions()
  game:place()
  p.shoes,p.run=false,false
  game.fade,game.areaTimer=nil,0
  game.world.random=function() return 100 end
  game:update(1/60)
  game.follower={x=p.x+1,z=p.z,dir="left"}
  local at=game.scene.lighting.at
  function game.scene.lighting:at(kind) return at(self,kind,8*3600) end
  local grass=game.scene.grass
  local seq=0
  local path=os.getenv("HEARTGOLD_GRASS_FRAMES")
  local function render()
    game:draw()
    local image=game.canvas:newImageData()
    if path then
      local f=assert(io.open(("%s/%03d.png"):format(path,seq),"wb"))
      f:write(image:encode("png"):getString())
      f:close()
    end
    seq=seq+1
    local pixels=image:getString()
    image:release()
    return pixels
  end
  local function step(key)
    if key and p.dir~=key then
      for _=1,6 do game:update(1/60) end
      game:keypressed(key)
      game:keyreleased(key)
      repeat game:update(1/60) until not game.motion
      assert(p.dir==key and not game.motion,"the first tap turns")
    end
    if key then game:keypressed(key) end
    repeat
      game:update(1/60)
      if key then game:keyreleased(key); key=nil end
      render()
    until not game.motion
  end
  local function settle()
    for _=1,28 do step() end
  end
  render()
  assert(#grass.tiles==0)
  step("down")
  assert(p.z==404 and #grass.tiles==1 and grass.tiles[1].start)
  step("down")
  assert(p.z==405 and #grass.tiles>=2,"second step in grass")
  settle()
  assert(#grass.tiles==2,"player and follower should both be standing in grass")
  -- Keep actors, shadows and camera identical. The resting blades should
  -- visibly overlap the player's feet, never the head.
  local current=render()
  grass.each=function() end
  game:draw()
  local image=game.canvas:newImageData()
  local plain=image:getString()
  image:release()
  grass.each=nil
  local changes=0
  for y=174,208 do
    for x=246,265 do
      local i=(512*y+x)*4
      if current:sub(i+1,i+4)~=plain:sub(i+1,i+4) then changes=changes+1 end
    end
  end
  assert(changes>12,"grass obscured by terrain or player")
  assert(render()==current,"drawing twice advanced the shake")
  step("right")
  step("right")
  game.options.dualScreen=true
  game:applyOptions()
  p.shoes,p.run=true,true
  step("right")
  step("right")
  assert(p.x==665 and #grass.tiles>=3,"missing trail while running")
  step("up")
  step("up")
  settle()
  assert(p.z==403 and #grass.tiles==1,"only the follower should still be covered")
  step("left")
  settle()
  assert(#grass.tiles==0,"a patch followed the player out of grass")
  game.world.random=function() return 1 end
  step("down")
  assert(p.z==404 and game.battle,"missing grass encounter")
  print("HeartGold grass: walking, running, follower, resting blades and wild battle passed",changes)
end
