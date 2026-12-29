local T = require("tests.harness")
local Battle = require("src.core.game5.Battle")
local Motion = require("src.core.game5.battle.Motion")

local function player(b,id)
  return {name="Test",starter=id,party={b:mon(id,5)},balls=5,potions=0}
end

local function finishMessage(b)
  if b.duration>0 then b:update(b.duration-b.elapsed)
  else b:update(b.printed) b:press("a") end
end

local function advance(b)
  for _=1,24 do
    if b.mode~="message" then return end
    finishMessage(b)
  end
  error("battle never reached a choice or result")
end

local function press(b,...)
  for _,button in ipairs({...}) do b:press(button) end
end

-- Keep deterministic command and party tests runnable without a cartridge.
local oldRandom=math.random
-- Always select the last encounter slot, choose stat moves for the two
-- trainers, and pin the damage variation and catch rolls.
math.random=function(n,m)
  if m then return m end
  if n==3 then return 1 end
  return n or 0
end
local b=Battle.new(nil)
b.data.text.get=function(_,bank,id) return bank.."/"..id end
local xp={}
for i=1,100 do xp[i]=i^3 end
for _,id in ipairs({495,504}) do
  b.data.species[id]={name="Test "..id,kind=0,base={50,50,50,50,50,50},abilities={65,0,0},items={0,0,0},exp=xp,
    learn={{level=1,id=33}},yield=30,catch=255}
end
b.data.moves[33]={id=33,name="Test move",kind=0,power=40,category=1,accuracy=100,pp=12,priority=0,flinch=0}
b.data.wildSlot=function() return 504,2 end
b.data.wild=function(data) return data:mon(504,2) end
b.data.trainer=function(data,index)
  return {id=index,class=38,party={data:wild()},quotes={[17]=109,[1]=111},ai=16,prize=25}
end

local function recordAudio(b)
  local plays,params={},{}
  local function record(_,id,pitch,gain)
    plays[id]=(plays[id] or 0)+1
    params[id]={pitch=pitch,gain=gain}
  end
  b.audio={play=record,cry=record,effect=record,fanfare=record,
    stopEffect=function(_,id) record(nil,-id) end}
  return plays,params
end

do
  T.eq(Motion.partyBall(0,false,0),-72,"party bar starts beyond the left edge")
  T.eq(Motion.partyBall(8/60,false,0),56,"party bar arrives in eight ticks")
  T.eq(Motion.partyBall(17/60,false,1),92,"first ball overshoots by two")
  T.eq(Motion.partyBall(17/60,true,1),164,"player ball mirrors rival overshoot")
  T.eq(Motion.partyBall(17/60,false,2),22,"second ball is still rolling")
  T.eq(Motion.partyBall(49/60,false,6),15,"sixth ball settles")
  T.eq(Motion.partyBall(49/60,true,6),241,"sixth player ball settles")

  local plays=recordAudio(b)
  local p=player(b,495)
  b:begin(p,"bianca")
  b:update(0.5)
  press(b,"a","a")
  T.eq(b.effect.kind,"challenge","A cannot cancel the trainer approach")
  T.eq(plays[1392],nil,"party bar waits for the orbit")
  b:update(Motion.challenge-b.elapsed+17/60)
  T.eq(plays[1392],1,"trainer party bar slides")
  T.eq(plays[1393],1,"trainer party ball settles")
  finishMessage(b)
  T.eq(b.elapsed,-b.printed-86/60,"print the opponent announcement before throwing")
  b:update(-b.elapsed)
  b:update(5/60)
  T.eq(plays[1382],nil,"foe holds the ball before the throw")
  b:update(1/60)
  T.eq(plays[1382],1,"foe starts the throw")
  T.eq(plays[504],nil,"cry waits for the sprite")
  b:update(30/60)
  T.eq(plays[1383],1,"ball opens at the effect cue")
  T.eq(plays[504],1,"opponent cries once")
  finishMessage(b)
  T.check(b.effect.firstThrow,"initial partner uses the trainer throw")
  b:update(89/60)
  T.eq(plays[1382],1,"player holds the ball through the windup")
  b:update(1/60)
  T.eq(plays[1382],2,"the two throws each play one sound")
  b:update(65/60)
  T.eq(plays[1383],1,"the hero ball is still flying")
  b:update(1/60)
  T.eq(plays[1383],2,"hero release at tick 156")
  T.eq(plays[495],1,"cry follows release")
  local y=Motion.camera(b).heroY
  press(b,"a","b")
  T.check(b.effect.firstThrow,"A and B preserve the landing")
  T.eq(Motion.camera(b).heroY,y,"the camera stays on the airborne partner")
  finishMessage(b)
  T.eq(plays[1400],2,"both partners land once")
  b:update(4/60)
  T.eq(b.panel,4,"lower Ball zooms in by four steps")
  b:update(0.2)
  T.eq(b.panel,8,"action buttons appear after eight ticks")
  T.eq(plays[495],1,"the landing does not repeat the cry")
  press(b,"a","a")
  b:update(4/60)
  T.eq(b.panel,4,"lower Ball zoom reverses on attack")
  b:update(0.3)
  T.eq(b.panel,0,"lower Ball returns to waiting size")
  b.audio=nil
