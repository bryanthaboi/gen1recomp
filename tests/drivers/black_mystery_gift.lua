-- Black's Mystery Gift against a gift server with every gift switched on, up to
-- the deliveryman's handover. GIFT_KEY is the public key of that server.
--   GIFT_KEY=... POKEPORT_SYNC_URL=http://127.0.0.1:8791 BLACK_OUT=/out \
--     tools/run_driver.sh black black-test-gift tests/drivers/black_mystery_gift.lua
-- BLACK_DUAL=1 shows both screens.
return function(g)
  io.stdout:setvbuf("no")
  assert((os.getenv("POKEPORT_IDENTITY") or ""):match("^black%-test%-"))
  local out=assert(os.getenv("BLACK_OUT"),"set BLACK_OUT")
  require("src.online.GiftFeed").PUBKEY=assert(os.getenv("GIFT_KEY"),"set GIFT_KEY")
  local MysteryGift=require("src.core.game5.MysteryGift")
  local Persistence=require("src.core.game5.Persistence")
  local Story=require("src.core.game5.Story")
  local n=0
  local function write(canvas,name)
    local f=assert(io.open(("%s/%s.png"):format(out,name),"wb"))
    f:write(canvas:newImageData():encode("png"):getString())
    f:close()
  end
  local function shot(name)
    g:draw()
    n=n+1
    write(g.canvas,("%02d-%s"):format(n,name))
    if g.dualScreen and g.bottom then write(g.bottom,("%02d-%s-low"):format(n,name)) end
  end
  local function check(ok,name)
    print(ok and "PASS" or "FAIL",name)
    if not ok then love.event.quit(1) coroutine.yield() end
  end
  local function listed() return g.mode=="services" and g.service and not g.service.job end
  local function printed() return g.mode~="dialogue" or g.printTime*g.printRate>=g.pageLength end
  local function settle(done,seen)
    for i=1,3000 do
      if done() then return end
      if seen then seen(i) end
      if g.mode=="dialogue" and printed() then g:press("a") end
      g:step(1/60)
      if g.service and g.service.job then love.timer.sleep(0.01) end
      if i%4==0 then coroutine.yield() end
    end
    error("stuck in "..tostring(g.mode))
  end
  local function key(name) g:press(name) for _=1,3 do g:step(1/60) end end
  local function pick(label)
    settle(listed)
    for i,row in ipairs(g.service.rows or g.service.buttons) do
      if row==label then g.service.index=i return key("a") end
    end
    error("no row "..label)
  end
  g.dualScreen=os.getenv("BLACK_DUAL")=="1"
  while g.background~="title" and g.background~="titlesave" and not g.battle do coroutine.yield() end

  g.script,g.motion=nil,nil
  local p=g.player
  p.stage,p.starter,p.name,p.season,p.townMap=5,495,"Test",1,true
  p.party={g.battle:mon(497,50,20)}
  local zone=g.field:zone("zone:20")
  local man
  for _,obj in ipairs(zone.list) do if obj.script==10397 then man=obj end end
  p.map,p.x,p.y,p.dir=g.field:mapName(20),man.x,man.y-1,"down"
  p.mysteryGift=nil
  check(Persistence.write(g),"test save")
  g.continue,g.hasFile=Persistence.read(g)
  g:scene("titlesave")
  g.cursor=3
  shot("title")
  key("a")
  settle(listed)
  shot("menu")
  pick("INFO")
  settle(listed)
  shot("info")
  key("b")
  local names={"Celebi","Liberty"}
  for turn,name in ipairs(names) do
    pick("RECEIVE GIFT")
    settle(listed)
    if turn==1 then shot("routes") end
    key("a")
    settle(function() return g.mode=="confirm" end)
    if turn==1 then shot("question") end
    key("a")
    for _=1,20 do g:step(1/60) coroutine.yield() end
    if turn==1 then shot("searching") end
    settle(listed)
    check(#g.service.rows>30,"the server's gifts: "..#g.service.rows-1)
    local found
    for i,row in ipairs(g.service.rows) do if row:find(name,1,true) then found=i break end end
    check(found,"offered "..name)
    g.service.index=found
    shot("gifts-"..name)
    key("a")
    settle(function() return g.mode=="confirm" end)
    shot("receive-"..name)
    key("a")
    local taken
    settle(listed,function(i) if i==40 and not taken then taken=true shot("received-"..name) end end)
  end
  pick("CHECK THE CARD ALBUM")
  settle(listed)
  shot("album")
  key("a")
  settle(listed)
  shot("card")
  key("b")
  settle(listed)
  key("b")
  settle(listed)
  key("b")
  settle(function() return g.background=="title" and not g.script end)
  for _=1,40 do g:step(1/60) end
  shot("back")
  local saved=Persistence.read(g)
  check(saved and #MysteryGift.cards(saved)==2,"both cards are saved")

  g.continue=saved
  g:scene("titlesave")
  g.cursor=1
  key("a")
  settle(function() return g.mode=="field" and not g.script end)
  p=g.player
  for _=1,300 do g:step(1/60) end
  shot("center")
  for turn,name in ipairs(names) do
    g:event(Story.talk,"local",man.x,man.y)
    local last
    settle(function() return g.mode=="field" and not g.script end,function()
      if g.mode=="dialogue" and printed() and g.page~=last then
        last=g.page
        shot("delivery-"..name)
      end
    end)
    check(not g.scriptError and MysteryGift.waiting(p)==#names-turn,"handed over "..name)
  end
  check(p.party[2].id==251 and p.inventory[574]==1,"Celebi and the Liberty Pass")
  love.event.quit(0)
end
