-- HEARTGOLD_ROM=/path/to/your.nds luajit tests/gen4/red_test.lua
-- Red at the Summit of Mt. Silver, with the real scripts and messages: his
-- words, his team, the hail, what a win leaves behind, the ribbon and his
-- return after the next win over the League. The Summit is opened for this
-- test even while the region file keeps it shut. The credits have a test of
-- their own. TRACE=1 lists every message by bank and number.
local T=require("tests.harness").suite("HeartGold Red")
local rom=os.getenv("HEARTGOLD_ROM")
if not rom then T.finish();return end
local Maps=require("src.core.game4.Maps")
local SUMMIT,HALL=465,306
for id,row in pairs(Maps.all) do if Maps.region[id]=="silver" or id==HALL then Maps[id]=row end end
local file=assert(io.open(rom,"rb"))
local cart=require("src.import.gen4.Cart").open(file:read("*a"))
file:close()
local Battle=require("src.core.game4.battle.Battle")
local Index=require("src.core.game4.field.ops.Index")
local Movement=require("src.core.game4.field.Movement")
local Profile=require("src.core.game4.Profile")
local RedIntro=require("src.core.game4.battle.RedIntro")
local Run=require("tests.gen4.support.field_run")
local Script=require("src.core.game4.field.Script")
local Trainer=require("src.core.game4.battle.Trainer")
local goldenrod=require("tests.gen4.support.goldenrod_save")
local trace=os.getenv("TRACE")
local check,eq=T.check,T.eq

local date,now=os.date,{month=12,day=28,wday=2,hour=12}
os.date=function(format,time)
  local t=date(format,time)
  if format=="*t" and not time then for key,value in pairs(now) do t[key]=value end end
  return t
end

