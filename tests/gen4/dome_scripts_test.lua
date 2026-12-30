-- Every script of the Pokéathlon Dome's eight maps from end to end: each
-- person, sign, tile and arrival, for players who have done nothing there or
-- everything, with all kinds of answers. Needs HEARTGOLD_ROM.
package.path="./?.lua;"..package.path
local T=require("tests.harness").suite("HeartGold Dome scripts")
local Screens=require("tests.gen4.support.screens")
local Maps=require("src.core.game4.Maps")
for id=280,287 do Maps[id]=Maps.all[id] end
local Support=require("tests.gen4.support.pokeathlon")
local cart=Support.cart()
if not cart then return T.finish() end
local Course=require("src.core.game4.pokeathlon.Course")
local Run=require("tests.gen4.support.field_run")
local Save=require("src.core.game4.pokeathlon.Save")
local Scripts=require("tests.gen4.support.scripts")
local check,eq=T.check,T.eq

local seed=1
local function random(n)
  seed=(seed*1103515245+12345)%0x80000000
  return math.floor(seed/65536)%n+1
end
-- A course is somebody else's test: it ends at once, in every place.
Course.open=function(_,_,done)
  local rank=random(4)-1
  done(random(4)==1 and {cancelled=true} or {total=300,points=100,rank=rank})
end

-- What the reward scripts look at grows from round to round.
local counts={{},{joined=1,jumps=1,tackles=1,dashes=1},{joined=5,jumps=999,tackles=600,dashes=1000},
  {joined=99,jumps=1000,tackles=1500,dashes=5000},{joined=300,jumps=9999,tackles=2001,dashes=999}}
