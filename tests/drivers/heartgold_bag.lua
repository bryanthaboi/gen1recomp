-- Pictures of the Bag, of what items do on the party screen, of selling and of
-- saving. Use a fresh, imported test identity.
--   HG_BAG_OUT=/out hg-driver tests/drivers/heartgold_bag.lua
-- HG_BAG_DUAL=1 shows both screens.
return function(game)
  assert((os.getenv("POKEPORT_IDENTITY") or ""):match("^heartgold%-test%-"))
  local out=assert(os.getenv("HG_BAG_OUT"),"set HG_BAG_OUT")
  local FieldMenu=require("src.core.game4.FieldMenu")
  local Inventory=require("src.core.game4.Inventory")
  local Profile=require("src.core.game4.Profile")
  local Roster=require("src.core.game4.battle.Roster")
  game.strict,game.title=true,nil
  game.options.dualScreen=os.getenv("HG_BAG_DUAL")=="1"
  game:applyOptions()
  local p=Profile.new(0,"Ethan")
  p.map,p.x,p.z,p.dir=33,665,404,"up"
  p.starter,p.bag,p.canSave,p.dex,p.gear,p.trainerCard,p.optionsButton=155,true,true,true,true,true,true
  p.party={{species=155,level=20,moves={33,43,108,52},isStarter=true,item=155},{species=16,level=14,moves={33,28,16,17}},
    {species=175,level=1,moves={33},egg=true},{species=133,level=20,moves={33}}}
  Roster.prepare(game.cart,p)
  for _,id in ipairs({17,17,17,18,19,20,21,22,23,24,28,44,50,76,78,84,94,92,378,379,328,420,425,149,155,140,450,445,468,502,437}) do Inventory.add(p,id) end
  game.player=p
  game:place()
  p.settings=p.settings or {1,1,0}
  p.settings[1]=2
  game.fade,game.areaTimer=nil,0
  if game.events then game.events.thread=nil end
  local n=0
  local function picture(name)
    n=n+1
    game:draw()
    for i,canvas in ipairs({game.canvas,game.dualScreen and game.bottom or nil}) do
      local image=canvas:newImageData()
      local f=assert(io.open(("%s/%02d-%s%s.png"):format(out,n,name,i==2 and "-lower" or ""),"wb"))
      f:write(image:encode("png"):getString())
      f:close()
      image:release()
    end
  end
  local function wait(frames) for _=1,frames or 20 do game:step(1/60) end end
  local function keys(...) for _,key in ipairs({...}) do game.menu:action(game,key) wait() end end
  local function app(slot)
    game.menu=FieldMenu.new(game)
    game.menu.cursor=slot
    keys("z")
    return game.menu.panel
  end
  local bag=app(3)
  keys("r") picture("list")
  keys("up") picture("tab")
  keys("down","z") picture("menu")
  keys("right","z") picture("throw")
  keys("up","z") wait(120) picture("throw-ask")
  keys("x","z","right","down","z","right") picture("move")
  keys("x","r","r") picture("machines")
  keys("z") picture("machine")
  keys("z") wait(120) picture("booted")
  keys("z") wait(120) keys("z") wait(120) picture("teach-ask")
  keys("z") picture("able")
  keys("z") wait(200) picture("taught")
  keys("x","x") wait(200)
  keys("x","x","x")
  bag=app(3)
  bag:select(4)
  bag.selection=4
  bag.at=nil
  keys("z") picture("hm")
  keys("x")
  bag:select(8) wait() picture("keys")
  bag:select(1) wait()
  -- Medicine, whose HP go up on the party screen.
  p.party[1].hp=2
  bag:select(2) bag.selection=1
  keys("z","z") picture("whom")
  keys("z") wait(1) picture("filling")
  wait(200) picture("filled")
  keys("z") wait(30)
  game.menu=nil
  local party=app(2)
  keys("z") wait(30) picture("party-menu")
  keys("down","z") wait(30) picture("switch")
  game.menu:action(game,"right") game.menu:action(game,"z") wait(16) picture("slide")
  wait(80) picture("switched")
  party=nil
  game.menu=nil
  local Mart=require("src.core.game4.Mart")
  local shop=Mart.new(game.cart,p,function() game.menu=nil end)
  shop.game,shop.audio=game,game.audio
  game.menu,game.fieldPanel=shop,true
  local function press(...) for _,key in ipairs({...}) do shop:keypressed(key) wait() end end
  press("down","z")
  shop.bag:select(2) shop.bag.selection=1 wait()
  picture("sell")
  press("z") wait(120) press("up") picture("sell-many")
  press("z") wait(120) picture("sell-ask")
  press("z") wait(120) picture("sold")
  game.menu,game.fieldPanel=nil,nil
  app(6)
  wait(60) picture("save")
  love.event.quit(0)
end
