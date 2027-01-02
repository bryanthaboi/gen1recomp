-- Attacks by effect number, as far as they do more than deal damage, give
-- the generic conditions or belong to MoveEffects.lua.
--   before(b,source,target,move)  returns true when the move can only fail
--   shape(b,source,target,move)   returns the move with another type or power
--   power(b,source,target,move,p) returns the power
--   hit(b,source,target,move,dealt)  the target itself lost HP
--   after(b,source,target,move)   the attack is over, whatever it hit
--   miss(b,source,target,move)    it missed, was blocked or can't touch the target
local Gear=require("src.core.game5.battle.Gear")
local Ground=require("src.core.game5.battle.Ground")
local Lines=require("src.core.game5.battle.Lines")
local dice=require("src.core.game5.battle.Random").dice
local min=math.min

return function(Rules,M,HeldItems)
local A={before={},shape={},power={},hit={},after={},miss={}}
local change,afflict=Rules.change,Rules.afflict
local function S(b,mon) return b.stages[mon] end
local function turned(move,with) return setmetatable(with,{__index=move}) end

-- ------- moves that go on by themselves

-- Thrash, Petal Dance and Outrage for two or three turns, Uproar for three.
local function goesOn(kind)
  return function(b,source,target,move)
    local s=S(b,source)
    if not s.lock then
      s.lock={kind=kind,move=move,slot=s.slot,left=kind=="uproar" and 3 or dice(2,3)}
      if kind=="uproar" then
        Lines.tell(b,"uproar",source)
        for _,mon in ipairs(Rules.field(b)) do
          if mon.status==2 and mon.hp>0 then
            Rules.cure(b,mon)
            Lines.tell(b,"wokenByNoise",mon)
          end
        end
      end
    end
  end
end
A.hit[27],A.hit[159]=goesOn("rampage"),goesOn("uproar")

-- Counted once the move is over, hit or miss.
local function tire(b,source)
  local s=S(b,source)
  local lock=s.lock
  if not lock or lock.kind~="rampage" then return end
  lock.left=lock.left-1
  if lock.left>0 then return end
  s.lock=nil
  if source.hp>0 and not s.confused and Rules.ability(b,source)~=20 then
    Lines.tell(b,"fatigue",source)
    s.confused=dice(1,4)
    Rules.berry(b,source)
  end
end
A.after[27]=tire

-- Rollout and Ice Ball, five hits at most.
A.power[117]=function(b,source,target,move,p)
  local s=S(b,source)
  return p*2^(s.rolled or 0)*(s.curled and 2 or 1)
end
A.hit[117]=function(b,source,target,move)
  local s=S(b,source)
  s.rolled=(s.rolled or 0)+1
  if s.rolled<5 then s.lock={kind="roll",move=move,slot=s.slot} else s.lock,s.rolled=nil,nil end
end

A.power[119]=function(b,source,target,move,p) return p*2^min(3,S(b,source).cuts or 0) end -- Fury Cutter
A.hit[119]=function(b,source) S(b,source).cuts=(S(b,source).cuts or 0)+1 end

-- Echoed Voice grows while someone uses it every turn.
A.power[302]=function(b,source,target,move,p) return p*min(5,(b.echo and b.echo.count or 1)) end
A.before[302]=function(b)
  local echo=b.echo
  if not echo or echo.turn<b.turn-1 then b.echo={turn=b.turn,count=1}
  elseif echo.turn<b.turn then b.echo={turn=b.turn,count=echo.count+1} end
end

A.before[81]=function(b,source) S(b,source).rage=true end

-- ------- moves that need something

A.before[8]=function(b,source,target) return target.status~=2 end -- Dream Eater
A.before[92]=function(b,source) return source.status~=2 end -- Snore
A.before[158]=function(b,source) return (S(b,source).deeds or 0)>1 end -- Fake Out
A.before[248]=function(b,source,target) -- Sucker Punch
  local action=Rules.pending(b,target)
  local move=action and action.move
  return not move or move.category==0
end
A.before[170]=function(b,source) -- Focus Punch
  if not S(b,source).hurt then return end
  Lines.tell(b,"lostFocus",source)
  return "said"
end
A.before[246]=function(b,source) -- Last Resort
  local s,others=S(b,source),0
  for _,slot in ipairs(source.moves) do
    if slot.id~=387 then
      others=others+1
      if not (s.used and s.used[slot.id]) then return true end
    end
  end
  return others==0
