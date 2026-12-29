-- Field services used by the US event programs. Script variables are
-- referenced by address in output parameters and resolved only for inputs.
local Inventory = require("src.core.game4.Inventory")
local Phone = require("src.core.game4.field.Phone")
local Roster = require("src.core.game4.battle.Roster")
local Trainer = require("src.core.game4.battle.Trainer")
local Movement = require("src.core.game4.field.Movement")
local Sound = require("src.core.game4.field.Sound")
local DSWorld = require("src.mods.DSWorld")
local TradeFilm = require("src.core.game4.field.TradeFilm")
local Door = require("src.core.game4.field.Door")
local Binary = require("src.import.gen5.Binary")
local Profile = require("src.core.game4.Profile")
local Gym = require("src.core.game4.AzaleaGym")
local Egg = require("src.core.game4.field.Egg")
local Heal = require("src.core.game4.field.Heal")
local Rope = require("src.core.game4.field.Rope")
local DayCare = require("src.core.game4.field.DayCare")
local Identity = require("src.core.game4.Identity")
local Checks = require("src.core.game4.field.Checks")
local Choices = require("src.core.game4.field.Choices")
local Loan = require("src.core.game4.field.Loan")
local Stage = require("src.core.game4.field.Stage")
local Travel = require("src.core.game4.field.Travel")
local StaticBattle = require("src.core.game4.field.StaticBattle")
local Index = require("src.core.game4.field.ops.Index")
local BallCapsules = require("src.core.game4.BallCapsules")
local Follower = require("src.core.game4.field.Follower")
local PartnerBall = require("src.core.game4.field.PartnerBall")
local Commands = {}
local dirs={[0]="up","down","left","right"}
local index={up=0,down=1,left=2,right=3}
local opposite={up="down",down="up",left="right",right="left"}
local standard={[0]=752,211,30,435}
local itemBank={[194]=222,[843]=223,[844]=224}
local pause=coroutine.yield

-- union_room_avatar.c rotates the four choices by trainer ID.
local choices={"0123","1670","2345","3056","4127","5270","6341","7456"}
local classes={60,6,24,57,48,14,32,49,3,10,36,25,85,35,18,33}
local sprites={3,5,11,31,50,51,62,70,6,7,13,14,35,37,42,63}
local function avatar(p,choice)
  local row=choices[p.trainerId%8+1]
  return tonumber(row:sub(choice+1,choice+1))+(p.sprite==97 and 9 or 1)
end

local function buffer(s,op,slot,id)
  local p, text = s.p, s.game.dialogue
  local raw = {plain=true,inks="raw"}
  local value
  if op==190 then value=p.name
  elseif op==191 then value=p.rivalName or ""
  elseif op==192 then value=p.friendName
  elseif op==193 or op==199 or op==845 then
    local mon=p.party[id+1]
    if mon then
      value=op==199 and mon.nickname or text:message(op==845 and 238 or 237,mon.species,nil,raw)
    end
  elseif itemBank[op] then value=text:message(itemBank[op],id,nil,raw)
  elseif op==195 then value=text:message(226,id,nil,raw)
  elseif op==196 then
    local move=Inventory.move(id)
    if move then value=text:message(750,move) end
  elseif op==198 then value=tostring(id)
  elseif op==201 then value=text:message(731,p.avatarClass or classes[avatar(p,0)])
  elseif op==202 then value=text:message(237,id)
  elseif op==626 then value=text:message(21,7+id)
  elseif op==849 then value=text:message(731,id)
  elseif op==851 then value=(s.buffers[slot+1] or ""):gsub("^%l",string.upper)
  end
  s.buffers[slot+1]=value
end

local function timeOfDay()
  local h = os.date("*t").hour
  return h<4 and 4 or h<10 and 0 or h<17 and 1 or h<20 and 2 or 3
end

-- field_bgm.c, sTrainerEncounterMusicParam, by trainer class. Youngsters,
-- Bug Catchers, Campers and Bird Keepers are among those with the default.
local cues={}
for cue,classes in pairs({
  [1107]={21,25,36,43,56,77,122},[1109]={31,63,68,78},[1110]={79,82},[1111]={47},
  [1112]={55,62,113,114,116,117,118},[1113]={3,5,8},[1114]={38,121},
  [1115]={9,11,14,20,24,34,42,46,52,64,65,115},
}) do
  for _,class in ipairs(classes) do cues[class]=cue end
