-- HEARTGOLD_ROM=/path/to/your.nds luajit tests/gen4/azalea_story_test.lua
-- The story from an existing Route 33 save to Goldenrod City and back, with
-- the real maps, scripts and messages. Battles return the result a test asks
-- for. TRACE=1 lists every message by bank and number.
local T=require("tests.harness").suite("HeartGold Azalea story")
local rom=os.getenv("HEARTGOLD_ROM")
if not rom then T.finish();return end
local file=assert(io.open(rom,"rb"))
local cart=require("src.import.gen4.Cart").open(file:read("*a"))
file:close()
local Run=require("tests.gen4.support.field_run")
local Gym=require("tests.gen4.support.gym_walk")
local route33=require("tests.gen4.support.route33_save")
local Inventory=require("src.core.game4.Inventory")
local Profile=require("src.core.game4.Profile")
local Roster=require("src.core.game4.battle.Roster")
local trace=os.getenv("TRACE")
local check,eq,same=T.check,T.eq,T.same

local function start(sprite,starter,change)
  local p=route33(sprite,starter)
  if change then change(p) end
  return Run.new(cart,p,{onMessage=function(s,b,i)
    if trace then print("",b.."/"..i,"map "..s.p.map,"event "..tostring(s.ev and s.ev.id)) end
    if s.watch then s.watch(b.."/"..i) end
  end})
end
local function saved(r,name) check(r:continue(),"Continue keeps everything: "..name) end
local function door(x,z) return x==9 and z==36 end
local function bugsy(x,z) return x==9 and z==6 end
local function clears(r,list,value,name)
  for _,id in ipairs(list) do check(r:flag(id)==value,name..(" flag 0x%X"):format(id)) end
end
local function partner(r,species,level)
  table.insert(r.p.party,2,{species=species,level=level})
  Roster.prepare(cart,r.p)
end

-- Azalea up to the rescue.
local function harass(r)
  r:walk(74,434,466)
  check(r.messages["564/16"] and r:var(0x4080)==1,"the grunts stop the player at the edge of town")
end
local function kurt(r)
  r:walk(164,4,5,"up")
  clears(r,{0x77,0x19E,0x19F},true,"Kurt leaves for the Well:")
end
local function rescue(r)
  r:walk(177,27,4,"up")
  check(r.p.map==164 and r:at(164,4,5),"the rescue ends at Kurt's house")
  eq(r:var(0x4080),4,"Kurt's thanks ran to its end after the warp")
  eq(r:var(0x4075),1,"the rival is on his way")
  eq(r:var(0x40F4),1,"the charcoal maker's scene is ready")
  clears(r,{0x7B,0x1AA,0x1D5,0x1AC},true,"after the rescue")
  clears(r,{0x1A7,0x1A8,0x1AD,0x1AB,0x19E},false,"after the rescue")
end
local function beat(r)
  r:walk(180,9,36)
  Gym.go(r,bugsy)
  r:talk("up")
end
local function birds(r)
  r:walk(117,25,66)
  r:walk(117,25,61,"down")
  check(r:flag(0x7D),"first Farfetch'd")
  r:walk(117,41,55,"up",true)
  r:walk(117,52,53,nil,true)
  saved(r,"between two Farfetch'd steps")
  local present
  r.watch=function(id)
    if id=="115/8" then present=r:shown(3) and r:shown(4) and r:shown(10) and r:shown(11) end
  end
  r:walk(117,48,54,"right",true)
  r.watch=nil
  check(present,"nobody vanishes while the charcoal maker is still talking")
  check(r:flag(0x7E) and r:flag(0x80) and r:count(420)==1,"HM01")
end
local function teach(r)
  local mon=r.p.party[1]
  check(Inventory.use(r.p,420,mon,cart,mon.moves[4]),"teach Cut")
  eq(r:count(420),1,"an HM is kept")
  for slot,id in ipairs(mon.moves) do
    if id==15 then check(not Inventory.use(r.p,336,mon,cart,15) and mon.moves[slot]==15,"Cut can't be replaced") end
  end
