-- Black's Summary from the party menu, on both layouts. Run in an isolated
-- black-test-* identity with a shot folder.
return function(game)
  assert((os.getenv("POKEPORT_IDENTITY") or ""):match("^%a+%-test%-"),"black_summary must run in a test profile")
  local dir=os.getenv("POKEPORT_SHOT_DIR")
  local g,failed=love.graphics,false
  local function check(ok,what)
    print((ok and "PASS " or "FAIL ")..what)
    failed=failed or not ok
  end
  local p=require("src.core.game5.Profile").new(game.version)
  p.name,p.stage,p.starter="Hilbert",65,495
  p.map,p.x,p.y,p.dir="zone:41",10,5,"up"
  local b=game.battle
  local egg=b:mon(504,1)
  egg.egg,egg.friendship=true,4
  p.party={b:mon(495,20),b:mon(571,45),egg}
  p.party[2].ribbons,p.party[2].markings={["1"]=true,["21"]=true},5
  game.player,game.continue=p,nil
  if not game.dualScreen then game:keypressed("f6") game:keyreleased("f6") end
  game:scene("field")
  local function shot(name)
    if not dir then return end
    game:draw()
    local both=g.newCanvas(256,game.dualScreen and 384 or 192,{dpiscale=1})
    g.push("all") g.reset() g.setCanvas(both)
    g.draw(game.canvas,0,0,0,.5,.5)
    if game.dualScreen then g.draw(game.bottom,0,192,0,.5,.5) end
    g.pop()
    local f=assert(io.open(dir.."/"..name..".png","wb"))
    f:write(both:newImageData():encode("png"):getString())
    f:close()
  end
  local function press(...)
    for _,key in ipairs({...}) do
      game:press(key)
      for _=1,4 do game:step(1/60) end
      coroutine.yield()
    end
  end
  local Summary=require("src.core.game5.menu.Summary")
  press("start")
  for _=1,30 do game:step(1/60) end
  game:menuAction(1)
  for _=1,40 do game:step(1/60) end
  press("right","a")
  for i,row in ipairs(game.service.rows) do
    if type(row)=="table" and row.action=="SUMMARY" then
      for _=1,#game.service.rows do if game.service.menu~=i then press("down") end end
    end
  end
  press("a")
  for _=1,30 do game:step(1/60) end
  local s=game.service
  check(s and s.screen==Summary and s.mon==p.party[2],"the party menu opens the Summary")
  shot("summary_01_info")
  press("right")
  check(s.page==1,"Right shows the moves")
  shot("summary_02_moves")
  local first,second=p.party[2].moves[1],p.party[2].moves[2]
  press("a","a","down","a")
  check(p.party[2].moves[1]==second and p.party[2].moves[2]==first,"two moves trade places")
  shot("summary_03_swapped")
  press("b","right","a")
  check(s.page==2 and s.ribbon==1,"Right again shows the Ribbons")
  shot("summary_04_ribbon")
  press("b","left","left","down")
  check(s.mon==egg,"Down shows the Egg")
  shot("summary_05_egg")
  press("up","y")
  check(p.ready and p.ready[1]==7,"Y registers the page")
  game:keypressed("f6") game:keyreleased("f6")
  shot("summary_06_one_screen")
  press("select")
  check(game.service.reading,"Select turns one screen to the upper page")
  shot("summary_07_one_screen_upper")
  press("select","start")
  for _=1,40 do game:step(1/60) end
  check(not game.script and game.mode=="field","the cross closes the menu")
  love.event.quit(failed and 1 or 0)
  while true do coroutine.yield() end
end
