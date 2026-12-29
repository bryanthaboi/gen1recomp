-- Verify both visible entry points with a real save. Run twice to exercise
-- reading settings persisted by an earlier LÖVE process.
return function(game)
  local script=assert(os.getenv("POKEPORT_DRIVER"))
  local ui=assert(loadfile((script:gsub("[^/]+$","black_host.lua"))))()(game)
  local f,press,touch,snap=ui.frame,ui.press,ui.touch,ui.snap
  local C=require("src.core.game5.native.Client").bind()
  local data=require("src.core.SaveData")
  local volume=require("src.core.ds.Volume")
  local function ready()
    return require("bit").band(f.flags,C.BLACK_RECOMP_BUTTON)~=0
  end
  local function matchesHG()
    local menu=assert(game.menu.recomp)
    local hg=require("src.core.game4.Recomp").new({options=game.host,dualScreen=game.dualScreen})
    local rows=menu:top().view
    assert(#rows==#hg:top().view)
    for i,expected in ipairs(hg:top().view) do
      assert(rows[i].id==expected.id and rows[i].label==expected.label,"root order: "..expected.id)
    end
  end
  local function saved()
    data.invalidateOptionsCache()
    local disk=data.loadOptions()
    for _,key in ipairs({"zoom","speedOverworld","speedBattle","speedMenu","blackMusicVol","blackSfxVol"}) do
      assert(game.host[key]==disk[key],"not saved: "..key)
    end
    assert(game.native.input.music==volume.get(disk,5,"musicVol"))
    assert(game.native.input.effects==volume.get(disk,5,"sfxVol"))
    assert(not game.menu.recomp or not game.menu.recomp.failed)
  end
  ui.title()
  saved()
  press("z",440)
  assert(game:quickSaveAllowed())
  press("escape",58)
  snap("x-menu")
  assert(ready(),"X menu link not live")
  touch(43,180)
  local menu=assert(game.menu.recomp,"missing X menu button")
  local pause=f.frame
  assert(menu:top().view[1].id=="group.speed")
  matchesHG()
  snap("settings")
  touch(111,36)
  snap("speeds")
  for i,key in ipairs({"speedOverworld","speedBattle","speedMenu"}) do
    local old=game.host[key]
    touch(225,12+24*i)
    assert(game.host[key]~=old,key)
    saved()
  end
  touch(225,180)
  local old=game.host.zoom
  touch(220,60)
  assert(game.host.zoom~=old and game.field.zoom==require("src.core.game4.Preferences").scale())
  touch(139,180)
  local root=menu:top()
  assert(root.view[7].id=="group.audio")
  snap("more")
  touch(65,132)
  snap("audio")
  for i,key in ipairs({"musicVol","sfxVol"}) do
    local value=volume.get(game.host,5,key)
    touch(value>0 and 150 or 226,12+24*i)
    assert(volume.get(game.host,5,key)~=value,key)
    saved()
  end
  press("x")
  assert(f.frame==pause,"game advanced behind settings")
  press("x")
  assert(not game.menu.recomp and ready())
  press("tab")
  assert(game.menu.recomp,"Select from X menu")
  press("f5")
  touch(190,138,false,142)
  snap("game-options")
  assert(f.overlay==68 and ready(),"Options shortcut not live")
  touch(131,156)
  assert(game.menu.recomp,"Options row")
  matchesHG()
  press("x")
  assert(f.overlay==68 and ready())
  for _,x in ipairs({22,231}) do
    touch(x,156)
    matchesHG()
    press("x")
  end
  press("e")
  assert(game.menu.recomp,"R in Options")
  press("f5")
  press("tab")
  assert(game.menu.recomp,"Select in Options")
  press("x")
  touch(145,179,false,155)
  assert(not game.menu.recomp)
  if not game:quickSaveAllowed() then press("x",115) end
  assert(game:quickSaveAllowed())
  press("f5")
  assert(game.menu.recomp)
  matchesHG()
  snap("field-settings")
  touch(44,180)
  assert(game.menu.recomp:top().title=="UNOVA")
  snap("unova")
  press("x")
  matchesHG()
  press("f5")
  saved()
  print("Black Native: field menu and Options links, F5, Select, R, speeds, zoom and mixer passed")
end
