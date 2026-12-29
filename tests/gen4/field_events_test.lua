-- Story branches are exercised with the real map, event and message data.
-- Battles resolve immediately here. The LÖVE route driver plays each turn.
local T=require("tests.harness").suite("HeartGold field events")
local Game=require("src.core.Game4")
local Maps=require("src.core.game4.Maps")
local Regions=require("tests.gen4.support.regions")
local World=require("src.core.game4.World")
local Profile=require("src.core.game4.Profile")
local SaveData=require("src.core.SaveData")
local Inventory=require("src.core.game4.Inventory")
local Gear=require("src.core.game4.Gear")
local Banks=require("src.core.game4.field.Banks")
local route=require("tests.gen4.world_test")
local Roster=require("src.core.game4.battle.Roster")
local Movement=require("src.core.game4.field.Movement")
local function noop() end

for map in pairs(World.names) do T.check(Banks[map]~=nil,"event bank for "..map) end
T.same({Gear.location({map=36,x=468,z=359})},{14,11,180},"Route 32 marker follows the route")
T.same({Gear.location({map=169})},{14,13,180},"Route 32 Center marker")
T.same({Gear.location({map=99})},{14,13,210},"Union Cave marker")
T.same({Gear.location({map=37,x=460,z=459})},{14,14,181},"Route 33 marker")
local rope={map=99,inventory={["78"]=1}}
T.check(not Inventory.use(rope,78) and rope.inventory["78"]==1,"missing cave entrance preserves the Rope")
local npc={x=3,z=1,dir="right"}
local tracks={Movement.start(npc,{{15,2},{1,1}})}
T.check(not Movement.update(tracks,0.05) and npc.x>3 and npc.x<4,"interpolation")
T.check(Movement.update(tracks,1) and npc.x==5 and npc.dir=="down","joined track")
local rom=os.getenv("HEARTGOLD_ROM")
if not rom then T.finish();return end
local file=assert(io.open(rom,"rb"))
local Cart=require("src.import.gen4.Cart")
local cart=Cart.open(file:read("*a"))
file:close()
-- Exercise real slot migration and the F6 write with an in-memory
-- filesystem. Only the cache lookup and GPU resources are substituted.
local function checkSlots(gym,south)
  local original=love
  love=require("tests.love_stub")
  assert(not SaveData.isPortable())
  local Scene=require("src.core.game4.Scene")
  local Title=require("src.core.game4.Title")
  local cached,scene,title=Cart.cached,Scene.new,Title.new
  Cart.cached=function() return cart end
  Scene.new=noop
  Title.new=function(_,save) return {save=save,startOpening=noop} end
  local function boot()
    SaveData.resetSlotState()
    local g=Game.new()
    g:load()
    return g
  end
  assert(SaveData.save(gym))
  local bytes=assert(love.filesystem.read("save_heartgold.lua"))
  local g=boot()
  T.check(g.title.save.map==135 and SaveData.activeSlot("heartgold")=="slot1","flat Gym save migrates")
  local first=SaveData.saveFilename("heartgold")
  local dual=g.dualScreen
  g:keypressed("f6")
  local second=SaveData.createSlot("heartgold")
  T.eq(second,"slot2","F6 preserves the newly migrated slot registry")
  assert(SaveData.setActiveSlot("heartgold",second)=="slot2")
  assert(SaveData.save(south))
  g=boot()
  T.check(g.title.save.map==37 and g.dualScreen~=dual,"new slot and display preference reload")
  T.eq(love.filesystem.read(first),bytes,"original Gym save remains byte-identical")
  assert(SaveData.setActiveSlot("heartgold","slot1"))
  T.eq(boot().title.save.map,135,"original Gym save can still Continue")
  Cart.cached,Scene.new,Title.new=cached,scene,title
  SaveData.resetSlotState()
  love=original
