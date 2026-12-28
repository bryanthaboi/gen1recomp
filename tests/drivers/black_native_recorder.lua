-- Use a copy of the seven-win Subway checkpoint. Exercise the actual
-- single-screen draw path and pointer callbacks for the embedded battle.
return function(game)
  local script=assert(os.getenv("POKEPORT_DRIVER"))
  local ui=assert(loadfile((script:gsub("[^/]+$","black_host.lua"))))()(game)
  local f=ui.frame
  local Single=require("src.core.game5.native.Single")
  local function checkView(id,base)
    game:draw()
    local v=Single.get(game)
    assert(f.overlay==id and v.layout.base==base,
      ("Expected %d/%d, got %d/%d at %d"):format(id,base,f.overlay,v.layout.base,f.frame))
  end
  if os.getenv("POKEPORT_BLACK_DUAL")=="1" then
    assert(game.dualScreen and game.host.game5.dualScreen==false)
    assert(require("src.core.SaveData").loadOptions().game5.dualScreen==false)
    print("Black Native: dual-screen shortcut preserved the single-screen preference")
    return
  end
  local function tap(x,y,n) ui.touch(x,y,false,n) end
  ui.title()
  if game.dualScreen then ui.press("f6") end
  ui.continueSingle()
  assert(f.zone==67)
  tap(238,178,70)
  tap(45,94,175)
  tap(11,180,69)
  tap(192,24,80)
  tap(181,132,260)
  checkView(187,2)
  tap(126,95,252)
  tap(102,41,216)
  tap(102,41,215)
  checkView(187,1)
  tap(151,176,249)
  for _=1,160 do
    if f.battle_screen==6 then break end
    ui.wait(12)
  end
  assert(f.battle_screen==6,"no video playback controls")
  checkView(187,0)
  tap(166,177,280)
  checkView(187,1)
  tap(215,176,152)
  checkView(187,2)
  tap(104,150,155)
  tap(104,150,260)
  checkView(70,2)
  print("Black Native: single-screen Vs. Recorder playback, stop and exit passed")
end
