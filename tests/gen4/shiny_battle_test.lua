-- The red Gyarados at the Lake of Rage, with the real map, script and battle,
-- and who sparkles in battle:
--   HEARTGOLD_ROM=/path/to/your.nds luajit tests/gen4/shiny_battle_test.lua
local T=require("tests.harness").suite("HeartGold shiny Pokémon in battle")
local path=os.getenv("HEARTGOLD_ROM")
if not path then return T.finish() end
love=love or {graphics={},image={},filesystem={},timer={},audio={},sound={},math={random=math.random}}
local file=assert(io.open(path,"rb"))
local cart=require("src.import.gen4.Cart").open(file:read("*a"))
file:close()
-- The lake isn't open yet. Its map is let in for this test alone.
local Maps=require("src.core.game4.Maps")
Maps[88]=Maps.all[88]
local Battle=require("src.core.game4.battle.Battle")
local Game=require("src.core.Game4")
local Identity=require("src.core.game4.Identity")
local Portrait=require("src.core.game4.battle.Portrait")
local Roster=require("src.core.game4.battle.Roster")
local Run=require("tests.gen4.support.field_run")
local Shiny=require("src.core.game4.battle.Shiny")
local save=require("tests.gen4.support.route33_save")
local check,eq=T.check,T.eq
math.randomseed(130)

-- ---- the lake

local LAKE,GYARADOS=88,3
local ENGAGING,CAUGHT,HIDDEN,LANCE,SCALE=0xA4,0x16A,0x1E3,0x1E4,0xC9
local function lake(trainerId,box)
  local p=save(0,155)
  p.trainerId=trainerId
  p.party={{species=157,level=80,moves={53},isStarter=true}}
  for i=2,box and 6 or 1 do p.party[i]={species=161,level=5,moves={33}} end
  p.inventory["1"]=1
  p.flags[tostring(HIDDEN)]=false
  p.map,p.x,p.z,p.dir,p.travel=LAKE,525,72,"up","surf"
  return Run.new(cart,p)
end
-- Plays the battle with the keys a player has.
local function fight(r,how)
  local update,game=r.ev.update,r.game
  local met
  -- The Pokédex waits for its own frames.
  r.menu=function(_,menu) menu:keypressed("z");menu:update(0.5) end
  function r.ev.update(ev,dt)
    local battle=game.battle
    if not battle then return update(ev,dt) end
    met=met or {species=battle.foe.species,level=battle.foe.level,shiny=Shiny.of(r.p,battle.foe),
      message=battle.message,opening=battle.opening}
    for _=1,20000 do
      if game.battle~=battle or game.menu then return end
      if battle.phase=="choose" and battle.menu=="command" and how=="ball" then battle:useItem(1)
      else battle:keypressed("z") end
      if game.battle==battle then battle:update(0.1) end
    end
    error("The battle didn't end")
  end
  r:talk()
  r.ev.update=nil
  return met
end

