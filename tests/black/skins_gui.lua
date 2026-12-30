-- Use a separate black-test-skins-* identity and a BLACK_TEST_SAVE field
-- checkpoint with C-Gear, empty Entree Forest and no prompt on Continue.
return function(game)
  io.stdout:setvbuf("no")
  assert((os.getenv("POKEPORT_IDENTITY") or ""):match("^black%-test%-skins%-"))
  assert(os.getenv("POKEPORT_BACKGROUND")=="1" and (not love.audio or love.audio.getVolume()==0))
  assert(game.native,game.problem)
  local fixture=assert(loadfile(assert(os.getenv("BLACK_FIXTURE"))))()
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
    for i,r in ipairs(root.view) do if r.id=="skins" then row=i end end
    assert(row,"Skins not visible")
    for i=2,row do press("down") end
    press("z")
    return game.menu.recomp:top()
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
  local function drop(name,s)
    assert(love.filesystem.write(name,s))
    local file=assert(love.filesystem.newFile(name))
    love.filedropped(file)
    assert(not file:isOpen(),"file left open")
    wait(20)
  end
  local function exists(ext)
    local f=io.open(game.native.paths.profile.."/saves/pokeblack.sav."..ext,"rb")
    if not f then return false end
    f:close()
    return true
  end
  assert(not exists("cgb") and not exists("pds"))
  drop("bad.cgb",fixture.dex)
  assert(not game.menu.recomp and game.hint:match("Invalid"))
  for _,ext in ipairs({"cgb","pds"}) do
    local name="test."..ext
    local raw=ext=="cgb" and fixture.gear or fixture.dex
    drop(name,raw)
    assert(game.menu.recomp:top().index==2)
    snap("preview-"..ext)
    press("z")
    assert(not game.menu.recomp and not exists(ext))
    drop(name,raw)
    if ext=="cgb" then tap(34,178)
    else press("left") press("z") end
    assert(exists(ext) and not game.menu.recomp)
  end
  local page=open()
  assert(page.title=="LOCAL SKINS" and page.view[1].exists and page.view[2].exists)
  snap("installed")
  tap(84,36)
  assert(game.menu.recomp:top().index==2)
  snap("restore")
  press("z",35)
  assert(game.menu.recomp:top()==page and exists("cgb"))
  tap(84,36)
  tap(225,95)
  wait(26)
  assert(not game.menu.recomp and not exists("cgb") and exists("pds"))
  open()
  press("down")
  press("z")
  press("up")
  press("z",35)
  assert(not game.menu.recomp and not exists("cgb") and not exists("pds"))
  print("Muted C-Gear and Pokédex drop, previews, default No, per-skin restore passed")
end
