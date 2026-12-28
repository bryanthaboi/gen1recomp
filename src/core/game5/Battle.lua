-- Singles on the Nuvema Town / Route 1 corridor. A battle script yields at
-- each message or choice, so an input can never advance two prompts at once.
local Data = require("src.core.game5.battle.Data")
local Sound = require("src.core.game5.battle.Sound")
local Motion = require("src.core.game5.battle.Motion")
local Timing = require("src.core.game5.battle.Timing")
local Capture = require("src.core.game5.battle.Capture")
local Tutorial = require("src.core.game5.battle.Tutorial")
local Battle = {}
Battle.__index = Battle

function Battle.new(cart)
  return setmetatable({cart=cart, data=Data.new(cart)},Battle)
end

function Battle:mon(id,level) return self.data:mon(id,level) end
function Battle:valid(mon) return self.data:valid(mon) end
function Battle:name(id) return self.data:personal(id).name end
function Battle:move(id) return self.data:move(id) end

function Battle:progress(mon)
  if mon.level==100 then return 1 end
  local exp=self.data:personal(mon.id).exp
  return math.min(1,(mon.exp-exp[mon.level])/(exp[mon.level+1]-exp[mon.level]))
end

function Battle:heal(p)
  for _,mon in ipairs(p.party) do
    mon.hp=mon.maxHp
    for _,move in ipairs(mon.moves) do move.pp=self:move(move.id).pp end
  end
end

function Battle:label(mon)
  return mon.nickname or self:name(mon.id)
end

-- The battle banks supply complete phrases (including separate own, wild
-- and opponent variants). Word slots are local to the individual message.
function Battle:msg(bank,id,...)
  local slots={...}
  local line=self.data.text:get(bank,id):gsub("{be%x%x:%d+}","")
  return (line:gsub("{%x+:(%d+)}",function(n) return tostring(assert(slots[tonumber(n)+1])) end))
end

local function wording(b,mon)
  if mon==b.hero then return 0 end
  return b.trainer and 2 or 1
end

local function phrase(b,id,mon)
  return b:msg(14,id+wording(b,mon),b:label(mon))
end

-- BTLV_GAUGE_UpdateLowHpBgm checks the gauge once its HP animation
-- finishes. Also check on advance if the player skips the animation.
local function gaugeMusic(b)
  local e=b.effect
  if not (b.audio and e) or b.kind=="tutorial" or b.foe.hp==0 then return end
  if e.kind~="hit" and e.kind~="heal" and not (e.kind=="enter" and e.target==b.hero) then return end
  local red=b.hero.hp>0 and b.hero.hp*5<=b.hero.maxHp
  if red~=b.lowHp then
    b.lowHp=red
    b.audio:play(red and 1146 or b.trainer and 1133 or 1128)
  end
end

-- The battle client prints the announcement before starting the effect
-- script. Keep the effect's clock at zero on the first frame of the pan.
-- The shorter wait is for advancing text, never for cutting an effect off.
local function playback(b,e)
  if not e then return 0 end
  local kind=e.kind
  if e.target then e.back=e.target==b.hero end
  if e.move then
    e.lead=b.p.noScene and 30/60 or 126/60
    return Timing.duration(e,b.p.noScene)
  end
  if kind=="enter" and not e.firstThrow and not e.wild then e.lead=Motion.foeLead end
  if Tutorial[kind] then return Tutorial[kind].duration/60 end
  if kind=="throw" then
    e.lead=126/60
    return Capture.duration(e.shakes)/60
  end
  if kind=="status" then return b.p.noScene and 0 or 88/60 end
  if kind=="heal" or kind=="exp" then return 34/60 end
  if kind=="trainer" then return 180/60 end
  return Motion.duration(e) or 0
end

local function say(b,text,effect)
  b.mode,b.message,b.effect="message",text,effect
  b.duration=playback(b,effect)
  b.elapsed=-(effect and effect.lead or 0)
  if effect and (effect.kind=="enter" or effect.kind=="release") then
    b.appeared[effect.target]=b.age-b.elapsed+Motion.release(effect)
  end
  Sound.start(b)
  coroutine.yield()
  Sound.finish(b)
  gaugeMusic(b)
  b.effect,b.message=nil,nil
end

local function choose(b,mode,count,cursor)
  b.mode,b.count,b.cursor,b.elapsed=mode,count,cursor or 1,0
  return coroutine.yield()
end