end
do
  local plays,params=recordAudio(b)
  local p=player(b,495)
  b:begin(p,"bianca")
  advance(b)
  press(b,"a","a")
  T.eq(b.elapsed,-b.printed-95/60,"move announcement precedes camera motion")
  b:press("a")
  T.eq(b.elapsed,-b.printed-95/60,"A does not skip the letters")
  b:update(b.printed)
  b:press("a")
  T.check(math.abs(b.elapsed+14/60)<1e-9,"A ends the wait after them")
  b:update(-b.elapsed)
  b:update(34/60)
  T.eq(plays[1437],nil,"Tackle sound waits for the lunge")
  b:update(1/60)
  T.eq(plays[1437],1,"Tackle starts with its move sound")
  T.eq(plays[1380],nil,"damage sound waits for contact")
  b:update(8/60)
  T.eq(plays[1424],1,"first Tackle layer")
  T.eq(params[1424].pitch,2^(-300/768),"Tackle pitch from effect VM")
  T.eq(params[1424].gain,115/127,"Tackle volume from effect VM")
  b:update(43/60)
  T.eq(plays[1424],2,"second Tackle layer")
  T.eq(plays[1380],nil,"damage waits for the camera to return")
  b:update(1/60)
  T.eq(plays[1380],1,"contact plays normal damage sound")
  finishMessage(b)
  T.eq(plays[1380],1,"damage cue does not repeat")
  b:press("start")
  T.eq(plays[1380],2,"explicitly skipping a second attack retains the impact")
  advance(b)

  p.noScene=true
  plays=recordAudio(b)
  b:begin(p,"wild")
  T.eq(plays[504],nil,"wild cry waits for the reveal")
  b:update(31/60)
  T.eq(plays[504],1,"wild encounter cry")
  T.eq(plays[1382],nil,"wild encounter skips trainer send-out")
  advance(b)
  press(b,"a","a")
  b:update(0.5-b.elapsed)
  T.eq(plays[1437],nil,"no move animation audio with battle scenes off")
  T.eq(plays[1380],1,"damage is still audible")
  b.audio=nil
end
do
  local fixed=math.random
  local rolls={0,31,20,0,10,9,1,1}
  b.data.species[495].genderRatio=31
  math.random=function() return table.remove(rolls,1) end
  local mon=b:mon(495,5)
  math.random=fixed
  T.eq(mon.gender,1,"female below the personal gender ratio")
  T.eq(mon.ivs[4],1,"speed IV uses the last of six rolls")
  T.eq(mon.maxHp,21,"HP ignores nature")
  T.eq(b.data:stat(mon,2),12,"Lonely boosts Attack after flooring")
  T.eq(b.data:stat(mon,3),9,"Lonely lowers Defense")
  T.check(b:valid(mon),"independent IVs validate")
  mon.ivs[2]=32
  T.check(not b:valid(mon),"invalid individual IV rejected")
  mon.ivs,mon.gender,mon.nature=nil,nil,nil
  T.check(b:valid(mon),"previous scalar IV save still validates")
  T.eq(b.data:stat(mon,3),11,"previous save retains neutral stats")