end
A.before[292]=function(b,source,target) -- Synchronoise
  local one,two=Rules.types(b,source)
  return not Rules.is(b,target,one) and not Rules.is(b,target,two)
end
A.before[38]=function(b,source,target) return source.level<target.level end -- One-hit knockouts
A.before[7]=function(b,source)
  local mon=Rules.talents.damp(b)
  if not mon then return end
  Rules.talents.show(b,mon)
  Lines.tell(b,"damp",source,S(b,source).slot and Lines.move(b,S(b,source).slot.id) or "")
  return "said"
end
A.before[161]=function(b,source) -- Spit Up
  local store=S(b,source).stock
  if not store then return true end
  S(b,source).spat=store.count
end
A.power[161]=function(b,source) return 100*(S(b,source).spat or 1) end
A.after[161]=function(b,source) if S(b,source).stock then M.unload(b,source) end end
A.before[148]=function(b,source,target,move) -- Future Sight and Doom Desire
  local f,lane=M.side(b,target),Rules.lane(b,target)
  f.foretold=f.foretold or {}
  if f.foretold[lane] then return true end
  Rules.announce(b,source,target,move)
  f.foretold[lane]={turns=3,move=move,source=source}
  Lines.tell(b,move.id==353 and "doom" or "foresaw",source)
  return "said"
end

-- ------- items

A.before[233]=function(b,source) -- Fling
  local s,item=S(b,source),source.item and b.data:item(source.item)
  if not item or (item.fling or 0)==0 or s.embargo or b.magicRoom or Rules.ability(b,source)==103
    or Gear.fixed(source,item.id) then return true end
end
A.shape[233]=function(b,source,target,move)
  local item=b.data:item(source.item)
  S(b,source).flung=item
  Rules.announce(b,source,target,move,true)
  Lines.tell(b,"fling",source,Lines.item(b,item.id))
  Gear.spend(b,source)
  return turned(move,{power=item.fling})
end
-- Toxic Orb, Flame Orb, Poison Barb and Light Ball; King's Rock and Razor Fang.
local thrown={[100]={5,15},[101]={4},[80]={5},[71]={1}}
A.hit[233]=function(b,source,target)
  local item=S(b,source).flung
  S(b,source).flung=nil
  if not item or target.hp<=0 then return end
  if item.effect==56 then S(b,target).startled=true
  elseif thrown[item.effect] then afflict(b,target,thrown[item.effect][1],{minTurns=thrown[item.effect][2]},source)
  elseif HeldItems.berry(item.id) then HeldItems.eat(b,target,item)
  elseif item.effect==49 then
    for i=2,8 do if (S(b,target)[i] or 0)<0 then S(b,target)[i]=nil end end
  elseif item.effect==54 then S(b,target).love=nil end
end

A.before[222]=function(b,source) -- Natural Gift
  local item=Gear.item(b,source)
  return not item or (item.gift or 0)==0 or not item.giftKind
end
A.shape[222]=function(b,source,target,move)
  local item=Gear.item(b,source)
  Gear.spend(b,source)
  return turned(move,{power=item.gift,kind=item.giftKind})
end

local function free(mon) return not mon.item or mon.item==0 end
A.hit[105]=function(b,source,target) -- Thief and Covet
  local id=target.item
  if source.hp<=0 or not free(source) or free(target) or not Rules.mayTake(b,source)
    or Rules.against(b,source,target)==60 or Gear.fixed(target,id) or Gear.fixed(source,id) then return end
  Gear.hand(b,target,nil)
  Gear.hand(b,source,id)
  Lines.both(b,"stole",source,target,Lines.item(b,id))
end
A.hit[188]=function(b,source,target) -- Knock Off
  local id=target.item
  if free(target) or not Rules.mayTake(b,source) or Rules.against(b,source,target)==60 or Gear.fixed(target,id) then return end
  Gear.hand(b,target,nil)
  Lines.both(b,"knocked",source,target,Lines.item(b,id))
end
A.hit[224]=function(b,source,target) -- Pluck and Bug Bite
  local id=target.item
  if source.hp<=0 or not HeldItems.berry(id) or Rules.against(b,source,target)==60 then return end
  Gear.hand(b,target,nil)
  Lines.tell(b,"ate",source,Lines.item(b,id))
  HeldItems.eat(b,source,b.data:item(id))
end

-- ------- type and power