end

-- 1. The whole way there and back, saving at every step.
do
  local r=start(0,155)
  check(r.p.badges==1 and Profile.hasBadge(r.p,0) and not Profile.hasBadge(r.p,1),"an old save's Badge is the Zephyr Badge")
  check(r.p.party[2].egg and r.p.party[2].gift=="togepi" and r.p.party[2].eggCycles==10,"an old save's Egg can hatch")
  check(r.p.ropeExit==nil and r.p.kurt==nil,"nothing is invented for an old save")
  saved(r,"Route 33")
  harass(r)
  check(not r:reaches(114,17,6),"the Well is guarded")
  check(not r:reaches(136,7,11),"the Gym is guarded")
  saved(r,"Azalea")
  check(not r:reaches(114,17,6) and not r:reaches(136,7,11),"both still guarded after Continue")
  kurt(r)
  saved(r,"Kurt gone")
  r:walk(166,8,13,"up")
  eq(r.p.spawn,4,"Azalea Center")
  r:walk(177,34,4,"down")
  r:walk(177,28,8)
  saved(r,"Slowpoke Well")
  rescue(r)
  for _,id in ipairs({101,13,12,486}) do eq(r.battles[id],1,"Rocket battle "..id) end
  eq(r:count(492),1,"Fast Ball")
  saved(r,"after the rescue")
  r:walk(180,9,36)
  Gym.go(r,bugsy,function() saved(r,"inside the Gym") end)
  r:talk("up")
  check(r.battles[21]==1 and r.p.badges==2 and Profile.hasBadge(r.p,1) and r:count(416)==1 and r:flag(0x7F),
    "Bugsy, Hive Badge and TM89")
  r:talk("up")
  check(r.battles[21]==1 and r:count(416)==1,"Bugsy gives nothing twice")
  saved(r,"after Bugsy")
  Gym.go(r,door)
  r:walk(74,394,462)
  check(r.battles[269]==1 and r:var(0x4075)==2,"the rival at the west exit")
  saved(r,"after the rival")
  r:walk(117,14,80)
  birds(r)
  saved(r,"HM01")
  r:walk(117,16,63,"up")
  check(r.messages["211/2"] and r:shown(5),"no one knows Cut yet")
  teach(r)
  r.refuse[10000]=true
  r:talk("up")
  check(r:shown(5) and not r:reaches(117,16,61),"declining leaves the tree")
  r.refuse[10000]=nil
  r:talk("up")
  check(not r:shown(5) and r.sounds[1610],"Cut the tree")
  r:walk(117,16,62)
  saved(r,"standing where the tree was")
  check(r:reaches(117,16,64) and r:reaches(117,16,61),"the way stays open after Continue")
  r:walk(117,30,17)
  check(r:var(0x40E9)==1 and r.messages["115/29"],"the Kimono Girl can't be walked round")
  saved(r,"Ilex Forest")
  r:walk(38,372,440)
  r:walk(38,362,404)
  check(r:var(0x408E)==3 and r.messages["385/9"] and r.messages["384/49"],"the Day Care scene runs to its end")
  saved(r,"Route 34")
  r:walk(76,360,372)
  r:walk(185,8,13,"up")
  eq(r.p.spawn,6,"Goldenrod is spawn 6")
  saved(r,"Goldenrod City")
  local cash,level=r.p.money,1
  for _,mon in ipairs(r.p.party) do if not mon.egg then level=math.max(level,mon.level) end end
  r.p.party[1].hp=0
  r.game:whiteOut();r:drain()
  check(r:at(185,8,13) and r.p.party[1].hp==r.p.party[1].maxHp,"blackout returns to Goldenrod")
  eq(r.p.money,cash-level*4*6,"two Badges cost six times four for each level")
  -- Back again, with nothing repeated.
  local battles,items={},{}
  for k,v in pairs(r.battles) do battles[k]=v end
  for k,v in pairs(r.p.inventory) do items[k]=v end
  r:walk(38,372,440)
  r:walk(117,16,61)
  check(r:shown(5) and not r:reaches(117,16,63),"the tree has grown back")
  r:talk("down")
  r:walk(117,14,80)
  r:walk(164,4,5)
  r:walk(177,28,8)
  r:walk(180,9,30+6)
  r:walk(37,460,470)
  r:walk(158,8,13)
  same(r.battles,battles,"no battle repeats on the way back")
  same(r.p.inventory,items,"no gift repeats on the way back")
  saved(r,"Violet City again")
