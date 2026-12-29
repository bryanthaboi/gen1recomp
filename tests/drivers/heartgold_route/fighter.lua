-- How the route player fights. It reads the battle as a careful player would
-- know it, asks the game's own damage rules what each move would do on an
-- average day, and picks one order: attack, medicine, a switch or a revive.
-- It never writes to the battle: every forecast works on copies.
local Rules=require("src.core.game4.battle.Rules")
local Roster=require("src.core.game4.battle.Roster")
local Inventory=require("src.core.game4.Inventory")
local Fighter={}

-- HP items from the plainest to the best, and what each gives back.
local drinks={{17,20},{43,20},{26,50},{30,50},{31,60},{32,80},{33,100},{25,200},{24,999},{23,999}}
local cures={sleep={21,150,27,157,54,36,42,23},freeze={20,153,27,157,54,36,42,23},
  paralyze={22,149,27,157},burn={19,152,27,157},poison={18,151,27,157},toxic={18,151,27,157}}
local revives={28,29}
-- Moves that rest or charge for a turn, and those that end their user.
local slow={[13]=true,[19]=true,[63]=true,[76]=true,[91]=true,[130]=true,[143]=true,[291]=true,
  [307]=true,[308]=true,[338]=true,[340]=true,[416]=true,[439]=true,[459]=true,[467]=true}
local last={[120]=true,[153]=true}
local lulls={[47]=true,[79]=true,[95]=true,[142]=true,[147]=true,[281]=true,[320]=true}
local mending={[105]=true,[135]=true,[208]=true,[234]=true,[235]=true,[236]=true,[303]=true,[355]=true}

-- What battles are fought in. Older battles only know rain.
function Fighter.weather(b) return b.weather or b.rain and "rain" or nil end

-- One level of tables is copied too, and two of the conditions: stages, PP
-- and counters are changed in place by the rules. Moves stay the same objects.
local copy
function copy(mon)
  local out={}
  local base=getmetatable(mon)
  if base and base.__index then
    for k,v in pairs(copy(base.__index)) do out[k]=v end
  end
  for k,v in pairs(mon) do
    if type(v)=="table" and k~="moves" and k~="growth" and k~="original" then
      local t={}
      for i,e in pairs(v) do
        t[i]=e
        if k=="volatile" and type(e)=="table" then
          t[i]={}
          for j,x in pairs(e) do t[i][j]=x end
        end
      end
      v=t
    end
    out[k]=v
  end
  return out
end

-- Hits, no critical hit, and the middle of every other roll.
local function average(n) return n==100 and 1 or math.ceil(n/2) end
-- What one use takes from the target: how much counting the misses, and how
-- much when it hits. Not cut off at the HP that are left.
function Fighter.damage(user,target,m,weather)
  if not m or m.category==2 then return 0,0 end
  local a,t=copy(user),copy(target)
  -- Nothing stands in the way of the forecast itself.
  a.hp,t.hp=math.max(1,a.hp),t.maxHp
  local state=t.volatile or t
  state.protected=nil
  -- Sucker Punch needs a target that is about to attack, as it will be.
  state.pending={category=0}
  local ok,why=pcall(Rules.attack,a,t,m,average,
    {cart=Fighter.game and Fighter.game.cart,rain=weather=="rain",weather=weather,skipStatus=true,alreadySpent=true})
  if not ok then
    print(("  No forecast for move %s: %s"):format(tostring(m.id),tostring(why)))
    return m.power/4,m.power/4
  end
  local dealt=math.max(0,t.maxHp-t.hp)
  local aim=(user.stages and user.stages.accuracy or 0)-(target.stages and target.stages.evasion or 0)
  local rate=m.accuracy>0 and m.accuracy/100*(aim<0 and 3/(3-aim) or (3+aim)/3) or 1
  return dealt*math.min(1,rate)*(slow[m.id] and 0.5 or 1),dealt
end