local function learn(b,mon,id)
  local move=b:move(id)
  local slot=#mon.moves+1
  if slot>4 then
    local request=b.data.text:get(204,4):match("^(.-){be01")
    say(b,(request:gsub("{0102:0}",function() return b:label(mon) end):gsub("{0107:1}",move.name)))
    b.learning,b.candidate=mon,move
    slot=choose(b,"learn",4)
    b.learning,b.candidate=nil,nil
    if not slot then return end
  end
  mon.moves[slot]={id=id,pp=move.pp}
  say(b,b:msg(204,3,b:label(mon),move.name),{kind="learn"})
end

local function levelUp(b,mon)
  local gains,totals={},{}
  for i=1,6 do gains[i]=b.data:stat(mon,i) end
  mon.level=mon.level+1
  for i=1,6 do
    totals[i]=b.data:stat(mon,i)
    gains[i]=totals[i]-gains[i]
  end
  mon.hp,mon.maxHp=mon.hp+gains[1],totals[1]
  local line=b:msg(15,60,b:label(mon),mon.level)
  say(b,line,{kind="level"})
  say(b,line,{kind="stats",page=16,values=gains})
  say(b,line,{kind="stats",page=17,values=totals})
  if b.audio then b.audio:effect(1351) end
end

local function reward(b)
  local count=0
  for _,mon in ipairs(b.p.party) do
    if b.used[mon] and mon.hp>0 then count=count+1 end
  end
  local foe=b.foe
  local base=b.data:personal(foe.id).yield*foe.level*(b.trainer and 1.5 or 1)
  for _,mon in ipairs(b.p.party) do
    if b.used[mon] and mon.hp>0 and mon.level<100 then
      local species=b.data:personal(mon.id)
      local scale=((2*foe.level+10)/(foe.level+mon.level+10))^2.5
      local award=math.floor(math.floor(base/(5*count))*scale)+1
      local old=b:progress(mon)
      mon.exp=math.min(species.exp[100],mon.exp+award)
      say(b,b:msg(15,42,b:label(mon),award),{kind="exp",target=mon,old=old})
      while mon.level<100 and mon.exp>=species.exp[mon.level+1] do
        levelUp(b,mon)
        for _,entry in ipairs(species.learn) do
          if entry.level==mon.level then learn(b,mon,entry.id) end
        end
      end
    end
  end
end

local function stat(b,mon,i)
  local stage=b.stages[mon][i] or 0
  local raw=b.data:stat(mon,i)
  return math.max(1,math.floor(raw*(2+math.max(0,stage))/(2+math.max(0,-stage))))
end

local function status(b,source,target,move)
  local stages=b.stages[source]
  if move.id==116 then
    stages.focus=true
    say(b,phrase(b,1041,source))
  elseif move.id==316 then
    say(b,phrase(b,369,target))
  elseif move.id==346 then
    b.waterSport=true
    say(b,b:msg(15,114))
  elseif move.stat>=1 and move.stat<=5 then
    local mon=move.target==7 and source or target
    local i=({2,3,5,6,4})[move.stat]
    local value=b.stages[mon][i] or 0
    local delta=move.change>=128 and move.change-256 or move.change
    local nextValue=math.max(-6,math.min(6,value+delta))
    b.stages[mon][i]=nextValue
    local base=delta>0 and 27 or 90
    if nextValue==value then base=delta>0 and 153 or 174 end
    say(b,phrase(b,base+3*(move.stat-1),mon),{kind="status",target=mon,up=delta>0,changed=nextValue~=value})
  else
    say(b,b:msg(15,71))
  end
end

local function attack(b,source,target,slot)
  local move=b:move(slot and slot.id or 165) -- Struggle
  if slot then slot.pp=slot.pp-1 end
  local action=b:msg(13,3*move.id+wording(b,source),b:label(source))
  if move.accuracy<100 and math.random(100)>move.accuracy then
    say(b,action)
    say(b,phrase(b,213,target))
    return
  end
  if move.category==0 then
    say(b,action,{kind="move",source=source,target=target,move=move})
    status(b,source,target,move)
    return
  end
  local special=move.category==2
  local offense=stat(b,source,special and 5 or 2)
  local defense=stat(b,target,special and 6 or 3)
  local power=move.power
  local same=b.data:personal(source.id).kind==move.kind and slot~=nil
  if same and move.kind>=9 and move.kind<=11 and source.hp*3<=source.maxHp then power=power*1.5 end
  if b.waterSport and move.kind==9 then power=power/3 end
  local damage=math.floor((math.floor(2*source.level/5)+2)*power*offense/defense/50)+2
  local crit=b.kind~="tutorial" and math.random(b.stages[source].focus and 4 or 16)==1
  damage=math.floor(damage*(crit and 2 or 1)*math.random(85,100)/100)
  if same then damage=math.floor(damage*1.5) end
  local old=target.hp
  target.hp=math.max(b.kind=="tutorial" and 1 or 0,old-math.max(1,damage))
  if not slot then source.hp=math.max(0,source.hp-math.max(1,math.floor(source.maxHp/4))) end
  say(b,action,{kind="hit",source=source,target=target,old=old,move=move})
  if crit then say(b,b:msg(15,81),{kind="critical",target=target}) end
  return move.flinch>0 and math.random(100)<=move.flinch
