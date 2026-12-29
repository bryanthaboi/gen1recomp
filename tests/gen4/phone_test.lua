-- HEARTGOLD_ROM=/path/to/your.nds luajit tests/gen4/phone_test.lua
-- Calls that come in by themselves, and TM05 from behind Route 32's tree.
-- The phone's clock is moved by hand, so no test waits for real time.
local T=require("tests.harness").suite("HeartGold phone and TM05")
local Phone=require("src.core.game4.field.Phone")
local Maps=require("src.core.game4.Maps")
local Profile=require("src.core.game4.Profile")
local check,eq,same=T.check,T.eq,T.same
local clock=1000000
Phone.now=function() return clock end
-- The highest roll every time: nobody calls without a reason. Chats and what
-- is said are in phone_calls_test.lua.
local Calls=require("src.core.game4.Calls")
Calls.roll=function(n) return n-1 end

local rom=os.getenv("HEARTGOLD_ROM")
if not rom or rom=="" then return T.finish() end
local file=assert(io.open(rom,"rb"))
local cart=require("src.import.gen4.Cart").open(file:read("*a"))
file:close()

-- Timing alone.
local function field(calls,map)
  local sounds={}
  local game={cart=cart,player={map=map or 38,gear=true,flags={},contacts={["6"]=true},calls=calls or {}},
    effect=function(_,id) sounds[#sounds+1]=id end}
  -- Stops early when the phone begins to ring.
  local function wait(seconds)
    local before=Phone.ringing(game)
    for _=1,seconds do
      clock=clock+1
      Phone.update(game)
      Phone.try(game)
      if not before and Phone.ringing(game) then break end
    end
    return Phone.ringing(game)
  end
  return game,wait,sounds
end
do
  local game,wait,sounds=field()
  Phone.trigger(game,Phone.eggFound)
  check(not wait(59),"nobody calls at once")
  local ring=wait(2)
  check(ring and ring.contact==6 and ring.trigger==5,"the man calls within a minute")
  for _=1,90 do Phone.sound(game,1/30) end
  same(sounds,{2169,2169,2169},"the tone comes once a second")
  check(wait(30),"it rings for half a minute")
  check(not wait(2),"and then gives up")
  eq(game.player.calls["5"],1,"but the call is still to come")
  check(not wait(9*60),"he waits ten minutes")
  check(wait(61),"and tries again")
  local before=Phone.answer(game)
  check(before.contact==6 and not Phone.ringing(game) and game.player.calls["5"]==nil,"an answered call is over")
  check(not wait(3600),"and doesn't come again")
  eq(Phone.answer(game),nil,"there is nothing left to answer")
end
do
  local game,wait=field({["5"]=1})
  check(not wait(599) and wait(61),"a call from the save rings after ten minutes")
  Phone.stop(game)
  check(not Phone.ringing(game) and game.player.calls["5"]==1,"an interrupted call stays pending")
  check(not wait(599) and wait(61),"and rings ten minutes later")
  -- The game was closed for an hour, or for a moment.
  game,wait=field({["5"]=1})
  game.player.clock=clock-3600
  check(not wait(540),"an hour away doesn't count")
  game,wait=field({["5"]=1})
  game.player.clock=clock-540
  check(wait(61),"nine minutes do")
  game,wait=field({["5"]=1})
  game.player.clock=clock+86400
  check(not wait(599) and wait(61),"a clock set back starts again")
  game,wait=field({["0"]=1},61)
  check(not wait(1300),"Elm doesn't call his own lab")
  game.player.map=60
  check(wait(661).contact==1,"but he does outside")
  game,wait=field({["5"]=1})
  game.player.contacts={}
  check(not wait(1300),"nobody without the number")
  game,wait=field({["5"]=1})
  game.player.gear=nil
  check(not wait(1300),"nobody without a Pokégear")
  -- Bill doesn't let it ring.
  game,wait=field({["3"]=1})
  local begun={}
  game.events={begin=function(_,id) begun[#begun+1]=id end}
  check(not wait(661) and begun[1]==2047,"a forced call begins at once")
  eq(Phone.forced(game).contact,9,"it is Bill")
  eq(game.player.calls["3"],nil,"and he is no longer waiting")
  -- Two at the same time come one after the other.
  game,wait=field({["0"]=1,["5"]=1})
  local seen={}
  for _=1,2 do
    check(wait(661),"someone calls")
    seen[Phone.answer(game).trigger]=true
  end
  check(seen[0] and seen[5] and not wait(1300),"each once")
  for _,id in ipairs({135,136,180}) do
    game,wait=field({["5"]=1},id)
    check(not wait(1300),Maps[id].name.." has no reception")
  end
end
-- Damaged and old saves.
do
  local function prepared(calls,at)
    local p=Profile.new(0,"T")
    p.calls,p.clock=calls,at
    Profile.prepare(p)
    return p.calls,p.clock
  end
  same(prepared(nil),{},"no calls in an old save")
  same(prepared({["5"]=0,["0"]=true,["13"]=1,x=2}),{["0"]=1,["5"]=1},"only known calls are kept")
  same(prepared("x"),{},"unreadable calls")
  for _,at in ipairs({"x",-5,1.5,0/0,1/0}) do eq(select(2,prepared({},at)),nil,"a damaged clock") end
  eq(select(2,prepared({},123)),123,"a good one is kept")
end

local Run=require("tests.gen4.support.field_run")
local route33=require("tests.gen4.support.route33_save")
local Inventory=require("src.core.game4.Inventory")
local Menu=require("src.core.game4.FieldMenu")

-- 1. TM05.
local function cutter(change)
  local p=route33(0,155)
  p.map,p.x,p.z,p.dir=36,462,321,"up"
  p.badges,p.badgeSet=2,{["0"]=true,["1"]=true}
  p.party={{species=155,isStarter=true,level=18,moves={15,52,43,98}},{species=95,level=18,moves={33}},
    {species=175,level=1,egg=true}}
  if change then change(p) end
  return Run.new(cart,p)
end
do
  local r=cutter()
  check(not r:reaches(36,471,311),"the man stands behind the tree")
  r:talk("up")
  check(r.sounds[1610] and r:reaches(36,471,311),"Cut opens the way")
  r:walk(36,471,311,"down")
  eq(r:count(332),1,"he gives TM05")
  check(r.messages["380/10"] and r.messages["380/12"],"and explains it")
  r:talk("down")
  eq(r:count(332),1,"only one")
  check(r:continue(),"Continue keeps it")
  r:talk("down")
  eq(r:count(332),1,"also after Continue")
  local cyndaquil,onix,egg=r.p.party[1],r.p.party[2],r.p.party[3]
  eq(Inventory.move(332),46,"TM05 is Roar")
  check(not Inventory.use(r.p,332,cyndaquil,cart,52),"Cyndaquil can't learn it")
  check(not Inventory.use(r.p,332,egg,cart),"nor can an Egg")
  eq(r:count(332),1,"a refusal costs nothing")
  check(Inventory.use(r.p,332,onix,cart),"Onix can")
  check(onix.moves[2]==46 and onix.pp["46"]==20,"with 20 PP")
  eq(r:count(332),0,"and the TM is used up")
  r.p.inventory["332"]=1
  check(not Inventory.use(r.p,332,onix,cart) and r:count(332)==1,"not twice")
  onix.moves,onix.pp={15,33,20,88},{["15"]=30,["33"]=35,["20"]=20,["88"]=15}
  check(not Inventory.use(r.p,332,onix,cart,15) and onix.moves[1]==15 and r:count(332)==1,"it can't replace Cut")
  check(Inventory.use(r.p,332,onix,cart,20) and onix.moves[3]==46 and onix.moves[1]==15,"but another move")
  check(r:continue(),"Continue keeps Roar")
  r=cutter(function(p) p.inventory["332"]=99 end)
  r:talk("up")
  r:walk(36,471,311,"down")
  eq(r:count(332),99,"no room for another")
  r.p.inventory["332"]=nil
  r:talk("down")
  eq(r:count(332),1,"he keeps it until there is")
end

-- 2. The real field, one step of the game at a time.
local function noop() end
local function dummy(w,h,_,bytes)
  if bytes and type(w)=="number" then assert(#bytes==w*h*4) end
  return {setFilter=noop,setWrap=noop,setPixel=noop,release=noop,setTexture=noop,send=noop}
end
local drawn
love={image={newImageData=dummy},graphics={newImage=dummy,newMesh=dummy,newShader=dummy,
  newQuad=function(...) return {...} end,getColor=function() return 1,1,1,1 end,setColor=noop,setBlendMode=noop,
  draw=function(image) assert(image);drawn=drawn+1 end,push=noop,pop=noop,rectangle=noop,clear=noop,
  setShader=noop,setDepthMode=noop,translate=noop,scale=noop}}
local function start(change)
  local p=route33(0,155)
  p.map,p.x,p.z,p.dir=38,372,440,"up"
  p.party[2]=nil
  p.contacts["6"]=true
  p.flags[tostring(0x70)],p.flags[tostring(0x9F)]=true,true
  if change then change(p) end
  return Run.new(cart,p)
end
-- seconds of real time, with a few steps of the game in each. Stops early
-- when the phone begins to ring.
local function wait(r,seconds)
  local before=Phone.ringing(r.game)
  for _=1,seconds do
    clock=clock+1
    for _=1,3 do r.game:step(1/60) end
    if not before and Phone.ringing(r.game) then break end
  end
  return Phone.ringing(r.game)
end
local function key(r,...) for _,k in ipairs({...}) do r.game:action(k) end end
-- Opens the menu, which offers the Pokégear while the phone rings.
local function pickUp(r)
  key(r,"escape")
  eq(r.game.menu.cursor,4,"the menu offers the Pokégear")
  key(r,"z")
  return r.game.menu.panel
end
local function hangUp(r)
  local gear=r.game.menu.panel
  for _=1,20 do
    if not gear.lines then break end
    gear.printed=1e6
    gear:keypressed("z")
    gear:update(1)
  end
  check(not gear.lines,"the call ends")
  key(r,"x","x","x")
  check(not r.game.menu,"and the menu closes")
end

do
  local r=start(function(p)
    p.daycare={mons={{species=16,level=10,moves={33},pp={},gender=0,pid=300,boarded=0},
      {species=16,level=10,moves={33},pp={},gender=1,pid=1,boarded=254}}}
  end)
  local DayCare=require("src.core.game4.field.DayCare")
  local step=DayCare.step
  DayCare.step=function(c,p) return step(c,p,function(low) return low end) end
  r:press("up")
  DayCare.step=step
  -- The lowest rolls make a personality of 0, which is no Egg. Try the next.
  if not r.p.daycare.egg then r.p.daycare.mons[2].boarded=254;DayCare.step=function(c,p)
    return step(c,p,function(low) return low+1 end) end;r:press("up");DayCare.step=step end
  check(r.p.daycare.egg and r.p.calls["5"]==1,"an Egg is found")
  check(r:continue() and r.p.calls["5"]==1,"the call survives Continue")
  check(not wait(r,300),"Continue starts the ten minutes again")
  check(wait(r,361),"then the phone rings")
  check(r.sounds[2169],"with its tone")
  local x,z=r.p.x,r.p.z
  r:press("up")
  check((r.p.x~=x or r.p.z~=z) and Phone.ringing(r.game),"walking doesn't stop it")
  drawn=0
  r.game.dualScreen=false
  -- The window's art comes from the lower screen, whose green must stay out.
  local newImageData,sheet=love.image.newImageData,nil
  love.image.newImageData=function(w,h,f,bytes)
    if w==256 and h==48 then sheet=bytes end
    return newImageData(w,h,f,bytes)
  end
  Menu.drawCaller(r.game,nil,1)
  love.image.newImageData=newImageData
  check(drawn>12,"the caller is shown with one screen")
  local green,solid=0,0
  for at=1,#sheet,4 do
    local red,g,b,alpha=sheet:byte(at,at+3)
    if alpha>0 then
      solid=solid+1
      if red==24 and g==206 and b==115 then green=green+1 end
    end
  end
  check(solid>0 and green==0,"without a green block over the map")
  key(r,"escape")
  r.game.menu.cursor=3
  key(r,"z")
  check(not Phone.ringing(r.game) and r.p.calls["5"]==1,"opening the Bag stops it")
  key(r,"x","x")
  check(not wait(r,540) and wait(r,120),"it rings again later")
  local gear=pickUp(r)
  eq(r.p.calls["5"],nil,"answered")
  check(r:flag(0x992),"the man remembers his first call")
  check(gear.lines and #gear.lines>0 and not gear.dial,"he speaks at once")
  eq(gear.contacts[gear.cursor],6,"and is chosen in the list")
  drawn=0
  gear:draw()
  check(drawn>0,"the call can be drawn")
  local first=table.concat(gear.lines)
  check(not first:find("{",1,true) and not first:find("nil",1,true),"with every word filled in")
  hangUp(r)
  check(not wait(r,1300),"nobody calls again")
  check(r.p.daycare.egg,"and the Egg is still with him")
  -- Later Eggs only with a subscription.
  r.p.daycare.egg=nil
  local function another()
    r.p.daycare.mons[2].boarded=254
    DayCare.step=function(c,p) return step(c,p,function(low) return low+1 end) end
    r:press("down");DayCare.step=step
    check(r.p.daycare.egg,"another Egg")
  end
  another()
  check(r.p.calls["5"]==nil and not wait(r,661),"no call unless asked for")
  r.p.daycare.egg=nil
  r.p.flags[tostring(0x99E)]=true
  another()
  check(wait(r,121),"a call when asked for")
  gear=pickUp(r)
  check(gear.lines and table.concat(gear.lines)~=first,"with other words")
  hangUp(r)
  -- Taking the Egg first makes the call pointless.
  r.p.daycare.egg=nil
  another()
  r:walk(38,365,411,"up")
  check(r.p.calls["5"]==nil and not wait(r,1300),"no call after a visit")
end

-- Nothing is interrupted.
do
  local function due() local r=start(function(p) p.calls={["5"]=1} end);wait(r,540);return r end
  local r=due()
  r.game.battle={update=noop}
  check(not wait(r,900),"no call in a battle")
  r.game.battle=nil
  check(wait(r,2),"but soon after it")
  r=due()
  key(r,"escape")
  check(not wait(r,900),"nor in the menu")
  key(r,"x")
  check(wait(r,2),"but soon after it")
  r=due()
  r.game:say("Hello.",noop)
  check(not wait(r,900),"nor during a message")
  key(r,"z","z")
  check(wait(r,2),"but soon after it")
  for _,name in ipairs({"list","pc","namingScreen","choice","fade"}) do
    r=due()
    r.game.starterView={update=noop}
    r.game[name]=name=="fade" and 1e6 or {update=noop}
    check(not wait(r,900),"nor during "..name)
    r.game[name]=nil
    check(wait(r,2),"but soon after it")
  end
  r=due()
  r.ev.thread=coroutine.create(function() while true do coroutine.yield("wait",1e9) end end)
  check(not wait(r,900),"nor in a scene")
  r.ev.thread,r.ev.timer=nil,nil
  check(wait(r,2),"but soon after it")
  -- What stops the ringing, and what doesn't.
  local function ringing() local s=due();assert(wait(s,62));return s end
  r=ringing()
  key(r,"escape")
  r.game.menu.cursor=6
  key(r,"z")
  check(Phone.ringing(r.game),"saving doesn't stop it")
  r=ringing()
  r.ev:begin(2022)
  check(not Phone.ringing(r.game) and r.p.calls["5"]==1,"a script does")
  r=ringing()
  local Battle=require("src.core.game4.battle.Battle")
  local new=Battle.new
  Battle.new=function() return {start=noop} end
  r.game:startBattle(16,3)
  Battle.new=new
  check(not Phone.ringing(r.game) and r.p.calls["5"]==1,"so does a wild Pokémon")
  r=ringing()
  r:walk(331,3,8)
  check(not Phone.ringing(r.game) and r.p.calls["5"]==1,"and a door")
  r=ringing()
  check(r:continue() and not Phone.ringing(r.game) and r.p.calls["5"]==1,"and Continue")
end

-- With two screens the icon on the lower one hops and can be tapped.
do
  local r=start(function(p) p.calls={["5"]=1} end)
  r.game.dualScreen=true
  drawn=0
  Menu.drawLower(r.game)
  local quiet=drawn
  assert(wait(r,661))
  for _,at in ipairs({0,0.1,0.3,0.5}) do
    r.game.time=at
    drawn=0
    Menu.drawLower(r.game)
    check(drawn>quiet+12,"the lower screen names the caller")
  end
  -- The caller's window covers no icon or caption, with RECOMP or without.
  local function window(menu)
    local x,y,x2,y2
    local draw=Menu.drawCaller
    Menu.drawCaller=function(...)
      love.graphics.rectangle=function(_,left,top,w,h) x,y,x2,y2=left-24,top-8,left+w+8,top+h+8 end
      draw(...)
      love.graphics.rectangle=noop
    end
    menu:draw(r.game)
    Menu.drawCaller=draw
    for slot in pairs(menu.icons) do
      local left,top=slot<=4 and 24 or 104,22+(slot-1)%4*40
      check(x2<=left or x>=left+40 or y2<=top or y>=top+40,"button "..slot.." stays free")
    end
    check(x>=0 and y>=0 and x2<=256 and y2<=192,"the window is on the screen")
    return x,y
  end
  local ring=r.game.phone.ring
  for _,contact in ipairs({6,1}) do
    ring.contact=contact
    for _,dual in ipairs({true,false}) do
      r.game.dualScreen=dual
      local menu=Menu.new(r.game)
      check(menu.icons[4] and menu.icons[8],"the menu has the Pokégear and RECOMP")
      local x=window(menu)
      check(x>=144,"the window is beside the buttons")
    end
    r.game.dualScreen=true
    same({window(r.game.lowerMenu)},{64,144},"it stays beside the Pokégear on the lower screen")
  end
  ring.contact=6
  Menu.touchLower(r.game,40,60)
  check(not Phone.ringing(r.game) and r.p.calls["5"]==1,"tapping another icon stops the ringing")
  r.game.menu=nil
  assert(wait(r,661))
  Menu.touchLower(r.game,40,150)
  local gear=r.game.menu and r.game.menu.panel
  check(gear and gear.lines and gear.contacts[gear.cursor]==6,"tapping the Pokégear answers")
  eq(r.p.calls["5"],nil,"and the call is done")
  hangUp(r)
  -- Without a call the same tap only opens the Pokégear.
  Menu.touchLower(r.game,40,150)
  check(r.game.menu.panel and not r.game.menu.panel.lines,"nobody is on the line otherwise")
end

-- 3. Elm and the Togepi.
do
  local r=start(function(p) p.party[2]={species=175,level=1,egg=true} end)
  local function elmCall()
    local gear=require("src.core.game4.Gear").new(cart,r.p,noop)
    for i,id in ipairs(gear.contacts) do if id==1 then gear.cursor=i end end
    for _=1,3 do gear:keypressed("z") end
    return table.concat(gear.lines)
  end
  local waiting=elmCall()
  r.p.party[2].eggCycles,r.p.eggSteps=0,254
  r:press("up")
  check(not r.p.party[2].egg and r:flag(0x983),"Togepi hatches")
  eq(r.p.calls["0"],1,"Elm has heard of it")
  check(wait(r,61),"and calls within a minute")
  eq(Phone.ringing(r.game).contact,1,"it is Elm")
  local gear=pickUp(r)
  local said=table.concat(gear.lines)
  hangUp(r)
  eq(r.p.calls["0"],nil,"he calls once")
  check(r:continue() and not wait(r,1300),"also after Continue")
  local own=elmCall()
  check(own~=waiting and own:find(said:sub(1,20),1,true),"he says the same when called")
  -- His thanks, once.
  local before=r:count(229)
  r.p.party[1],r.p.party[2]=r.p.party[2],r.p.party[1]
  r.p.map,r.p.x,r.p.z=61,4,12
  r.p.calls["0"]=1
  r.game:place();r:drain()
  local elm
  for _,o in ipairs(r.w:objects(61)) do if o.id==0 then elm=o end end
  local function visit()
    r.ev:begin(elm.script,elm);r:drain()
  end
  visit()
  eq(r:count(229),before+1,"an Everstone for showing Togepi")
  eq(r.p.calls["0"],nil,"a visit makes his call pointless")
  visit()
  eq(r:count(229),before+1,"only one")
  check(r:flag(0x11A) and r:continue(),"Continue keeps it")
  visit()
  eq(r:count(229),before+1,"also after Continue")
  check(elmCall()~=own,"he has something else to say now")
end
-- 4. The Bike Shop is on the line at once, also while the player rides.
do
  local r=start(function(p)
    p.travel,p.flags["2436"],p.calls="bike",nil,{["2"]=1}
    p.inventory["450"]=1
  end)
  local spoken={}
  r.onMessage=function(_,bank,id) spoken[#spoken+1]=bank.."/"..id end
  local input=require("src.core.Input")
  input:keypressed("down")
  local seconds=0
  repeat wait(r,1);seconds=seconds+1 until r.ev.thread or seconds==700
  input:keyreleased("down")
  check(r.ev.thread and seconds>=590 and not r.game.motion,"the call begins within the ten minutes, standing")
  check(not Phone.ringing(r.game),"without waiting for the Pokégear")
  r:drain()
  same(spoken,{"642/3"},"it is the Bike Shop")
  check(r:flag(2436) and r.p.calls["2"]==nil,"the Bicycle is the player's to keep")
  check(r.p.travel=="bike" and not r.game.follower,"who rides on alone")
  check(not wait(r,1300) and #spoken==1 and r:continue(),"and never hears from them again")
end

T.finish()