end
local p=player(b,495)
b:begin(p,"bianca")
advance(b)
press(b,"a","b")
T.eq(b.mode,"commands","cancel Fight")
press(b,"left","a","a")
advance(b)
T.eq(p.balls,5,"no throwing in trainer battles")
press(b,"down","a")
advance(b)
T.eq(b.mode,"commands","cannot flee from a trainer")
p.party[1].hp=1
p.party[2]=b:mon(504,5)
b:begin(p,"wild")
advance(b)
press(b,"a","a")
advance(b)
T.eq(b.mode,"party","faint forces party selection")
T.eq(b.cursor,2,"selects a healthy replacement")
b:press("b")
T.eq(b.mode,"party","forced switch cannot be cancelled")
b:press("a")
advance(b)
T.eq(b.hero,p.party[2],"replacement sent out")
T.eq(b.hero.hp,b.hero.maxHp,"no free attack on a forced switch")
b:heal(p)
T.eq(p.party[1].moves[1].pp,12,"healing restores PP")
T.eq(p.party[1].hp,p.party[1].maxHp,"healing restores HP")

do
  local silent=function() end
  local music={}
  b.audio={play=function(_,id) music[#music+1]=id end,cry=silent,effect=silent}
  local low=player(b,495)
  low.potions=1
  low.party[1].hp=4
  b:begin(low,"wild")
  advance(b)
  T.eq(music[1],1146,"red gauge triggers low HP music on entry")
  press(b,"left","a","right","a")
  b:update(1)
  advance(b)
  T.eq(music[2],1128,"healing restores the wild battle theme")
  T.eq(#music,2,"gauge changes do not retrigger the same cue")
  b.audio=nil
end

p.potions=1
b:begin(p,"wild")
advance(b)
press(b,"left","a","right","a")
advance(b)
T.eq(p.potions,1,"full HP does not spend the Potion")
p.party[1].hp=1
press(b,"left","a","right","a")
advance(b)
T.eq(p.potions,0,"Potion spent on a wounded lead")
T.check(p.party[1].hp>1,"Potion heals before foe's attack")
press(b,"right","a","right","a")
advance(b)
T.eq(b.hero,p.party[2],"voluntary switch")
T.check(b.hero.hp<b.hero.maxHp,"voluntary switch costs a turn")
local caught=recordAudio(b)
press(b,"left","a","a")
advance(b)
T.eq(b.result,"caught","wild catch")
T.eq(p.party[3],b.foe,"caught member joins the party")
T.eq(p.balls,4,"catch costs one Ball")
T.eq(caught[1148],1,"duplicate catch plays WIN1 without a dex entry")
T.eq(caught[1384],3,"a successful throw completes all three shakes")
b.audio=nil
b:begin(p,"wild")
advance(b)
press(b,"down","a")
advance(b)
T.eq(b.result,"run","escape")
p=player(b,495)
p.party[1].hp=1
b:begin(p,"wild")
advance(b)
press(b,"a","a")
advance(b)
T.eq(b.result,"lose","loss with no healthy reserve")

local path=os.getenv("BLACK_ROM")
if path then
  local file=assert(io.open(path,"rb"))
  local cart=require("src.import.gen5.Cart").open(file:read("*a"))
  file:close()
  local Art=require("src.core.game5.battle.Art")
  local Animation=require("src.import.gen5.Animation")
  local Lz=require("src.import.gen5.Lz")
  local function track(path,member,seq)
    return Art.track(Animation.nmar(Lz.decode(cart:member(path,member))),seq)
  end
  for _,side in ipairs({7,16}) do
    local idle=track("a/0/0/4",501*20+side,0)
    T.eq(#idle,690,"Oshawott full loop")
    T.eq(idle[577].frame.map_index,2,"Oshawott third map")
    T.eq(idle[577].age,0,"new map restarts child animations")
    local tepig=track("a/0/0/4",498*20+side,0)
    T.eq(tepig[48].age,47,"Tepig's six-tick keys share one track")
    local minccino=track("a/0/0/4",572*20+side,0)
    T.eq(#minccino,424,"Minccino full loop")
    T.eq(minccino[217].frame.map_index,1,"Minccino alternate pose")
  end
  for id=0,2 do
    local throwing=track("a/0/7/3",id*8+5,1)
    T.eq(throwing[38].frame.map_index,3,"trainer holds the ball overhead")
    T.eq(throwing[39].frame.map_index,4,"trainer follows through")
    T.eq(throwing[39].frame.translate_x,13,"follow-through moves forward")
  end
  b=Battle.new(cart)
  T.eq(b:name(495),"Snivy","species name from Black")
  T.eq(b:move(33).name,"Tackle","move name from Black")
  T.eq(b:move(33).power,50,"Black Tackle power")
  T.eq(b.data:wild(1).id,504,"Route 1 first grass slot")
  T.eq(b.data:wild(100).id,506,"Route 1 last grass slot")
  for _,row in ipairs({{495,501,498},{498,495,501},{501,498,495}}) do
    p=player(b,row[1])
    local mon=p.party[1]
    T.check(b:valid(mon),"fresh starter validates")
    for i,kind in ipairs({"bianca","cheren","wild"}) do
      b:heal(p)
      local audio=recordAudio(b)
      b:begin(p,kind)
      T.eq(b.foe.id,row[i+1] or 506,"opponent for "..kind)
      local quotes,openingMove={}
      local oldMax,pages,gain=mon.maxHp,0,nil
      for _=1,100 do
        if b.result then break end
        if b.effect and b.effect.kind=="stats" then
          pages=pages+1
          T.eq(b.effect.page,15+pages,"level windows progress from gains to totals")
          if pages==1 then gain=b.effect.values[1]
          else T.eq(b.effect.values[1],oldMax+gain,"HP total includes the displayed gain") end
        end
        if b.effect and b.effect.kind=="hit" and b.effect.source==b.foe and b.turn==1 then
          openingMove=b.effect.move.id
        end
        if b.effect and (b.effect.kind=="trainer" or b.effect.kind=="victory") then
          quotes[#quotes+1]=b.message
        end
        if b.mode=="message" then finishMessage(b) else b:press("a") end
      end
      if kind~="wild" then
        local start=kind=="bianca" and 109 or 100
        T.eq(openingMove,33,"rival opens with Tackle")
        T.eq(#quotes,3,"one first-hit line, victory and defeat line")
        T.eq(quotes[1],b:msg(189,start),"rival responds to first damage")
        T.eq(quotes[3],b:msg(189,start+2),"defeated rival speaks before prize")
      end
      T.eq(b.result,"win","Tackle wins "..kind)
      T.eq(pages,kind=="bianca" and 0 or 2,"two stat pages per level")
      T.eq(audio[1389],pages==2 and 2 or 1,"EXP gain sounds before and after the level")
      T.eq(audio[-1389],pages==2 and 2 or 1,"EXP tick stops at end of gain")
      T.eq(audio[1390],pages==2 and 1 or nil,"full EXP cue only on level-up")
      T.eq(audio[kind=="wild" and 1148 or 1149],1,"victory theme")
      b.audio=nil
      T.check(b:valid(mon),"valid progression after "..kind)
    end
    T.eq(mon.level,7,"scaled EXP, two rivals and a level 4 Lillipup")
    T.eq(p.money,4000,"Nuvema prize money")
    T.eq(mon.moves[3].id,({[495]=22,[498]=52,[501]=55})[row[1]],"level 7 move")
    local hp=mon.hp
    local cues=recordAudio(b)
    b:begin(p,"tutorial")
    T.eq(b.hero.id,572,"Juniper uses Minccino")
    T.eq(b.foe.id,504,"Juniper catches Patrat")
    for _=1,32 do b:update(2) end
    T.eq(b.result,"caught","tutorial auto-advances")
    T.eq(#p.party,1,"tutorial never modifies party")
    T.eq(p.balls,5,"tutorial uses Juniper's own Ball")
    T.eq(mon.hp,hp,"tutorial never damages starter")
    T.eq(cues[1420],2,"Minccino's two Pound cues")
    T.eq(cues[1449],2,"Patrat's Leer cues")
    T.eq(cues[1558],1,"defense fall cue")
    T.eq(cues[0x54d],6,"Juniper selects Fight, Pound, Bag, pocket, Ball and Use")
    T.eq(cues[1387],3,"ball bounces")
    T.eq(cues[1384],3,"three shakes, even with large time steps")
    T.eq(cues[1396],1,"caught click")
    T.eq(cues[1304],1,"caught fanfare")
    b.audio=nil
    mon.moves[1].pp=100
    T.check(not b:valid(mon),"invalid PP rejected")
    b:heal(p)
    mon.exp=0
    T.check(not b:valid(mon),"invalid EXP rejected")
  end
end
math.random=oldRandom
T.finish("Black battles")