local RED,LEGEND=260,"72"
local GONE,WON,LAB=607,0x40FD,0x4131
local balls={766,767,768}
-- The credits end the game, so here they only note what they were asked for.
local rolls={}
Index.ops[163]={"HOFCredits","h",run=function(s,red)
  rolls[#rolls+1]=red
  if s.p.map==HALL then error("the credits") end
end}
-- The machine in the Hall of Fame shows nothing here either.
Index.ops[514]={"HallOfFameAnim","h",run=function() end}

local function start(change)
  local p=goldenrod(0,155)
  for badge=2,15 do Profile.giveBadge(p,badge) end
  p.nationalDex=true
  for _,id in ipairs(balls) do p.flags[tostring(id)]=true end
  p.map,p.x,p.z,p.dir=SUMMIT,30,12,"up"
  if change then change(p) end
  local r=Run.new(cart,p,{onMessage=function(s,b,i,text)
    if trace then print("",b.."/"..i,"map "..s.p.map,(text:gsub("%s+"," "))) end
    s.said=(s.said or "").." "..b.."/"..i
  end})
  r.said=""
  rolls={}
  return r
end
local function heard(r)
  local said=r.said:sub(2)
  r.said=""
  return said
end

-- 1. Losing: nothing changes.
local r=start()
check(r:shown(0),"Red waits at the Summit")
r.lose[RED]=true
r:talk()
check(heard(r):sub(1,5)=="126/0" and r.battles[RED]==1 and r.blackouts==1 and r.p.map~=SUMMIT,"he says nothing and wins")
check(not r:flag(GONE) and r:var(WON)==0 and #rolls==0,"he stays there")

-- 2. Winning. An Egg gets no ribbon.
r=start()
local party=r.p.party
local egg={}
for key,value in pairs(party[1]) do egg[key]=value end
egg.egg,egg.eggCycles,egg.ribbons=true,20,nil
party[2]=egg
r:talk()
eq(heard(r),"126/0 126/1","before and after")
check(r.battles[RED]==1 and r.blackouts==0,"a battle with trainer 260")
check(not r:shown(0) and r:flag(GONE) and r:var(WON)==1,"Red is gone")
eq(r:var(LAB),1,"Professor Oak has something to offer")
for _,id in ipairs(balls) do check(not r:flag(id),"a Poké Ball stands on his table: flag "..id) end
check(party[1].ribbons and party[1].ribbons[LEGEND]==true,"the Legend Ribbon")
check(not (party[2].ribbons and party[2].ribbons[LEGEND]),"but not for an Egg")
check(#rolls==1 and rolls[1]==1,"the credits of this win")
check(r:continue(),"the save afterwards")
r:go(SUMMIT,30,12,"up")
check(not r:shown(0) and heard(r)=="","nobody is there any more")

-- 3. The next win over the League brings him back, and Moltres with him if it
-- was not caught.
local MOLTRES,CAUGHT=775,0x16D
r.p.flags[tostring(MOLTRES)]=true
local function champion()
  local ok,why=pcall(r.go,r,HALL,8,16,"up")
  check(not ok and tostring(why):find("the credits",1,true),"the Hall of Fame: "..tostring(why))
end
champion()
check(#rolls==2 and rolls[2]==0,"the other credits: "..heard(r))
check(not r:flag(GONE) and not r:flag(MOLTRES),"Red and Moltres are back")
r.p.flags[tostring(MOLTRES)],r.p.flags[tostring(CAUGHT)]=true,true
champion()
heard(r)
check(r:flag(MOLTRES),"a caught Moltres isn't")
-- The table in the laboratory is only laid once.
r.p.vars[tostring(LAB)]=2
for _,id in ipairs(balls) do r.p.flags[tostring(id)]=true end
r:go(SUMMIT,30,12)
check(r:shown(0),"he waits again")
r:talk()
check(heard(r):find("126/0 126/1",1,true) and r.battles[RED]==2 and r:flag(GONE),"a second battle")
check(r:var(LAB)==2 and r:flag(766) and rolls[#rolls]==1,"nothing new from Professor Oak")

-- 4. His team, from the cartridge (trainers.json has the same rows).
local red=Trainer.load(cart,r.p,RED)
eq(red.name.." "..red.class.." "..table.concat(red.items," "),"Red 109 23 23 23 23","four Full Restores")
eq(red.battleMusic.." "..red.victoryMusic.." "..red.prize,"1124 1128 16800","the Champion's music, but the usual one after a win")
check(not Trainer.league(red.class),"he doesn't count as one of the League")
local team={}
for _,mon in ipairs(red.party) do
  local moves={}
  for _,move in ipairs(mon.moves) do moves[#moves+1]=move.id end
  team[#team+1]=mon.species.."@"..mon.level..(mon.item and mon.item>0 and "+"..mon.item or "").." "..mon.ability..":"..table.concat(moves,",")
end
eq(table.concat(team,"; "),"25@88+236 9:344,231,98,85; 131@80 75:59,362,94,34; 143@82 47:247,242,59,416; "
  .."3@84 65:188,202,79,338; 6@84 66:394,403,307,406; 9@84 67:411,308,59,430","six Pokémon")

-- 5. The battle begins in the hail of the Summit, which never ends. On the
-- days of the diamond dust there is none.
local function fight(month,day,own)
  now.month,now.day=month,day
  local run=start(function(p) p.party=own or p.party end)
  run.w:reshape()
  for _,mon in ipairs(run.p.party) do if not mon.egg then mon.hp=mon.maxHp end end
  local over
  local b=Battle.trainer(cart,run.p,RED,function(how) over=how end)
  run.game.battle=b
  b.hail=0
  local display=b._display
  function b:_display(text,...)
    if tostring(type(text)=="table" and text.text or text):find("hail",1,true) then self.hail=self.hail+1 end
    return display(self,text,...)
  end
  b:start(run.game)
  return b,run,function() return over end
end
local b,run,over=fight(12,28)
eq(b.weather,"hail","hail")
local function begin(battle)
  for _=1,1200 do
    if battle.phase=="choose" then return end
    if battle.levelWindow then battle:keypressed("z") end
    battle:update(2)
  end
  error("The battle doesn't begin")
end
begin(b)
eq(b.hail,1,"it is announced once")
eq(b.terrain.." "..b.tile,"6 168","snow underfoot, wherever the player stands in it")
-- Whole battles from start to end. The first Pokémon that can go on does.
local function finish(battle,done)
  for _=1,6000 do
    if done() then return done() end
    if battle.levelWindow then battle:keypressed("z") end
    if battle.phase~="choose" then battle:update(2)
    elseif battle.panel then
      for i,mon in ipairs(battle.player.party) do
        if mon.hp>0 and not mon.egg and not battle:isActiveSlot(i) and battle:switch(i,battle.panel.forced) then break end
      end
    elseif battle.menu=="options" then battle:_select()
    else
      if battle.menu=="field" then battle:_select() end
      if battle.menu=="command" then battle.cursor=1;battle:_select() end
      if battle.menu=="moves" then battle.cursor=math.random(#battle.moves);battle:_select() end
      battle.emptyPP,battle.blockedNotice=nil,nil
    end
  end
  return battle.phase
end
eq(finish(b,over),"lost","a Pokémon from Goldenrod City has no chance")
local function strong(species,...)
  return {species=species,level=100,moves={...},pid=species*7919,gender=0,ivs={25,25,25,25,25,25},ot="Ethan",otId=1}
end
local results={won=0,lost=0}
for seed=1,3 do
  math.randomseed(seed)
  local own={strong(306,157,242,89,231),strong(149,200,53,349,85),strong(130,127,56,349,242),
    strong(289,264,263,359,332),strong(260,89,57,58,127),strong(373,337,53,89,403)}
  local battle,_,done=fight(12,28,own)
  begin(battle)
  local how=finish(battle,done)
  results[how]=(results[how] or 0)+1
  check(battle.weather=="hail" and battle.turns>5,"it hails to the end of battle "..seed)
end
check(results.won+results.lost==3 and results.won>0,"three battles: "..results.won.." won")
b=fight(12,31)
eq(b.weather,nil,"no hail in the diamond dust")
begin(b)
eq(b.hail,0,"and none is announced")
now.month,now.day=12,28

-- 6. The way into the battle: two flashes, then 48 squares in any order.
local intro=RedIntro.new({},red,function() end)
check(RedIntro.new({},{class=86},function() end)==nil,"only for Red")
local seen,order={},{}
for tick=0,76 do
  intro.tick=tick
  local upper,below,count=intro:look()
  seen[#seen+1]=upper
  if tick==1 then check(upper==0 and below==0 and count==0,"it starts with the field alone") end
  if tick==10 then eq(below,16,"the lower screen is dark after eight updates") end
  if tick==26 then eq(count,0,"no square before the flashes are over") end
  if tick==27 then eq(count,1,"the first square") end
  if tick==74 then eq(count,48,"and the last") end
end
eq(table.concat(seen," ",1,28),"0 0 0 0 0 5 10 16 16 16 11 6 0 0 0 5 10 16 16 16 11 6 0 0 0 0 0 0","two flashes")
for _,at in ipairs(intro.order) do order[at]=(order[at] or 0)+1 end
local whole=#intro.order==48
for at=0,47 do whole=whole and order[at]==1 end
check(whole,"every place once")
intro.tick=0
local updates=0
repeat updates=updates+1 until intro:update(1/Movement.rate) or updates>100
eq(updates,77,"over after 77 updates")

T.finish()
