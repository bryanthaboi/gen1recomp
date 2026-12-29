-- Muted packaged run on an isolated copy of the pre-Lenora save.
return function(game)
  local script=assert(os.getenv("POKEPORT_DRIVER"))
  local ui=assert(loadfile((script:gsub("[^/]+$","black_host.lua"))))()(game)
  local f,press,wait=ui.frame,ui.press,ui.wait
  local function snap(label,screen,lcd)
    ui.snap("single-"..label)
    assert(not game.dualScreen and game:singleIndex()==lcd,label.." LCD")
    assert(f.battle_screen==screen,label.." menu "..f.battle_screen)
  end
  local function tap(x,y,n) ui.touch(x,y,false,n or 56) end
  local function ready()
    return f.battle_screen==1 and f.battle_busy==0
  end
  ui.title()
  if game.dualScreen then press("f6") end
  ui.continueSingle()
  assert(game:quickSaveAllowed(),"expected Nacrene Gym")
  for _=1,240 do
    if ready() then break end
    press("z",12)
  end
  assert(ready())
  wait(39)
  snap("command",1,1)
  press("down",22)
  press("right",22)
  snap("cursor",1,1)
  tap(220,176,87)
  snap("party",198,2)
  tap(237,174,88)
  snap("command2",1,1)
  tap(103,176,85)
  snap("bag",197,2)
  tap(195,38)
  snap("balls",197,2)
  tap(237,174)
  tap(237,174,87)
  snap("command3",1,1)
  tap(35,176)
  snap("moves",2,1)
  tap(241,14)
  snap("back",1,1)
  tap(35,176)
  tap(62,144,122)
  snap("attack",0,1)
  wait(138)
  snap("effect",0,1)
  for _=1,2500 do
    if ready() then break end
    wait(1)
  end
  assert(ready(),"next turn")
  wait(30)
  snap("next",1,1)
  print("Muted packaged single-screen battle passed")
end
