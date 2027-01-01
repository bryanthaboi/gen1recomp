-- Status moves by effect number, for those that do more than the generic
-- stat changes, conditions and healing of Rules.effects. Each gets the
-- battle, the user, the target and the move, and returns whether it worked.
local Gear=require("src.core.game5.battle.Gear")
local Ground=require("src.core.game5.battle.Ground")
local Lines=require("src.core.game5.battle.Lines")
local Types=require("src.core.game4.battle.Types")
local dice=require("src.core.game5.battle.Random").dice
local floor,max,min=math.floor,math.max,math.min

return function(Rules,M)
local Status={}
local change,afflict=Rules.change,Rules.afflict
local function of(b,mon) return Rules.ability(b,mon) end
local function side(b,mon) return M.side(b,mon) end

-- A move that can go to the user or to its partner.
local function friend(b,source,target)
  return Rules.ally(b,source)==target and target or source
end

-- A turn's worth of something that can't be doubled.
local function mark(key,value,line,own)
  return function(b,source,target)
    local mon=own and source or target
    local s=b.stages[mon]
    if s[key] then return false end
    s[key]=value
    if line then Lines.tell(b,line,mon) end
    return true
  end
end

-- ------- stats

Status[109]=function(b,source,target) -- Curse
  if not Rules.is(b,source,7) then
    change(b,source,source,5,-1)
    change(b,source,source,1,1)
    change(b,source,source,2,1)
    return true
  end
  if target==source then target=Rules.foes(b,source)[1] end
  if not target or b.stages[target].cursed then return false end
  b.stages[target].cursed=true
  Lines.both(b,"curse",source,target)
  Rules.hurt(b,source,source.maxHp/2)
  return true
end

Status[142]=function(b,source) -- Belly Drum
  local half=max(1,floor(source.maxHp/2))
  if (b.stages[source][2] or 0)>=6 or source.hp<=half then return false end
  b.stages[source][2]=of(b,source)==126 and -6 or 6
  Rules.hurt(b,source,half,"bellyDrum")
  return true
end

Status[168]=function(b,source,target,move) -- Memento
  if b.stages[target].substitute then return false end
  for _,which in ipairs({1,3}) do change(b,source,target,which,-2) end
  source.hp=0
  return true
end