end

-- 2. The other starters, a girl, the other order: Cut before the Badge.
do
  local r=start(97,152)
  harass(r);kurt(r);rescue(r)
  r:walk(74,394,462)
  check(r.battles[266]==1 and r:var(0x4075)==2,"Chikorita's rival")
  birds(r)
  teach(r)
  r:walk(117,16,63,"up")
  check(r.messages["211/2"] and r:shown(5),"Cut needs the Hive Badge")
  saved(r,"refused at the tree")
  r:talk("up")
  check(r:shown(5),"and still does after Continue")
  beat(r)
  Gym.go(r,door)
  r:walk(117,16,63,"up")
  check(not r:shown(5),"the Badge allows Cut")
end
do
  local r=start(97,158,function(p) p.apricorns={} end)
  harass(r);kurt(r);rescue(r)
  check(r.p.kurt==nil,"Kurt can't ask for Apricorns the player doesn't have")
  r:walk(74,394,462)
  check(r.battles[1]==1,"Totodile's rival")
end

-- 3. Kurt's order: one colour at a time, ready the next day.
-- In the Apricorn Box, to the colour, up to how many and then YES.
local function order(color,count)
  return function(_,pc)
    if pc.mode~="kurt" then return end
    if pc.prompt then return pc.prompt.no and "up" or "z" end
    if pc.panel then return pc.panel.value<count and "up" or "z" end
    local at=2*(pc.row or 0)+(pc.area or 0)
    return at%2<color%2 and "right" or at<color and "down" or "z"
  end
end
do
  local r=start(0,155,function(p) p.apricorns={["3"]=2,["4"]=5} end)
  r.pc=order(4,3)
  harass(r);kurt(r);rescue(r)
  check(r.p.apricorns["4"]==2 and r.p.kurt.quantity==3 and r.p.kurt.apricorn==4,"Kurt takes three")
  eq(r:var(0x4080),4,"giving Apricorns ends the scene too")
  saved(r,"Kurt at work")
  r:walk(164,4,5,"up")
  check(r:count(496)==0 and r.p.kurt,"not ready on the same day")
  r.p.day="20260101"
  r:walk(74,399,457)
  r:walk(164,4,5,"up")
  check(r:count(496)==3 and r.p.kurt==nil,"three Friend Balls the next day")
  r.pc=nil
  r:talk("up")
  check(r.p.kurt==nil and r.p.apricorns["4"]==2,"cancelling costs nothing")
  -- The town's own tree is White, for a Fast Ball.
  local before=r:count(492)
  r:walk(74,396,454,"up")
  eq(r.p.apricorns["5"],1,"a White Apricorn from Azalea's tree")
  eq(r.p.apricorns["0"],nil,"and no other colour")
  r:talk("up")
  eq(r.p.apricorns["5"],1,"one a day")
  r.p.apricorns={["5"]=1}
  r.pc=order(5,1)
  r:walk(164,4,5,"up")
  check(r.p.kurt and r.p.kurt.apricorn==5,"Kurt takes it")
  r.p.day="20260102"
  r:walk(74,399,457)
  r:walk(164,4,5,"up")
  eq(r:count(492),before+1,"a Fast Ball")