function Fighter.usable(mon,m)
  return not m.key or (mon.pp[m.key] or 0)>0 and not Rules.moveBlocked(mon,m)
end

-- The move that ends the fight soonest. Of those that would end it now, the
-- surest one, then the one with the most PP left. Also what it takes, with
-- and without its misses.
function Fighter.best(user,target,weather,moves)
  local pick,most,hard,score=nil,0,0,-1
  for i,m in ipairs(moves or user.moves) do
    if Fighter.usable(user,m) then
      local d,dealt=Fighter.damage(user,target,m,weather)
      local w=d
      if dealt>=target.hp then
        w=target.hp+(m.accuracy>0 and m.accuracy or 101)+(m.key and user.pp[m.key] or 0)/100
      end
      -- Going down with the foe is worth it only if nothing else works.
      if last[m.id] then w,d=w/50,d/50 end
      hard=math.max(hard,dealt)
      if w>score then pick,most,score=i,d,w end
    end
  end
  return pick,most,hard
end

function Fighter.faster(a,b)
  return Rules.stat(a,"speed")*(a.status=="paralyze" and 0.25 or 1)
    >Rules.stat(b,"speed")*(b.status=="paralyze" and 0.25 or 1)
end

-- The hardest hit to expect from a foe. One that can put its target to sleep
-- will also use what only works then.
function Fighter.threat(foe,ally,weather)
  local _,_,most=Fighter.best(foe,ally,weather)
  if ally.status then return most end
  for _,m in ipairs(foe.moves) do
    if lulls[m.id] and Fighter.usable(foe,m) then
      local _,_,n=Fighter.best(foe,setmetatable({status="sleep"},{__index=ally}),weather)
      return math.max(most,n)
    end
  end
  return most
end

-- A duel from here on: what each side takes with a blow, also once it is down
-- to a third (Blaze and its like), the turns the ally needs and the blows it
-- gets in before it falls. hp is what the ally starts with.
function Fighter.duel(ally,foe,weather,hp,moves)
  hp=hp or ally.hp
  local function at(mon,n) return setmetatable({hp=math.max(1,math.min(mon.hp,math.floor(n)))},{__index=mon}) end
  local _,mine=Fighter.best(ally,foe,weather,moves)
  local _,weak=Fighter.best(at(ally,ally.maxHp/3),foe,weather,moves)
  local d={mine=mine,mineLow=weak,first=Fighter.faster(ally,foe),foeHp=foe.hp,foeThird=foe.maxHp/3,
    maxHp=ally.maxHp,
    -- A little over the average, and no hope of a miss.
    theirs=Fighter.threat(foe,ally,weather)*1.1,theirsLow=Fighter.threat(at(foe,foe.maxHp/3),ally,weather)*1.1}
  d.need=mine>0 and math.ceil(foe.hp/mine) or math.huge
  function d.blows(left)
    local foeHp,n=foe.hp,0
    if left<=0 or mine<=0 then return 0 end
    while n<99 do
      if d.first then foeHp=foeHp-Fighter.mine(d,left);n=n+1 end
      if foeHp<=0 then break end
      left=left-Fighter.theirs(d,foeHp)
      if left<=0 then return n end
      if not d.first then foeHp=foeHp-Fighter.mine(d,left);n=n+1 end
      if foeHp<=0 then break end
    end
    d.left=left
    return math.huge
  end
  d.got=d.blows(hp)
  d.wins=d.got==math.huge
  return d
end
function Fighter.mine(d,hp) return hp*3<=d.maxHp and d.mineLow or d.mine end
function Fighter.theirs(d,foeHp) return foeHp<=d.foeThird and d.theirsLow or d.theirs end

-- How well someone does against a foe: above 1 it wins, with the HP it keeps,
-- below 1 it is the part of the foe it takes along.
function Fighter.rate(ally,foe,weather,hp)
  local d=Fighter.duel(ally,foe,weather,hp)
  if d.wins then return 1+math.max(0,d.left)/ally.maxHp end
  return d.mine>0 and math.min(0.99,d.got*d.mine/foe.hp) or 0