Status[226]=function(b,source,target) -- Acupressure
  local mon,open=friend(b,source,target),{}
  if mon~=source and b.stages[mon].substitute then return false end
  for which=1,7 do if Rules.room(b,mon,which,1) then open[#open+1]=which end end
  if #open==0 then return false end
  return change(b,source,mon,open[dice(#open)],2)
end

Status[258]=function(b,source,target) -- Defog
  local f=side(b,target)
  if not b.stages[target].substitute then change(b,source,target,7,-1) end
  for _,key in ipairs({"reflect","light","safeguard","mist","spikes","toxic","rocks"}) do f[key]=nil end
  return true
end

Status[308]=function(b,source) -- Shell Smash
  for _,row in ipairs({{2,-1},{4,-1},{1,2},{3,2},{5,2}}) do change(b,source,source,row[1],row[2]) end
  return true
end

Status[316]=function(b,source) -- Growth
  local by=Rules.weather(b)=="sun" and 2 or 1
  change(b,source,source,1,by)
  change(b,source,source,3,by)
  return true
end

Status[284]=function(b,source) -- Autotomize
  if change(b,source,source,5,2) then
    b.stages[source].lighter=(b.stages[source].lighter or 0)+1000
    Lines.tell(b,"nimble",source)
  end
  return true
end

Status[174]=function(b,source) -- Charge
  b.stages[source].charged=2
  Lines.tell(b,"charging",source)
  change(b,source,source,4,1)
  return true
end

Status[156]=function(b,source) -- Defense Curl
  b.stages[source].curled=true
  change(b,source,source,2,1)
  return true
end

Status[108]=function(b,source) -- Minimize
  b.stages[source].minimized=true
  change(b,source,source,7,2)
  return true
end

Status[265]=function(b,source,target) -- Captivate
  if not Rules.opposite(source,target) or Rules.against(b,source,target)==12 then return false end
  change(b,source,target,3,-2)
  return true
end

local function trade(line,...)
  local stats={...}
  return function(b,source,target)
    local one,two=b.stages[source],b.stages[target]
    for _,i in ipairs(stats) do one[i],two[i]=two[i],one[i] end
    Lines.tell(b,line,source)
    return true
  end
end
Status[243]=trade("powerSwap",2,5)
Status[244]=trade("guardSwap",3,6)
Status[250]=trade("heartSwap",2,3,4,5,6,7,8)

local function split(line,...)
  local stats={...}
  return function(b,source,target)
    for _,i in ipairs(stats) do
      local half=floor((Rules.raw(b,source,i)+Rules.raw(b,target,i))/2)
      Rules.setRaw(b,source,i,half)
      Rules.setRaw(b,target,i,half)
    end
    Lines.tell(b,line,source)
    return true
  end
end
Status[279]=split("guardSplit",3,6)
Status[280]=split("powerSplit",2,5)

Status[238]=function(b,source) -- Power Trick
  local attack,defense=Rules.raw(b,source,2),Rules.raw(b,source,3)
  Rules.setRaw(b,source,2,defense)
  Rules.setRaw(b,source,3,attack)
  Lines.tell(b,"powerTrick",source)
  return true
end

-- ------- healing

Status[102]=function(b,source,_,move) -- Heal Bell and Aromatherapy
  Lines.field(b,move.id==215 and "healBell" or "aromatherapy")
  for _,mon in ipairs(Rules.team(b,source)) do
    if not (move.id==215 and b.stages[mon] and Rules.active(b,mon) and of(b,mon)==43) then Rules.cure(b,mon) end
  end
  return true
end

Status[193]=function(b,source) -- Refresh
  if not source.status or source.status==2 or source.status==3 then return false end
  Rules.cure(b,source)
  Lines.tell(b,"cured",source)
  return true
end

Status[309]=function(b,source,target) -- Heal Pulse
  return Rules.heal(b,target,target.maxHp/2)
end

Status[214]=function(b,source) -- Roost
  if not Rules.heal(b,source,source.maxHp/2) then return false end
  b.stages[source].roost=true
  return true
end

local function unload(b,mon)
  local s=b.stages[mon]
  local store=s.stock
  s.stock=nil
  for _,i in ipairs({3,6}) do
    if store[i]>0 then s[i]=max(-6,(s[i] or 0)-store[i]) end
  end
  Lines.tell(b,"stockpileEnd",mon)
  return store.count
end
M.unload=unload

Status[160]=function(b,source) -- Stockpile
  local s=b.stages[source]
  local store=s.stock or {count=0,[3]=0,[6]=0}
  if store.count>=3 then return false end
  s.stock,store.count=store,store.count+1
  Lines.tell(b,"stockpile",source,store.count)
  if change(b,source,source,2,1) then store[3]=store[3]+1 end
  if change(b,source,source,4,1) then store[6]=store[6]+1 end
  return true
end

Status[162]=function(b,source) -- Swallow
  local store=b.stages[source].stock
  if not store or source.hp>=source.maxHp then return false end
  Rules.heal(b,source,source.maxHp/2^(3-store.count))
  unload(b,source)
  return true
end

Status[179]=function(b,source) -- Wish
  local f,lane=side(b,source),Rules.lane(b,source)
  f.wishes=f.wishes or {}
  if f.wishes[lane] then return false end
  f.wishes[lane]={turns=2,mon=source,hp=source.maxHp/2}
  return true
end

local function sacrifice(kind)
  return function(b,source)
    if not Rules.reserves(b,source) then return false end
    local f=side(b,source)
    f.blessing=f.blessing or {}
    f.blessing[Rules.lane(b,source)]=kind
    source.hp=0
    return true
  end
end
Status[220],Status[270]=sacrifice("healingWish"),sacrifice("lunarDance")

-- ------- types

local function become(b,mon,kind,second)
  b.stages[mon].kinds={kind,second or kind}
  return true
end

local function paint(b,mon,kind)
  become(b,mon,kind)
  Lines.tell(b,"newType",mon,Lines.kind(b,kind))
  return true
end

local function pure(b,mon,kind)
  local one,two=Rules.types(b,mon)
  return one==kind and two==kind
end

Status[30]=function(b,source) -- Conversion
  if of(b,source)==121 then return false end
  local kinds={}
  for _,slot in ipairs(source.moves) do
    local move=b:move(slot.id)
    if move.id~=160 and not Rules.is(b,source,move.kind) then kinds[#kinds+1]=move.kind end
  end
  return #kinds>0 and paint(b,source,kinds[dice(#kinds)])
end

Status[93]=function(b,source,target) -- Conversion 2
  local last,kinds=b.stages[target].last,{}
  if not last or of(b,source)==121 or target==source then return false end
  for kind=0,16 do
    if not Rules.is(b,source,kind) and Types.matchup(Rules.typeIndex(last.kind),Rules.typeIndex(kind))<1 then
      kinds[#kinds+1]=kind
    end
  end
  return #kinds>0 and paint(b,source,kinds[dice(#kinds)])
end

Status[213]=function(b,source) -- Camouflage
  local kind=Ground.of(b).kind
  if of(b,source)==121 or pure(b,source,kind) then return false end
  return paint(b,source,kind)
end

Status[294]=function(b,source,target) -- Soak
  if of(b,target)==121 or pure(b,target,10) then return false end
  return paint(b,target,10)
end

Status[318]=function(b,source,target) -- Reflect Type
  if of(b,source)==121 then return false end
  become(b,source,Rules.types(b,target))
  Lines.both(b,"reflectType",source,target)
  return true
end

-- ------- Abilities

local function grant(ability,...)
  local not_={}
  for _,id in ipairs({...}) do not_[id]=true end
  return function(b,source,target)
    local old=of(b,target)
    if old==ability or not_[old] or old==121 or old==54 then return false end
    b.stages[target].ability,b.stages[target].suppressed=ability,nil
    Lines.tell(b,"newAbility",target,Lines.abilityName(b,ability))
    if ability==15 and target.status==2 then Rules.cure(b,target) end
    return true
  end
end
Status[247],Status[298]=grant(15),grant(86)

Status[299]=function(b,source,target) -- Entrainment
  local mine,theirs=of(b,source),of(b,target)
  if mine==theirs or theirs==54 or theirs==121 or not Rules.talents.copyable(mine) then return false end
  b.stages[target].ability,b.stages[target].suppressed=mine,nil
  Lines.tell(b,"newAbility",target,Lines.abilityName(b,mine))
  Rules.talents.arrive(b,target)
  return true
end

Status[178]=function(b,source,target) -- Role Play
  local theirs=of(b,target)
  if of(b,source)==theirs or of(b,source)==121 or theirs~=36 and not Rules.talents.copyable(theirs) then return false end
  b.stages[source].ability,b.stages[source].suppressed=theirs,nil
  Lines.both(b,"rolePlay",source,target,Lines.abilityName(b,theirs))
  Rules.talents.arrive(b,source)
  return true
end

Status[191]=function(b,source,target) -- Skill Swap
  local one,two=of(b,source),of(b,target)
  for _,id in ipairs({one,two}) do if id==0 or id==25 or id==121 or id==149 or id==161 then return false end end
  b.stages[source].ability,b.stages[target].ability=two,one
  Lines.tell(b,"skillSwap",source)
  Rules.talents.arrive(b,source)
  Rules.talents.arrive(b,target)
  return true
end

Status[239]=function(b,source,target) -- Gastro Acid
  if b.stages[target].suppressed or of(b,target)==121 then return false end
  b.stages[target].suppressed=true
  Lines.tell(b,"suppressed",target)
  return true
end

-- ------- conditions

Status[120]=function(b,source,target) -- Attract
  return Rules.canLove(b,source,target) and Rules.love(b,source,target)
end

Status[107]=function(b,source,target) -- Nightmare
  if target.status~=2 or b.stages[target].nightmare then return false end
  b.stages[target].nightmare=true
  Lines.tell(b,"nightmare",target)
  return true
end

Status[216]=function(b,source,target) -- Miracle Eye
  b.stages[target].eyed=true
  Lines.tell(b,"identified",target)
  return true
end

Status[232]=function(b,source,target) -- Embargo
  if of(b,target)==121 then return false end
  return mark("embargo",5,"embargo")(b,source,target)
end

Status[285]=function(b,source,target) -- Telekinesis
  local s=b.stages[target]
  if b.gravity or s.rooted or s.smacked or Rules.weighed(b,target) then return false end
  return mark("telekinesis",3,"telekinesis")(b,source,target)
end

Status[234]=function(b,source,target) -- Psycho Shift
  local kind=source.status
  if not kind or not Rules.canAfflict(b,target,min(5,kind),source) then return false end
  afflict(b,target,min(5,kind),{minTurns=kind==6 and 15 or 0},source)
  Rules.cure(b,source)
  Lines.tell(b,"cured",source)
  return true
end

Status[94]=function(b,source,target) -- Lock-On and Mind Reader
  b.stages[source].aim={at=target,turns=2}
  Lines.both(b,"aim",source,target)
  return true
end

Status[98]=function(b,source) -- Destiny Bond
  b.stages[source].bond=true
  Lines.tell(b,"bond",source)
  return true
end

Status[194]=function(b,source) -- Grudge
  b.stages[source].grudge=true
  Lines.tell(b,"grudge",source)
  return true
end

Status[100]=function(b,source,target) -- Spite
  local last=b.stages[target].last
  for _,slot in ipairs(target.moves) do
    if last and slot.id==last.id and slot.pp>0 then
      local lost=min(4,slot.pp)
      slot.pp=slot.pp-lost
      Lines.tell(b,"spite",target,last.name,lost)
      return true
    end
  end
  return false
end

Status[192]=function(b,source) -- Imprison
  local shared=false
  for _,foe in ipairs(Rules.foes(b,source)) do
    for _,one in ipairs(foe.moves) do
      for _,two in ipairs(source.moves) do shared=shared or one.id==two.id end
    end
  end
  if b.stages[source].imprison or not shared then return false end
  b.stages[source].imprison=true
  Lines.tell(b,"imprison",source)
  return true
end

-- ------- items

Status[177]=function(b,source,target) -- Trick and Switcheroo
  local mine,theirs=source.item,target.item
  if mine==0 then mine=nil end
  if theirs==0 then theirs=nil end
  if not mine and not theirs or not Rules.mayTake(b,source) or Rules.against(b,source,target)==60
    or Gear.fixed(source,mine) or Gear.fixed(target,theirs) or Gear.fixed(source,theirs) or Gear.fixed(target,mine) then
    return false
  end
  Gear.hand(b,source,theirs)
  Gear.hand(b,target,mine)
  Lines.tell(b,"swapped",source)
  if theirs then Lines.tell(b,"obtained",source,Lines.item(b,theirs)) end
  if mine then Lines.tell(b,"obtained",target,Lines.item(b,mine)) end
  b.stages[source].choice,b.stages[target].choice=nil,nil
  return true
end

Status[323]=function(b,source,target) -- Bestow
  local id=source.item
  if not id or id==0 or target.item and target.item~=0 or Gear.fixed(source,id) or Gear.fixed(target,id) then return false end
  Gear.hand(b,source,nil)
  Gear.hand(b,target,id)
  Lines.both(b,"bestow",target,source,Lines.item(b,id))
  return true
end

Status[184]=function(b,source) -- Recycle
  local id=b.spent and b.spent[source]
  if source.item and source.item~=0 or not id then return false end
  source.item,b.spent[source],b.stages[source].unburdened=id,nil,nil
  Lines.tell(b,"recycle",source,Lines.item(b,id))
  return true
end

-- ------- the field and the team

Status[215]=function(b) -- Gravity
  if b.gravity then return false end
  b.gravity=5
  Lines.field(b,"gravity")
  for _,mon in ipairs(Rules.field(b)) do
    local s=b.stages[mon]
    if s.hidden=="air" or s.magnet or s.telekinesis then
      if s.hidden=="air" then Rules.land(b,mon) end
      s.magnet,s.telekinesis=nil,nil
      Lines.tell(b,"grounded",mon)
    end
  end
  return true
end

-- Used again, a room goes back to normal.
local function room(key,line)
  return function(b)
    b[key]=not b[key] and 5 or nil
    Lines.field(b,b[key] and line or line.."End")
    return true
  end
end
Status[281],Status[286]=room("wonderRoom","wonderRoom"),room("magicRoom","magicRoom")

Status[201]=function(b) -- Mud Sport
  if b.mudSport then return false end
  b.mudSport=true
  Lines.field(b,"mudSport")
  return true
end

Status[240]=function(b,source) -- Lucky Chant
  local f=side(b,source)
  if f.luckyChant then return false end
  f.luckyChant=5
  Lines.team(b,"luckyChant",source)
  return true
end

local function guard(key)
  return function(b,source)
    local f=side(b,source)
    if f[key] or not next(b.queue or {}) then return false end
    f[key]=true
    Lines.team(b,key,source)
    return true
  end
end
Status[278],Status[306]=guard("wideGuard"),guard("quickGuard")

-- ------- this turn

Status[172]=function(b,source) -- Follow Me and Rage Powder
  if not Rules.ally(b,source) then return false end
  for _,mon in ipairs(Rules.field(b)) do
    if Rules.own(b,mon)==Rules.own(b,source) then b.stages[mon].centre=nil end
  end
  b.stages[source].centre=true
  Lines.tell(b,"centre",source)
  return true
end

Status[176]=function(b,source,target) -- Helping Hand
  local mate=Rules.ally(b,source)
  if not mate or target~=mate or not Rules.pending(b,mate) then return false end
  b.stages[mate].helped=(b.stages[mate].helped or 0)+1
  Lines.tell(b,"helping",source,b:label(mate))
  return true
end

Status[183]=function(b,source) -- Magic Coat
  if not next(b.queue or {}) then return false end
  b.stages[source].coat=true
  Lines.tell(b,"magicCoat",source)
  return true
end

Status[195]=function(b,source) -- Snatch
  if not next(b.queue or {}) then return false end
  b.stages[source].snatching=true
  Lines.tell(b,"snatch",source)
  return true
end

local function reorder(line,place)
  return function(b,source,target)
    local _,at=Rules.pending(b,target)
    if not at then return false end
    local action=table.remove(b.queue,at)
    table.insert(b.queue,place(b.queue),action)
    Lines.tell(b,line,target)
    return true
  end
end
Status[300]=reorder("afterYou",function() return 1 end)
Status[315]=reorder("quash",function(queue) return #queue+1 end)

Status[307]=function(b,source) -- Ally Switch, between the two ends
  local mate
  for _,mon in ipairs(Rules.field(b)) do
    if mon~=source and Rules.own(b,mon)==Rules.own(b,source) and mon.hp>0
      and b.lanes and b.lanes[mon]==(b.format==1 and 3 or 4)-b.lanes[source] then mate=mon end
  end
  if not mate or b.format==3 or b.allyTrainer and Rules.own(b,source) or b.partner and not Rules.own(b,source) then return false end
  Lines.tell(b,"allySwitch",source,b:label(mate))
  local from,to=b.lanes[source],b.lanes[mate]
  b.lanes[source],b.lanes[mate]=to,from
  for _,list in ipairs({b.allies,b.enemies}) do table.sort(list,function(a,c) return b.lanes[a]<b.lanes[c] end) end
  return true
end

-- ------- becoming another

Status[57]=function(b,source,target) -- Transform
  if target==source then return false end
  return Rules.transform(b,source,target)
end

local unsketched={[165]=true,[166]=true,[448]=true}
Status[95]=function(b,source,target) -- Sketch
  local last,slot=b.stages[target].last,b.stages[source].slot
  if not last or unsketched[last.id] or not slot or slot.id~=166 or b.borrowed and b.borrowed[source] then return false end
  for _,known in ipairs(source.moves) do if known.id==last.id then return false end end
  slot.id,slot.pp,slot.ppUps=last.id,last.pp,nil
  Lines.tell(b,"sketch",source,last.name)
  return true
end

return Status
end
