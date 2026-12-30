-- Real input and display checks for a disposable Black or White test profile.
return function(game, checks)
  local version=game.version
  assert(version=="black" or version=="white")
  local name=version=="white" and "White" or "Black"
  assert((os.getenv("POKEPORT_IDENTITY") or ""):match("^"..version.."%-test%-"))
  assert(getmetatable(game)==require("src.core.Game5") and game.dualScreen)
  local driver=assert(os.getenv("POKEPORT_DRIVER"))
  local tests=driver:match("^(.*[/])drivers/") or "tests/"
  local standalone=driver:match("black_route%.lua$")~=nil
  if standalone then checks={} end
  local output=os.getenv("BLACK_FRAMES")
  local capture=os.getenv("BLACK_CAPTURE")
  local function saveImage(label,target)
    local data=target:newImageData()
    if output and (not capture or label==capture) then
      local png=assert(io.open(output.."/"..label..".png","wb"))
      png:write(data:encode("png"):getString())
      png:close()
    end
    if checks.image then checks.image(label,data) end
    data:release()
  end
  local function snap(label)
    game:draw()
    saveImage(label,game.canvas)
    if game.dualScreen then saveImage(label.."-lower",game.bottom) end
    if checks.observe then checks.observe(label) end
    coroutine.yield()
  end
  if checks.resume or os.getenv("BLACK_CONTINUE") then
    assert(loadfile(tests.."support/black_title.lua"))()(game)
    assert(game.mode=="titlesave" and game.continue and not game.recovered)
    snap("continue")
    game:press("a")
    assert(game.mode=="startrow")
    for _=1,30 do game:update(1/60) end
    assert(game.mode=="season")
    for _=1,44 do game:update(0.1) end
    assert(game.mode=="field" and game.player.map=="route" and #game.player.party==2)
    snap("resumed")
    game:keypressed("f6")
    assert(not game.dualScreen)
    snap("single")
    game:keypressed("f6")
    assert(game.dualScreen)
    local prefs=require("src.core.game4.Preferences")
    local x,y,s=prefs.viewport(true)
    local u,v=prefs.touch(x+2*s*60,y+2*s*(192+44),true,false)
    assert(u and math.abs(u-120)<0.01 and math.abs(v-88)<0.01,"invalid lower screen coordinates")
    game:mousepressed(x+2*s*60,y+2*s*(192+44),1,false)
    assert(game.mode=="menu","tap the lower panel to open the field menu, got "..game.mode..
      " motion="..tostring(game.motion~=nil).." paused="..tostring(game.paused))
    game:mousepressed(x+2*s*60,y+2*s*(192+44),1,false)
    for _=1,14 do game:update(1/60) end
    assert(game.mode=="services" and game.service.screen==require("src.core.game5.menu.Member"),"lower touch menu")
    game:press("b")
    for _=1,14 do game:update(1/60) end
    assert(game.mode=="menu")
    game:press("b")
    for _=1,14 do game:update(1/60) end
    assert(game.mode=="field")
    print("PASS "..name.." Continue, single screen, dual screen, touch and party")
  else
    local turn=assert(loadfile(tests.."support/black_turn.lua"))()
    assert(loadfile(tests.."support/black_route.lua"))()(game,tonumber(os.getenv("BLACK_CHOICE")) or 1,snap,turn)
  end
  if standalone then assert(love.filesystem.write(version.."-test-complete.txt","route")) end
end