for i,id in ipairs({0,1,23516,65535,40000,777}) do
  local r=lake(id,i%2==0)
  check(r:shown(GYARADOS),"the Gyarados is there")
  local met=fight(r,i==5 and "fight" or "ball")
  T.same(met,{species=130,level=30,shiny=true,opening=1246,message="A wild GYARADOS appeared!"},"Trainer "..id)
  check(not r:shown(GYARADOS) and r:flag(HIDDEN),"and gone afterwards")
  check(r:flag(CAUGHT)==(i~=5) and r:flag(SCALE) and not r:flag(LANCE) and not r:flag(ENGAGING),"flags")
  eq(r:count(478),1,"the Red Scale")
  if i==5 then eq(#r.p.party,1,"beaten, not caught")
  else
    local boxed=i%2==0
    local list=boxed and r.p.box or r.p.party
    local mon=list[#list]
    eq(mon.species,130,"caught")
    check(Shiny.of(r.p,mon) and mon.shiny==nil and mon.otId==nil,"still shiny, and nothing more is saved")
    local pid=mon.pid
    r:go(37,448,470)
    r.p.travel=nil
    check(r:continue(),"Continue")
    list=boxed and r.p.box or r.p.party
    mon=list[#list]
    check(mon.pid==pid and Shiny.of(r.p,mon) and Shiny.of(r.p,Roster.mon(cart,mon)),"shiny after Continue")
    -- Out of the Box or into it, with the keys of the PC.
    local PC=require("src.core.game4.field.PC")
    r.game.dualScreen=nil
    if boxed then
      table.remove(r.p.party)
      local pc=PC.new(r.game,function() end,1)
      require("tests.gen4.support.boxes").press(pc,"z","z")
      check(r.p.party[6]==mon and #r.p.box==0,"out of the Box")
    else
      local pc=PC.new(r.game,function() end,0)
      require("tests.gen4.support.boxes").press(pc,"right","z","z","z")
      check(r.p.box[1]==mon and #r.p.party==1,"into the Box")
    end
    check(mon.pid==pid and Shiny.of(r.p,mon),"and shiny there")
  end
end

-- ---- the fields that make a battle

local function player(...)
  local p=save(0,155)
  p.party={...}
  Roster.prepare(cart,p)
  return p
end
local otId=23516 -- of that save
local function shiny(species,gender)
  local pid
  repeat pid=Shiny.personality(otId) until not gender or Identity.gender(cart,species,pid)==gender
  return {species=species,level=50,pid=pid,moves={33},ivs={1,2,3,4,5,6}}
end
local function plain(species,level) return {species=species,level=level or 50,pid=0x12345678,moves={33},ivs={1,2,3,4,5,6}} end

do
  local p=player(plain(155))
  local b=Battle.new(cart,p,130,30,nil,nil)
  T.same({b.opening,b.message},{nil,"A wild GYARADOS appeared!"},"an ordinary battle has message 965")
  -- A script's battle that isn't shiny rolls like any other.
  local count=0
  for _=1,300 do if Shiny.of(p,Battle.new(cart,p,185,20,nil,{scripted=true,shiny=false}).foe) then count=count+1 end end
  check(count<=1,"no other scripted battle is shiny")
  b=Battle.trainer(cart,p,20,function() end)
  b.foe.pid=Shiny.personality(otId)
  check(not Shiny.of(p,b.foe),"nobody else's Pokémon are, whatever their personality")
  b=Battle.tutorial(cart,p,function() end)
  b.foe.pid,b.ally.pid=0,0
  check(not Shiny.of(b.player,b.foe) and not Shiny.of(b.player,b.ally),"nor in the friend's demonstration")
end

-- ---- what the field asks for

do
  local r=lake(otId)
  local Commands=require("src.core.game4.field.Commands")
  local StaticBattle=require("src.core.game4.field.StaticBattle")
  local s=require("src.core.game4.field.Script").new(r.game)
  local got={}
  r.game.startBattle=function(_,species,level,after,_,_,how)
    got[#got+1]={species,level,how or false}
    after("won")
  end
  for _,args in ipairs({{589,130,30,1},{589,185,20,0},{249,109,23}}) do
    local answer
    local thread=coroutine.wrap(function() Commands.run(s,args[1],0,args[2],args[3],args[4]) end)
    local kind,species,level,how=thread()
    eq(kind,"wild","a battle")
    StaticBattle.start(r.game,species,level,function(v) answer=v end,how)
    thread(answer)
    eq(s.outcome,1,"won")
  end
  T.same(got,{{130,30,{scripted=true,shiny=true}},{185,20,{scripted=true,shiny=false}},{109,23,false}},
    "WildBattle and RocketTrapBattle")
end

-- ---- the sparkle

local log
local function game(p)
  local g=Game.new()
  g.cart,g.player=cart,p
  g.dialogue=require("src.core.game4.Dialogue").new(cart)
  g.world=require("src.core.game4.World").new(cart,function(_,b) return b or 100 end)
  g.world:setPlayer(p)
  log={}
  g.audio={ambient=function() end,cryPlaying=function() end,effectPlaying=function() end,stopEffect=function() end,
    fanfare=function() end,play=function(_,id) log[#log+1]=id end,
    cry=function(_,id) log[#log+1]="cry "..id end,
    effect=function(_,id) if id==1808 then log[#log+1]="sparkle" end end}
  return g
end
-- Plays the opening. Returns when each message was complete, and the longest
-- time a sparkle was on screen.
local function opening(g)
  local b=g.battle
  local at,seen,clip={},{}
  for i=1,6000 do
    b:update(1/60)
    local a=b.anim
    if a and a.sparkle then clip=a.sparkle end
    if b.message and (not b.printer or b.printer.done) and not seen[b.message] and not b.transition and not a then
      seen[b.message]=true
      at[#at+1]=i
    end
    if b.phase=="choose" then return at,clip end
  end
  error("No command prompt")
end

for _,settings in ipairs({{1,0,0,0,0,0},{1,1,0,0,0,0}}) do
  local label=settings[2]==0 and "" or ", without battle pictures"
  local times={}
  for n,how in ipairs({{scripted=true,shiny=false},{scripted=true,shiny=true}}) do
    local p=player(plain(155))
    p.settings=settings
    local g=game(p)
    local seed=n
    math.randomseed(seed)
    g:startBattle(130,30,function() end,nil,nil,how)
    local at,clip=opening(g)
    times[n]=at
    T.same(log,n==1 and {"wild","cry 130","cry 155"} or {"wild","cry 130","sparkle","cry 155"},"wild"..label)
    if n==2 then
      -- The first message is late by the sparkle, which begins when the
      -- picture has come to rest.
      local rest=math.ceil(30*Portrait.timing(cart,130,false).duration)
      eq(clip.at,95+rest,"after the picture's movement"..label)
      check(clip.length>=50 and clip.length<=60 and #clip.record[16].parts>0,"with stars"..label)
      check(clip.user==g.battle.foe,"on the wild one"..label)
      local late=times[2][1]-times[1][1]
      check(late>60 and late<130,"the message waits: "..late.." frames"..label)
    end
  end
end

do
  -- Someone of one's own: out of a Ball, walking in, and after a switch.
  local p=player(shiny(155),plain(16),shiny(161))
  local g=game(p)
  g:startBattle(16,3)
  g.battle.foe.pid=0x12345678
  opening(g)
  T.same(log,{"wild","cry 16","cry 155","sparkle"},"out of the Ball")
  for _,case in ipairs({{2,{"cry 16"}},{3,{"cry 161","sparkle"}}}) do
    local b=g.battle
    log={}
    b.random=function() return 1 end
    b:switch(case[1])
    opening(g)
    local heard={}
    for _,v in ipairs(log) do if v~=16 then heard[#heard+1]=v end end
    T.same(heard,case[2],"switching to number "..case[1])
  end
  -- The partner on the field walks in instead, and a wild one that breaks out
  -- of a Ball sparkles again.
  g=game(player(shiny(155)))
  g.followerVisible=function() return true end
  g:startBattle(130,30,function() end,nil,nil,{scripted=true,shiny=true})
  opening(g)
  T.same(log,{"wild","cry 130","sparkle","cry 155","sparkle"},"walking in")
  log={}
  require("src.core.game4.battle.Animation").throw(g.battle,4,1)
  local clip=g.battle.anim.sparkle
  check(clip and clip.user==g.battle.foe and g.battle.anim.length==clip.at+clip.length,"breaking out of a Ball")
  g.battle.anim=nil
  require("src.core.game4.battle.Animation").throw(g.battle,4,4)
  check(not g.battle.anim.sparkle,"but not when caught")
  -- A trainer's never does, even with a personality that would.
  g=game(player(plain(155)))
  g:challenge("trainer",20,function() end)
  g.battle.foe.pid=Shiny.personality(otId)
  opening(g)
  local heard=table.concat(log," ")
  check(not heard:find("sparkle",1,true),"no trainer's: "..heard)
end

-- ---- Transform takes the colours along, and leaving gives them back

do
  local Rules=require("src.core.game4.battle.Rules")
  local p=player(plain(155),plain(16))
  local b=Battle.new(cart,p,130,30,nil,{shiny=true})
  local function transform(user,target)
    return Rules.attack(user,target,Rules.move(cart,144,user.pp),function() return 1 end,{cart=cart,battle=b})
  end
  check(not Shiny.of(p,b.ally) and Shiny.of(p,b.foe),"before")
  transform(b.ally,b.foe)
  check(b.ally.species==130 and Shiny.of(p,b.ally),"a copy of a shiny Pokémon is shiny")
  local mine=b.ally
  b:_leave(mine)
  check(mine.species==155 and not Shiny.of(p,mine),"and itself again")
end

-- ---- the first look in the Pokédex is at this one

do
  local p=player(plain(155))
  local g=game(p)
  local shown
  local Dex=require("src.core.game4.Dex")
  local entry=Dex.entry
  function Dex.entry(...) shown=select(5,...);return entry(...) end
  g:startBattle(130,30,nil,nil,nil,{scripted=true,shiny=true})
  local record={species=130,level=30,pid=g.battle.foe.pid}
  g.battle.register=function(_,after) after() end
  g:capture(record,true)
  Dex.entry=entry
  check(shown==record and g.menu.mon==record and Shiny.of(p,g.menu.mon),"registered with its own colours")
end
T.finish()
