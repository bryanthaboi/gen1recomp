-- HEARTGOLD_ROM=/path/to/your.nds luajit tests/gen4/bug_contest_story_test.lua
-- Whole Bug-Catching Contests with the real maps, scripts, messages and
-- battles: from the officer to the prize, and every way they can end. The
-- region is opened in memory. TRACE=1 lists every message.
local T=require("tests.harness").suite("HeartGold Bug-Catching Contest")
local rom=os.getenv("HEARTGOLD_ROM")
if not rom or rom=="" then T.finish();return end
local file=assert(io.open(rom,"rb"))
local cart=require("src.import.gen4.Cart").open(file:read("*a"))
file:close()
local Contest=require("tests.gen4.support.contest_run")
local BugContest=require("src.core.game4.field.BugContest")
local FieldMenu=require("src.core.game4.FieldMenu")
local Phone=require("src.core.game4.field.Phone")
local Roster=require("src.core.game4.battle.Roster")
local check,eq,same=T.check,T.eq,T.same
math.randomseed(11)
if not Contest.wired then print("Nothing calls the Contest yet");T.finish();return end

local function party(...)
  local levels={...}
  return function(p)
    for i=#p.party,1,-1 do p.party[i]=nil end
    p.box={}
    for i,level in ipairs(levels) do p.party[i]={species=({155,16,19,41,74,129})[i],level=level} end
    p.party[1].isStarter,p.starter=true,155
    Roster.prepare(cart,p)
    p.inventory["80"],p.inventory["158"],p.inventory["229"],p.inventory["295"]=nil,nil,nil,nil
  end
end
local function species(list)
  local ids={}
  for i,mon in ipairs(list) do ids[i]=mon.species end
  return table.concat(ids," ")
end
-- Whether messages came, in this order.
local function told(r,...)
  local at=1
  for _,key in ipairs({...}) do
    while r.said[at] and r.said[at]~=key do at=at+1 end
    if not r.said[at] then return check(false,"no "..key.." in "..table.concat(r.said," ")) end
  end
  check(true,"messages")
end
local function forget(r) r.said={} end
local function over(r,what)
  local p=r.p
  eq(p.map,96,what..": in the judging area")
  eq(p.contest,nil,what..": over")
  check(not p.flags["2451"] and not p.flags["2454"] and not p.flags["590"] and not p.flags["351"],what..": flags")
  check(p.flags["2727"]==true,what..": once a day")
  eq(r:var(0x4118)+r:var(0x40F7),0,what..": vars")
  check(r:continue(),what..": saved and continued")
end
local function prizes(p)
  local n=0
  for _,id in ipairs({"80","158","229","295"}) do n=n+(p.inventory[id] or 0) end
  return n
end

-- A love that draws nothing, for the menu.
local function drawing(run)
  local old,noop=love,function() end
  local function resource() return setmetatable({},{__index=function() return noop end}) end
  local graphics=setmetatable({newImage=resource,newQuad=resource,newMesh=resource,newShader=resource,
    getColor=function() return 1,1,1,1 end},{__index=function() return noop end})
  love=setmetatable({graphics=graphics,image={newImageData=resource}},{__index=old})
  local ok,err=pcall(run)
  love=old
  check(ok,"drawing: "..tostring(err))
end

