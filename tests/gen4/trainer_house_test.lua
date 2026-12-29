-- HEARTGOLD_ROM=/path/to/your.nds luajit tests/gen4/trainer_house_test.lua
-- The Trainer House in Viridian City: who waits in the basement, one battle a
-- day with the Frontier's rules, and a party that nothing of it touches.
local T=require("tests.harness").suite("HeartGold Trainer House")
local rom=os.getenv("HEARTGOLD_ROM")
if not rom then T.finish();return end
require("tests.gen4.support.viridian")
local file=assert(io.open(rom,"rb"))
local cart=require("src.import.gen4.Cart").open(file:read("*a"))
file:close()
local Run=require("tests.gen4.support.field_run")
local goldenrod=require("tests.gen4.support.goldenrod_save")
local Aim=require("tests.gen4.support.battle_aim")
local House=require("src.core.game4.TrainerHouse")
local Days=require("src.core.game4.field.Days")
local Roster=require("src.core.game4.battle.Roster")
local SaveData=require("src.core.SaveData")
local eq,check=T.eq,T.check

local date,day=os.date,20261228
os.date=function(format,time)
  if format=="%Y%m%d" then return tostring(day) end
  return date(format,time)
end
math.randomseed(5)
local function noop() end
local function words(text) return (text:gsub("%s+"," ")) end

-- 1. The one who is always there.
do
  local t=House.trainer(cart)
  eq(t.title.." "..t.name,"Ace Trainer Cal","who he is")
  eq(t.flags,7,"how he thinks")
  local list={}
  for i,mon in ipairs(t.party) do
    local moves={}
    for j,move in ipairs(mon.moves) do moves[j]=move.id end
    list[i]=table.concat({mon.species,mon.level,mon.ability,mon.friendship,mon.maxHp,mon.attack,mon.defense,mon.speed,
      mon.specialAttack,mon.specialDefense,table.concat(moves,",")}," ")
  end
  -- (2*base + IV + EV/4) * level/100, with the natures of 257, 4112 and 17.
  eq(table.concat(list,"|"),"154 50 65 0 181 97 126 85 98 146 73,182,412,92|157 50 66 0 148 99 93 146 155 100 284,164,53,411|"
    .."160 50 67 0 186 151 115 83 103 98 349,127,8,242","the three starters of Johto, grown up")
  eq(words(House.message(cart,"intro")),"It’s MATCH!","before")
  eq(words(t.wins),"VICTORY! Thank you!","when he wins")
  eq(words(t.loses),"You win... THANKS!","when he loses")
end

-- 2. A battle from the first message to the last, with buttons only.
local function player(species,level,moves,team)
  local p=goldenrod(0,155)
  p.map=499
  p.party={{species=species,level=level,moves=moves,pid=7,ivs={31,31,31,31,31,31},ot=p.name,otId=p.trainerId,
    item=94,friendship=70},{species=16,level=12,moves={33},pid=9,ot="Rudy",otId=9}}
  for i=1,team or 0 do table.insert(p.party,2,{species=species,level=level,moves=moves,pid=7+i}) end
  Roster.prepare(cart,p)
  return p