end

-- 4. Losing. The scene waits, nothing advances and the party is healed.
do
  local r=start(0,155)
  local function lost(id,map,play,name)
    local before=r.battles[id] or 0
    r.lose[id]=true
    play()
    r.lose[id]=nil
    check(r.battles[id]==before+1 and r.p.map==map and not r.p.trainers[tostring(id)],name.." wins once")
    check(r.p.party[1].hp==r.p.party[1].maxHp,name.." leaves a healed party")
    saved(r,"after losing to "..name)
  end
  local function to(...)
    local a={...}
    return function() check(r:walk(unpack(a))==false,"a loss ends in a blackout") end
  end
  harass(r);kurt(r)
  lost(101,169,to(177,28,8),"a grunt")
  r:walk(166,8,13,"up")
  lost(486,166,to(177,27,4,"up"),"Proton")
  check(r:var(0x4080)==1 and r:var(0x4075)==0 and not r:flag(0x7B),"losing to Proton moves nothing on")
  rescue(r)
  lost(269,166,to(74,394,462),"the rival")
  eq(r:var(0x4075),1,"the rival waits at his post")
  lost(21,166,function() beat(r) end,"Bugsy")
  check(r.p.badges==1 and r:count(416)==0,"no Badge for losing")
  r:walk(180,9,36)
  same(r.p.azaleaGym,{spiders={0,1,2,7},switches=0},"the Gym starts again on the next visit")
  beat(r)
  eq(r.p.badges,2,"Bugsy after a loss")
end

-- 5. The Twins battle as a pair, or not at all.
do
  local r=start(0,155,function(p)
    p.flags[tostring(0x1A9)]=true
    for _,f in ipairs({0x7B,0x77,0x19F,0x1AA,0x1D5,0x1AC}) do p.flags[tostring(f)]=true end
    p.vars[tostring(0x4080)]=4
  end)
  local function twins(x,z) return x==3 and z==8 end
  r:walk(180,9,36)
  Gym.go(r,twins)
  check(not r.battles[10],"one Pokémon and an Egg are not enough for the Twins")
  r:talk("up")
  check(not r.battles[10] and not r.p.trainers["10"],"they say so when talked to")
  partner(r,16,9)
  r:press("down")
  r:press("up")
  check(r.battles[10]==1 and r.last.second==nil,"with two the pair battles once, as one trainer")
  check(r.p.trainers["10"],"both are beaten")
  r:talk("up")
  r:walk(180,2,8,"right")
  eq(r.battles[10],1,"neither starts again")
end

-- 6. Two trainers who see the player at the same time.
do
  local r=start(0,155)
  partner(r,16,9)
  r:walk(74,447,470)
  local p=r.p
  local function stage()
    p.map,p.x,p.z,p.dir=38,370,425,"down"
    r.game:place();r:drain()
  end
  p.trainers["62"],p.trainers["64"]=true,true
  stage()
  p.trainers["62"],p.trainers["64"]=nil,nil
  local a,b=r.w:object(38,0),r.w:object(38,2)
  a.x,a.z,a.dir=p.x-3,p.z,"right"
  b.x,b.z,b.dir=p.x+2,p.z,"left"
  r.ev:step();r:drain()
  check(r.battles[62]==1 and not r.battles[64] and r.last.second==64,"two trainers join forces")
  check(p.trainers["62"] and p.trainers["64"] and a.x==p.x-1 and b.x==p.x+1,"both walk up and both are beaten")
  p.trainers["62"],p.trainers["64"]=nil,nil
  p.party[2].hp=0
  a.x,b.x=p.x-3,p.x+2
  r.ev:step();r:drain()
  check(r.battles[62]==2 and r.battles[64]==1 and r.last.second==nil,"with one Pokémon they take turns")
end