-- 1. Time runs out with a Pokémon caught. Two are held, in their places.
do
  local r=Contest.new(cart,0,155,party(18,9,12))
  local p=r.p
  p.party[1].hp=0
  local first,second,third=p.party[1],p.party[2],p.party[3]
  Contest.enter(r)
  told(r,"246/4","246/10","246/13","246/14","246/15")
  same({p.map,p.x,p.z,p.contest.balls,p.contest.elapsed,p.contest.day},{487,40,86,20,0,2},"in the Park")
  check(#p.party==1 and p.party[1]==second,"the first that can battle takes part")
  check(p.contest.held[1]==first and p.contest.held[2]==third,"the officer has the others")
  check(BugContest.active(p) and p.flags["351"],"it is on")
  for _,id in ipairs({0,1,2,3,4,5,6,7,8,9}) do
    eq(p.flags[tostring(627+id)]==true,not BugContest.registered(p,id),"contestant "..id.." is there only if registered")
  end
  -- The menu: Retire first, no Bag, no saving, no registered items.
  drawing(function()
    local menu=FieldMenu.new(r.game)
    local places={}
    for i=1,8 do places[i]=menu.icons[i] and menu.icons[i].slot or 0 end
    same(places,{9,1,2,4,5,7,0,8},"its places")
    eq(menu.icons[1].caption,r.game.dialogue:message(196,8),"Retire")
    menu:draw(r.game)
    p.contest.caught={species=10,level=9}
    menu:draw(r.game)
    p.contest.caught=nil
    FieldMenu.drawLower(r.game)
  end)
  -- A walk doesn't end it before its time, and the Bag's items stay away.
  local menu=r.game.menu
  r.game:keypressed("select")
  eq(r.game.menu,menu,"no registered item")

  local throws=0
  Contest.meet(r,cart,123,14,function(battle)
    throws=throws+1
    battle.ally.hp=battle.ally.maxHp
    if throws<3 then Contest.throw(false)(battle) else Contest.flee(battle) end
  end)
  same({p.contest.caught,p.contest.balls,p.map},{nil,18,487},"two missed Balls and away")
  Contest.meet(r,cart,123,14,Contest.throw(true))
  eq(p.contest.caught.species,123,"Scyther")
  eq(p.contest.caught.ball,499,"in a Sport Ball")
  eq(#p.party+#p.box,1,"which isn't in the party or the PC")
  check(p.caught["123"] and p.seen["123"],"but in the Pokédex")
  -- Out and in again, with a save in between that has everything.
  Contest.now=Contest.now+61
  Phone.update(r.game)
  eq(p.contest.elapsed,1,"a minute")
  check(r:continue(),"Continue in the middle")
  p=r.p
  same({p.contest.elapsed,p.contest.balls,p.contest.caught.species,#p.contest.held,#p.party},
    {1,p.contest.balls,123,2,1},"it goes on")
  check(BugContest.active(p) and p.map==487,"in the Park")
  forget(r)
  Contest.now=Contest.now+18*60
  Phone.update(r.game)
  check(not BugContest.update(r.game),"nineteen minutes are not twenty")
  Contest.now=Contest.now+60
  Phone.update(r.game)
  check(BugContest.update(r.game),"time is up")
  Contest.settle(r,cart)
  over(r,"time up")
  p=r.p
  told(r,"246/0","246/29","246/32","246/32","246/32","246/47","246/42","246/43")
  eq(species(p.party),"155 16 19 123","all are back, with the new one")
  same({p.party[1].level,p.party[2].level,p.party[3].level,p.party[1].hp},{18,9,12,0},"in their places")
  eq(p.party[4].nickname,"Silver","with a name")
  eq(prizes(p),1,"one prize")
  -- The officer has had enough for today.
  forget(r)
  Contest.enter(r)
  told(r,"246/18")
  eq(r.p.contest,nil,"not twice a day")
end

-- 2. The last Ball misses: straight to the judging, last without a Pokémon.
do
  Contest.weekday=5
  local r=Contest.new(cart,97,152,party(18))
  Contest.enter(r)
  told(r,"246/5","246/14","246/15")
  local p=r.p
  check(not r.messages["246/10"] and not p.flags["351"],"nobody to leave with the officer")
  eq(p.contest.day,4,"Thursday")
  p.contest.balls=1
  forget(r)
  Contest.meet(r,cart,10,7,Contest.throw(false))
  over(r,"last Ball missed")
  told(r,"246/29","246/32","246/42")
  check(r.sounds[1521],"the chime")
  check(not r.messages["246/47"] and not r.messages["246/43"],"nothing to give back or to name")
  eq(species(r.p.party),"155","the party")
  eq(r.p.inventory["295"],1,"a Shed Shell for taking part")
end

-- 3. The last Ball catches. The party is full, so it goes to the PC.
do
  Contest.weekday=7
  local r=Contest.new(cart,0,158,party(30,9,12,8,14,5))
  Contest.enter(r)
  told(r,"246/6")
  local p=r.p
  eq(#p.contest.held,5,"five are held")
  p.contest.balls=1
  forget(r)
  r.no={["246/43"]=true}
  Contest.meet(r,cart,127,14,Contest.throw(true))
  told(r,"246/1","246/29","246/47","246/42","246/43","246/46")
  over(r,"last Ball caught")
  p=r.p
  eq(species(p.party),"155 16 19 41 74 129","the party as it was")
  eq(#p.box,1,"one in the PC")
  same({p.box[1].species,p.box[1].nickname,p.box[1].hp==p.box[1].maxHp},{127,nil,true},"Pinsir, healthy and without a name")
end

-- 4. Only one can be kept.
do
  Contest.weekday=3
  local r=Contest.new(cart,0,155,party(30,9))
  Contest.enter(r)
  local p=r.p
  Contest.meet(r,cart,10,7,Contest.throw(true))
  local first=p.contest.caught
  Contest.meet(r,cart,13,8,Contest.throw(true),false)
  eq(p.contest.caught,first,"No keeps the old one")
  Contest.meet(r,cart,14,9,Contest.throw(true),true)
  eq(p.contest.caught.species,14,"Yes takes the new one")
  eq(p.contest.balls,17,"three Balls")
  Contest.meet(r,cart,11,9,Contest.flee)
  check(p.contest.caught.species==14 and p.map==487 and not r.ev.thread,"running away changes nothing")
  -- Retiring asks first.
  forget(r)
  r.no={["246/3"]=true}
  r.ev:begin(10404)
  Contest.settle(r,cart)
  check(p.map==487 and BugContest.active(p),"No goes on")
  r.no={}
  forget(r)
  r.ev:begin(10404)
  Contest.settle(r,cart)
  told(r,"246/3","246/29","246/42")
  over(r,"retired")
end

-- 5. A lost battle. No money, no Pokémon Center.
do
  local r=Contest.new(cart,0,155,party(5,9))
  Contest.enter(r)
  local p=r.p
  local money,spawn=p.money,p.spawn
  p.party[1].hp=1
  forget(r)
  Contest.meet(r,cart,123,14,function(battle)
    battle.ally.hp,battle.foe.hp=1,battle.foe.maxHp
    battle:keypressed("z")
  end)
  over(r,"lost")
  p=r.p
  told(r,"246/29","246/47","246/42")
  same({p.money,p.spawn,r.blackouts},{money,spawn,0},"nothing is lost")
  check(p.party[1].hp==p.party[1].maxHp,"and it is healed")
end

-- Through the game's own loop: the grass, the clock and Retire in the menu,
-- by key and by touch.
do
  local r=Contest.new(cart,0,155,party(30))
  Contest.enter(r)
  local game,p=r.game,r.p
  local function steps(n) for _=1,n do game:step(1/30) end end
  local grass
  for z=1,90 do for x=1,90 do
    if not grass and r.w:cell(487,x,z) and r.w:canStand(487,x,z,nil,{}) and r.w:canStand(487,x+1,z,nil,{})
        and r.w:tile(487,x,z)%256==2 and r.w:tile(487,x+1,z)%256==2 then grass={x,z} end
  end end
  assert(grass,"no grass in the Park")
  r:go(487,grass[1],grass[2])
  -- The lowest rolls find something at once, and Repel nothing.
  local original=r.w.random
  r.w.random=function(low,high) return high and low or 1 end
  local dir="right"
  for _=1,12 do
    if game.battle then break end
    game:walk(dir)
    if game.motion then game:updateMotion(1) end
    dir=dir=="right" and "left" or "right"
  end
  r.w.random=original
  local battle=game.battle
  check(battle and battle.contest,"the grass starts a battle of the Contest")
  eq(battle and battle.foe.species or battle and battle.foe.id,127,"with what lives in the Park")
  Contest.settle(r,cart,Contest.flee)
  eq(p.contest.balls,20,"no Ball")
  -- BALL is where BAG is at other times, for a finger too.
  local touched
  Contest.meet(r,cart,10,7,function(battle)
    if touched then return Contest.flee(battle) end
    battle.ally.hp=battle.ally.maxHp
    if battle.menu=="field" then battle:_select() end
    touched=true
    battle:mousepressed(80,338,1)
  end)
  eq(p.contest.balls,19,"a Ball by touch")
  check(game.fade,"the field comes back out of black")
  steps(8)
  check(not game.fade,"and then the player is free")
  drawing(function()
    game.lastSelection=1
    game:action("escape")
    game.menu:action(game,"z")
  end)
  check(r.ev.thread and r.ev.id==10404 and not game.menu,"Retire asks from the menu")
  r.no={["246/3"]=true}
  Contest.settle(r,cart)
  drawing(function() FieldMenu.touchLower(game,40,30) end)
  check(r.ev.thread and r.ev.id==10404,"and from the lower screen")
  Contest.settle(r,cart)
  check(BugContest.active(p),"No to both")
  forget(r)
  Contest.now=Contest.now+20*60
  steps(4)
  check(r.ev.thread and r.ev.id==10400,"time runs out while standing around")
  Contest.settle(r,cart)
  over(r,"standing around")
end

-- 6. No room anywhere, or a prize that didn't fit.
do
  local r=Contest.new(cart,0,155,function(p)
    party(30,9,12,8,14,5)(p)
    for i=1,540 do p.box[i]={species=10,level=5} end
    Roster.prepare(cart,p)
  end)
  Contest.enter(r)
  told(r,"246/4","246/16")
  eq(r.p.contest,nil,"no room, no Contest")
  r=Contest.new(cart,0,155,function(p)
    party(30)(p)
    p.inventory["80"]=999
    p.vars[tostring(0x4058)]=80
  end)
  Contest.enter(r)
  told(r,"246/20","246/21")
  eq(r:var(0x4058),80,"it is still kept")
  r.p.inventory["80"]=nil
  r.p.contest=nil
end

-- 7. The gates: ask, stay, leave.
for _,gate in ipairs({{40,86,"down",102},{75,39,"right",104}}) do
  local r=Contest.new(cart,0,155,party(30))
  Contest.enter(r)
  forget(r)
  r.no={["246/23"]=true}
  r:go(487,gate[1],gate[2],gate[3])
  r:press(gate[3])
  Contest.settle(r,cart)
  told(r,"246/23","246/26")
  eq(r.p.map,487,"back in the Park from "..gate[4])
  check(BugContest.active(r.p),"and it goes on")
  r.no={}
  forget(r)
  r:go(487,gate[1],gate[2],gate[3])
  r:press(gate[3])
  Contest.settle(r,cart)
  told(r,"246/23","246/27","246/29")
  over(r,"left through "..gate[4])
end

-- 8. Other days, and the Park when nothing is on.
for day,line in pairs({[1]="246/7",[2]="246/7",[4]="246/7",[6]="246/7"}) do
  Contest.weekday=day
  local r=Contest.new(cart,0,155,party(30))
  r:walk(76,366,336)
  r:walk(102,23,4,"left")
  told(r,line)
  eq(r.p.contest,nil,"none on day "..day)
end
T.finish()