end
local function encounterMusic(s,trainer)
  s.game.audio:play(cues[s.cart:member("a/0/5/5",trainer):byte(2)] or 1108)
end

-- TrainerApproach_Start. The trainer faces the player, thinks for a second
-- and walks up. Only the first of a pair makes the player turn around.
local function eyes(s,op,a,b)
  local seen=s.game.events.eyes
  if op==170 then return s:set(a,seen.kind) end
  local one=seen[s:get(a)+1]
  if op==171 then s:set(b,one and one.actor.trainer or 0)
  elseif op==168 then
    if not one then return end
    local face=index[one.dir]
    one.track=Movement.start(one.actor,{{face,1},{75,1,silent=true},{64,1},{60,7},
      one.distance>1 and {12+face,one.distance-1} or {60,1},{60,4}})
  else
    if one and one.track then
      local tracks={}
      for _,other in ipairs(seen) do
        tracks[#tracks+1],other.track=other.track,nil
        -- Who came up to the player stays there until the next visit.
        other.actor.movement=0
      end
      pause("move",tracks)
      s.p.dir=opposite[(seen.kind==1 and seen[1] or one).dir]
    end
    s:set(b,1)
  end
end

-- CameraShake_Update, a sine wave sampled on every other tick.
local function shake(world,x,y,repeats,period)
  local updates,time=math.ceil(period/2),0
  return {update=function(_,dt)
    time=time+dt*Movement.rate
    local n=math.floor(time+1e-6)
    if n>=updates*repeats then world.quake=nil;return true end
    local at=n%updates
    local f=at<updates-1 and math.sin(2*math.pi*(2*at+1)/period) or 0
    world.quake={x=x*f,y=y*f}
  end}
end

local function playFanfare(game,id)
  if game.audio.fanfare then game.audio:fanfare(id)
  else game:effect(id) end
end

local function waitFanfare(s)
  local audio=s.game.audio
  if not audio.fanfarePlaying or not audio:fanfarePlaying() then return end
  -- The reward message can be pending when the script starts its jingle.
  -- Show it immediately so the music and message run together.
  s:flush()
  if audio:fanfarePlaying() then pause("fanfare") end
end

local function member(s,slot)
  local mon=s.p.party[slot+1]
  return mon and not mon.egg and mon or nil
end

local function moveSlot(mon,id)
  for i,known in ipairs(mon and mon.moves or {}) do if known==id then return i end end
end

-- HeadbuttEffect_Update: the camera jumps half a tile towards the tree and
-- back, twice, two ticks each way.
local jolt={up={0,-8},down={0,8},left={-8,0},right={8,0}}
local function knock(world,dir)
  local time,x,y=0,unpack(jolt[dir])
  return {update=function(_,dt)
    time=time+dt*Movement.rate
    local n=math.floor(time+1e-6)
    if n>=24 then world.quake=nil;return true end
    world.quake=n<8 and n%4<2 and {x=x,y=y} or nil
  end}
end

-- Cut, Rock Smash and Headbutt, from facing the obstacle. The script owns the
-- prompt, the Badge check and the messages; this is only the effect.
local function fieldMove(s,op,a,b)
  local p=s.p
  if op==141 then
    local user=DSWorld.moveUser(s.game,s:get(b),function()
      for i,mon in ipairs(s.p.party) do
        if member(s,i-1) and moveSlot(mon,s:get(b)) then return mon end
      end
    end)
    local slot=6
    for i,mon in ipairs(s.p.party) do if mon==user then slot=i-1 end end
    s:set(a,slot)
  elseif op==560 then
    local kind=s:get(a)
    s.game:effect(kind>=4 and 2302 or (kind==1 or kind==2) and 1609 or 1610)
    if kind>=4 then pause("task",knock(s.game.world,p.dir)) end
    s:set(b,1)
  end
end

local function partyMove(s,op,a,b,c)
  local p=s.p
  if op==656 then
    local mon=member(s,s:get(a))
    s:set(b,mon~=nil and not moveSlot(mon,29) and s.cart:tutorBit(mon.species,51))
  elseif op==139 then
    local mon=member(s,s:get(a))
    local slot,id=s:get(b)+1,s:get(c)
    if not mon or slot>4 or slot>#mon.moves+1 then return end
    local pp=s.cart:member("a/0/1/1",id):byte(7)
    if slot>#mon.moves then mon.moves[slot]=id
    elseif not Roster.replace(s.cart,mon,slot,id) then return end
    mon.pp[tostring(id)]=pp
  elseif op==140 then s:set(a,moveSlot(member(s,s:get(c)),s:get(b))~=nil)
  elseif op==357 then
    local count=0
    for i,mon in ipairs(p.party) do
      if i-1~=s:get(b) and not mon.egg and (mon.hp or 0)>0 then count=count+1 end
    end
    s:set(a,count)
  elseif op==396 then
    local mon=member(s,s:get(b))
    s:set(a,mon and #mon.moves or 0)
  elseif op==399 then
    local mon=member(s,s:get(b))
    local id=mon and mon.moves[s:get(c)+1]
    s.buffers[a+1]=id and s.game.dialogue:message(750,id)
  end
end

-- Answers false for a command that has no effect.
function Commands.run(s,op,bank,...)
  local entry=Index.ops[op]
  if entry then
    s.bank=bank
    entry.run(s,...)
    return
  end
  local a,b,c,d,e=...
  local p,game=s.p,s.game
  local x,y=s:get(a),s:get(b)
  if op==44 or op==45 or op==46 or op==55 or op==59 then s:message(bank,x)
  elseif op==132 then s:message(bank,p.sprite==97 and b or a)
  elseif op==438 then s:set(b,standard[x])
  elseif op==440 then s:message(x,y)
  elseif op==748 then s:set(a,s:flush(true) and 0 or 1)
  elseif op==53 or op==54 or op==49 or op==50 or op==51 then s:flush()
  elseif op==3 then s:flush();pause("wait",a/Movement.rate);s:set(b,0)
  elseif (op==73 or op==74) and x==2133 and game.audio and game.audio.ambient then
    -- The Guide Gent explicitly starts and stops the seashore loop
    -- during scripted movement instead of triggering the local plate.
    game.audio:ambient(op==73 and x or nil,127,128)
  elseif op==73 then game:effect(x)
  elseif op==74 then
    if game.audio and game.audio.stopEffect then game.audio:stopEffect(x) end
  elseif op==75 or op==77 then
    -- Let the pending message print while the sound plays (e.g. Marill).
    -- Wait only for this sequence or cry, never for unrelated UI effects.
    local audio=game.audio
    local playing=audio and audio[op==75 and "effectPlaying" or "cryPlaying"]
    if playing and playing(audio,x) then
      s:flush()
      while playing(audio,x) do pause("wait",1/Movement.rate) end
    end
  elseif op==76 then Sound.cry(game,x,y)
  elseif op==78 then playFanfare(game,x)
  elseif op==79 then
    if s.newIcon then
      pause("reveal",s.newIcon)
      s.newIcon=nil
    else waitFanfare(s) end
  elseif op==80 or op==87 then game.audio:play(a)
  elseif op==81 then
    if game.audio.stopMusic then game.audio:stopMusic() end
  elseif op==82 then game.audio:play(p.map)
  elseif op==84 or op==85 then
    local target,frames=op==84 and a or 127,op==84 and b or a
    if game.audio.fadeMusic and game.audio:fadeMusic(target,frames,op==85) and frames>0 then
      pause("wait",frames/Movement.rate)
    end
  elseif op==100 or op==101 then
    -- What was said before is read first: the Copycat's doll isn't back until
    -- she has seen it.
    s:flush()
    local actor=s:actor(x)
    if actor then
      actor.hidden=op==101
      if actor.flag and actor.flag>0 then s:flag(actor.flag,actor.hidden) end
      if actor.item and actor.hidden then p.taken[p.map..":"..actor.id]=true end
    end
  elseif op==104 and s.object then s.object.dir=opposite[p.dir]
  elseif op==105 then s:set(a,p.x);s:set(b,p.z)
  elseif op==106 then
    local actor=s:actor(x) or p
    s:set(b,actor.x);s:set(c,actor.z)
  elseif op==109 or op==340 then
    local actor=s:actor(x)
    if actor then
      actor.movement=y
      -- Types 14 to 17 stand still and look one way.
      actor.dir=dirs[y-14] or actor.dir
    end
  elseif op==454 and s.object then
    -- A trainer met in battle, and the other one of a pair, stays as they are.
    for _,o in ipairs(game.world:objects(p.map)) do
      if o==s.object or o.trainer and o.trainer==s.object.trainer then
        o.movement=14+index[s.object.dir]
        o.dir=s.object.dir
      end
    end
  elseif op==339 then
    local actor=s:actor(x)
    if actor then actor.x,actor.z,actor.dir=y,s:get(d),dirs[s:get(e)] or actor.dir end
    if actor and actor.floor then actor.floor=s:get(c)*8 end
  elseif op==113 or op==114 then game.showMoney=op==113
  elseif op==125 then s:set(c,Inventory.add(p,x,y))
  elseif op==126 then s:set(c,Inventory.remove(p,x,y))
  elseif op==127 then s:set(c,Inventory.space(p,x)>=y)
  elseif op==128 then s:set(c,Inventory.count(p,x)>=y)
  elseif op==129 then s:set(b,x>=328 and x<=427)
  elseif op==130 then s:set(b,(Inventory.pocket(x) or 1)-1)
  elseif op==131 then
    p.starter=x
    if #p.party==0 then
      p.party[1]=require("src.core.game4.EventMons").starter(s.cart,p,x)
    end
    Roster.prepare(s.cart,p)
  elseif op==143 then
    s:flush()
    p.rivalName=pause("name","rival")
    s:set(a,0)
  elseif op==144 then s:set(a,p.sprite==97 and 0 or 97)
  elseif op==145 then
    if a==2 then p.radioCard=true else p.mapCard=true end
  elseif op==146 then p.contacts[tostring(x)]=true
  elseif op==147 then s:set(b,p.contacts[tostring(x)]==true)
  elseif op==148 then
    p.calls[tostring(a)]=1
    if b~=0 then Phone.soon(game) end
  elseif op==149 then p.calls[tostring(a)]=nil
  elseif op==157 then s:flush();pause("townMap")
  elseif op==158 then
    s:flush()
    pause("pc",a)
    Phone.checkBoxes(game)
  elseif op==167 then s:flush();pause("starter")
  elseif op>=168 and op<=171 then eyes(s,op,a,b)
  elseif op==174 then
    s:flush()
    game.shade={time=0,length=a*b/Movement.rate,out=c==0,white=d~=0}
  elseif op==175 then
    local shade=game.shade
    if shade and shade.time<shade.length then pause("wait",shade.length-shade.time) end
  elseif op==176 then
    s:flush()
    -- The script keeps running on the new map, with its own messages.
    p.map,p.x,p.z,p.y,p.dir=x,s:get(c),s:get(d),nil,dirs[s:get(e)]
    s.object=nil
    game:place()
  elseif op>=190 and op<=202 or op==626 or op>=843 then buffer(s,op,a,y)
  elseif op==206 then s:set(a,p.starter or 0)
  elseif op==212 then s:set(a,s.object.trainer)
  elseif op==213 then
    s:flush()
    s.won=pause("trainer",x,y>0 and y~=x and y or nil,c==1)=="won"
    -- The Dance Theater changes its cast while the battle is on.
    if s.won then game.events:resume() end
    if c==1 and not s.won then Roster.heal(s.cart,p) end
  elseif op==214 then
    s:flush()
    s.pending=Trainer.text(s.cart,x,y)
    if game.strict then assert(s.pending,"Missing trainer message "..x.."/"..y) end
  elseif op==215 and Trainer.isDouble(s.cart,s.object.trainer) then
    local first=not s.object.partner
    s:set(a,first and 3 or 7);s:set(b,first and 5 or 9);s:set(c,first and 6 or 10)
  elseif op==215 then s:set(a,0);s:set(b,2);s:set(c,0)
  elseif op==217 then s:set(a,Trainer.isDouble(s.cart,s.object.trainer))
  elseif op==222 then s:set(a,Roster.eligibleCount(p)>=2)
  elseif op==218 then encounterMusic(s,x)
  elseif op==219 or op==279 then
    -- Some scripts still put things back afterwards.
    s:flush()
    game:whiteOut()
  elseif op==220 then s:set(a,s.won==true)
  elseif op==221 or op==589 or op==683 then StaticBattle.command(s,op,a,b,c)
  elseif op==251 then s:flush();pause("tutorial")
  elseif op==280 then p.spawn=x
  elseif op==281 then s:set(a,p.sprite==97)
  elseif op==282 then Roster.heal(s.cart,p)
  elseif op==287 then
    for i=0,3 do s.buffers[i+1]=game.dialogue:message(730,classes[avatar(p,i)]) end
  elseif op==288 then s:set(b,classes[avatar(p,x)])
  elseif op==558 then s:set(b,sprites[avatar(p,x)])
  elseif op==289 then
    p.avatar=x
    for i,sprite in ipairs(sprites) do if sprite==x then p.avatarClass=classes[i] end end
  elseif op==291 then p.dex=true
  elseif op==293 then p.shoes=true
  elseif op==294 then s:set(b,Profile.hasBadge(p,x))
  elseif op==295 then Profile.giveBadge(p,x)
  elseif op>=307 and op<=311 then Door.command(s,op,a,b,c,d,e)
  elseif op==326 then Gym.reset(p)
  elseif op==327 then
    s:flush()
    local ride=Gym.ride(game,a)
    if ride then pause("task",ride) end
  elseif op==328 then s:flush();game:effect(Gym.flip(p,a))
  elseif op==332 then s:set(a,#p.party)
  elseif op==356 then
    local count=0
    for _,mon in ipairs(p.party) do if not mon.egg then count=count+1 end end
    s:set(a,count)
  elseif op==354 then
    local mon=member(s,x)
    -- The lift of Silph Co. runs with a Rotom. Until the room it leads to is
    -- open it stays as broken as without one.
    local still=p.map==445 and not require("src.core.game4.Maps")[403]
    s:set(b,mon and not still and mon.species or 0)
  elseif op==360 then p.money=math.max(0,p.money-x)
  elseif op==369 then s:flush();pause("hatch")
  elseif op==379 then s:set(a,timeOfDay())
  elseif op==382 then
    local mon=p.party[y+1]
    s:set(a,mon and (mon.friendship or s.cart:member("a/0/0/2",mon.species):byte(19)) or 0)
  elseif op==386 then s:set(a,index[p.dir])
  elseif op==446 then s:set(a,p.map)
  elseif op==470 then
    s.trade=Binary.reader(s.cart:member("a/1/1/2",x))
    s.tradeIndex=x
  elseif op==472 then s:set(a,s.trade.u32(76))
  elseif op==473 then
    local t,slot=s.trade,x+1
    local old=p.party[slot]
    assert(old and old.species==t.u32(76) and not old.egg,"Incorrect trade selection")
    s:flush()
    pause("task",TradeFilm.start(game,slot,Loan.record(s.cart,game.dialogue,s.tradeIndex,old.level)))
  elseif op==484 then s:set(a,os.date("*t").wday-1)
  elseif op==487 then
    -- The machine finishes before the nurse turns around and the separate
    -- HealParty command runs.
    s:flush()
    pause("task",Heal.new(game,x))
  elseif op==495 then s:set(a,7)
  elseif op==529 or op==727 then s:set(a,(Roster.first(p) or 1)-1)
  elseif op==561 then
    s:flush()
    pause("task",shake(game.world,x,y,s:get(c),s:get(d)))
  elseif op==574 then s:set(a,s.object and s.object.movement or 0)
  elseif op==582 then Rope.set(p,x,y,s:get(c))
  elseif op==599 then
    s:flush()
    pause("task",PartnerBall.hop(game))
  elseif op==600 then
    s:flush()
    pause("task",PartnerBall.recall(game))
    -- It stays in, whoever walks on, until 606 or another map.
    game.tucked=true
  elseif op==606 or op==607 then
    PartnerBall.stow(game)
    if op==606 and Follower.allowed(game,p.map) then game.release,game.comeOut,game.tucked=true,"down",nil end
  elseif op==609 or op==602 and a==1 then Movement.follow(p,nil)
  elseif op==605 and p.starter and not p.travel then
    local dx=a==3 and 1 or a==2 and -1 or 0
    local dz=a==1 and 1 or a==0 and -1 or 0
    game.follower,game.tucked={x=p.x+dx,z=p.z+dz,dir=dirs[b]},nil
  elseif op==608 and game.follower then PartnerBall.play(game,"release")
  elseif op==621 then
    -- PlaceStarterBallsInElmsLab runs whenever the room is loaded.
    game.world.starterBalls=p.flags["115"] and 0 or p.flags["153"] and 1 or #p.party>0 and 2 or 3
  elseif op==729 then s:set(a,p.starter~=nil)
  elseif op==749 or op==750 then
    -- Without d there is no way out but an answer.
    s.options,s.destination,s.menuBank={must=d==0 or nil,buttons=true},e,op==749 and 191 or bank
  elseif op==751 then
    local text,column=game.dialogue:message(s.menuBank,x,s.buffers)
    s.options[#s.options+1]={text=text,column=column,value=s:get(c),
      button=Choices.label(game,s.menuBank,x,s.buffers),
      hint=y~=255 and game.dialogue:message(s.menuBank,y,s.buffers)}
  elseif op==752 then
    -- The list opens by itself beside a question, which stays to be read.
    s.options.asked=s.pending~=nil
    game.asks=s.pending and not s.pending:find("[\r\f]$")
    s:flush()
    s:set(s.destination,pause("list",s.options))
    -- Someone may ask for as long as the player wants to know more.
    s.steps=0
  elseif op==141 or op==560 then fieldMove(s,op,a,b)
  elseif op==139 or op==140 or op==357 or op==396 or op==399 or op==656 then
    partyMove(s,op,a,b,c)
  elseif op==730 then s:set(a,1)
  elseif op==698 or op==733 then s:set(op==698 and c or b,0)
  elseif op==178 then
    s:flush()
    pause("task",Travel.board(game,s:get(a)))
  elseif op==184 then s:set(a,Travel.riding(p))
  elseif op==187 then s:set(a,Travel.state(p))
  elseif op==299 then s:set(a,p.flags["2401"]==true)
  elseif op==185 then Travel.set(game,a==1 and "bike" or nil)
  elseif op==827 then s:set(b,0)
  elseif op==753 then
    s:flush()
    local RockSmash=require("src.core.game4.field.RockSmash")
    local found,item,species,level=RockSmash.check(game,x~=0)
    s:set(b,found and 1 or 0)
    s:set(c,item or 0)
    if game.events then game.events.wild=species and {species,level} or nil end
  elseif op==590 then s:set(a,require("src.core.game4.TrainerCard").stars(p))
  elseif op==596 then s:set(a,Follower.large(game))
  elseif op==349 or op==566 then
    s:flush()
    s.selection=op==566 and BallCapsules.part(s) or pause("party")
  elseif op==551 then
    -- Its Summary choice is left out: the party screen has one of its own.
    s:flush()
    s.selection=BallCapsules.part(s)
  elseif op==351 then s:set(a,s.selection or 255)
  elseif op==552 then s:set(a,s.selection or 255);s:set(b,0)
  elseif op==312 or op==313 or op==358 or op==361 or op>=365 and op<=367 or op>=371 and op<=373
      or op==385 or op==387 or op==388 or op==690 or op==715 then DayCare.command(s,op,a,b,c,d)
  elseif op==111 or op==112 or op==503 or op==504 or op==506 or op==522 or op==541
      or op==669 or op==688 then Checks.command(s,op,a,b,c,d)
  elseif op==102 or op==103 or op==314 or op==317 or op==374 or op==375 or op==464 or op==523 then
    Stage.command(s,op,a,b,c,d,e)
  elseif op>=362 and op<=364 or op==426 or op==428 or op==781 then Loan.command(s,op,a,b,c)
  elseif op==754 then
    s:flush()
    local ok,Headbutt=pcall(require,"src.core.game4.field.Headbutt")
    local species,level
    if ok then species,level=Headbutt.encounter(game) end
    s:set(a,species~=nil)
    -- The battle starts once the script has ended.
    game.events.wild=species and {species,level}
  elseif op==829 then
    local f=game.follower
    s:set(a,f~=nil and math.abs(f.x-p.x)+math.abs(f.z-p.z)==1)
  elseif op==138 then Egg.give(s.cart,p,x,nil,y)
  elseif op==776 then Egg.give(s.cart,p,175,"togepi")
  elseif op==368 then s:set(a,p.money>=y)
  elseif op==838 then s:set(b,(x==1 and p.money or p.savings or 0)>=999999)
  elseif op==793 then
    local savings=p.savings or 0
    local limit=x==0 and math.min(p.money,999999-savings) or math.min(savings,999999-p.money)
    local amount=pause("bank",x,limit)
    local delta=x==0 and amount or -amount
    p.money,p.savings=p.money-delta,savings+delta
    s:set(b,amount==0)
  elseif op==795 or op==796 then game.showSavings=op==795
  elseif op==794 then s:set(a,(p.savings or 0)>=b)
  else return false
  end
end

return Commands
