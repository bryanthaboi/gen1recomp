-- Passersby on the C-Gear page, with the server of POKEPORT_SYNC_URL.
return function(game)
  assert((os.getenv("POKEPORT_IDENTITY") or ""):match("^%a+%-test%-"),"black_passersby must run in a test profile")
  assert((os.getenv("POKEPORT_SYNC_URL") or ""):match("^http://127%.0%.0%.1"),"black_passersby needs a server on this computer")
  local dir,failed=os.getenv("POKEPORT_SHOT_DIR"),false
  local function check(ok,what)
    print((ok and "PASS " or "FAIL ")..what)
    failed=failed or not ok
  end
  local function wait(n) for _=1,n do coroutine.yield() end end
  local function shot(name)
    wait(3)
    if not dir then return end
    love.graphics.captureScreenshot(function(image)
      local f=assert(io.open(dir.."/"..name..".png","wb"))
      f:write(image:encode("png"):getString()) f:close()
    end)
    wait(3)
  end
  local p=require("src.core.game5.Profile").new(game.version)
  p.name,p.stage,p.starter,p.trainerId="Hilbert",65,495,3
  p.map,p.x,p.y,p.dir="zone:41",10,5,"up"
  p.party,p.cgear={game.battle:mon(497,90)},true
  game.player,game.continue=p,nil
  require("src.core.game5.Lifecycle").write=function() return true end
  game:scene("field")
  wait(60)
  local services=require("src.core.game5.Services").care(p)
  services.survey={rank=1,request=7,started=1,collected={},passed=0,votes={}}
  game:keypressed("escape")
  wait(60)
  if game.mode~="menu" then game:openMenu() wait(30) end
  game.menu.recomp=require("src.core.game5.Recomp").new(game)
  local menu=game.menu.recomp
  local function press(...) for _,key in ipairs({...}) do menu:action(key) wait(4) end end
  press("select","z","down","down","down","down")
  shot("1_gear")
  press("z","z")
  shot("2_shared")
  press("down","z")
  for _=1,3000 do if not menu:top().downloadJob then break end wait(1) end
  check(#menu:top().view>=5,"three players passed by, "..tostring(menu:top().footer))
  check(services.survey.passed==#menu:top().view-2,"and are counted")
  shot("3_list")
  press("down","z")
  shot("4_card")
  check(game.field.linkPeer and #game.field.linkPeer.visitors==3,"three visitors for the Entralink")
  press("down","down","down","z")
  for _=1,3000 do if not menu:top().downloadJob then break end wait(1) end
  shot("5_thanks")
  check(menu:top().footer=="Your thanks are on the way.","thanks sent")
  love.event.quit(failed and 1 or 0)
  while true do coroutine.yield() end
end
