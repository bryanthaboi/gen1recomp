-- POKEPORT_TOUCH=1 tools/run_driver.sh heartgold heartgold-test-<id> tests/drivers/ds_face_buttons.lua <shots>
-- POKEPORT_TOUCH=1 tools/run_driver.sh black black-test-<id> tests/drivers/ds_face_buttons.lua <shots>
return function(game)
  local version=(os.getenv("POKEPORT_IDENTITY") or ""):match("^(%a+)%-test%-")
  assert(version==require("src.core.GameVersion").get(),"run in a <version>-test-* profile")
  local U=require("tests.drivers.util")
  local Pad=require("src.core.TouchControls")
  local out,failed=os.getenv("POKEPORT_SHOT_DIR"),false
  local function check(ok,what)
    print((ok and "PASS " or "FAIL ")..version..": "..what)
    failed=failed or not ok
  end
  local black=require("src.core.GameVersion").generation()==5
  local p
  if black then
    p=require("src.core.game5.Profile").new(require("src.core.GameVersion").get())
    p.name,p.stage,p.starter,p.ready="Hilbert",65,495,{require("src.core.game5.menu.Ready").dex,require("src.core.game5.menu.Ready").card}
    p.map,p.x,p.y,p.dir="zone:41",10,5,"up"
    p.flags[0x73]=true
    p.party={game.battle:mon(495,20)}
    game.player,game.continue=p,nil
    game:scene("field")
  else
    game.title=nil
    p=require("src.core.game4.Profile").new(0,"Ethan")
    p.starter,p.level,p.dex,p.delivered,p.eggReturned,p.towerCleared=155,20,true,true,true,true
    p.trainers=setmetatable({},{__index=function() return true end})
    game.player=p
    game:place()
    game.events.thread,game.events.checkFrame,game.dialog,game.pages=nil,nil,nil,{}
    p.map,p.x,p.z,p.dir=73,467,263,"right"
    game.fade,game.areaTimer,game.toastTimer=nil,0,0
  end
  local function screens(dual)
    if (game.dualScreen or false)~=dual then game:keypressed("f6"); game:keyreleased("f6"); U.wait(3) end
  end
  local function tap(name)
    local z=Pad:layout()[name]
    game:touchpressed(name,z.cx,z.cy)
    local held=game.touchControls.held[name]~=nil
    U.wait(3)
    game:touchreleased(name,0,0)
    U.wait(40)
    return held
  end
  for _,v in ipairs({{"phone",390,844},{"tablet",932,704},{"wide",844,390}}) do
    assert(love.window.updateMode(v[2],v[3],{resizable=true}))
    for _,dual in ipairs({false,true}) do
      screens(dual)
      U.wait(3)
      if out then U.shot(game,out.."/"..version.."_"..v[1]..(dual and "_dual" or "")..".png"); U.wait(2) end
    end
  end
  screens(false)
  assert(love.window.updateMode(390,844,{resizable=true}))
  U.wait(10)
  local function menu() return black and game.mode=="menu" or not black and game.menu~=nil end
  check(Pad:shown("x") and Pad:shown("y"),"X and Y are on the screen")
  check(tap("x") and menu(),"X opens the menu")
  game:gamepadpressed(nil,"x"); game:gamepadreleased(nil,"x")
  U.wait(40)
  check(not menu(),"X of a controller closes it")
  Pad.controllerHidden=false
  check(tap("y") and (black and game.mode~="field" or not black and game.dialog~=nil),"Y asks for a registered item")
  if out then U.shot(game,out.."/"..version.."_y.png"); U.wait(2) end
  local Skin=require("src.core.TouchSkin")
  for _,v in ipairs({{"gb_anim",390,844},{"gba_purple",844,390}}) do
    assert(love.window.updateMode(v[2],v[3],{resizable=true}))
    for _,dual in ipairs({false,true}) do
      screens(dual)
      assert(Pad:selectSkin(v[1]))
      U.wait(10)
      local zones,clear=Pad:skinFace(),true
      local page=Skin.page()
      for _,name in ipairs({"x","y"}) do
        local z=zones and zones[name]
        for _,ctl in ipairs(page.controls) do
          clear=clear and z~=nil and (ctl.decorative or not Skin.hits(page,ctl,v[2],v[3],z.cx,z.cy))
        end
      end
      check(clear,"X and Y beside the "..v[1].." skin"..(dual and " with two screens" or ""))
      if out then U.shot(game,out.."/"..version.."_skin_"..v[1]..(dual and "_dual" or "")..".png"); U.wait(2) end
    end
  end
  love.event.quit(failed and 1 or 0)
end