end
local function run(sprite,starter,rival)
  local p=Profile.new(sprite,"Tester")
  local w=World.new(cart,function() return 100 end)
  local game=Game.new()
  game.input:init(true)
  game.cart,game.player,game.world,game.strict=cart,p,w,true
  game.dialogue=require("src.core.game4.Dialogue").new(cart)
  game.font=require("src.core.game4.Font").new(cart)
  game.hud=require("src.core.game4.Hud").new(cart,game.font)
  game.scene={lifting=noop,update=noop}
  game.audio={play=noop,effect=noop,cry=noop,stopEffect=noop}
  game.starterView=require("src.core.game4.Starter").new(cart)
  local messages,challenged={},{}
  local deposit,gearReceipt,decline,gym
  function game:onMessage(bank,id,text)
    messages[bank.."/"..id]=assert(text)
    if bank==542 and (id==15 or id==16) then
      local ally=game:cast()[2]
      T.check(ally and ally.x==684 and ally.z==396 and ally.dir=="down"
        and p.x==685 and p.z==396,"partner follows the scripted walk outside Elm's Lab")
    end
  end
  function game:challenge(kind,id,after)
    challenged[id or kind]=(challenged[id or kind] or 0)+1
    after("won")
  end
  function game:naming(_,_,after) after("Silver") end
  game:place()
  local ev=game.events
  local function drain()
    for _=1,600 do
      if game.dialog then
        if ev.pendingGear then
          T.check(p.gear and game.dialog:find("Pokégear"),"hold the icon through the receipt page")
          gearReceipt=true
        end
        game.textTime=1e7
        local no=ev.id==decline or (p.map==61 and ev.id==13)
        game:advance(game.prompt and no and "x" or "z")
      elseif game.list and ev.id==9200 then game:action("x") -- finish Teala's explanation
      elseif game.list and deposit~=nil then
        if deposit then game:action("down") end
        game:action("z")
      elseif game.fieldPanel and game.menu and game.menu.limit then
        game.menu:keypressed("1")
        for _=2,#game.menu.digits do game.menu:keypressed("0") end
        game.menu:keypressed("return")
      elseif game.choice then
        local view=game.starterView
        if view.state=="ready" and not view.path then
          game:action(view.phase~="none" and game.choice~=(starter-149)/3 and (starter==155 and "left" or "right") or "z")
        end
        view:update(1)
      elseif game.pc then game.pc:action("z");game.pc:update(1)
      elseif ev.thread or ev.checkFrame then ev:update(100)
      else return end
    end
    error("Event did not finish on map "..p.map..", script "..ev.id)
  end
  local function walk(map,x,z,dir)
    local dest={map=map,x=x,z=z,liftUp=map==135 and z<18}
    local function arrived()return p.map==map and p.x==x and p.z==z end
    for _=1,16 do
      if arrived() then break end
      for _,k in ipairs(route(w,p,dest,p.starter)) do
        game:walk(k)
        if game.motion then game:updateMotion(5) elseif not game.fade then break end
        game.fade=nil
        local a,b,c=p.map,p.x,p.z
        drain()
        if p.map~=a or p.x~=b or p.z~=c then break end
      end
    end
    assert(arrived(),"Destination missed "..map.." "..x.." "..z)
    if dir then
      game:walk(dir)
      assert(not game.motion and not game.fade,"Expected to face the target")
      game:talk()
      drain()
    end
  end
  local function resume()
    p.actors=w:snapshot(p.map)
    p=assert(SaveData.decode(SaveData.encode(p)))
    w=World.new(cart,function() return 100 end)
    w:setPlayer(p)
    w:restore(p.map,p.actors)
    T.check(Profile.valid(w,p),"valid save on map "..p.map)
    game.world,game.player,game.events=w,p,nil
    game:place()
    ev=game.events
    drain()
  end
  local function step(dir)
    game:walk(dir)
    assert(game.motion,"Expected to move "..dir.." from "..p.map.."/"..p.x.."/"..p.z)
    game:updateMotion(5)
    drain()
  end
  local function blocked(x,reason)
    walk(36,x,304)
    step("down")
    local guard=w:object(36,1)
    T.check(p.x==x and p.z==303 and p.dir=="down" and messages["380/"..reason]
      and guard.x==477 and guard.z==305 and guard.dir=="left","Route 32 guard returns both actors")
    T.check(not p.flags["112"] and not p.inventory["239"] and (p.vars[tostring(0x408D)] or 0)==0,
      "blocked passage has no reward and keeps the trigger active")
  end
  local function crossing()
    walk(36,470,326)
    T.check(challenged[49]==1 and p.trainers["49"],"Route 32 trainer spots the player")
    walk(36,456,338,"up")
    T.check(p.taken["36:12"] and p.inventory["79"]==1,"Route 32 Repel")
    decline=3026
    walk(36,467,342,"left")
    decline=nil
    T.check(challenged[27]==1 and not p.contacts["12"] and messages["680/3"],"decline Liz's phone number")
    walk(36,468,383)
    T.check(challenged[57]==1 and messages["712/2"] and p.contacts["11"],"register Ralph")
    walk(36,451,400,"down")
    T.check(p.taken["36:16"] and p.inventory["336"]==1,"TM09 pickup after declining")
    walk(36,463,416,"left")
    T.check(messages["380/15"]~=nil,"Slowpoke Tail offer")
    walk(170,12,6)
    T.check(messages["267/4"] and p.inventory["437"]==1,"Route 32 escalator and first basement visit")
    decline=2
    walk(169,4,16,"up")
    decline=nil
    T.check(not p.inventory["445"] and messages["381/4"],"Old Rod can be declined")
    walk(169,4,16,"up")
    T.check(p.inventory["445"]==1 and p.spawn==28,"Old Rod and Route 32 blackout point")
    walk(169,2,18,"left")
    T.eq(p.inventory["494"],2,"Lure Balls")
    local mon=p.party[1]
    local key=tostring(mon.moves[1])
    mon.hp,mon.status,mon.pp[key]=1,"poison",0
    Roster.sync(p)
    walk(169,8,13,"up")
    T.check(mon.hp==mon.maxHp and not mon.status and mon.pp[key]>0,"nurse restores HP, status and PP")
    resume()
    walk(169,4,16,"up")
    walk(169,2,18,"left")
    T.check(messages["381/5"] and messages["381/11"] and p.inventory["494"]==2,
      "Center gifts remain claimed after Continue")
    walk(36,460,431)
    p.dir="down"
    game:talk();drain()
    T.check(p.flags["805"] and p.inventory["3"]==1,"hidden Great Ball")
    walk(99,27,43)
    resume()
    Inventory.add(p,78,2)
    local exit=p.ropeExit
    T.same({exit.map,exit.x,exit.z},{36,462,431},"the cave mouth on Route 32 is remembered")
    p.ropeExit={map=36,x=462,z=430} -- the cave mouth itself
    T.check(Inventory.use(p,78),"queue Rope return")
    game:step(1/60);drain()
    T.check(p.map==99 and not p.escapeRope and p.inventory["78"]==2,"blocked return refunds the Rope")
    -- Older saves have the inside of the same mouth instead.
    p.ropeExit,p.caveEntrance=nil,{map=36,x=27,z=43}
    T.check(Inventory.use(p,78),"use Rope at northern entrance")
    game:step(1/60)
    while game.motion do game:updateMotion(5) end
    drain()
    T.check(p.map==36 and p.x==462 and p.z==431 and p.inventory["78"]==1,"north Rope landing")
    walk(99,3,35,"up")
    T.check(p.inventory["57"]==1 and p.taken["99:5"],"Union Cave item ball")
    walk(99,8,29)
    walk(99,27,93)
    T.check(challenged[390]==1 and challenged[25]==1 and challenged[319]==1,"cave sightlines")
    resume()
    step("down")
    T.check(p.map==37 and p.x==467 and p.z==462,"emerge on Route 33")
    walk(37,471,475,"up")
    walk(37,472,475,"up")
    T.check(p.apricorns["4"]==1 and p.apricorns["6"]==1,"Route 33 Pink and Black Apricorns")
    walk(37,458,465)
    T.check(challenged[61]==1 and p.contacts["14"],"Anthony approaches and registers")
    walk(37,448,470)
    step("left")
    T.check(p.map==74 and p.x==447 and p.z==470,"Route 33 leads into Azalea Town")
    resume()
    walk(37,448,470)
    checkSlots(gym,assert(SaveData.decode(SaveData.encode(p))))
    local gear=Gear.new(cart,p,noop)
    T.check(gear.book[14] and gear.book[14].map==37 and gear.book[11] and not gear.book[12],"saved phone choices")
    walk(99,27,43)
    resume()
    T.check(Inventory.use(p,78),"use Rope after backtracking and Continue")
    game:step(1/60)
    while game.motion do game:updateMotion(5) end
    drain()
    T.check(p.map==37 and p.x==467 and p.z==462 and not p.inventory["78"],"south Rope landing")
    walk(99,27,43)
    for _,record in ipairs(p.party) do record.hp=0 end
    Roster.sync(p)
    game:whiteOut();drain()
    T.check(p.map==169 and p.x==8 and p.z==13 and p.hp==p.maxHp,
      "blackout in Union Cave recovers in Route 32 Center")
    walk(36,460,431)
    p.dir="down"
    game:talk();drain()
    T.eq(p.inventory["3"],1,"no second hidden pickup")
    walk(36,467,342,"left")
    T.check(challenged[27]==1 and messages["680/4"] and p.contacts["12"],"register later without a rematch")
    walk(98,3,7,"down")
    T.check(messages["382/2"]~=nil,"Route 32 gatehouse NPC")
    if not Maps[Regions.beyond(game.world,98,1,7,"left")] then
      walk(98,1,7)
      game:walk("left")
      T.check(not game.motion and p.map==98,"Ruins exit remains closed")
    end
    walk(158,8,13)
    T.check(challenged[49]==1 and challenged[61]==1 and challenged[25]==1 and p.spawn==3 and p.inventory["239"]==1,
      "return to Violet without repeated battles or reward")
  end
  drain()
  walk(64,9,5,"up")
  T.check(messages["733/33"]~=nil,"bedroom TV")
  walk(61,8,5,"up")
  T.eq(p.starter,starter,"starter")
  T.check(p.bag and p.canSave and p.trainerCard and p.optionsButton,"Mom's unlocks")
  T.check(messages[sprite==97 and "545/1" or "545/0"]:find(p.name),"correct Mom greeting")
  walk(63,5,7,"right")
  T.check(gearReceipt and not ev.pendingGear and not ev.menuGranted,"finish the Pokégear handoff")
  T.check(messages[sprite==97 and "542/16" or "542/15"],"meet friend outside lab")
  T.check(p.gear and p.inventory["17"]==5,"Pokégear and Potions")
  walk(33,654,387,"up")
  T.check(p.inventory["17"]==6 and p.taken["33:8"],"item ball removed after pickup")
  walk(143,5,8)
  T.check(p.dex and p.shoes and p.mapCard and p.inventory["468"]==1,"Route 30 rewards")
  walk(33,596,393,"up")
  T.eq(p.apricorns["3"],1,"Route 29 tree")
  game:talk();drain()
  T.eq(p.apricorns["3"],1,"one harvest per day")
  walk(61,4,11)
  T.check(challenged[rival]==1 and p.rivalName=="Silver" and p.eggReturned,"rival and Egg")
  T.check(messages["543/27"]:find(p.rivalName),"rival substitution")
  walk(68,6,8,"up")
  T.check(messages["20/5"]~=nil,"Mart shelf")
  T.check(challenged.tutorial==1 and p.inventory["4"]==5,"catching tutorial")
  walk(69,8,13,"up")
  T.check(p.hp==p.maxHp and messages["40/2"],"Pokémon Center script")
  local lane=sprite==97 and 476 or 475
  blocked(lane,4)
  walk(156,12,10,"up")
  T.check(challenged[290]==1 and p.towerCleared and p.inventory["397"]==1,"Elder Li and Flash")
  walk(135,15,5,"up")
  T.check(challenged[20]==1 and p.badges==1 and p.inventory["378"]==1,"Badge and Roost")
  T.check(messages["558/2"]:find(p.name) and messages["558/2"]:find("Zephyr"),"badge dialogue")
  game:talk();drain()
  T.check(messages["558/5"] and challenged[20]==1 and p.inventory["378"]==1,"post-badge dialogue")
  T.check(Profile.valid(w,p),"valid upper Gym save")
  if starter==155 then gym=assert(SaveData.decode(SaveData.encode(p))) end
  blocked(lane,2)
  T.check(messages[sprite==97 and "716/36" or "716/35"]~=nil,"Elm call")
  if starter==155 then
    decline=3
    walk(157,6,9,"up")
    decline=nil
    T.check(not p.party[2] and messages["557/8"],"declining the Egg leaves the aide available")
    resume()
    blocked(476,2)
  elseif starter==158 then
    for i=2,6 do p.party[i]={species=16,level=3} end
    walk(157,6,9,"up")
    T.check(#p.party==6 and not p.flags["112"] and messages["557/7"],"full party cannot claim the Egg")
    for i=6,2,-1 do table.insert(p.box,table.remove(p.party)) end
    resume()
  end
  walk(157,6,9,"up")
  T.check(p.party[2].egg and p.party[2].species==175 and not p.caught["175"],"Togepi Egg")
  walk(158,8,13)
  T.check(messages["556/16"]~=nil,"Kimono Girl")
  if starter==158 then Inventory.add(p,239,999) end
  walk(36,lane,304)
  step("down")
  if starter==158 then
    T.check(p.z==305 and not p.flags["116"] and p.vars[tostring(0x408D)]==1,
      "a full stack still opens the route without claiming the gift")
    Inventory.remove(p,239,999)
    resume()
    walk(36,476,305,"right")
  end
  T.check(p.z==305 and p.flags["112"] and p.vars[tostring(0x408D)]==1
    and p.inventory["239"]==1 and p.flags["116"],"Egg unlocks the guard and one Miracle Seed")
  resume()
  walk(36,476,305,"right")
  T.check(messages["380/7"] and p.inventory["239"]==1,"guard cannot repeat the gift after Continue")
  if starter==155 then crossing() end
  for _,record in ipairs(p.party) do record.hp=0 end
  Roster.sync(p)
  game:whiteOut();drain()
  T.check(p.hp==p.maxHp and messages["40/44"]~=nil,"blackout recovery")
  local cash=p.money
  deposit=true
  walk(63,5,7,"right")
  T.check(p.savings==1000 and p.money==cash-1000 and messages["545/23"],"deposit at home")
  deposit=false
  game:talk();drain()
  T.check(p.savings==0 and p.money==cash and messages["545/24"],"withdraw at home")
  w:resetObjects(135)
  local trainer=w:object(135,1)
  local oldX,oldZ=trainer.x,trainer.z
  trainer.x=oldX+1
  local state=w:snapshot(135)
  w:resetObjects(135)
  T.check(not w:canStand(135,oldX,oldZ,true),"trainer blocks original tile")
  w:restore(135,state)
  T.check(w:canStand(135,oldX,oldZ,true),"resume after trainer approach")
end
run(0,155,497)
run(97,152,496)
run(0,158,495)
T.finish()