end

-- Looks a duel through to its end, turn by turn: hit, or drink one of the two
-- best kinds in the bag. Returns the first thing to do on the way that wins
-- with the least medicine ("hit" or an item), or nil if none wins.
function Fighter.course(p,ally,d)
  if d.wins then return "hit" end
  if d.mine<=0 then return end
  local kinds={}
  for i=#drinks,1,-1 do
    local n=Inventory.count(p,drinks[i][1])
    if n>0 and #kinds<2 then
      kinds[#kinds+1]={id=drinks[i][1],gives=drinks[i][2],left=math.min(n,8),cost=math.min(ally.maxHp,drinks[i][2])}
    end
  end
  local known={}
  local function look(hp,foeHp,a,b,depth)
    if depth>24 then return end
    hp,foeHp=math.floor(hp),math.ceil(foeHp)
    local key=hp..":"..foeHp..":"..a..":"..b
    if known[key]~=nil then return known[key] or nil,key end
    known[key]=false
    local best,first
    local function offer(cost,what)
      if cost and (not best or cost<best) then best,first=cost,what end
    end
    local blow=foeHp-(d.first and Fighter.mine(d,hp) or 0)
    if blow<=0 then offer(0,"hit")
    else
      local left=hp-Fighter.theirs(d,blow)
      if left>0 then
        blow=blow-(d.first and 0 or Fighter.mine(d,left))
        if blow<=0 then offer(0,"hit") else offer(look(left,blow,a,b,depth+1),"hit") end
      end
    end
    for i,kind in ipairs(kinds) do
      local used=i==1 and a or b
      local after=math.min(ally.maxHp,hp+kind.gives)-Fighter.theirs(d,foeHp)
      -- Only what leaves more than there was is worth a turn.
      if used<kind.left and after>hp then
        local cost=look(after,foeHp,a+(i==1 and 1 or 0),b+(i==2 and 1 or 0),depth+1)
        offer(cost and cost+kind.cost,kind.id)
      end
    end
    known[key]=best or false
    return best,first
  end
  local cost,first=look(ally.hp,d.foeHp,0,0,0)
  return cost and first
end

-- With no way to win, a drink that still buys another blow, or nil.
function Fighter.drink(p,ally,d)
  local pick,gain=nil,d.got
  for _,e in ipairs(drinks) do
    if Inventory.count(p,e[1])>0 then
      local after=d.blows(math.min(ally.maxHp,ally.hp+e[2])-d.theirs)
      if after>gain then pick,gain=e[1],after end
    end
  end
  return pick
end

-- For the field: the drink that wastes least and still fills the most.
function Fighter.sip(p,missing)
  local pick
  for _,d in ipairs(drinks) do
    if Inventory.count(p,d[1])>0 and (not pick or d[2]<=missing) then pick=d[1] end
  end
  return pick
end

function Fighter.cure(p,status)
  for _,id in ipairs(cures[status] or {}) do if Inventory.count(p,id)>0 then return id end end
end

function Fighter.revive(p)
  for _,id in ipairs(revives) do if Inventory.count(p,id)>0 then return id end end
end

-- What to buy with the money there is: a list of {item,number} from what the
-- Mart has. want.drinks is how many good drinks to own, want.cures the
-- conditions to have two cures for, want.revive one Revive.
function Fighter.basket(cart,p,items,want)
  local sold,money,list={},p.money,{}
  for _,id in ipairs(items) do sold[id]=true end
  local function take(id,n)
    local price=Inventory.price(cart,id)
    n=math.min(n,math.floor(money/price),Inventory.space(p,id))
    if n<1 then return end
    money=money-n*price
    list[#list+1]={id,n}
  end
  for _,status in ipairs(want.cures or {}) do
    local have=0
    for _,id in ipairs(cures[status]) do have=have+Inventory.count(p,id) end
    for _,id in ipairs(cures[status]) do
      if sold[id] then take(id,2-have);break end
    end
  end
  -- The drink that gives the most HP for the number wanted and the money left.
  -- More than the lead can hold is wasted.
  local pick,number,most,full=nil,0,0,p.party[1].maxHp or 50
  for _,d in ipairs(drinks) do
    if sold[d[1]] then
      local need=want.drinks or 0
      for _,e in ipairs(drinks) do if e[2]>=d[2] then need=need-Inventory.count(p,e[1]) end end
      local n=math.min(need,math.floor(money/Inventory.price(cart,d[1])))
      local gives=n*math.min(d[2],full)
      if gives>most then pick,number,most=d[1],n,gives end
    end
  end
  if pick then take(pick,number) end
  if want.revive and sold[28] and not Fighter.revive(p) then take(28,1) end
  return list
end

-- How much medicine there is, for the log.
function Fighter.supply(p)
  local n=0
  for _,d in ipairs(drinks) do n=n+Inventory.count(p,d[1]) end
  return n
end

-- Everyone who could come in: {index,mon,rate,full}, best first. free is a
-- change that costs no turn; otherwise they take a hit while they come in.
-- full is what they would be worth with all their HP.
function Fighter.bench(b,foe,free)
  local out={}
  for i,record in ipairs(b.player.party) do
    if Roster.eligible(record) and not b:isActiveSlot(i) then
      local mon=Roster.mon(b.cart,record)
      local hp=mon.hp
      if not free then hp=hp-Fighter.threat(foe,mon,Fighter.weather(b))*1.1 end
      out[#out+1]={index=i,mon=mon,rate=hp>0 and Fighter.rate(mon,foe,Fighter.weather(b),hp) or -1,
        full=mon.hp<mon.maxHp and Fighter.rate(mon,foe,Fighter.weather(b),mon.maxHp) or -1}
    end
  end
  table.sort(out,function(x,y)
    if x.rate~=y.rate then return x.rate>y.rate end
    return x.index<y.index
  end)
  return out
end

-- The one to mend while somebody else stands in front: worth clearly more
-- with all its HP than anybody is now.
local function patient(bench)
  local pick
  for _,m in ipairs(bench) do
    if m.full>bench[1].rate+0.1 and m.rate<1.3 and (not pick or m.full>pick.full) then pick=m end
  end
  return pick
end

-- Who comes in for one that fainted. If the best is hurt and there is
-- medicine, somebody weaker holds the foe up while it is mended.
function Fighter.replacement(b,foe)
  local bench=Fighter.bench(b,foe,true)
  local best,hurt=bench[1],patient(bench)
  if not best or b.double then return best end
  if hurt and best.rate<=1 and Fighter.sip(b.player,hurt.mon.maxHp-hurt.mon.hp) then
    local stand
    for _,m in ipairs(bench) do
      if m~=hurt and (not stand or m.mon.level<stand.mon.level) then stand=m end
    end
    return stand or best
  end
  return best
end

-- The order for the active Pokémon. state remembers what was already tried
-- against this foe, so nobody is swapped to and fro.
function Fighter.order(b,state)
  local p,ally=b.player,b.ally
  local foes=b.double and b:livingFoes() or {{mon=b.foe}}
  local target,plan,best=1,nil,nil
  for i,f in ipairs(foes) do
    local d=Fighter.duel(ally,f.mon,Fighter.weather(b),nil,b.moves)
    -- The one that falls soonest, then the one that hits hardest.
    local w=(d.need<math.huge and 100/d.need or 0)+d.theirs/ally.maxHp
    if not best or w>best then target,plan,best=i,d,w end
  end
  local foe=foes[target].mon
  -- Both foes of a double battle may pick the same target.
  if b.double and #foes>1 then
    local other=Fighter.duel(ally,foes[3-target].mon,Fighter.weather(b),nil,b.moves).theirs
    plan.theirs,plan.theirsLow=plan.theirs+other/2,plan.theirsLow+other/2
    plan.got=plan.blows(ally.hp)
    plan.wins=plan.got==math.huge
  end
  local move=Fighter.best(ally,foe,Fighter.weather(b),b.moves) or 1
  local attack={kind="fight",move=move,target=target,foe=foe}
  -- Paralysis only counts once it has cost a few turns in a row.
  local idle=state.idle and state.idle.ally==ally and state.idle.turns or 0
  local asleep=ally.status=="sleep" or ally.status=="freeze" or ally.status=="paralyze" and idle>=2
  if ally.status and (asleep or idle>=1) and plan.got>1 then
    local id=Fighter.cure(p,ally.status)
    if id then return {kind="item",id=id,member=b.active,cures=true},plan end
  end
  local course=not asleep and Fighter.course(p,ally,plan)
  if course=="hit" then return attack,plan end
  -- Out of danger for now: hit on, and heal when the next blow would tell.
  local urgent=plan.got<=1 and not plan.wins
  if urgent or course then
    for i,m in ipairs(b.moves) do
      if mending[m.id] and m.key and Fighter.usable(ally,m) and ally.maxHp/2>plan.theirs*1.2 then
        return {kind="fight",move=i,target=target,foe=foe},plan
      end
    end
  end
  if course then return {kind="item",id=course,member=b.active},plan end
  -- Someone else may do better, but only once for each foe and only if the
  -- hit on the way in is worth it.
  local free=not b.tutorialMode and not Rules.trappedBy(ally,b.double and b.foes or b.foe,false)
  if free and not (state.swaps[foe] and state.swaps[foe]>=2) and (urgent or plan.need>=5 or asleep or b.trainer and plan.got<plan.need) then
    local here=asleep and 0 or Fighter.rate(ally,foe,Fighter.weather(b))
    local next=Fighter.bench(b,foe)[1]
    if next and (next.rate>1.2 or idle>=2 and next.rate>0.6) and here<=1 and not (b.double and b.pendingSwitchSlot==next.index) then
      return {kind="switch",member=next.index,foe=foe},plan
    end
  end
  local drink=urgent and Fighter.drink(p,ally,plan)
  if free and urgent and b.trainer and not b.double then
    -- Nothing here turns it. Somebody weaker can stand in while the best of
    -- the team is mended, which costs no hit. That has to buy a blow, or the
    -- stand-ins are gone when they are needed.
    local bench=Fighter.bench(b,foe)
    local here=Fighter.rate(ally,foe,Fighter.weather(b),ally.maxHp)
    local ace=plan.blows(ally.maxHp)>plan.got and Fighter.sip(p,ally.maxHp-ally.hp)
    for _,m in ipairs(bench) do if m.full>=here or m.rate>=here then ace=nil end end
    if ace and bench[1] then
      local stand
      for _,m in ipairs(bench) do
        if not stand or m.mon.level<stand.mon.level then stand=m end
      end
      return {kind="switch",member=stand.index,foe=foe},plan
    end
  end
  if not plan.wins and b.trainer and not b.double then
    local hurt=patient(Fighter.bench(b,foe,true))
    local id=hurt and hurt.full>Fighter.rate(ally,foe,Fighter.weather(b),ally.maxHp)
      and Fighter.sip(p,hurt.mon.maxHp-hurt.mon.hp)
    if id then return {kind="item",id=id,member=hurt.index},plan end
  end
  if drink then return {kind="item",id=drink,member=b.active},plan end
  -- Falling anyway: bring back the strongest who fainted, for afterwards.
  if urgent and not b.double then
    local id,strong=Fighter.revive(p),nil
    for i,record in ipairs(p.party) do
      if id and not record.egg and record.hp<=0 and record.level>ally.level
          and (not strong or record.level>p.party[strong].level) then strong=i end
    end
    if strong and not state.revived[strong] then
      return {kind="item",id=id,member=strong,revives=true},plan
    end
  end
  return attack,plan
end

return Fighter
