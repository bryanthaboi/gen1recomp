-- HEARTGOLD_ROM=/path/to/your.nds luajit tests/gen4/league_test.lua
-- The Pokémon League: the lobby, the Elite Four and Lance up to the door of
-- the Hall of Fame, with the real maps, scripts and messages. Battles return
-- the result a test asks for. The maps are opened for this test even while the
-- region file keeps them shut.
-- TRACE=1 lists every message by bank and number.
local T=require("tests.harness").suite("HeartGold Pokémon League")
local rom=os.getenv("HEARTGOLD_ROM")
if not rom then T.finish();return end
local Maps=require("src.core.game4.Maps")
for id,row in pairs(Maps.all) do
  local region=Maps.region[id]
  if region=="victoryroad" or region=="league" then Maps[id]=row end
end
local file=assert(io.open(rom,"rb"))
local cart=require("src.import.gen4.Cart").open(file:read("*a"))
file:close()
local Index=require("src.core.game4.field.ops.Index")
local Run=require("tests.gen4.support.field_run")
local goldenrod=require("tests.gen4.support.goldenrod_save")
local Profile=require("src.core.game4.Profile")
local Trainer=require("src.core.game4.battle.Trainer")
local MapMusic=require("src.core.game4.field.MapMusic")
local Mart=require("src.core.game4.Mart")
local check,eq=T.check,T.eq
local trace=os.getenv("TRACE")

-- The ceremony has its own test. Here the machine ends the story.
local ceremony=0
Index.ops[514]={"HallOfFameAnim","h",run=function(s)
  ceremony=ceremony+1
  s.stop,s.game.events.data.conditions=true,{}
end}

local date,day,weekday=os.date,20261227,1
os.date=function(format,time)
  if format=="%Y%m%d" then return tostring(day) end
  local now=date(format,time)
  if format=="*t" and not time then now.wday=weekday end
  return now
end

local PLATEAU,LOBBY,LANCE,HALL,WIFI=58,300,305,306,539
local KANTO,REMATCH,DAILY=0x4135,0x4119,0xAA9
local DOOR,JOY=1561,1107
-- Their rooms, in order: the trainer, the team after all sixteen Badges, where
-- they stand and the flags of the door behind, the exit and the victory.
local four={
  {map=301,name="Will",trainer=245,again=702,z=10,bank=523},
  {map=302,name="Koga",trainer=247,again=703,z=11,bank=524},
  {map=303,name="Bruno",trainer=418,again=704,z=10,bank=525},
  {map=304,name="Karen",trainer=246,again=705,z=10,bank=526},
}

