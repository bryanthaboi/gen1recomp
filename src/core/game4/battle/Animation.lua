-- Timeline shared by battle input, the renderer and the native sound player.
-- The result of a command is rolled once. Displayed HP catches up on impact.
local Species = require("src.core.game4.Species")
local MoveList = require("src.core.game4.MoveList")
local Ailments = require("src.core.game4.battle.Ailments")
local Chatot = require("src.core.game4.Chatot")
local Portrait=require("src.core.game4.battle.Portrait")
local Forms=require("src.core.game4.Forms")
local Scripts=require("src.core.game4.battle.MoveScript")
local Particles=require("src.core.game4.battle.Particles")
local Rules=require("src.core.game4.battle.Rules")
local Ball=require("src.core.game4.battle.Ball")
local Gauge=require("src.core.game4.battle.Gauge")
local Shiny=require("src.core.game4.battle.Shiny")
local Show=require("src.core.game4.battle.anim.Show")
local BallCapsules=require("src.core.game4.BallCapsules")
local DSHooks=require("src.mods.DSHooks")
local Animation={}
local min,max,floor=math.min,math.max,math.floor
local function clip(kind,mon,length)
  return {kind=kind,mon=mon,frame=0,length=length,clouds={},sounds={}}
end
local function sound(a,at,id,kind,mon,pan,volume)
  a.sounds[#a.sounds+1]={at=at,id=id,kind=kind,mon=mon,pan=pan,volume=volume}
end

-- src/battle/battle_controller_opponent.c:2557
local THEIRS=117
function Animation.side(b,mon)
  local ours=b.isAlly and b:isAlly(mon) or mon==b.ally
  return ours and -THEIRS or THEIRS
end

local function moves(a,first)
  local e=a.sounds[first]
  if not e.pan then return end
  local list={{at=0,side=e.pan}}
  for i=first+1,#a.sounds do
    local v=a.sounds[i]
    if v.kind=="pan" and v.at>=e.at then list[#list+1]={at=v.at-e.at,side=v.pan}
    elseif not v.kind and v.id==e.id then break end
  end
  return list
end

function Animation.enabled(b)
  return not b.player.settings or b.player.settings[2]~=1
end

-- gBattleEncounterTerrains (asm/battle_controller_opponent_data.s).
local encounterEmitter = {
  [0]=9,[1]=23,[2]=5,[3]=19,[4]=13,[5]=17,[6]=15,[7]=7,[8]=21,[9]=11,
}

-- What it looks like: species, form and sex. The rules are ahead of the
-- screen, which still has the old looks of one that is about to transform.
function Animation.body(b,mon)
  local a,held=b.anim,b.held and b.held[mon]
  local body=a and a.bodies and a.frame<a.bodies.untilFrame and a.bodies[mon] or held and held.body or mon
  return body
end

-- How far up its picture has to go to stand on the ground.
function Animation.lift(b,mon,back)
  return Portrait.lift(b.cart,Animation.look(b,mon),back,Animation.body(b,mon).female)
end

function Animation.center(b,mon)
  local back=b.isAlly and b:isAlly(mon) or mon==b.ally
  local h=Animation.lift(b,mon,back)
  local info=Portrait.timing(b.cart,Animation.body(b,mon).species,back)
  -- gBattlerPokepicPositions (asm/battle_anim_data.s): singles (64,112)/(192,50),
  -- doubles allies (44,112)/(84,120) and enemies (212,50)/(172,42).
  if b.double then
    if back then
      local slot=b.allies and mon==b.allies[2] and 2 or 1
      return {x=slot==1 and 44 or 84,y=(slot==1 and 112 or 120)+h}
    end
    local slot=b.foes and mon==b.foes[2] and 2 or 1
    return {x=slot==1 and 212 or 172,y=(slot==1 and 50 or 42)+h-info.shadowHeight}
  end
  return {x=back and (b.allyX or 64) or 192,y=back and 112+h or 50+h-info.shadowHeight}
end

local function emit(b,a)
  local audio=b.audio
  if not audio then return end
  for i,e in ipairs(a.sounds) do
    if not e.played and e.at<=a.frame then
      e.played=true
      if e.kind=="cry" then
        -- Somebody else's Chatot, or a copy of one, was taught nothing.
        local id=e.id
        if e.mon.species==441 and Chatot.speaks(id) and not Chatot.own(b,e.mon) then id="plain" end
        audio:cry(Forms.voice(e.mon),id,e.volume or 127,e.pan)
      elseif e.kind=="stop" then audio:stopEffect(e.id)
      elseif e.kind~="pan" then audio:effect(e.id,nil,nil,moves(a,i)) end
    end
  end
end

local function start(b,a)
  b.anim=a
  -- The action script starts after its text printer has released the
  -- controller. This also keeps particles, sound, and button lock in step.
  if b.printer and (a.kind=="move" or a.kind=="send" or a.kind=="capture") then
    a.waitText=true
    a.frame=a.kind=="move" and -9 or -7
    b.timer=0
  else b.timer=max(b.timer or 0,a.length/30) end
  emit(b,a)
end

function Animation.advance(b,dt)
  local a=b.anim
  if not a then return end
  local nextFrame=a.frame+dt*30
  -- Task_PlayFaintAnimation waits for the pitched cry to finish before
  -- playing the sink sound. Stop on the cue even on a long update.
  for i=1,a.faints and #a.faints or 0 do
    local at=a.faints[i]
    if nextFrame>=at and a.frame<at then
      nextFrame=at
      break
    elseif a.frame==at and b.audio and b.audio.cryPlaying and b.audio:cryPlaying() then
      return
    end
  end
  a.frame=nextFrame
  -- The row of Balls goes as this one is thrown, or shortly before.
  if a.kind=="send" and b.gauges and a.frame>=(a.gaugeOff or 0) then Gauge.hide(b,b:isAlly(a.mon) and 1 or 2) end
  if a.kind=="send" and a.mon==b.ally and b.playerPose and a.frame>=0 and not b.playerPose.throw then
    b.playerPose.throw=b.time-a.frame/30
  end
  if a.hush and a.frame>=a.hush then b.message,a.hush="",nil end
  emit(b,a)
  if a.frame>=a.length-0.00001 then b.anim=nil end
end

local function playScript(b,a,script,delay,source,target)
  if not script then return end
  for _,v in ipairs(script.sounds) do
    sound(a,delay+v.at,v.id,v.kind,a.mon,v.pan and -math.abs(v.pan))
    a.length=max(a.length,delay+v.at+2)
  end
  for _,v in ipairs(script.emitters) do Particles.add(a,b.cart,v,delay,source,target) end
  a.length=max(a.length,delay+script.duration)
end

-- The pictures of a move or of an effect that belongs to none.
local function play(b,a,at,user,target,move,dealt,effect,dolls)
  local show=Show.new(b,user,target,move,dealt,effect,dolls)
  if not show then return end
  show.at=at
  -- The sparkle goes over the ordinary picture. The others replace it.
  if effect==11 then a.sparkle=show
  else
    a.shows=a.shows or {}
    a.shows[#a.shows+1]=show
  end
  for _,v in ipairs(show.sounds) do sound(a,at+v.at-1,v.id,v.kind,show.user,v.pan,v.param) end
  a.length=max(a.length,at+show.length)
  return show
end

-- The one on screen now, and what it shows.
function Animation.show(b)
  local a=b.anim
  for _,show in ipairs(a and a.shows or {}) do
    local frame=Show.frame(show,a.frame)
    if frame then return show,frame end
  end
end

-- Returns the tick when the last particle is gone.
-- battle_anim_ball.c uses different release and burst resource tables.
local skip={0,2,1,3,1,1,1,1,2,3,1,0,1,0,1,1,3,3,3,3,3,3,3,3}
local function burst(b,a,id,at,point,kind)
  if not Animation.enabled(b) then return at end
  if kind=="recall" then
    for i=0,1 do Particles.add(a,b.cart,{bank=2052,id=i,at=at},0,point,point) end
    return at
  end
  local ball=id>=492 and id-475 or id
  if not skip[ball] then ball=4 end
  local bank=(kind=="open" and 2000 or 2026)+ball
  local set=Particles.bank(b.cart,bank)
  local over=at
  for i=0,#set.emitters do
    if kind=="open" or (i==skip[ball])==(kind=="click") then
      Particles.add(a,b.cart,{bank=bank,id=i,at=at},0,point,point)
      local cloud=a.clouds[#a.clouds]
      over=max(over,cloud and cloud.untilFrame or at)
    end
  end
  return over
end

local function entry(b,a,at)
  local m=a.mon
  local info=Portrait.timing(b.cart,m.species,m==b.ally)
  a.entry=at
  sound(a,at+info.cryDelay*30,m.hp*5<=m.maxHp and "weak" or nil,"cry",m,Animation.side(b,m))
  a.length=max(a.length,at+math.ceil(30*max(info.duration,info.cryDelay+0.32)))
  -- A shiny Pokémon sparkles once it has stopped moving, also with battle
  -- pictures turned off, and the next message waits (Task_PokemonEncounter).
  if Shiny.of(b.player,m) then play(b,a,max(a.sealed or 0,at+math.ceil(30*info.duration)),m,m,nil,0,11) end
end

-- Effect 41 enters from x=-80, effect 42 exits in the opposite direction.
-- BattleAnimUtil_UpdateLinearMotion advances in 20.12 fixed point. With
-- the 20-tick follower script this lands on x=63, one pixel left of a Ball.
function Animation.slideX(a,frame)
  local tick=min(a.ticks,max(0,floor(frame-a.open+1e-6)))
  return a.from+floor(a.step*tick/4096)
end

local function follow(b,a,entering)
  local script=Scripts.read(b.cart,entering and 41 or 42,false,true)
  local motion=script.motions[1]
  a.ticks=motion[3]
  local pointing=entering and b.playerPose
  a.open=pointing and 3 or 0
  a.from=entering and -80 or (b.allyX or 64)
  a.step=floor(((entering and 64 or -80)-a.from)*4096/a.ticks+.5)
  a.length=a.open+a.ticks
  playScript(b,a,script,a.open)
  if entering then
    b.allyX=Animation.slideX(a,a.length)
    entry(b,a,a.length+(pointing and 4 or 3))
    a.hpAt=max(a.entry+24,a.length+5)
    a.length=a.hpAt+19
  end
  start(b,a)
end

function Animation.open(b)
  -- Task_PlayEncounterAnimation starts after the field wipe, bank load
  -- and black hold. The two orthographic emitters use consecutive IDs
  -- from gBattleEncounterTerrains. The second pass outlasts the slide.
  local a=clip("entrance",b.foe,115)
  a.slideAt,a.hpAt=62,99
  local terrain=b.terrain~=nil and encounterEmitter[b.terrain]
    or (b.tile==2 and 5 or b.tile==8 and 17 or 9)
  if b.cart and b.cart.archive then
    for pass=0,1 do
      local bank=terrain+pass
      local set=Particles.bank(b.cart,bank)
      -- SPL_Create pushes to the front of the active list. Draw the
      -- distant blades before the lighter foreground in each pass.
      for i=#set.emitters,0,-1 do
        Particles.add(a,b.cart,{bank=bank,id=i,at=38+pass*19,field=true},0)
      end
    end
    sound(a,38,2127)
    sound(a,60,2128)
  end
  if not b.trainer then entry(b,a,95) end
  start(b,a)
end

-- how: dragged is for one that Roar or Whirlwind brings out, late for the
-- second of two that one trainer throws together. It leaves its Ball later.
function Animation.send(b,mon,how)
  if not b.animated then
    if b.audio and b.audio.cry then
      b.audio:cry(Forms.voice(mon),mon.species==441 and not Chatot.own(b,mon) and "plain" or nil,127,Animation.side(b,mon))
    end
    return
  end
  local a=clip("send",mon,30)
  local back=b.isAlly and b:isAlly(mon) or mon==b.ally
  if back and b.onFoot and b:onFoot(mon) then return follow(b,a,true) end
  if back and not b.double then b.allyX=64 end
  local list=b.double and (back and b.allies or b.foes)
  local slot=list and (mon==list[2] and 2 or 1)
  local record=back and b.player.party[b.double and b.activeSlots[slot] or b.active]
  a.ball=record and record.ball or 4
  -- The first Ball leaves the trainer's hand, or lies behind the opponent as
  -- they walk off. Later ones come in without a trainer.
  local pose=back and b.playerPose
  local lead=pose or not back and b.trainer and not b.leadSent
  if not back then b.leadSent=true end
  Ball.start(a,pose,b.time)
  a.toX,a.toY=Ball.target(back,slot)
  a.behind=lead and true or nil
  a.open=a.thrown+(back and Ball.allyOpen or Ball.foeOpen)
  sound(a,a.open,1798,nil,nil,Animation.side(b,mon))
  local x,y=Ball.light(back,slot)
  if not BallCapsules.open(b,a,record,mon,a.open,back,slot) then
    burst(b,a,a.ball,a.open+1,{x=x,y=y},"open")
  end
  local late=how=="late"
  if late then a.open=a.open+12 end
  entry(b,a,a.open+8)
  a.gone=a.thrown+(back and Ball.allyGone or Ball.foeGone)
  -- WaitTime in subscripts 0, 9 and 231. The box does not wait for the cry.
  a.hpAt=(lead and (back and 50 or 57) or 37)+(late and 4 or 0)
  a.length=max(a.length,a.hpAt+6)
  start(b,a)
  -- An opponent's next one is announced under a row of Balls: it comes first,
  -- and fades before the Ball opens (subscripts 9, 10 and 231).
  if a.waitText and not (back or lead or how) and b.trainer then
    Gauge.show(b,2,0,slot or 2)
    b.printer.elapsed=b.printer.elapsed-10
    a.frame,a.gaugeOff=-25,-18
  end
end

function Animation.recall(b,mon)
  if not b.animated then return end
  mon=mon or b.ally
  local a=clip("recall",mon,45)
  local back=b.isAlly and b:isAlly(mon) or mon==b.ally
  local slot=b.double and (mon==b.allies[2] or mon==b.foes[2]) and 2 or 1
  if not back then
    sound(a,0,1798,nil,nil,Animation.side(b,mon))
    a.ball,a.closed,a.hpOut=4,33,37
    a.toX,a.toY=Ball.target(false,b.double and slot or nil)
    burst(b,a,a.ball,7,{x=a.toX,y=a.toY},"recall")
    start(b,a)
  elseif b.onFoot and b:onFoot(mon) then
    follow(b,a,false)
  else
    sound(a,0,1798,nil,nil,Animation.side(b,mon))
    local record=b.recordAt and b:recordAt(1,slot) or b.player.party[b.active]
    a.ball=record and record.ball or 4
    a.closed,a.hpOut=33,37
    if b.double then
      a.toX,a.toY=Ball.target(true,slot)
      a.toY=a.toY+8
    else a.toX,a.toY=64,152 end
    burst(b,a,a.ball,7,{x=a.toX,y=a.toY},"recall")
    start(b,a)
  end
  -- Keep the outgoing partner offscreen until its message completes.
  a.length=max(a.length,math.ceil(b.timer*30))
end

-- One that makes way by itself: after U-turn with the end of that move's
-- pictures, then its box slides out. Returns false if nothing is seen.
function Animation.vanish(b,mon,move,target)
  if not b.animated then return false end
  local a=clip("recall",mon,0)
  if move and Animation.enabled(b) then
    b.look={variant=1}
    play(b,a,0,mon,target,move,0,nil,{})
    b.look=nil
  end
  a.hpOut=a.length
  a.length=a.length+7
  start(b,a)
  return true
end

-- The HP bar on its way from before to hp.
local function drain(b,a,mon,before,hp,at)
  -- BattleHpBar_CalculatePixelsChangeFrame keeps eight fractional bits
  -- for a small HP total and scrolls the number separately from the bar.
  local step=mon.maxHp<48 and floor(mon.maxHp*256/48) or 256
  local frames=math.ceil(math.abs(before-hp)*256/step)
  local bar={before=before,after=hp,at=at,frames=frames,step=step/256,earlier=a.bars[mon]}
  a.bars[mon]=bar
  a.length=max(a.length,at+frames)
  return bar
end

local function sink(b,a,mon,bar)
  a.faints=a.faints or {}
  bar.faint=a.length
  a.faints[#a.faints+1]=bar.faint
  local back=b.isAlly and b:isAlly(mon) or mon==b.ally
  bar.shadow=back and 0 or max(0,Portrait.timing(b.cart,mon.species,false).shadowHeight)
  bar.height=80-Animation.lift(b,mon,back)
  bar.sink=bar.faint+2+math.ceil(bar.shadow/8)
  sound(a,bar.faint,"faint","cry",mon,Animation.side(b,mon))
  sound(a,bar.faint+1,1795,nil,nil,Animation.side(b,mon))
  a.length=bar.sink+math.ceil(bar.height/8)+1
end

-- last: the HP it stops at, if more hits follow.
local function change(b,a,mon,before,at,last)
  local hp=last or mon.hp
  if before==hp then return end
  local bar=drain(b,a,mon,before,hp,at)
  if hp==0 then sink(b,a,mon,bar) end
end

-- While an attack is told, battle.held has what is on screen (see Pages.lua).
local function shown(b,mon) return b.held and b.held[mon] end

function Animation.hp(b,mon)
  local a=b.anim
  local bar=a and a.bars and a.bars[mon]
  if not bar then
    local held=shown(b,mon)
    return held and held.hp or mon.hp
  end
  while bar.earlier and a.frame<bar.at do bar=bar.earlier end
  local amount=max(0,floor(a.frame-bar.at+1e-6))*bar.step
  if bar.before>bar.after then
    local hp=max(bar.after,bar.before-amount)
    return math.ceil(hp),hp
  end
  local hp=min(bar.after,bar.before+amount)
  return floor(hp),hp
end

-- Where Fly, Dig and the like have taken a Pokémon.
function Animation.away(mon)
  local rolling=mon.volatile and mon.volatile.rolling
  return rolling and rolling.away
end

-- Whether it is out of sight. That changes when the pictures of a move are
-- over, or with the whole action if there are none (Task_ToggleVanish).
-- mon.volatile.unseen is how the screen has it so far.
function Animation.hidden(b,mon)
  local a=b.anim
  if a and a.unseen and a.frame<a.turned then return a.unseen[mon] end
  if shown(b,mon) then return mon.volatile and mon.volatile.unseen end
  return Animation.away(mon)
end

local function everyone(b)
  return b.double and {b.allies[1],b.allies[2],b.foes[1],b.foes[2]} or {b.ally,b.foe}
end

-- An action begins: who is out of sight now.
local function conceal(b,a)
  a.unseen={}
  for _,mon in pairs(everyone(b)) do a.unseen[mon]=mon.volatile and mon.volatile.unseen end
end

function Animation.settle(b)
  for _,mon in pairs(everyone(b)) do if mon.volatile then mon.volatile.unseen=Animation.away(mon) end end
end

-- The pictures are over, and so is that.
local function turn(b,a)
  if a.turned then return end
  a.turned=a.length
  Animation.settle(b)
end

-- Whether it is gone from the screen, and its HP bar with it.
function Animation.fallen(b,mon)
  if mon.hp>0 or shown(b,mon) and not mon.fainted then return false end
  local bar=b.anim and b.anim.bars and b.anim.bars[mon]
  return not (bar and bar.faint)
end

-- The condition beside the HP bar. A new one appears once its message is out.
function Animation.status(b,mon)
  local held=shown(b,mon)
  if not held then return Ailments.shown(mon) end
  if b.printer and not b.printer.done then return held.was end
  return held.status
end

-- What is seen of it (see Forms.look), and how coarse the picture is: one that
-- changes dissolves into blocks, a size every other tick, and comes together
-- again as the other.
local dissolve=18
function Animation.look(b,mon)
  local now=Portrait.of(Animation.body(b,mon))
  local morph=b.anim and b.anim.morph
  if not morph or morph.mon~=mon then return now,0 end
  local t=floor(b.anim.frame-morph.at+1e-6)
  if t<dissolve then return morph.from,max(0,min(8,floor((t+1)/2))) end
  return now,max(0,8-floor((t-dissolve+1)/2))
end

-- Whether a substitute stands in front.
function Animation.doll(b,mon)
  local a=b.anim
  local at=a and a.dolls and a.dolls[mon]
  if at then return (a.frame<at.untilFrame)==at.shown end
  local held=shown(b,mon)
  if held then return held.doll end
  return mon.volatile~=nil and mon.volatile.substitute~=nil
end

-- The pictures of a move. dolls says who stands behind a substitute. If the
-- user does, it comes out for its move and goes back.
local function strike(b,a,at,user,target,move,dealt,dolls,behind,outcome)
  local out,back={},{}
  for mon,doll in pairs(dolls) do out[mon],back[mon]=doll,doll end
  out[user],back[user]=false,true
  if behind then
    play(b,a,at,user,user,nil,0,15,back)
    play(b,a,a.length,user,user,nil,0,16,out)
    at=a.length
  end
  -- Making a substitute has a script of its own instead of the move's.
  local show=outcome==348 and play(b,a,at,user,user,nil,0,25,out) or play(b,a,at,user,target,move,dealt,nil,out)
  if behind then
    play(b,a,a.length,user,user,nil,0,15,out)
    play(b,a,a.length,user,user,nil,0,16,back)
  end
  return at+(show and show.hit or 10)
end

-- The hit itself: six visibility toggles after the pictures. Returns when the
-- HP begins to drain.
local function flicker(b,a,at,factor,mon)
  a.flickers=a.flickers or {}
  a.flicker=at
  a.flickers[#a.flickers+1]=at
  sound(a,at,factor>1 and 1788 or factor<1 and 1789 or 1790,nil,nil,Animation.side(b,mon))
  a.length=max(a.length,at+16)
  return at+16
end

-- The substitute breaks and its owner is back.
local function unveil(b,a,mon)
  play(b,a,a.length,mon,mon,nil,0,26,{[mon]=true})
  a.dolls[mon]={shown=true,untilFrame=a.length}
  play(b,a,a.length,mon,mon,nil,0,16,{[mon]=false})
end

-- One part of an attack, between two messages. p has
--   user, target, move, outcome and look   the attack
--   pictures   whether the move is seen before each hit, or once without any
--   blows      the hits: {hp= left,dealt=,shielded= by a substitute,again= not
--              the first}
--   bars       who else gains or loses HP: {mon=,hp=}
--   fades      the target's substitute breaks
--   effect     {number,mon,from}: a sleeping, burning, stronger Pokemon, and
--              who does it if that is another one
--   item       the same for a held item, which is seen before the HP moves
--   also       and another one after it
--   opening    it goes with the message that is being printed
-- Returns false if there is nothing to see. Nobody sinks here (see fall).
function Animation.part(b,p)
  if not b.animated then return false end
  local a=clip("move",p.user,0)
  a.bars,a.dolls,a.target={},{},p.target
  local held,enabled=b.held or {},Animation.enabled(b)
  local dolls={}
  for mon,now in pairs(held) do dolls[mon]=now.doll or false end
  local function own(mon) return {[mon]=dolls[mon] or false} end
  conceal(b,a)
  local function pictures(at,dealt,shielded)
    a.length=max(a.length,at+13)
    if not enabled then return turn(b,a) end
    a.move=p.move.id or 165
    if shielded then dolls[p.target]=true end
    b.look=p.look
    local hit=strike(b,a,at,p.user,p.target,p.move,dealt,dolls,dolls[p.user] and p.outcome~=348,p.outcome)
    a.hit=a.hit or hit
    b.look=nil
    turn(b,a)
    if p.outcome==348 then
      a.dolls[p.user]={shown=false,untilFrame=a.length}
      dolls[p.user]=true
      if held[p.user] then held[p.user].doll=true end
    end
  end
  local function bar(mon,goal)
    local now=held[mon]
    if not now or now.hp==goal then return end
    drain(b,a,mon,now.hp,goal,a.length)
    now.hp=goal
  end
  local first=p.opening and 3 or 0
  if p.pictures and #p.blows==0 then pictures(first,0) end
  for i,blow in ipairs(p.blows) do
    -- The window is empty from the second hit on.
    if blow.again then a.hush=a.hush or a.length end
    if p.pictures then pictures(i==1 and first or a.length,blow.dealt,blow.shielded) end
    flicker(b,a,a.length+(p.pictures and 6 or 0),blow.shielded and 1 or Rules.multiplier(p.move.type,p.target),p.target)
    if not blow.shielded then bar(p.target,blow.hp) end
  end
  local struck=p.pictures or #p.blows>0
  local function effect(row)
    if row and enabled and row[2].hp>0 then
      play(b,a,a.length,row[3] or row[2],row[2],nil,0,row[1],own(row[2]))
    end
  end
  effect(p.item)
  effect(p.also)
  for _,row in ipairs(p.bars) do bar(row.mon,row.hp) end
  if p.fades then
    if enabled then unveil(b,a,p.target) end
    if held[p.target] then held[p.target].doll=false end
  end
  effect(p.effect)
  if a.length==0 then return false end
  if struck then a.length=a.length+11 end
  a.turned=a.turned or a.length
  b.timer=0
  start(b,a)
  return true
end

-- Time for something that is drawn without a timeline of its own.
function Animation.pause(b,kind,length)
  b.timer=0
  start(b,clip(kind,nil,length))
end

-- Pictures that come before their message: the weather, by number, or a move.
-- Returns false if there is nothing to see.
function Animation.ahead(b,mon,number,move)
  if not b.animated or not Animation.enabled(b) then return false end
  local a=clip("move",mon,0)
  a.bars,a.dolls={},{}
  play(b,a,0,mon,mon,move,0,number)
  if a.length==0 then return false end
  b.timer=0
  start(b,a)
  return true
end

-- Another shape (subscript 262), which was `from` until now. The substitute
-- steps aside and stays away for the message. `returning` is for its way back.
function Animation.morph(b,mon,from,returning)
  local doll=mon.volatile.substitute~=nil
  if not b.animated or returning and not doll then return false end
  local a=clip("move",mon,0)
  a.bars,a.dolls={},{}
  b.held=b.held or {}
  local function swap(out,back)
    play(b,a,a.length,mon,mon,nil,0,15,{[mon]=out})
    play(b,a,a.length,mon,mon,nil,0,16,{[mon]=back})
  end
  if returning then
    b.held[mon]=nil
    swap(false,true)
  else
    local now=mon.volatile.shape
    mon.volatile.shape=floor(from/Species.FORM)
    if doll then
      swap(true,false)
      b.held[mon]={hp=mon.hp,status=Ailments.shown(mon),doll=false}
    end
    mon.volatile.shape=now
    a.morph={mon=mon,from=from,at=a.length}
    sound(a,a.length,1980,nil,nil,Animation.side(b,mon))
    sound(a,a.length+dissolve,1984,nil,nil,Animation.side(b,mon))
    a.length=a.length+2*dissolve
  end
  b.timer=0
  start(b,a)
  return true
end

-- Someone sinks. Returns false if it isn't on screen any more.
function Animation.fall(b,mon)
  local held=shown(b,mon)
  if not b.animated or not held or mon.hp>0 then return false end
  b.held[mon]=nil
  local a=clip("move",mon,0)
  a.bars,a.dolls={},{}
  sink(b,a,mon,drain(b,a,mon,0,0,0))
  b.timer=0
  start(b,a)
  return true
end

-- All of it at once: the end of a turn, a Pokémon that can't move, and
-- attacks that are not told in parts.
-- battle.hits: the damage of each hit, if there were several.
function Animation.action(b,user,target,move,outcome,old,oldTarget)
  if not b.animated then
    b.look,b.hits=nil,nil
    if target and target.hp<oldTarget and b.audio then b.audio:effect("hit") end
    return
  end
  local a=clip("move",user,16)
  a.bars,a.target={},target
  local enabled=Animation.enabled(b)
  local hit=6
  local shielded=target and target~=user and target.volatile and target.volatile.shielded
  a.dolls={}
  conceal(b,a)
  local function pictures(at,dealt)
    local hit=strike(b,a,at,user,target,move,dealt,shielded and {[target]=true} or {},
      user.volatile and user.volatile.substitute and outcome~=348,outcome)
    turn(b,a)
    return hit
  end
  if enabled and move and outcome~=false and not Show.fails(move,outcome) then
    a.move=move.id or 165
    hit=pictures(3,target and oldTarget-target.hp or 0)
    if outcome==348 then a.dolls[user]={shown=false,untilFrame=a.length} end
  elseif enabled and not move then
    local effect=Show.alone[outcome]
    if effect==33 then effect=Show.wraps[MoveList.base(user.volatile.wrapMove)] or effect
    elseif not effect and outcome~=285 and old>user.hp then
      effect=(user.status=="poison" or user.status=="toxic") and 2 or user.status=="burn" and 3 or nil
    end
    -- Leech Seed draws from its victim to the one who planted it.
    if effect==32 then play(b,a,0,target or user,user,nil,0,effect)
    elseif effect then play(b,a,0,user,user,nil,0,effect) end
  end
  a.hit=hit
  if target and target.hp<oldTarget and move then
    local factor=Rules.multiplier(move.type,target)
    -- The script's impact and the ensuing damage controller are separate.
    -- Six visibility toggles follow the animation, then the HP drains. Each
    -- hit of several has all of it, the pictures too.
    local before,hits=oldTarget,b.hits or {}
    for i=1,max(1,#hits) do
      local last=i<#hits and max(target.hp,before-hits[i]) or target.hp
      if i>1 and a.move then pictures(a.length,hits[i]) end
      change(b,a,target,before,flicker(b,a,a.length+6,factor,target),last)
      before=last
    end
  elseif target then change(b,a,target,oldTarget,a.shows and a.length or hit) end
  if a.move and shielded then
    flicker(b,a,a.length+6,1,target)
    if not target.volatile.substitute then unveil(b,a,target) end
  end
  -- What the move brought about comes after the damage.
  local after=a.move and Show.after[outcome]
  if after then
    a.stat=b.look and b.look.about or (after==12 or MoveList.base(a.move)==156) and user or target
    if a.stat and a.stat.hp>0 then play(b,a,a.length,a.stat,a.stat,nil,0,after) end
  end
  -- What the user loses or gains itself comes after the target's HP.
  local bar=target and a.bars[target]
  if outcome==797 and old>user.hp then
    a.target=user
    hit=flicker(b,a,a.length+6,1,user)
    change(b,a,user,old,hit)
  else change(b,a,user,old,bar and a.shows and bar.at+bar.frames or a.shows and a.length or hit+3) end
  if b.printer then a.length=a.length+11 end
  turn(b,a)
  b.look,b.hits=nil,nil
  start(b,a)
end

function Animation.throw(b,id,shakes)
  if not b.animated then return end
  local a=clip("capture",b.foe,0)
  a.ball=id
  sound(a,0,1802)
  -- It flies for 19 ticks, opens, and takes the Pokémon in 24 ticks later.
  a.land,a.opened,a.absorb=19,39,43
  sound(a,a.land,1800,nil,nil,THEIRS)
  sound(a,a.absorb,1797)
  Ball.capture(a,burst(b,a,id,41,{x=192,y=56}),b.time)
  -- Drop, five bounce contacts, up to three shakes and a separate click.
  for i,frame in ipairs({1,8,14,18,20}) do sound(a,a.bounce+frame,1510+max(0,i-2),nil,nil,THEIRS) end
  for i=1,min(shakes,3) do sound(a,a.shake+34*(i-1)+4,1533,nil,nil,THEIRS) end
  a.shakes=shakes
  a.result=a.bounce+24+34*min(shakes,3)+(shakes==4 and 12 or 0)
  sound(a,a.result,shakes==4 and 1801 or 1798,nil,nil,THEIRS)
  a.length=a.result+14
  if shakes==4 then
    burst(b,a,id,a.result+3,Ball.rest,"click")
  else
    local x,y=Ball.light(false)
    burst(b,a,id,a.result+1,{x=x,y=y},"open")
    entry(b,a,a.result+8)
  end
  start(b,a)
end

function Animation.experience(b,previous)
  if not b.animated or b.ally.experience==previous.experience then return end
  local a=clip("exp",b.ally,0)
  -- STATE_GET_EXP_WAIT_MESSAGE_DELAY holds for seven ticks after printing.
  a.waitText,a.frame,a.gauges=true,-7,{}
  local from=previous.experience
  for level=previous.level,min(99,b.ally.level) do
    if from>=b.ally.experience then break end
    local base=previous.growth.u32(4*level)
    local limit=previous.growth.u32(4*(level+1))
    local goal=min(b.ally.experience,limit)
    local span=limit-base
    local mon=previous
    if level==b.ally.level then mon=b.ally
    elseif level>previous.level then
      -- A single reward can pass through several levels.
      local record=b.player.party[b.active]
      mon=Rules.mon(b.cart,previous.species,level,nil,{},record.ivs or record.iv)
      mon.hp=previous.hp+mon.maxHp-previous.maxHp
      mon.nickname,mon.gender,mon.status=previous.nickname,previous.gender,previous.status
    end
    -- BattleHpBar_StepGauge uses 8 fractional bits for small totals,
    -- otherwise an integer EXP step per pixel of the 96-pixel track.
    local pixels=floor((goal-base)*96/span)-floor((from-base)*96/span)
    local step=span<96 and floor(span*256/96)/256 or max(1,floor((goal-from)/max(1,pixels)))
    local at=a.length
    a.gauges[#a.gauges+1]={mon=mon,at=at,from=from,goal=goal,step=step}
    local finish=at+max(8,math.ceil((goal-from)/step))
    sound(a,at,1803)
    sound(a,finish,1803,"stop")
    if goal==limit then sound(a,finish,1804) end
    a.length=finish+2
    from=goal
  end
  start(b,a)
end

function Animation.expStatus(b)
  local a=b.anim
  if b.pendingExp then return b.pendingExp,b.pendingExp.experience end
  if not a or a.kind~="exp" then return b.ally,b.ally.experience end
  for i=#a.gauges,1,-1 do
    local bar=a.gauges[i]
    if i==1 or a.frame>=bar.at then
      local ticks=max(0,floor(a.frame-bar.at+1e-6))
      return bar.mon,min(bar.goal,bar.from+ticks*bar.step)
    end
  end
end

local function sirens(b,on)
  if on then
    if not b.alertAt or (not b.audio:effectPlaying(1796) and b.time>=b.alertAt) then
      b.audio:effect(1796)
      b.alertAt=b.time+4/30
    end
  elseif b.alertAt then
    b.audio:stopEffect(1796)
    b.alertAt=nil
  end
end

function Animation.alert(b)
  if not b.animated or not b.audio or not b.audio.effectPlaying then return end
  local hp=Animation.hp(b,b.ally)
  local low=hp>0 and hp*5<=b.ally.maxHp and b.foe.hp>0 and not b.result and not b.playerPose
  DSHooks.alarm(b,low,function(on) sirens(b,on) end)
end

return Animation