local plates={[298]=9,10,12,11,14,1,3,4,2,13,6,5,7,15,16,8}
local drives={[116]=10,[117]=12,[118]=9,[119]=14}
A.shape[268]=function(b,source,target,move) -- Judgment and Techno Blast
  local item=Gear.item(b,source)
  local kind=item and (move.id==546 and drives or plates)[item.id]
  return kind and turned(move,{kind=kind}) or move
end

A.shape[122]=function(b,source,target,move) -- Present
  local roll=dice(100)
  if roll>80 then
    Rules.announce(b,source,target,move,true)
    if not Rules.heal(b,target,target.maxHp/4) then b:notify(target,210) end
    return nil
  end
  return turned(move,{power=roll<=40 and 40 or roll<=70 and 80 or 120})
end

A.power[319]=function(b,source,target,move,p) -- Retaliate
  return M.side(b,source).fell==b.turn-1 and p*2 or p
end
A.power[301]=function(b,source,target,move,p) return b.chorus==b.turn and p*2 or p end -- Round
A.after[301]=function(b)
  if b.chorus==b.turn then return end
  b.chorus=b.turn
  local front={}
  for i=#(b.queue or {}),1,-1 do
    local action=b.queue[i]
    if action.move and action.move.effect==301 then table.insert(front,1,table.remove(b.queue,i)) end
  end
  for i,action in ipairs(front) do table.insert(b.queue,i,action) end
end
local function shrunk(b,source,target,move,p) return S(b,target).minimized and p*2 or p end
A.power[150]=shrunk
local function fused(partner)
  return function(b,source,target,move,p) return b.fused==partner and b.fusedOn==b.turn and p*2 or p end
end
A.power[335],A.power[336]=fused(559),fused(558)
local function fuse(b,source,target,move) b.fused,b.fusedOn=move.id,b.turn end
A.after[335],A.after[336]=fuse,fuse
A.power[128]=function(b,source,target,move,p) return b.fleeing==target and p*2 or p end -- Pursuit

-- ------- after the hit

A.hit[320]=function(b,source) source.hp=0 end -- Final Gambit

A.hit[36]=function(b,source,target,move) -- Tri Attack
  if Rules.comes(b,source,target,20) then afflict(b,target,({4,3,1})[dice(3)],{},source) end
end
A.hit[197]=function(b,source,target,move) -- Secret Power
  if not Rules.comes(b,source,target,move.chance>0 and move.chance or 30) then return end
  local ground=Ground.of(b)
  if ground.flinch then S(b,target).startled=true
  elseif ground.ailment then afflict(b,target,ground.ailment,{},source)
  elseif not S(b,target).substitute then change(b,source,target,ground.stat,-1,true) end
end
A.hit[34]=function(b,source) -- Pay Day
  if Rules.own(b,source) then b.coins=(b.coins or 0)+5*source.level end
  Lines.field(b,"coins")
end
A.hit[223]=function(b,source,target) -- Feint
  local s,f=S(b,target),M.side(b,target)
  if not s.protect and not (Rules.own(b,source)~=Rules.own(b,target) and (f.quickGuard or f.wideGuard)) then return end
  s.protect=nil
  if Rules.own(b,source)~=Rules.own(b,target) then f.quickGuard,f.wideGuard=nil,nil end
  Lines.tell(b,"feint",target)
end
A.hit[287]=function(b,source,target) -- Smack Down
  local s=S(b,target)
  if target.hp<=0 or Rules.grounded(b,target) and s.hidden~="air" then return end
  if s.hidden=="air" then Rules.land(b,target) end
  s.smacked,s.magnet,s.telekinesis=true,nil,nil
  Lines.tell(b,"smackedDown",target)
end
A.hit[289]=function(b,source,target) -- Flame Burst
  for _,mon in ipairs(Rules.field(b)) do
    if mon~=target and mon.hp>0 and Rules.own(b,mon)==Rules.own(b,target) and Rules.beside(b,mon,target)
      and Rules.ability(b,mon)~=98 then Rules.hurt(b,mon,mon.maxHp/16,"burst") end
  end
end

A.miss[7]=function(b,source) source.hp=0 end
-- Jump Kick and Hi Jump Kick
A.miss[45]=function(b,source)
  if Rules.ability(b,source)==98 then return end
  Rules.hurt(b,source,source.maxHp/2,"crashed")
end
local function stop(b,source) S(b,source).lock,S(b,source).rolled,S(b,source).cuts=nil,nil,nil end
A.miss[117],A.miss[119]=stop,stop

-- ------- damage that isn't worked out from power

A.fixed={[38]=function(b,source,target) return target.hp end,
  [320]=function(b,source) return source.hp end}

return A
end