end
local function fight(p,choose)
  local out={said={},songs={},world={}}
  local game={player=p,cart=cart,world={},audio={effect=noop,cry=noop,ambient=noop,stopEffect=noop,
    play=function(_,id) out.songs[#out.songs+1]=id end}}
  local before=SaveData.encode(p)
  local Records=require("src.core.game4.Records")
  local function fell() return Records.get(p,42)+Records.get(p,97) end
  local fallen=fell()
  local seen,over
  local b=House.fight(game,function(result) out.result=result;over=true end)
  eq(b.backdrop.." "..b.terrain,"6 9","indoors")
  for i=1,40000 do
    if over then break end
    b:update(1/30)
    if b.message~=seen then seen=b.message;out.said[#out.said+1]=words(seen or "") end
    if i%4==0 then
      if b.panel and b.panel.forced then Aim.party(b) end
      if b.phase=="choose" and choose then choose(b) else b:keypressed("z") end
    end
  end
  check(over and not game.battle,"it ends, and the field is back")
  if over then
    local down=0
    for _,line in ipairs(out.said) do if line:find("fainted!",1,true) then down=down+1 end end
    eq(fell()-fallen,down,"who fainted is counted")
    p.records=SaveData.decode(before).records
  end
  eq(SaveData.encode(p),before,"nothing else of it reaches the save")
  out.battle,out.all=b,table.concat(out.said,"|")
  return out
end
-- Ice Beam, Psychic and Thunderbolt, for the one that minds.
local against={[154]=2,[157]=1,[160]=4}
local function strong(b)
  if b.menu=="moves" then b.cursor=b.ally.species==150 and against[b.foe.species] or 1 end
  b:keypressed("z")
end
do
  local p=player(150,100,{94,58,126,85},3)
  local r=fight(p,strong)
  eq(r.result,"won","a win")
  eq(r.battle.player.party[1].level,50,"nobody is above level 50")
  eq(r.battle.player.party[5].level,12,"and nobody is raised to it")
  eq(r.battle.player.settings[3],1,"nobody is asked to change")
  check(r.all:find("You are challenged by Ace Trainer Cal!",1,true),"the challenge")
  check(r.all:find("defeated Ace Trainer Cal!|+You win%.%.%. THANKS!"),"the end: "..r.all:sub(-90))
  check(not r.all:find("EXP",1,true) and not r.all:find("Exp",1,true) and not r.all:find("$",1,true),"no EXP and no money")
  eq(table.concat(r.songs," "),"1117 1128 499","the music")
  check(r.said[#r.said]=="You win... THANKS!" and r.battle.visitor.who==1,"he steps in to say it")
end
do -- In Kanto's own version once the player knows Vermilion City.
  local p=player(150,100,{94,58,126,85},3)
  p.flags[tostring(0x9B5)]=true
  eq(fight(p,strong).songs[1],1126,"Kanto's trainers")
end
do
  local r=fight(player(129,20,{150}),function(b) b:keypressed("z") end)
  eq(r.result,"lost","a loss")
  eq(r.said[#r.said],"VICTORY! Thank you!","he says so")
  check(not r.all:find("usable",1,true) and not r.all:find("blacked out",1,true),"and that is all")
  eq(table.concat(r.songs," "),"1117 499","without another song")
end
do
  -- The Bag, then Run and No, then Run and Yes.
  local step,menus=0,{}
  local function choose(b)
    if b.menu=="field" then return b:keypressed("z") end
    if b.menu=="options" then
      menus[#menus+1]="asked"
      step=step+1
      b.cursor=step==2 and 2 or 1
      return b:keypressed("z")
    end
    b.menu="command"
    b.cursor=step==0 and 2 or 3
    if step==0 then step=1 end
    b:_select()
  end
  local r=fight(player(150,100,{94}),choose)
  eq(r.result,"lost","given up")
  eq(#menus,2,"asked twice")
  local refused=words(r.battle:_text(593))
  check(r.all:find(refused,1,true),"the Bag: "..refused)
  eq(r.said[#r.said],words(r.battle:_text(956,r.battle.player.name)),"who gave up")
end

-- 3. The basement, with the real scripts.
local PLACE,STEP=499,0x412E
local real=House.fight
local function visit(change)
  local p=goldenrod(0,155)
  if change then change(p) end
  local r=Run.new(cart,p,{onMessage=function(s,bank,id) s.said=(s.said or "").." "..bank.."/"..id end})
  r.ev.said=nil
  return r
end
local ends,fights="won",0
House.fight=function(game,done) fights=fights+1;assert(game.player.party[1].hp>0);done(ends) end

do
  local r=visit()
  r.refuse[1],r.refuse[3]=true,true
  r:go(498,8,11)
  r:go(PLACE,7,4)
  for slot=0,9 do
    check(r:flag(653+slot) and not r:shown(2+slot),"nobody has come from a Pokéwalker, "..slot)
  end
  check(r:shown(1),"but he is there")
  check(r:var(STEP)~=0,"the first visit has been explained, "..r:var(STEP))
end

-- Before him, whatever the desk has said.
local function before(change)
  local r=visit(function(p)
    p.vars[tostring(STEP)]=4
    p.flags[tostring(0x176)],p.flags[tostring(0x25B)]=true,true
    if change then change(p) end
  end)
  r:go(PLACE,8,12)
  r.said=nil
  return r
end
do
  local r=before()
  r.refuse[10351]=true
  r:talk("up")
  eq(r.said," 726/0 726/1","no thanks")
  eq(fights,0,"no battle")
  check(not r:flag(2740),"he can be asked again")
  r.refuse[10351],r.said=nil,nil
  r:talk("up")
  eq(r.said," 726/0 294/3 726/2","a battle that is won")
  eq(words(r.messages["294/3"]),"It’s MATCH!","in his words")
  eq(fights,1,"one battle");eq(r.p.frontier.points,1,"for one Battle Point")
  check(r.sounds[1187] or next(r.sounds),"with a fanfare")
  r.said=nil
  r:talk("up")
  eq(r.said," 726/1","once a day")
  check(r:continue(),"Continue keeps it")
  r:talk("up")
  eq(fights,1,"also after Continue")
  day=day+1
  Days.update(r.p)
  r.said,ends=nil,"lost"
  r:talk("up")
  eq(r.said," 726/0 294/3","the next day, lost")
  eq(r.p.frontier.points,1,"for nothing")
  eq(r.blackouts,0,"and nobody blacks out")
  check(r:at(PLACE,8,12) and r:flag(2740),"but that was today's battle")
end
House.fight,os.date=real,date
T.finish()