local function player(done,fans,round)
  local p=Support.game(cart).player
  p.starter,p.level,p.dex,p.delivered,p.eggReturned,p.towerCleared=155,20,true,true,true,true
  p.money=done and 99999 or 0
  if done then Support.fill(p);p.flags["2455"]=true end
  if fans then Save.fans(p,fans) end
  for name,n in pairs(counts[(round or 0)%#counts+1]) do Save.add(p,name,n-Save.count(p,name)) end
  Save.setStatues(p,{{species=155},{species=25},{species=241}})
  return p
end

-- What was said, by bank and number.
local said={}
local places={[280]={42,28},[281]={14,14},[282]={14,12},[283]={8,10},[284]={8,9},[285]={8,9},[286]={8,9},[287]={7,8}}
local function visit(p,map)
  p.map,p.x,p.z,p.dir=map,places[map][1],places[map][2],"up"
  local run=Run.new(cart,p,{onMessage=function(_,bank,id) said[bank.."/"..id]=true end})
  run.choose=function(_,list)
    for _,item in ipairs(list.items) do said[item.text]=true end
    return random(#list.items)
  end
  run.refuse=setmetatable({},{__index=function() return random(2)==1 end})
  run.pc=function(_,pc) return ({"z","z","x"})[random(3)] end
  run.game.save=function() return random(3)>1 end
  run.menu=function(_,panel)
    if panel.kind=="prizes" or panel.kind=="cards" then
      for _=1,60 do if run.game.menu==panel then Screens.press(panel,({"z","z","z","down","right","x"})[random(6)],random(200)) end end
      for _=1,10 do if run.game.menu==panel then Screens.press(panel,"x",400) end end
    else
      for _=1,400 do if run.game.menu==panel then panel:update(1/30);if _%20==0 then panel:keypressed("x") end end end
    end
    assert(run.game.menu~=panel,"a panel stays open")
  end
  return run
end

local count=0
local broken={}
local function play(run,map,entry,what)
  local ev,p=run.ev,run.p
  p.map=map
  local actor
  for _,o in ipairs(run.w:allObjects(map)) do if entry.what=="person "..o.id then actor=o end end
  local ok,err=pcall(function()
    if ev:begin(entry.id,actor) then run:drain() end
  end)
  count=count+1
  if not ok and not broken[map.."/"..entry.id] then
    broken[map.."/"..entry.id]=true
    print(map,entry.id,entry.what,what,err)
  end
  return ok
end

-- What was seen before, which changes what is said: the shops, the guide and
-- the prizes on show that are still hidden behind their signs.
local marks={276,277,250,725,726,727,728,729,2455}
local function vary(p,round)
  if round<=12 then return end
  for _,flag in ipairs(marks) do p.flags[tostring(flag)]=random(2)==1 or nil end
  if random(4)==1 then p.travel="bike" end
  if round%7==0 then
    for card=0,26 do Save.buyCard(p,card) end
    for place=0,20 do Save.buyToday(p,place) end
  elseif round%7==1 then -- a whole set
    local sets=random(4)
    for card=0,6*sets-1 do Save.buyCard(p,card) end
    p.vars[tostring(0x4139)]=sets-1
  end
end

local date=os.date
for map=280,287 do
  for round=1,105 do
    local day=round%7
    -- Always the same week, so that every run is the same.
    local noon=os.time({year=2026,month=1,day=4+day,hour=12})
    os.date=function(form) return date(form,noon) end
    local p=player(round%4>1,({0,30,160,700,5000,30000})[(round-1)%6+1],round)
    local run=visit(p,map)
    vary(p,round)
    local list=Scripts.of(run.w,cart,map)
    for i=#list,2,-1 do local j=random(i);list[i],list[j]=list[j],list[i] end
    for _,entry in ipairs(list) do
      if entry.id~=0 and entry.id~=65535 then play(run,map,entry,"round "..round) end
      -- A scene can lead elsewhere.
      if run.p.map~=map or not run.game.events or run.game.events.thread then run=visit(player(round%2==0,nil,round),map) end
    end
  end
end
os.date=date
check(count>1000,"a thousand scripts were played ("..count..")")
eq(next(broken),nil,"and all came to their end")
local text=require("src.core.game4.Dialogue").new(cart)
-- ------- some of them for what they do
local function calm(run,pick)
  run.refuse={}
  run.choose=function() return pick end
end
do -- Maximo meets the player outside, and Performance shows from then on
  local p=player(false)
  local run=visit(p,280)
  local tile=run.ev:mapData(280).tiles[1]
  for x=39,45 do
    p.vars[tostring(0x40DB)],p.flags["2434"]=nil,nil
    run:go(280,x,tile.z)
    calm(run,1)
    check(run.ev:begin(1),"the scene begins at "..x)
    run:drain()
    check(run:var(0x40DB)==1 and run:flag(0x225) and run:flag(0x982),"Maximo has met the player at "..x)
  end
  check(run:continue(),"save and continue after him")
end
do -- the stand
  local p=player(true)
  local run=visit(p,280)
  for _,used in ipairs({true,false}) do
    p.money,p.party[1].juice=50000,nil
    calm(run,1)
    run.pc=function(_,pc) return used and "z" or "x" end
    run.ev:begin(20)
    run:drain()
    check((p.money<50000)==used and (p.party[1].juice~=nil)==used,used and "a glass costs money" or "nobody pays for nothing")
  end
  check(run:continue(),"save and continue with juice in it")
  p=player(false)
  run=visit(p,280)
  calm(run,3)
  run.ev:begin(20)
  run:drain()
  check(run:flag(0x997),"whoever has no Apriblender gets one first")
end
do -- the owner in his Friendship Room
  local p=player(true)
  local run=visit(p,287)
  p.vars[tostring(0x40D3)]=nil
  p.nationalDex=true
  p.flags[tostring(0x2B3)]=true
  calm(run,1)
  run.ev:begin(6)
  run:drain()
  check(run:var(0x40D3)==1 and not run:flag(0x2B3),"opens the Supreme Cup")
end
do -- the track suit
  local Costume=require("src.core.game4.field.ops.Costume")
  local p=player(false)
  local run=visit(p,281)
  local s={game=run.game,p=p,cart=cart}
  local function wear(bits)
    Costume.ops[188].run(s,bits)
    Costume.ops[189].run(s)
    local hero={sprite=p.sprite,frame=2,runTick=5}
    Costume.dress(run.game,hero)
    return hero
  end
  for _,at in ipairs({{0,407},{97,408}}) do
    p.sprite=at[1]
    T.same(wear(2^12),{sprite=at[2],frame=2,runTick=5},"the suit walks like its wearer")
    T.same(wear(1),{sprite=at[1],frame=2,runTick=5},"and comes off")
  end
end

-- What no script ever says: greetings of counters that were left out.
local unused={[138]="59 78 79 100 102",[143]="9 10 11 12 13"}
for bank=137,143 do
  local missed={}
  for id=0,200 do
    local line=text:message(bank,id,{},true)
    if line and line:find("%a") and not said[bank.."/"..id] and not said[text:message(bank,id) or ""] then missed[#missed+1]=id end
  end
  eq(table.concat(missed," "),unused[bank] or "","every message of bank "..bank)
end
T.finish()
