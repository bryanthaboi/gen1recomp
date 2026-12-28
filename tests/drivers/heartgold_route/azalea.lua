-- Phases: azalea kurt well rescue webs hive rival bird cut tree forest daycare goldenrod back egg
-- Forest first: azalea kurt well rescue rival bird cut refused webs hive tree forest daycare goldenrod back egg
-- Aside: refused
-- Azalea Town to Goldenrod City and back, one checkpoint per phase. Every
-- phase continues the previous one's save in a new process and ends in a new
-- slot. needs and after list the story state that must hold at both ends.
local Inventory=require("src.core.game4.Inventory")
local Profile=require("src.core.game4.Profile")
local Gym=require("src.core.game4.AzaleaGym")
local Phone=require("src.core.game4.field.Phone")
local explore=require("tests.gen4.azalea_gym_test")
local Regions=require("tests.gen4.support.regions")
local HM01,TM89,TM12,TM05,FAST_BALL,CHARCOAL,EVERSTONE=420,416,339,332,492,249,229
local CUT=15

return function(game,P,opts)
  local p,world,walk,trigger=P.player,game.world,P.walk,P.trigger
  local rival=({[152]=266,[155]=269,[158]=1})[opts.starter]
  local function flag(id) return p.flags[tostring(id)]==true end
  local function var(id) return p.vars[tostring(id)] or 0 end
  local function count(id) return Inventory.count(p,id) end
  local function has(list,id)
    for _,v in ipairs(list) do if v==id then return true end end
  end
  local function apricorns()
    local n=0
    for _,owned in pairs(p.apricorns or {}) do n=n+owned end
    return n
  end
  local function beat(id) return p.trainers[tostring(id)]==true end
  -- Leaders, Proton and the rival have no trainer flag. This phase's log does.
  local function fought(id) return has(P.log,id) end
  local function shown(map,id)
    for _,o in ipairs(world:objects(map)) do if o.id==id then return true end end
    return false
  end
  local function check(ok,text) assert(ok,text.." (map "..p.map.." at "..p.x..","..p.z..")") end
  -- Walks to a tile and faces a closed door or an actor in the way.
  local function shut(map,x,z,dir,text)
    walk(map,x,z)
    P.step(dir)
    check(P.at(map,x,z),text)
  end
  local function center(map,spawn)
    walk(map,8,13,"up")
    check(p.spawn==spawn and p.hp==p.maxHp,"The nurse heals and sets the return point")
  end
  local function shop(map,x,z,dir,item,times)
    P.shopping=item
    for _=1,times do
      if p.money<Inventory.price(game.cart,item) then break end
      P.bought=nil
      walk(map,x,z,dir)
      check(P.bought,"Mart")
    end
    P.shopping=nil
  end

  -- Azalea Gym. Finds the keys from the live state of the carriers and
  -- levers, so it works from any save, and checks each ride's landing.
  local function gymState() local s=Gym.state(p);return {x=p.x,z=p.z,sw=s.switches,sp={unpack(s.spiders)}} end
  local function web(goal,text)
    local states=explore(game.cart,world,gymState())
    local target
    for _,s in ipairs(states) do if goal(s) then target=s;break end end
    check(target,"No way across the webs: "..text)
    local path={}
    while target.prev do table.insert(path,1,target);target=target.prev end
    local rides,levers=0,0
    for _,s in ipairs(path) do
      local before=table.concat(Gym.state(p).spiders,",")
      if #s.keys==2 then P.tap(s.keys[1]);P.settle();P.tap("z");P.settle() else P.press(s.keys[1]) end
      local now=gymState()
      -- A trainer's challenge can turn the player but never moves them.
      check(now.x==s.x and now.z==s.z and now.sw==s.sw and table.concat(now.sp,",")==table.concat(s.sp,","),
        ("Web step ended at %d,%d and not %d,%d"):format(now.x,now.z,s.x,s.z))
      if table.concat(now.sp,",")~=before then rides=rides+1;print("rode to",p.x,p.z) end
      if #s.keys==2 then levers=levers+1;print("lever",now.sw) end
    end
    return rides,levers
  end

  local phases={}
  -- C1. The scene on the way in, and what stays shut because of it.
  phases.azalea={needs=function()
    check(p.map==37 and Profile.hasBadge(p,0) and not Profile.hasBadge(p,1) and p.badges==1,"Route 33 save")
    check(var(0x4080)==0,"Azalea not visited yet")
  end,run=function()
    local wins=p.wins
    walk(74,447,470)
    P.shot("azalea_entry")
    trigger(74,434,466)
    check(var(0x4080)==1,"The Rocket sends the man away")
    check(p.wins==wins,"No battle on the way in")
    P.shot("azalea_well_guard")
    check(not P.reachable(114,17,6),"The well is shut")
    shut(74,405,473,"up","A Rocket stands before the Gym")
    check(not P.reachable(136,7,10),"The Gym is shut")
    walk(74,406,462)
    P.shot("azalea_town")
  end,after=function()
    check(var(0x4080)==1 and not P.reachable(114,17,6),"The well is still shut")
  end}
  -- C2. Kurt runs off to the well.
  phases.kurt={needs=function()
    check(var(0x4080)==1 and not flag(0x77),"Kurt not met")
    check(not P.reachable(114,17,6) and not P.reachable(136,7,10),"Well and Gym still shut after Continue")
  end,run=function()
    center(166,4)
    shop(165,4,6,"left",26,2)
    walk(163,5,8)
    P.shot("charcoal_kiln")
    -- The Apricorn tree by the house, for Kurt later on.
    if opts.kurt~="none" then
      local white=(p.apricorns or {})["5"] or 0
      walk(74,396,454,"up")
      check((p.apricorns["5"] or 0)>white,"Azalea's tree gives a White Apricorn")
      local picked=apricorns()
      P.talk("up")
      check(apricorns()==picked,"The tree is bare until tomorrow")
      P.shot("apricorn_tree")
    end
    walk(164,4,5,"up")
    check(flag(0x77) and flag(0x19E) and flag(0x19F),"Kurt leaves for the well")
    check(not shown(164,0),"Kurt is gone")
  end,after=function()
    check(P.reachable(114,17,6),"The well is open")
    check(not P.reachable(136,7,10),"The Gym is still shut")
  end}
  -- C3. Down the well, up to Proton.
  phases.well={needs=function()
    check(flag(0x77) and P.reachable(114,17,6) and not beat(101),"The well is open, nobody beaten")
  end,run=function()
    walk(114,17,9,"up")
    P.shot("well_top")
    walk(177,42,16)
    P.wild(177,42,17)
    walk(177,34,6,"up")
    check(p.taken["177:8"] and count(26)>=1,"Super Potion")
    walk(177,27,4)
    P.shot("well_proton")
    for _,id in ipairs({101,13,12}) do check(beat(id),"Grunt "..id.." stands in the way") end
    check(world.names[181] or not P.reachable(181,1,1),"The lower floor is closed")
  end,after=function() check(not fought(486) and not flag(0x7B),"Proton is waiting") end}
  -- C4. Proton, and the scene at Kurt's that follows without a break.
  phases.rescue={needs=function() check(p.map==177 and not flag(0x7B) and shown(177,4),"Proton is here") end,
  run=function()
    local carried=apricorns()
    -- One Apricorn goes to Kurt, unless this run says no to him (see pilot.lua).
    P.talk("up")
    local left=apricorns()
    local given=carried>0 and opts.kurt~="cancel" and 1 or 0
    check(left==carried-given and (p.kurt and p.kurt.quantity or 0)==given,
      ("Kurt took %d of %d Apricorns"):format(carried-left,carried))
    print("Kurt: carried",carried,"gave",given)
  end,after=function()
    check(p.map==164,"Back at Kurt's house")
    check(var(0x4080)==4 and var(0x4075)==1 and var(0x40F4)==1,"Kurt's scene ran to its end")
    for _,id in ipairs({0x7B,0x1AA,0x1D5,0x1AC}) do check(flag(id),("flag %X set"):format(id)) end
    for _,id in ipairs({0x1A7,0x1A8,0x1AD,0x1AB,0x19E}) do check(not flag(id),("flag %X clear"):format(id)) end
    check(count(FAST_BALL)==1,"Fast Ball")
    check(p.contacts["5"],"Kurt's number")
    check(P.reachable(136,7,10),"The Gym is open")
  end}
  -- C5. Part of the way through the Gym.
  phases.webs={needs=function() check(flag(0x7B) and not Profile.hasBadge(p,1),"Gym open") end,run=function()
    center(166,4)
    shop(165,4,6,"left",26,2)
    -- Scyther is too much for a Grass type. Rocky, the Onix traded for in
    -- Violet City, is what beats it, and obeys up to level 20.
    if opts.starter==152 then
      P.lead(4)
      check(p.party[1].species==95 and p.party[1].otId,"Rocky leads")
      local function rest() center(166,4) end
      P.train(10,177,42,17,0,rest)
      P.train(18,177,42,17,99,rest)
      check(has(p.party[1].moves,88),"Rocky knows Rock Throw")
    end
    walk(136,9,10,"up")
    walk(180,9,36)
    check(table.concat(Gym.state(p).spiders,",")=="0,1,2,7" and p.azaleaGym.switches==0,"The Gym starts afresh")
    P.shot("gym_entrance")
    local rides,levers=web(function(s) return s.sw==1 end,"first lever")
    check(rides>=1 and levers==1,"A ride and a lever")
    P.shot("gym_lever")
  end,after=function() check(p.map==180 and p.azaleaGym.switches==1,"Mid-Gym save") end}
  -- C6. Bugsy, and out again.
  phases.hive={needs=function()
    check(p.map==180 and p.azaleaGym.switches==1 and table.concat(p.azaleaGym.spiders,",")~="0,1,2,7",
      "Continue keeps the carriers and levers")
  end,run=function()
    local before=table.concat(p.azaleaGym.spiders,",")
    local able=P.able()
    web(function(s) return s.x==9 and s.z==6 end,"Bugsy")
    check(beat(10),"The Twins see everyone who lands there")
    if able>=2 then check((P.doubles or 0)==1,"The Twins fight side by side") end
    P.shot("gym_bugsy")
    P.talk("up")
    check(Profile.hasBadge(p,1) and Profile.hasBadge(p,0) and p.badges==2 and fought(21),"Hive Badge")
    check(count(TM89)==1 and flag(0x7F),"TM89")
    for _,id in ipairs({10,67,68,69}) do check(beat(id),"Gym trainer "..id.." is done") end
    P.talk("up")
    check(count(TM89)==1,"TM89 is given once")
    check(table.concat(p.azaleaGym.spiders,",")~=before,"Rode on")
    if opts.starter==152 then P.lead(4) end
    web(function(s) return s.x==9 and s.z==36 end,"the door")
    walk(136,7,9)
    walk(180,9,36)
    check(table.concat(Gym.state(p).spiders,",")=="0,1,2,7" and p.azaleaGym.switches==0,"Coming back resets the webs")
    walk(74,405,473)
  end,after=function() check(p.badges==2,"Two Badges") end}
  -- C7. The rival by the west gate. Works before or after the Gym.
  phases.rival={needs=function() check(var(0x4075)==1,"The rival is waiting") end,run=function()
    center(166,4)
    P.stock(165,4,6,"left",{drinks=4})
    trigger(74,395,464)
    check(var(0x4075)==2 and fought(rival),"Rival "..rival.." beaten")
    check(P.reachable(100,9,7),"The way west is open")
  end,after=function() check(not shown(74,9),"The rival has left") end}
  -- C8. The first Farfetch'd, and the tree before anyone can cut it.
  phases.bird={needs=function() check(var(0x4075)==2 and var(0x40F4)==1 and count(HM01)==0,"Before the forest") end,
  run=function()
    walk(100,5,7)
    P.shot("ilex_gate")
    walk(117,15,78)
    trigger(117,15,66)
    check(var(0x40F4)==0,"The apprentice asks for help")
    P.shot("ilex_apprentice")
    check(not P.reachable(117,16,61),"The tree blocks the way")
    trigger(117,25,66)
    walk(117,25,61,"down")
    check(flag(0x7D) and not flag(0x7E),"First Farfetch'd")
    check(not shown(117,0) and P.at(117,15,65),"It is back with the apprentice")
  end,after=function() check(flag(0x7D) and count(HM01)==0,"One bird found") end}
  -- C9. The second one, and HM01.
  phases.cut={needs=function() check(flag(0x7D) and not flag(0x7E) and not flag(0x80),"One bird to go") end,run=function()
    walk(117,41,55,"up")
    trigger(117,52,53)
    walk(117,48,54,"right")
    check(flag(0x7E) and flag(0x80) and count(HM01)==1,"HM01")
    P.shot("ilex_hm01")
    -- Nobody knows the move yet.
    walk(117,16,63,"up")
    check(shown(117,5),"The tree stands without the move")
  end,after=function() check(count(HM01)==1 and not P.reachable(117,16,61),"HM01, tree standing") end}
  -- Only in runs that take the forest first: no Hive Badge, no Cut.
  phases.refused={needs=function() check(flag(0x80) and not Profile.hasBadge(p,1),"HM01 but no Badge") end,run=function()
    P.teachCut()
    walk(117,16,63,"up")
    check(shown(117,5) and not P.reachable(117,16,61),"Cut needs the Hive Badge")
    walk(74,395,462)
  end,after=function() check(P.knows(CUT) and count(HM01)==1,"Knows Cut") end}
  -- C10. The tree, the forest beyond it, and a save where the tree stood.
  phases.tree={needs=function() check(flag(0x80) and Profile.hasBadge(p,1),"HM01 and the Hive Badge") end,run=function()
    if not P.knows(CUT) then P.teachCut() end
    P.refuse=true
    walk(117,16,63,"up")
    P.refuse=nil
    check(shown(117,5),"No means no")
    P.talk("up")
    check(not shown(117,5),"Cut down")
    P.shot("ilex_cut")
    walk(117,16,62)
  end,after=function() check(P.at(117,16,62) and not shown(117,5) and count(HM01)==1,"Standing where the tree was") end}
  phases.forest={needs=function() check(P.at(117,16,62) and not shown(117,5),"The tree is still down") end,run=function()
    walk(117,16,58)
    P.wild(117,16,57)
    for id,at in pairs({[7]={27,42,57},[8]={20,30,18},[9]={47,16,38}}) do
      local item=count(at[3])
      P.pickUp(117,at[1],at[2])
      check(p.taken["117:"..id] and count(at[3])==item+1,"Item "..id)
    end
    P.shot("ilex_light")
    trigger(117,40,20)
    check(var(0x40E9)~=0,"Kimono Girl")
    walk(171,7,7,"right")
    check(count(TM12)==1,"TM12")
    P.talk("right")
    check(count(TM12)==1,"TM12 is given once")
  end,after=function() check(p.map==171 and var(0x408E)==0,"At the Route 34 gate") end}
  -- C11. Route 34 and the Day Care.
  phases.daycare={needs=function() check(p.map==171 and var(0x408E)==0,"Before the Day Care") end,run=function()
    walk(38,372,447)
    P.shot("route34")
    local night=flag(0x1D1)
    print("Route 34 at",os.date("%H:%M"),night and "policeman on duty" or "policeman off duty")
    check(shown(38,3)==night and shown(38,9)==not night,"Policeman Keith keeps to his hours")
    P.wild(38,opts.grass and opts.grass[1] or 375,opts.grass and opts.grass[2] or 440)
    trigger(38,366,413)
    check(var(0x408E)==3 or var(0x408E)==2,"Day Care scene, at step "..var(0x408E))
    P.shot("daycare")
    if p.map==331 then walk(38,368,411) end
  end,after=function()
    check(var(0x408E)==3 and flag(0x22D) and p.map==38,"The Day Care scene is over")
  end}
  -- C12. Goldenrod City.
  phases.goldenrod={needs=function() check(var(0x408E)==3,"Day Care done") end,run=function()
    walk(76,360,376)
    P.shot("goldenrod")
    -- The quiz, not a missing Gym map, keeps the door blocked on arrival.
    walk(76,366,336)
    P.press("up")
    check(P.at(76,366,336) and shown(76,20),"The Gym door is guarded")
    for _,z in ipairs({335,375}) do
      if not world.names[Regions.beyond(world,76,347,z,"up")] then
        walk(76,347,z)
        P.press("up")
        check(P.at(76,347,z),"The Underground is still closed")
      end
    end
    center(185,6)
    P.shot("goldenrod_center")
    check(P.reachable(219,13,10),"The Center's lower floor is open")
  end,after=function() check(p.map==185 and p.spawn==6,"Goldenrod save") end}
  -- C13. All the way back. Nothing may happen twice.
  phases.back={needs=function() check(p.map==185 and p.spawn==6,"From Goldenrod") end,run=function()
    -- A trainer passed by on the way up may still fight, but only once.
    local items,done={},{["486"]=true,["21"]=true,[tostring(rival)]=true}
    for k,v in pairs(p.inventory) do items[k]=v end
    for id in pairs(p.trainers) do done[id]=true end
    local seen=0
    local function quiet(text)
      while seen<#P.log do
        seen=seen+1
        local id=tostring(P.log[seen])
        check(id=="wild" or not done[id],"Trainer "..id.." fights twice: "..text)
        done[id]=id~="wild"
      end
      for k,v in pairs(p.inventory) do check(v<=(items[k] or 0),"No item twice: "..k.." "..text) end
      for k in pairs(items) do
        check(k=="17" or k=="26" or p.inventory[k]==items[k],"No item lost: "..k.." "..text)
      end
    end
    walk(38,366,414);quiet("Route 34")
    walk(171,7,7,"right");quiet("gate")
    walk(117,12,19)
    P.shot("ilex_north")
    walk(117,16,61);quiet("Ilex Forest")
    check(shown(117,5),"The tree has grown back")
    P.talk("down")
    check(not shown(117,5),"Cut from the north")
    walk(117,15,66);quiet("the apprentice")
    walk(74,395,464);quiet("the rival")
    walk(163,4,5,"right")
    check(count(CHARCOAL)==1,"Charcoal")
    P.talk("right")
    check(count(CHARCOAL)==1,"Charcoal is given once")
    items[tostring(CHARCOAL)]=1
    -- Yesterday's White Apricorn earns one new Fast Ball. The first
    -- visit's gift must not repeat, even if Kurt has an order ready.
    local order=p.kurt
    walk(164,4,5)
    local ready=order and not flag(0xAA2)
    P.talk("up")
    if ready then
      check(order.apricorn==5 and order.quantity==1 and not p.kurt,"Kurt delivered the order")
      items[tostring(FAST_BALL)]=items[tostring(FAST_BALL)]+1
    end
    quiet("Kurt")
    if ready then P.talk("up");quiet("Kurt again") end
    walk(114,17,7);quiet("the well")
    walk(177,42,20);quiet("the well floor")
    walk(136,9,10,"up")
    walk(180,9,36);quiet("the Gym")
    center(166,4)
    walk(37,448,469);quiet("Azalea")
    walk(99,19,51);quiet("Union Cave")
    center(169,28)
    -- The man behind the tree on Route 32 is in reach now that Cut works.
    check(not P.reachable(36,471,313),"The tree still bars the way")
    walk(36,462,321,"up")
    P.pickUp(36,471,312)
    check(count(TM05)==1,"TM05")
    P.pickUp(36,471,312)
    check(count(TM05)==1,"TM05 is given once")
    items[tostring(TM05)]=1
    P.shot("tm05")
    center(158,3);quiet("Violet City")
  end,after=function() check(p.map==158 and p.spawn==3 and count(TM05)==1,"Violet City again") end}
  -- The Egg opens on the way, or here. Then Elm's reward for bringing it.
  phases.egg={needs=function() check(p.map==158,"Violet City") end,run=function()
    local n=0
    while not flag(0x983) do
      local egg
      for _,mon in ipairs(p.party) do if mon.egg then egg=mon end end
      check(egg,"The Egg is still there")
      if n==0 then print("Egg",egg.eggCycles,"cycles left at step",p.eggSteps) end
      walk(158,8,14);walk(158,8,17)
      n=n+1
      check(n<1500,"The Egg never hatches")
    end
    local hatched,mon
    for i,member in ipairs(p.party) do if member.species==175 then hatched,mon=i,member end end
    check(mon and not mon.egg and mon.level==1 and has(mon.moves,326) and p.caught["175"],"Togepi, with Extrasensory")
    P.shot("togepi")
    P.answer("0","elm_call")
    -- Elm looks at the first Pokémon that can battle.
    walk(61,6,7)
    P.lead(hatched)
    walk(61,6,6,"up")
    check(count(EVERSTONE)==1,"Elm's Everstone")
    P.talk("up")
    check(count(EVERSTONE)==1,"The Everstone is given once")
    P.shot("elm_togepi")
  end,after=function() check(count(EVERSTONE)==1,"Everstone") end}

  -- Helpers that need the state above.
  -- A call waits until the phone rings, which takes up to ten minutes of real
  -- time. Only that clock is moved on. The rest is played: it rings while the
  -- player stands in the field, and opening the menu there picks it up.
  function P.answer(trigger,name)
    check(p.calls[trigger]==1,"A call is waiting")
    local now,ahead=Phone.now,0
    Phone.now=function() return now()+ahead end
    for _=1,24 do
      if Phone.ringing(game) then break end
      ahead=ahead+60
      for _=1,4 do coroutine.yield() end
    end
    local ring=Phone.ringing(game)
    check(ring and tostring(ring.trigger)==trigger,"The phone rings")
    P.shot(name.."_ringing")
    local menu=P.openMenu(4)
    check(menu.panel and menu.panel.lines and p.calls[trigger]==nil,"The call is answered")
    for _=1,60 do coroutine.yield() end
    P.shot(name)
    for _=1,80 do if not menu.panel.lines then break end;P.tap("z") end
    check(not menu.panel.lines,"The call ends")
    P.tap("x");P.closeMenu()
    Phone.now=now
    for _=1,60 do coroutine.yield() end
    check(not Phone.ringing(game) and p.calls[trigger]==nil,"It rings only once")
  end
  function P.able()
    local n=0
    for _,mon in ipairs(p.party) do if not mon.egg and mon.hp>0 then n=n+1 end end
    return n
  end
  function P.knows(move)
    for _,mon in ipairs(p.party) do if not mon.egg and has(mon.moves,move) then return true end end
    return false
  end
  function P.teachCut()
    local mon=p.party[1]
    local forget
    -- The weakest move goes. HM moves are never offered.
    local least=math.huge
    for _,id in ipairs(mon.moves) do
      local power=game.cart:member("a/0/1/1",id):byte(4)
      if power<least then least,forget=power,id end
    end
    P.teach(HM01,1,forget)
    check(has(mon.moves,CUT) and count(HM01)==1,"HM01 stays in the bag")
  end
  function P.pickUp(map,x,z)
    for dir,d in pairs({up={0,1},down={0,-1},left={1,0},right={-1,0}}) do
      if world:canStand(map,x+d[1],z+d[2]) and P.reachable(map,x+d[1],z+d[2]) then
        return walk(map,x+d[1],z+d[2],dir)
      end
    end
    check(false,("No way to the item at %d,%d"):format(x,z))
  end
  return phases
end
