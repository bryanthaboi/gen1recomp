-- A dream, its visitor in the Entree Forest and its Berries, with the server of POKEPORT_SYNC_URL.
return function(game)
  assert((os.getenv("POKEPORT_IDENTITY") or ""):match("^%a+%-test%-"),"black_game_sync must run in a test profile")
  assert((os.getenv("POKEPORT_SYNC_URL") or ""):match("^http://127%.0%.0%.1"),"black_game_sync needs a server on this computer")
  local dir,failed=os.getenv("POKEPORT_SHOT_DIR"),false
  local function check(ok,what)
    print((ok and "PASS " or "FAIL ")..what)
    failed=failed or not ok
  end
  local function wait(n) for _=1,n do coroutine.yield() end end
  local function shot(name)
    wait(3)
    if not dir then return end
    local taken=false
    love.graphics.captureScreenshot(function(image)
      local f=assert(io.open(dir.."/"..name..".png","wb"))
      f:write(image:encode("png"):getString()) f:close()
      taken=true
    end)
    for _=1,2000 do if taken then break end wait(1) end
  end
  local function key(name) game:keypressed(name) wait(1) game:keyreleased(name) end
  local Inventory=require("src.core.game5.Inventory")
  local p=require("src.core.game5.Profile").new(game.version)
  p.name,p.stage,p.starter,p.trainerId="Hilbert",65,495,3
  p.map,p.x,p.y,p.dir="zone:41",10,5,"up"
  p.party,p.cgear={game.battle:mon(497,90)},true
  Inventory.add(p,155,2)
  game.player,game.continue=p,nil
  require("src.core.game5.Lifecycle").write=function() return true end
  game:scene("field")
  wait(60)
  game:keypressed("escape")
  wait(60)
  if game.mode~="menu" then game:openMenu() wait(30) end
  game.menu.recomp=require("src.core.game5.Recomp").new(game)
  local menu=game.menu.recomp
  local function press(...) for _,key in ipairs({...}) do menu:action(key) wait(4) end end
  local function to(label)
    for i,row in ipairs(menu:top().view) do if row.label==label then menu:top().index=i return row end end
  end
  press("select","z") to("Game Sync") press("z")
  to("Leave a Berry") press("z")
  shot("1_sync")
  to("Sleep") press("z")
  for _=1,3000 do if not menu:top().downloadJob then break end wait(1) end
  local d=p.services.dream
  check(d and d.asleep and Inventory.count(p,155)==1,"a dream, "..tostring(menu:top().footer))
  check(to("KAZ") and to("MIO"),"with two pals")
  shot("2_dream")
  local area=require("src.core.game5.offline.Dream").areas[d.area].name
  local function play()
    local board=menu:top()
    for i=1,12 do board.matched[i]=true end
    board.pairs=6
    wait(4)
    press("z")
  end
  to(area) press("z") shot("3_board") play()
  shot("4_invite")
  press("z")
  check(#d.visitors==1,"one visitor")
  to("Berry garden") press("z") play() press("z")
  check(#d.parcels>=1,"Berries")
  shot("5_done")
  local v=d.visitors[1]
  for i,id in ipairs({133,175,92}) do d.visitors[i+1]={id=id,gender=0,room=280,seat=i+1} end
  check(require("src.core.game5.Services").valid(p,game.battle,game.field),"the save accepts it")
  if game.closeRecomp then game:closeRecomp() end
  game.menu.recomp=nil
  game:scene("field")
  game:event(require("src.core.game5.Story").warp,{map="zone:280",x=14,y=19,dir="up"})
  wait(240)
  shot("6_forest")
  local function talk(times,name)
    for i=1,times do key("z") wait(70) if name then shot(name..i) end end
  end
  talk(5,"7_talk")
  for _=1,1200 do if game.mode=="battle" and game.battle.mode=="commands" then break end
    if game.mode=="battle" then key("z") end wait(8) end
  check(game.mode=="battle" and game.battle.foe.id==v.id and game.battle.foe.level>=10,"it is the visitor")
  check(game.battle.foe.abilitySlot==3 or game.battle.data:personal(v.id).abilities[3]==0,"with its hidden ability")
  shot("8_battle")
  local b=game.battle
  local function tap(name) key(name) wait(25) end
  b.cursor=2
  for _=1,3 do
    if b.mode=="commands" then b:advance(2) wait(30) end
  end
  shot("9_bag")
  if b.sack then
    b.sack.cursor=3 tap("z") shot("10_balls") tap("z") shot("11_ball") tap("z")
  end
  wait(20) shot("12_throw") wait(60) shot("13_throw")
  for _=1,1500 do if game.mode~="battle" then break end key("z") wait(8) end
  check(#p.party==2 and p.party[2].id==v.id and p.party[2].ball==25,"caught in a Dream Ball")
  for _=1,30 do key("x") wait(10) end
  check(#d.visitors==3 and not game.script,"and gone from the forest")
  shot("14_after")
  game:event(require("src.core.game5.Story").warp,{map="zone:279",x=31,y=24,dir="up"})
  wait(240)
  shot("15_entrance")
  local boy
  for _,a in ipairs(game.field:actors(p)) do print("actor",a.id,a.script,a.x,a.y,a.flag) if a.flag==0x2d7 or a.script==2 then boy=a end end
  check(boy,"the boy is there")
  if boy then
    p.x,p.y,p.dir=boy.x,boy.y+1,"up"
    wait(30)
    for i=1,10 do key("z") wait(70) if i<9 then shot("16_boy"..i) end end
    check(#d.parcels==0 and Inventory.count(p,157)>0,"parcels picked up")
  end
  love.event.quit(failed and 1 or 0)
  while true do coroutine.yield() end
end