end

local function available(mon)
  local list={}
  for _,move in ipairs(mon.moves) do
    if move.pp>0 then table.insert(list,move) end
  end
  return list
end

local function rivalMove(b)
  local moves=available(b.foe)
  if #moves==0 then return nil end
  if b.trainer and #moves==2 then
    -- Both rivals use script mask 0x10 (a/1/7/1 member 4). Tackle
    -- gets +1 on turn zero. The stat move gets two independent chances
    -- for +1 as player HP falls. Ties are uniform.
    if b.turn==1 then return moves[1] end
    local percent=math.floor(100*b.hero.hp/b.hero.maxHp)
    if percent<=50 and math.random(0,255)>=128 then return moves[2] end
    if percent<=25 and math.random(0,255)>=128 then return moves[2] end
  end
  return moves[math.random(#moves)]
end

local function fight(b,slot)
  local hero,foe=b.hero,b.foe
  local other=rivalMove(b)
  local p1=b:move(slot and slot.id or 165).priority
  local p2=b:move(other and other.id or 165).priority
  local speed=stat(b,hero,4)-stat(b,foe,4)
  if p2>p1 or p2==p1 and (speed<0 or speed==0 and math.random(2)==1) then
    hero,foe,slot,other=foe,hero,other,slot
  end
  local flinch=attack(b,hero,foe,slot)
  if foe.hp==0 or hero.hp==0 then return end
  if flinch then say(b,phrase(b,363,foe))
  else attack(b,foe,hero,other) end
end

local function switch(b,forced)
  local party=b.p.party
  local first=1
  for i,mon in ipairs(party) do
    if mon.hp>0 and mon~=b.hero then first=i break end
  end
  repeat
    local index=choose(b,"party",#party,forced and first or 1)
    if not index then
      if not forced then return false end
    elseif party[index].hp==0 then
      say(b,b:msg(18,87,b:label(party[index])))
    elseif party[index]==b.hero then
      say(b,b:msg(18,86,b:label(b.hero)))
    else
      b.hero=party[index]
      b.stages[b.hero]={}
      b.used[b.hero]=true
      say(b,b:msg(15,11,b:label(b.hero)),{kind="enter",target=b.hero})
      return true
    end
  until false
end

local function throw(b)
  local foe=b.foe
  local shakes=3
  if b.kind~="tutorial" then
    b.p.balls=b.p.balls-1
    -- ov093/btl_server_flow.c, BTL_SERVER_FLOW_CalcCaptureShakes.
    -- Ordinary grass, standard Ball, no status or critical capture bonus.
    local rate=b.data:personal(foe.id).catch*(3*foe.maxHp-2*foe.hp)/(3*foe.maxHp)
    local threshold=(rate/255)^0.25
    for i=1,3 do
      if math.random()>=threshold then shakes=i-1 break end
    end
  end
  local line=b.kind=="tutorial" and b:msg(20,1) or b:msg(15,33,b.p.name,b:msg(54,4))
  say(b,line,{kind="throw",shakes=shakes})
  local caught=shakes==3
  if caught then
    b.caught=true
    local newEntry=true
    if b.kind=="wild" then
      for _,mon in ipairs(b.p.party) do
        if mon.id==foe.id then newEntry=false end
      end
      table.insert(b.p.party,foe)
    end
    say(b,b:msg(15,65,b:label(foe)),{kind="caught"})
    -- BTL_CLIENT_StepThrowBall starts WIN1 even for an existing dex entry.
    if b.kind=="wild" and b.audio then b.audio:play(1148,true) end
    if b.kind=="wild" and newEntry then
      say(b,b:msg(15,66,b:label(foe)))
    end
  else
    say(b,b:msg(15,61+shakes),
      {kind="release",target=foe})
  end
  return caught
end

local function turn(b)
  -- BTL_CLIENT_FindTrainerLine checks for the first lost HP before
  -- offering another action. Key 20 only applies to larger parties.
  if b.trainer and not b.spoken and b.foe.hp<b.foe.maxHp then
    b.spoken=true
    say(b,b:msg(189,b.quote),{kind="trainer"})
  end
  local command=choose(b,"commands",4)
  if command==1 then
    if #available(b.hero)==0 then
      say(b,phrase(b,836,b.hero))
      fight(b,nil)
    else
      local i=choose(b,"moves",#b.hero.moves)
      if not i then return end
      local move=b.hero.moves[i]
      if move.pp==0 then say(b,b:msg(15,82)) return end
      fight(b,move)
    end
  elseif command==2 then
    local item=choose(b,"bag",2)
    if not item then return end
    if item==2 then
      if (b.p.potions or 0)==0 then return end
      if b.hero.hp==b.hero.maxHp then say(b,b:msg(18,91)) return end
      local amount=math.min(20,b.hero.maxHp-b.hero.hp)
      b.p.potions,b.hero.hp=b.p.potions-1,b.hero.hp+amount
      say(b,phrase(b,387,b.hero),{kind="heal",target=b.hero,old=b.hero.hp-amount})
    else
      if b.trainer then say(b,b:msg(15,67)) return end
      if b.p.balls<=0 then return end
      if #b.p.party>=6 then say(b,b:msg(17,45)) return end
      if throw(b) then return "caught" end
    end
    attack(b,b.foe,b.hero,rivalMove(b))
  elseif command==3 then
    if not switch(b,false) then return end
    attack(b,b.foe,b.hero,rivalMove(b))
  elseif command==4 then
    if b.trainer then say(b,b:msg(15,76)) return end
    b.attempts=b.attempts+1
    local speed,other=stat(b,b.hero,4),stat(b,b.foe,4)
    if speed>=other or math.random(256)<=math.floor(128*speed/other)+30*b.attempts then
      say(b,b:msg(15,72),{kind="run"})
      return "run"
    end
    say(b,b:msg(15,73))
    attack(b,b.foe,b.hero,rivalMove(b))
  else
    return
  end
  b.turn=b.turn+1
  if b.hero.hp==0 then
    say(b,phrase(b,0,b.hero),{kind="faint",target=b.hero})
    local alive=false
    for _,mon in ipairs(b.p.party) do if mon.hp>0 then alive=true end end
    if not alive then return "lose" end
    if b.foe.hp>0 then switch(b,true) end
  end
  if b.foe.hp==0 then
    say(b,phrase(b,0,b.foe),{kind="faint",target=b.foe})
    if b.audio then b.audio:play(b.trainer and 1149 or 1148,true) end
    reward(b)
    if b.trainer then
      say(b,b:msg(15,44,b.class,b.trainer),{kind="victory"})
      say(b,b:msg(189,b.quote+2),{kind="victory"})
      local prize=b.prize*4*b.foe.level
      b.p.money=(b.p.money or 3000)+prize
      say(b,b:msg(15,58,b.p.name,prize),{kind="prize"})
    end
    return "win"
  end
end

local function script(b)
  if b.trainer then
    say(b,b:msg(15,7,b.class,b.trainer),{kind="challenge"})
    say(b,b:msg(15,14,b.class,b.trainer,b:label(b.foe)),{kind="enter",target=b.foe})
  else
    say(b,b:msg(15,1,b:label(b.foe)),{kind="enter",target=b.foe,wild=true})
  end
  say(b,b:msg(15,11,b:label(b.hero)),{kind="enter",target=b.hero,firstThrow=true})
  if b.kind=="tutorial" then
    say(b,b:msg(15,69,b:label(b.hero)),{kind="tutorialFight"})
    attack(b,b.hero,b.foe,b.hero.moves[1])
    -- ov093 BTLV_CORE tutorial steps 6–10 use Pound followed by Leer.
    attack(b,b.foe,b.hero,b.foe.moves[2])
    say(b,b:msg(20,0),{kind="tutorialBag"})
    throw(b)
    return "caught"
  end
  local result
  repeat result=turn(b) until result
  return result
end

local function resume(b,answer)
  local camera=b.mode and Motion.camera(b)
  b.trainerOnStage=Motion.speaking(b.effect)
  local message,effect=b.message,b.effect
  local ok,result=coroutine.resume(b.script,answer)
  assert(ok,result)
  if result then
    -- Keep the final prompt on both LCDs while the field fades back in.
    b.mode,b.result,b.script="done",result,nil
    b.message,b.effect=message,effect
    return
  end
  b.cameraStart=camera
end

function Battle:begin(p,kind)
  self.mode,self.effect,self.cameraStart=nil,nil,nil
  self.age,self.appeared,self.panel=0,{},0
  self.p,self.kind,self.trainer=p,kind,nil
  self.spoken,self.quote,self.lowHp=false,nil,false
  self.showCursor=false
  self.learning,self.candidate=nil,nil
  self.result,self.caught,self.waterSport=nil,false,false
  self.turn,self.attempts,self.hero=1,0,nil
  for _,mon in ipairs(p.party) do if mon.hp>0 then self.hero=mon break end end
  if kind=="wild" then
    self.foe=self.data:wild(math.random(100))
  elseif kind=="tutorial" then
    -- EVENT_BATTLE_CreateCatchTutorial in Aletheia's ov010/event_battle.c.
    self.hero,self.foe=self.data:mon(572,7),self.data:mon(504,2)
    self.hero.moves[3]=nil
    self.foe.moves[2]={id=43,pp=self:move(43).pp}
  else
    local index
    self.foe,index=self.data:rival(kind,p.starter)
    self.trainer=self:msg(190,index)
    -- a/0/9/0 maps IDs 53-55 and 59-61 to three consecutive lines each.
    self.quote=kind=="bianca" and 109+(index-59)*3 or 100+(index-53)*3
    local trainer=self.cart:member("a/0/9/2",index)
    self.class=self:msg(191,trainer:byte(2))
    self.prize=trainer:byte(18)
  end
  assert(self.hero,"A battle needs a healthy Pokémon")
  self.used={[self.hero]=true}
  self.stages={[self.hero]={},[self.foe]={}}
  self.script=coroutine.create(script)
  resume(self,self)
end

function Battle:update(dt)
  if not self.mode or self.mode=="done" then return end
  local panel=self.mode=="commands" or self.mode=="moves" or self.mode=="learn"
  self.panel=math.max(0,math.min(8,self.panel+(panel and 60 or -60)*dt))
  self.age=self.age+dt
  local before=self.elapsed
  self.elapsed=self.elapsed+dt
  if self.mode~="message" then return end
  Sound.update(self,before,self.elapsed)
  if self.elapsed+1e-8<self.duration then return end
  if self.duration>0 or self.kind=="tutorial" and self.elapsed>=1.8 then resume(self) end
end

-- ov094 positions the three lower commands below Fight. Move directly
-- toward Bag, Run and Pokémon from the top, then across the lower row.
local commands={
  [1]={left=2,down=4,right=3},
  [2]={up=1,right=4},
  [4]={up=1,left=2,right=3},
  [3]={up=1,left=4},
}

function Battle:press(key)
  if not self.script then return end
  if self.mode=="bag" and key=="a" and
      (self.cursor==1 and not self.trainer and self.p.balls==0
        or self.cursor==2 and (self.p.potions or 0)==0) then
    if self.audio then self.audio:effect(1367) end
    return
  end
  if self.audio and self.mode~="message" then
    self.audio:effect(key=="a" and 0x54d or key=="b" and 0x548 or 0x552)
  end
  if self.mode=="message" then
    if key=="start" then
      resume(self)
    elseif key=="a" or key=="b" then
      local e=self.effect
      if self.duration==0 and self.elapsed>=0 then resume(self)
      elseif self.elapsed<0 then
        if e.target and e.kind=="enter" then self.appeared[e.target]=self.age+Motion.release(e) end
        Sound.update(self,self.elapsed,0)
        self.elapsed=0
      elseif e and (e.kind=="challenge" and self.elapsed>=Motion.challenge+50/60
          or e.kind=="trainer" and self.elapsed>=0.5) then
        resume(self)
      end
    end
  elseif key=="a" then
    resume(self,self.cursor)
    self.showCursor=true
  elseif key=="b" then
    resume(self,nil)
    self.showCursor=true
  elseif key=="left" or key=="right" or key=="up" or key=="down" then
    self.showCursor=true
    if self.mode=="commands" then
      self.cursor=commands[self.cursor][key] or self.cursor
      return
    end
    local stride=self.count<=2 and 1 or (key=="up" or key=="down") and 2 or 1
    self.cursor=(self.cursor-1+((key=="left" or key=="up") and -stride or stride))%self.count+1
  end
end

local function view(b)
  if not b.view then b.view=require("src.core.game5.battle.View").new(b.cart,b) end
  return b.view
end

function Battle:tap(x,y,dual) view(self).controls:tap(self,x,y,dual) end
function Battle:drawParty(...) view(self).controls:party(...) end
function Battle:drawPartyTop() view(self).controls:partyTop() end
function Battle:partyTap(x,y) return view(self).controls.partyTap(x,y) end
function Battle:sprite(...) return view(self):sprite(...) end
function Battle:draw(time,screen) view(self):draw(self,time,screen) end

return Battle
