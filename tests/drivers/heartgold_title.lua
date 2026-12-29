-- Real GPU playback from boot through the full camera circuit. Optional
-- HEARTGOLD_TITLE_FRAMES or SOULSILVER_TITLE_FRAMES names a capture directory.
return function(game)
  local ss=game.version=="soulsilver"
  local identity=os.getenv("POKEPORT_IDENTITY") or ""
  assert(identity:match("^heartgold%-test%-") or ss and identity:match("^soulsilver%-test%-"))
  local title=assert(game.title)
  assert(title.opening,"pre-title movie missing")
  title:action(game,"z")
  assert(not title.skippedAt,"no skip before the GAME FREAK logo")
  while title.opening do title:action(game,"z") coroutine.yield() end
  assert(not title.exitAt,"skip must stop on the title")
  local frames=os.getenv(ss and "SOULSILVER_TITLE_FRAMES" or "HEARTGOLD_TITLE_FRAMES")
  local probes={[0]=true,[30]=true,[90]=true,[270]=true,[419]=true,[510]=true,
    [632]=true,[695]=true,[825]=true,[941]=true,[1131]=true,[1300]=true}
  local function checkView(frame)
    -- LÖVE can skip presentation while another window covers the test.
    -- Draw the probe tick explicitly so the canvas cannot be stale.
    game:draw()
    local pixels=game.canvas:newImageData(1,1,16,128,480,188)
    local plumage=0
    for y=0,187 do
      for x=0,479 do
        local r,g,b=pixels:getPixel(x,y)
        -- Between the logo and prompt, only Lugia is neutral silver and
        -- only Ho-Oh has saturated red feathers.
        if ss then
          if r>0.25 and math.abs(r-g)<0.02 and math.abs(r-b)<0.02 then plumage=plumage+1 end
        elseif r>0.17 and r>2.5*g and r>1.8*b then plumage=plumage+1 end
      end
    end
    pixels:release()
    -- Sky or cloud geometry accidentally drawn from its back face can
    -- fill the entire viewport when the camera drops beneath the model.
    local mascot=ss and "Lugia" or "Ho-Oh"
    assert(plumage>500,mascot.." obscured at frame "..frame.." ("..plumage.." pixels)")
    if not ss and frame==695 then
      local sky=game.canvas:newImageData(1,1,0,0,512,180)
      local stars=0
      for y=0,179 do
        for x=0,511 do
          local r,g,b=sky:getPixel(x,y)
          if b>0.6 and r>g and b>r then stars=stars+1 end
        end
      end
      sky:release()
      assert(stars>6500,"galaxy missing or too small on the low pass")
    end
  end
  game.driverSpeed=1
  for i=0,1390 do
    if i==1310 then
      game:keypressed("z")
      game:keyreleased("z")
    end
    if frames then game.capturePath=("%s/%04d.png"):format(frames,i) end
    coroutine.yield()
    coroutine.yield()
    if probes[i] then checkView(i) end
    if i==0 then assert(title.mode=="title" and title.flight) end
    if i==1320 then assert(title.exitAt and title.mode=="title") end
  end
  assert(title.mode==(title.save and "menu" or "tutorial"),"title transition failed")
  print(game.label.." title: camera circuit and Start passed")
end