local function start(map,x,z,dir,change,sprite,starter)
  local p=goldenrod(sprite or 0,starter or 155)
  for badge=0,7 do Profile.giveBadge(p,badge) end
  p.flags["592"],p.flags["593"]=true,true
  p.map,p.x,p.z,p.dir=map,x,z,dir or "up"
  if change then change(p) end
  local r
  r=Run.new(cart,p,{onMessage=function(s,b,i,text)
    s.said[#s.said+1]=b.."/"..i
    if trace then print("",b.."/"..i,(text:gsub("%s+"," "))) end
    if s.during then s.during(b,i) end
  end})
  return r
end
local new=Run.new
function Run.new(c,p,opts)
  local onMessage=opts.onMessage
  opts.onMessage=function(s,...) s.said=s.said or {};return onMessage(s,...) end
  local r=new(c,p,opts)
  r.said=r.said or {}
  return r
end
local function heard(r)
  local list=table.concat(r.said," ")
  r.said={}
  return list
end
-- Continue, as the title starts it.
local function saved(r,name)
  local place=r.game.place
  r.game.place=function(game) game.place=nil;return game:place(true) end
  local same=r:continue()
  r.game.place=place
  check(same,"Continue keeps everything: "..name)
end
-- The doors, by what the player can see of them.
local function doors(r)
  local n=0
  for _,o in ipairs(r.w:objects(r.p.map)) do if o.sprite>=289 and o.sprite<=290 and not o.unseen then n=n+1 end end
  return n
end
-- The way on, and into the next place with it: scripted steps lead through walls.
local function shut(r) return not r:reaches(r.p.map+1,6,r.p.map==304 and 28 or 22) end
local function on(r)
  local door=r.p.map==LOBBY and {11,8} or {6,3}
  assert(r:walk(r.p.map,unpack(door)),"No way to the door")
  local map=r.p.map
  r:press("up")
  assert(r.p.map==map+1,"The door leads to map "..r.p.map)
end

-- 1. The lobby.
do
  local r=start(PLATEAU,912,201)
  r:press("up")
  check(r:at(LOBBY,11,25),"in from Indigo Plateau")
  eq(r.p.spawn,22,"the player wakes up here from now on")
  r:walk(LOBBY,9,15,"up")
  eq(heard(r),"522/1","the old man")
  r:walk(LOBBY,8,15,"up")
  eq(heard(r),"522/2","Abra")
  r:walk(LOBBY,15,24,"up")
  eq(heard(r),"522/0","the fighter")
  r.p.party[1].hp=1
  r:walk(LOBBY,6,21,"up")
  check(r.p.party[1].hp>1,"the nurse heals")
  heard(r)
  local stock
  r.menu=function(_,menu)
    stock=menu.stock or menu.items or menu.list
    r.game.menu=nil
  end
  local real=Mart.new
  local counter
  Mart.new=function(c,p,done,kind) counter=kind;return real(c,p,done,kind) end
  for _,at in ipairs({{16,21,"up"},{14,19,"right"},{16,17,"down"},{18,19,"left"}}) do
    if not counter and r:reaches(LOBBY,at[1],at[2]) then r:walk(LOBBY,at[1],at[2],at[3]) end
  end
  Mart.new=real
  eq(counter,13,"the shop has its own counter")
  heard(r)
  saved(r,"the lobby")
  -- The man before Will's door steps aside once spoken to.
  check(not r:reaches(301,6,22),"a man stands before the first room")
  r:walk(LOBBY,11,9,"up")
  eq(heard(r),"522/5","he wants a word first")
  local man=r.w:object(LOBBY,8)
  check(not (man.x==11 and man.z==8),"and steps aside")
  saved(r,"the open door")
  man=r.w:object(LOBBY,8)
  check(not (man.x==11 and man.z==8),"which Continue remembers")
  heard(r)
  r:go(LOBBY,11,9,"up")
  eq(heard(r),"522/5","but the next visit doesn't")
  -- Down to the Wi-Fi room and back.
  r:walk(WIFI,8,6)
  check(r.p.map==WIFI,"the stairs lead down to the Wi-Fi room")
  r:walk(LOBBY,11,20)
  check(r.p.map==LOBBY,"and up again")
  check(r:walk(PLATEAU,912,201),"and out")
end

-- 2. Each room: the way in, the door behind, the battle and the way on.
local function enter(r,room)
  check(r:at(room.map,6,16),"six steps into "..room.name.."'s room")
  check(r.sounds[DOOR] and shut(r),"the door falls shut")
  eq(heard(r),"","without a word")
  check(not r:reaches(LOBBY,11,8),"and there is no way back")
end
for _,again in ipairs({false,true}) do
  local r=start(LOBBY,11,9,"up",function(p) if again then p.vars[tostring(KANTO)]=8 end end)
  r:talk("up")
  heard(r)
  on(r)
  for i,room in ipairs(four) do
    enter(r,room)
    saved(r,room.name.."'s room")
    check(shut(r),"still shut after Continue")
    r.sounds={}
    r:walk(room.map,6,room.z+1,"up")
    local id=again and room.again or room.trainer
    check(r.battles[id]==1,room.name.." battles with team "..id)
    eq(heard(r),room.bank.."/0 "..room.bank.."/1","what "..room.name.." says")
    check(r.sounds[DOOR] and not shut(r),"the next door opens")
    saved(r,"after "..room.name)
    check(not shut(r),"and stays open")
    r:talk("up")
    eq(heard(r),room.bank.."/2",room.name.." has a last word")
    check(r.battles[id]==1,"and no second battle")
    r.sounds={}
    on(r)
  end
  check(r:at(LANCE,6,22) and r.sounds[DOOR],"the last door shuts behind the player")
  check(not r:reaches(304,6,3),"for good")
  saved(r,"Lance's room")
  check(r:at(LANCE,6,22),"Continue doesn't walk in a second time")
  local id=again and 701 or 244
  local scene={}
  r.during=function(b,i)
    if b==527 then
      scene[#scene+1]=i
      if i==5 then
        check(r.w:object(LANCE,2).x==6 and r.w:object(LANCE,2).z==8,"Mary comes running")
      elseif i==6 then
        local oak=r.w:object(LANCE,1)
        check(oak.x==6 and oak.z==9,"and Professor Oak behind her")
      end
    end
  end
  r:walk(LANCE,6,11)
  r:press("up")
  check(r.battles[id]==1,"Lance battles with team "..id)
  eq(table.concat(scene," "),"0 2 5 6 8 9 11","the words of a boy's victory")
  check(r.sounds[JOY],"with Mary's music")
  eq(heard(r):match("528.*"),"528/0","Lance speaks in the Hall of Fame")
  check(r.p.map==HALL and ceremony==(again and 2 or 1),"and the machine is where this piece ends")
  check(r:var(0x411A)==1 and r.p.flags["593"]~=true,"the first victory brings Oak to the harbour")
end

-- From all three columns before Lance, as a girl, with a partner and without.
for column=5,7 do
  for _,partner in ipairs({true,false}) do
    local r=start(LANCE,column,12,"up",nil,97)
    r.p.x,r.p.z=column,11
    if partner then r.game.follower={x=column,z=12,dir="up"} end
    r.during=function(b,i)
      if b==527 and i==1 then check(r.p.x==6 and r.p.z==8 and r.p.dir=="up","stands before Lance from column "..column) end
      if b==527 and i==9 then check(false,"wrong words for a girl") end
    end
    r:press("up")
    eq(heard(r):match("527/1 .*"),"527/1 527/3 527/5 527/7 527/8 527/10 527/11 528/1","the words of a girl's victory")
    check(r.p.map==HALL and not r.p.emote,"on to the Hall of Fame")
  end
end
do
  local r=start(LANCE,6,11,"up",function(p) p.flags[tostring(0x964)]=true end)
  r:press("up")
  check(r:var(0x411A)==0 and r.p.flags["593"],"a later victory leaves the harbour alone")
  eq(MapMusic.of(r.p,HALL),"silence","no map music comes back in the Hall of Fame")
end

-- 3. A loss, in every room: back to the lobby, and all over again.
local rooms={unpack(four)}
rooms[5]={map=LANCE,name="Lance",trainer=244}
for i,room in ipairs(rooms) do
  local r=start(LOBBY,11,9,"up")
  r:talk("up")
  r.lose[room.trainer]=true
  on(r)
  for j=1,i do
    local at=rooms[j]
    if j>1 then on(r) end
    if at.map==LANCE then r:walk(LANCE,6,11);r:press("up")
    else r:walk(at.map,6,at.z+1,"up") end
  end
  check(r.blackouts==1 and r:at(LOBBY,6,21),"a loss to "..room.name.." ends in the lobby")
  heard(r)
  check(r.p.party[1].hp>0,"with healthy Pokémon")
  for j=1,4 do check(not r.p.flags[tostring(521+7+j)],"the exits are shut again") end
  r.lose={}
  r:walk(LOBBY,11,9,"up")
  on(r)
  r:walk(301,6,11,"up")
  check(r.battles[245]==2,"Will wants another battle")
  check(not shut(r),"and lets the winner on")
end

-- 4. The rival trains here on Mondays and Wednesdays, once the story allows.
local team={[152]=490,[155]=491,[158]=489}
local function rival(starter,change)
  return start(LOBBY,11,16,"up",function(p)
    p.vars[tostring(0x40FC)]=2
    if change then change(p) end
  end,nil,starter)
end
for d=1,7 do
  weekday=d
  local r=rival(155)
  eq(r:var(REMATCH),(d==2 or d==4) and 1 or 0,"weekday "..d)
end
weekday=2
for starter,id in pairs(team) do
  for column=10,12 do
    local r=rival(starter)
    if column~=11 then r:walk(LOBBY,column,16) end
    r:press("up")
    check(not r.battles[id],"nobody calls yet")
    r:press("up")
    check(r.battles[id]==1,"starter "..starter.." meets team "..id.." in column "..column)
    eq(heard(r),"522/3 522/4","before and after")
    check(r:var(REMATCH)==0 and r:flag(DAILY) and not r:shown(5),"and that is it for today")
    saved(r,"after the rival")
    r:go(LOBBY,11,16)
    eq(r:var(REMATCH),0,"he doesn't come back the same day")
    day=day+1
    r:go(LOBBY,11,16)
    eq(r:var(REMATCH),1,"but on another day")
  end
end
do
  local r=rival(155)
  r.lose[491]=true
  r:press("up");r:press("up")
  check(r.blackouts==1 and r:at(LOBBY,6,21),"a loss to him ends at the nurse")
  check(not r:flag(DAILY) and r:var(REMATCH)==1 and not r:shown(5),"and he waits for another try")
  r=start(LOBBY,11,16,"up")
  eq(r:var(REMATCH),0,"before Mt. Moon he never comes")
end

-- 5. The teams, from the cartridge.
for id,levels in pairs({[245]="40 41 41 41 42",[247]="40 41 43 42 44",[418]="42 42 42 43 46",
    [246]="42 42 45 44 47",[244]="46 49 49 48 48 50",[702]="58 60 59 60 61 62",[701]="72 68 72 73 68 75"}) do
  local t=Trainer.load(cart,{},id)
  local list={}
  for i,mon in ipairs(t.party) do list[i]=mon.level end
  eq(table.concat(list," "),levels,"levels of team "..id)
  eq(t.battleMusic,(id==244 or id==701) and 1124 or 1118,"music against team "..id)
end
-- 6. How their battles begin. A field update at a time, without a picture.
do
  local Intro=require("src.core.game4.battle.LeagueIntro")
  local game={cart=cart,player={sprite=0}}
  local function begin(id) return Intro.new(game,Trainer.load(cart,{},id),function() end) end
  local function run(id)
    local intro=begin(id)
    local n,seen=0,{}
    repeat
      n=n+1
      local done=intro:update(1/30)
      if intro.shown and not seen.shown then seen.shown=n end
      if intro.versus.count==4 and not seen.versus then seen.versus=n end
      if intro.glow and not seen.lit then seen.lit=n;eq(intro.white,16,"the portraits light up behind white") end
      if n<200 and intro.shown and not intro.dark and intro.white==0 and not seen.rest then
        seen.rest=n
        eq(intro.ally.x..","..intro.ally.y.." "..intro.foe.x..","..intro.foe.y,"56,92 200,92","where the portraits stop")
      end
    until done or n>400
    check(intro.white==16 and intro.below==16 and not intro.named,"it ends in white on both screens")
    return n,seen
  end
  local n,seen=run(245)
  eq(n,116,"updates of the Elite Four's intro")
  check(seen.shown<seen.versus and seen.versus<seen.lit and seen.lit<seen.rest,"portraits, VS sign, colors")
  eq(run(244),n-23,"Lance's shakes for a shorter time")
  for _,id in ipairs({247,418,246,701,702,703,704,705,733}) do check(begin(id),"an intro for trainer "..id) end
  check(not begin(272) and not begin(491),"but none of this kind for the rival")
  -- A tick that comes late must not skip or repeat anything.
  local late,m=begin(245),0
  repeat m=m+1 until late:update(1/10)
  eq(m,39,"three updates at once")
end
os.date=date
T.finish()
