-- Only a private QA copy and the supplied test save are used here.
return function(game)
  io.stdout:setvbuf("no")
  local path=assert(os.getenv("BLACK_TEST_SAVE"))
  assert((os.getenv("POKEPORT_IDENTITY") or ""):match("^black%-test%-"))
  assert(game.native,game.problem)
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
    wait(n or 22)
  end
  local function tap(x,y)
    local l,t,s=require("src.core.game4.Preferences").viewport(true)
    local a,b=l+2*s*x,t+2*s*(y+192)
    game:mousepressed(a,b,1,false)
    wait(4)
    game:mousereleased(a,b,1)
    wait(24)
  end
  local function shot(id)
    game:draw()
    local dir=os.getenv("BLACK_FRAMES")
    if dir and os.getenv("BLACK_CAPTURE")==id then
      local pix=game.bottom:newImageData()
      local file=assert(io.open(dir.."/"..id..".png","wb"))
      file:write(pix:encode("png"):getString())
      file:close()
      pix:release()
    end
  end
  game.speedOverride=1
  wait(560)
  press("z",222)
  press("z",215)
  assert(game:atTitleMenu())
  if game.native.frame.slot_count==0 then
    love.filedropped({getSize=function() return 524288 end,
      getFilename=function() return path end})
    wait(138)
  end
  local f=game.native.frame
  print("Menu",f.slot,f.title_cursor,f.zone)
  shot("title")
  press("z",300)
  -- The game asks whether to turn on C-Gear after the Striaton events.
  for _=1,5 do
    if game:quickSaveAllowed() then break end
    press("x",115)
  end
  if not game:quickSaveAllowed() then press("z",400) end
  print("Continue",f.slot,f.title_cursor,f.overlay,f.zone,game.mode,game.hint)
  shot("continued")
  assert(game:quickSaveAllowed() and game.native.frame.zone==28)
  press("f5")
  local menu=assert(game.menu.recomp)
  tap(44,180)
  assert(menu:top().view[1].id=="localEvents")
  shot("menu")
  tap(65,36)
  local page=menu:top()
  assert(page.title=="LOCAL EVENTS")
  shot("events")
  press("up")
  assert(page.index==#page.view+1)
  press("down")
  press("z")
  assert(menu:top().labels and menu:top().index==2)
  shot("confirm")
  press("z")
  assert(game.menu.recomp==menu and menu:top()==page and not game.request)
  -- The last event is reached through the same paging control as the
  -- shared RECOMP pages. Pick the actual visible row, then check that
  -- importing the matching card after a reload detects the duplicate.
  tap(143,180)
  assert(page.index==#page.view and page.view[page.index].label=="Thundurus")
  local selected=page.index
  tap(69,156)
  assert(menu:top().labels and menu:top().index==2)
  assert(page.footer=="Add Thundurus card?")
  tap(226,95)
  assert(game:quickSaveAllowed())
  print("Accepted",game.hint)
  assert(game.hint:find("Card received",1,true))
  press("f1",225)
  press("f2",330)
  assert(game:quickSaveAllowed())
  local data=require("src.core.game5.native.Gifts").card(selected)
  assert(data:byte(0x36)==2,"new cards must be safe in the original album")
  local function drop(s)
    -- Use a fresh LÖVE File, with the same closed state as an OS drop.
    assert(love.filesystem.write("test.pgf",s))
    local file=assert(love.filesystem.newFile("test.pgf"))
    love.filedropped(file)
    assert(not file:isOpen(),"file left open")
    wait(28)
    print("Dropped",game.hint)
  end
  drop(data)
  assert(game.hint:find("already received",1,true))
  -- Existing redeemed cards used the courier's 0xff gender sentinel.
  drop(data:sub(1,0x35)..string.char(255)..data:sub(0x37))
  assert(game.hint:find("already received",1,true))
  drop(data:sub(1,0x12)..string.char(48,2)..data:sub(0x15)) -- move 560
  assert(game.hint:find("Invalid Wonder Card",1,true))
  drop(string.rep("\0",204))
  assert(game.hint:find("Invalid Wonder Card",1,true))
  print("Black Native: field menu, event selection, opt-in, save, reload, duplicate and invalid card passed")
end