-- 7. A state after the rescue, for the parts that don't need the story.
local function later(map,x,z,change)
  local r=start(0,155,function(p)
    for _,f in ipairs({0x77,0x7B,0x7F,0x19F,0x1A9,0x1AA,0x1D5,0x1AC}) do p.flags[tostring(f)]=true end
    for _,f in ipairs({0x19E,0x1AB,0x1AD,0x1A7,0x1A8}) do p.flags[tostring(f)]=false end
    p.vars[tostring(0x4080)],p.vars[tostring(0x4075)]=4,2
    p.badges,p.badgeSet=2,{["0"]=true,["1"]=true}
    if change then change(p) end
  end)
  if map then
    r.p.map,r.p.x,r.p.z=map,x,z
    r.game:place();r:drain()
  end
  return r
end

-- Every area and switch setting of the Gym, saved and continued there.
do
  local r=later(180,9,36,function(p) for _,id in ipairs({21,10}) do p.trainers[tostring(id)]=true end end)
  local states=Gym.states(r)
  local areas,out,kept={},0,0
  for _,s in ipairs(states) do
    areas[s.root]=s
    r.p.x,r.p.z=s.x,s.z
    r.p.azaleaGym={spiders={unpack(s.spiders)},switches=s.switches}
    if r:continue() then kept=kept+1 end
    same(r.p.azaleaGym,{spiders=s.spiders,switches=s.switches},"Continue keeps the Gym in state "..s.root)
    if Gym.plan(r,door) then out=out+1 end
  end
  local count=0
  for root,s in pairs(areas) do
    count=count+1
    r.p.x,r.p.z=s.x,s.z
    r.p.azaleaGym={spiders={unpack(s.spiders)},switches=s.switches}
    r:continue()
    Gym.go(r,door)
    r:walk(74,405,472)
    check(true,"walk out from "..root)
    r:walk(180,9,36)
    eq(r.p.azaleaGym.switches,0,"the Gym is reset on the way in")
  end
  check(count==8 and out==#states and kept==#states,
    ("the door stays in reach from all %d states in 8 areas (%d, %d, %d)"):format(#states,count,out,kept))
  Inventory.add(r.p,78,2)
  check(not Inventory.use(r.p,78),"no Escape Rope in the Gym")
end

-- 8. The Escape Rope goes back to where the player came in.
do
  local r=later()
  Inventory.add(r.p,78,20)
  local function rope(map,x,z,name)
    local before=r:count(78)
    check(Inventory.use(r.p,78),"use the Rope: "..name)
    r.game:step(1/60)
    check(r.game.motion~=nil,"the Rope spins the player up: "..name)
    while r.game.motion do r.game:updateMotion(5) end
    r.game.fade=nil;r:drain()
    check(r:at(map,x,z),("%s: at %d %d,%d"):format(name,r.p.map,r.p.x,r.p.z))
    eq(r:count(78),before-1,"one Rope: "..name)
  end
  check(not Inventory.use(r.p,78),"no Rope outdoors")
  r:walk(177,28,8)
  saved(r,"in the Well")
  rope(74,433,453,"Slowpoke Well")
  r:walk(117,11,70)
  saved(r,"in the forest from Azalea")
  rope(74,392,462,"Ilex Forest from Azalea")
  r.p.map,r.p.x,r.p.z=38,372,440
  r.game:place();r:drain()
  r:walk(117,16,61)
  saved(r,"in the forest from Route 34")
  rope(38,373,449,"Ilex Forest from Route 34")
  r:walk(185,8,13)
  check(not Inventory.use(r.p,78),"no Rope in a building")
  -- A save from Sprout Tower or Union Cave before exits were recorded.
  r=later(110,9,10)
  Inventory.add(r.p,78,2)
  check(r.p.ropeExit==nil,"old save in Sprout Tower")
  rope(73,487,229,"Sprout Tower")
end

-- 9. Full pockets. Kurt doesn't check for room, Bugsy does.
do
  local r=start(0,155,function(p) p.inventory["416"],p.inventory["492"]=99,999 end)
  harass(r);kurt(r);rescue(r)
  eq(r:count(492),999,"no room for the Fast Ball")
  beat(r)
  check(r.p.badges==2 and r:count(416)==99 and not r:flag(0x7F),"the Badge without room for TM89")
  saved(r,"TM89 left with Bugsy")
  r.p.inventory["416"]=nil
  r:talk("up")
  check(r:count(416)==1 and r:flag(0x7F) and r.battles[21]==1,"TM89 later")
end

-- 10. The Headbutt tutor, with a Hidden Machine move that has to stay.
do
  local r=later(117,37,40,function(p) p.party[1].moves={15,52,43,98} end)
  local refused
  r.menu=function(run,menu)
    if not menu.thread then menu.cursor=1;return menu:keypressed("z") end
    local kept=menu
    require("tests.gen4.support.move_screens")(menu,{"z","down","z","z"},function(m,i)
      if i==2 then refused=kept.refused end
    end)
  end
  -- Every change between light and dark is a fade.
  local fades={}
  local quake,dark
  local update=r.ev.update
  function r.ev.update(...)
    update(...)
    if r.w.quake then quake=true end
    local shade=r.game.shade
    local now=shade and shade.out or false
    if now~=dark then fades[#fades+1]=now and "out" or "in" end
    dark=now
  end
  r.dt=1/30
  r:walk(117,37,42)
  r:walk(117,36,38,"up")
  r.dt=nil
  local moves=r.p.party[1].moves
  check(quake and not r.w.quake,"the tree shakes the view and stops")
  check(refused and moves[1]==15 and moves[2]==29,"forget a move for Headbutt, but never Cut")
  eq(r.p.party[1].pp["29"],15,"Headbutt's PP")
  check(r.game.shade==nil,"no fade is left behind")
  same(fades,{"in","out","in","out","in"},"to the party and back, to the summary and back")
  saved(r,"Headbutt")
end

-- 11. Badges from both regions, in any order.
do
  local r=later(74,410,462,function(p) p.badges=7;p.badgeSet={["1"]=true,["8"]=true,["12"]=true,["0"]=true} end)
  eq(r.p.badges,4,"the count follows the set")
  saved(r,"mixed Badges")
  local held={}
  for i=0,15 do if Profile.hasBadge(r.p,i) then held[#held+1]=i end end
  same(held,{0,1,8,12},"Johto and Kanto Badges stay apart")
  Profile.giveBadge(r.p,12)
  eq(r.p.badges,4,"no Badge counts twice")
  local level=r.p.party[1].level
  local cash=r.p.money
  r.game:whiteOut();r:drain()
  eq(r.p.money,cash-level*4*12,"money lost with four Badges")
end

-- 12. An Egg hatches on a step in the field and the walk goes on.
do
  local r=later(74,410,462,function(p) p.eggSteps=254 end)
  r.p.party[2].eggCycles,r.p.eggSteps=0,254
  r.refuse[2021]=true
  r:press("down")
  local mon=r.p.party[2]
  check(r.messages["40/62"] and not mon.egg and mon.level==1 and mon.nickname==nil and r:flag(0x983),"the Egg hatches")
  check(not r.ev.thread and r:press("down"),"and the player can walk on")
  saved(r,"Togepi")
end

-- 13. Scripted fades keep time and always clear.
do
  local r=later(74,410,462)
  r.game.shade={time=0,length=0.2,out=true}
  r.ev:update(0.5)
  check(r.game.shade and r.game.shade.out,"a fade out stays")
  r.game.shade={time=0,length=0.2}
  r.ev:update(0.1)
  check(r.game.shade,"a fade in runs")
  r.ev:update(0.2)
  check(not r.game.shade,"and removes itself")
end
T.finish()
