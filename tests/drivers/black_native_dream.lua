-- Use a separate black-test-dream-* identity and a BLACK_TEST_SAVE field
-- checkpoint with C-Gear, empty Entree Forest and no prompt on Continue.
return function(game)
  io.stdout:setvbuf("no")
  assert((os.getenv("POKEPORT_IDENTITY") or ""):match("^black%-test%-dream%-"))
  assert(os.getenv("POKEPORT_BACKGROUND")=="1" and (not love.audio or love.audio.getVolume()==0))
  assert(game.native,game.problem)
  local view=require("src.core.game4.Preferences")
  local path=assert(os.getenv("BLACK_TEST_SAVE"))
  local function snap(id)
    print(id)
    game:draw()
    local dir=os.getenv("BLACK_FRAMES")
    if dir and os.getenv("BLACK_CAPTURE")==id then
      local canvas=game.dualScreen and game.bottom or game.canvas
      local pixels=canvas:newImageData()
      local file=assert(io.open(dir.."/"..id..".png","wb"))
      file:write(pixels:encode("png"):getString())
      file:close()
      pixels:release()
    end
  end
  local function wait(n)
    for _=1,n do
      game:update(1/60)
      assert(not game.problem,game.problem)
    end
  end
  local function press(key,n)
    game:keypressed(key)
    wait(4)
    game:keyreleased(key)
    wait(n or 12)
  end
  local function tap(x,y)
    local l,t,s=view.viewport(game.dualScreen)
    local px,py=l+2*s*x,t+2*s*(y+(game.dualScreen and 192 or 0))
    game:mousepressed(px,py,1,false)
    wait(4)
    game:mousereleased(px,py,1)
    wait(8)
  end
  local function open()
    press("f5")
    press("tab")
    local root=game.menu.recomp:top()
    local row
    for i,r in ipairs(root.view) do if r.id=="dreamWorld" then row=i end end
    assert(row,"Dream World not visible")
    for i=2,row do press("down") end
    press("z")
    return game.menu.recomp:top()
  end
  local function flip(i)
    tap((i-1)%4*64+32,44+40*math.floor((i-1)/4))
  end
  local function solve(garden)
    love.math.setRandomSeed(511)
    tap(85,36)
    local board=game.menu.recomp:top()
    local prefix=garden and "garden-" or ""
    assert(#board.view==12 and board.pairs==0)
    snap(prefix.."deal")
    press("left")
    assert(board.index==4)
    press("up")
    assert(board.index==12)
    press("z")
    assert(board.first==12)
    flip(12)
    assert(board.turns==0)
    flip(board.view[1]~=board.view[12] and 1 or 2)
    assert(board.turns==1 and board.missUntil)
    snap(prefix.."miss")
    wait(60)
    local previous={}
    for i,id in ipairs(board.view) do
      if previous[id] then
        flip(previous[id])
        flip(i)
      else previous[id]=i end
    end
    assert(board.pairs==6 and board.turns==7)
    snap(prefix.."complete")
    tap(42,180)
    assert(game.menu.recomp:top().title==(garden and "PICK BERRIES" or "INVITE ONE"))
    snap(prefix.."choices")
    return board.ids[1]
  end

  game.speedOverride=1
  wait(560)
  press("z",222)
  press("z",215)
  assert(game:atTitleMenu())
  if game.native.frame.slot_count==0 then
    love.filedropped({getSize=function() return 524288 end,getFilename=function() return path end})
    wait(138)
  end
  assert(game.native.frame.slot_count==1 and game:atTitleMenu())
  press("z",295)
  for _=1,5 do
    if game:quickSaveAllowed() then break end
    press("x",115)
  end
  if not game:quickSaveAllowed() then press("z",400) end
  assert(game:quickSaveAllowed())
  open()
  snap("dream-world")
  press("z")
  local menu=game.menu.recomp:top()
  assert(#menu.view==7)
  snap("habitats")
  for i=1,#menu.view do
    if i>1 then press("down") end
    press("z")
    snap("habitat-"..i)
    press("x")
    assert(game.menu.recomp:top()==menu)
  end
  for i=2,#menu.view do press("up") end
  local id=solve()
  press("z")
  assert(game.menu.recomp:top().index==2)
  snap("confirm")
  press("z",30)
  assert(game.menu.recomp:top().title=="INVITE ONE" and not game.request)
  tap(66,36)
  tap(229,96)
  wait(40)
  assert(game:quickSaveAllowed() and game.hint=="Save, then visit the Entree Forest.",game.hint)
  assert(game.native.input.dream_species==id)
  open()
  press("z")
  assert(solve()==id)
  press("z")
  press("up")
  press("z",45)
  assert(game:quickSaveAllowed() and game.native.dreamChoice and game.hint:find("Already"))
  assert(open().title=="INVITE ONE")
  press("down")
  press("z")
  press("up")
  press("z",45)
  assert(game:quickSaveAllowed() and game.hint=="Save, then visit the Entree Forest.",game.hint)
  assert(game.native.input.dream_species~=id)
  open()
  press("down")
  snap("garden-guide")
  tap(96,60)
  snap("beds")
  local garden=game.menu.recomp:top()
  assert(#garden.view==8)
  for i=1,#garden.view do
    if i>1 then press("down") end
    press("z")
    snap("bed-"..i)
    press("x")
  end
  for i=2,#garden.view do press("up") end
  local berry=solve(true)
  assert(berry<=-149 and berry>=-156)
  press("z")
  snap("berry-confirm")
  press("up")
  press("z",45)
  assert(game:quickSaveAllowed() and game.hint=="Save, then see the Entralink boy.",game.hint)
  print("Muted Dream World keyboard, taps, mismatches, default No, duplicate retry and berry delivery passed")
end
