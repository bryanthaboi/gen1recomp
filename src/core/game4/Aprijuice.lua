-- Aprijuice: what the Apriblender makes of Apricorns while the player walks,
-- and what a glass of it does for a Pokémon (apricorn_box.c). The screens are
-- in src/core/game4/aprijuice.
--
-- The five flavors count from 1: spicy, sour, dry, bitter and sweet. They
-- raise Power, Stamina, Skill, Jump and Speed, in this order. Pokéathlon's
-- Stats has the same five in the same places.
local Data=require("src.core.game4.pokeathlon.Data")
local Profile=require("src.core.game4.Profile")
local Records=require("src.core.game4.Records")
local Aprijuice={slots=5,servings=3,most=63}
local floor,min,max=math.floor,math.min,math.max
local WHITE,BLACK=5,6
-- The kinds a rank can have besides 0 to 4: several flavors of about the same
-- strength, and none.
local MIXED,NONE=5,6
Aprijuice.mixed,Aprijuice.none=MIXED,NONE
-- GAME_STAT_STEPS_WALKED.
Aprijuice.steps=0
-- What the Apriblender has to say: how it works, nothing, new juice, a change.
Aprijuice.howTo,Aprijuice.quiet,Aprijuice.made,Aprijuice.changed=0,1,2,3
-- FLAG_0x997, which comes with the Apriblender.
local blender="2455"

-- The original counts in single precision.
local cell=require("ffi").new("float[1]")
local function single(v) cell[0]=v;return cell[0] end

-- ------- the save

-- queue holds the Apricorns in the Apriblender, 0 to 6. since and aged are
-- step counts: when the last one went in, and up to where the juice has aged.
Aprijuice.default={servings=0,queue={},since=0,aged=0,progress=0,news=0,mildness=0,flavors={0,0,0,0,0}}
local function whole(v,top) return type(v)=="number" and v%1==0 and v>=0 and v<=top end
local function list(v,least,most,top)
  if type(v)~="table" or #v<least or #v>most then return false end
  local count=0
  for _,n in pairs(v) do
    count=count+1
    if not whole(n,top) then return false end
  end
  return count==#v
end
function Aprijuice.valid(v)
  return type(v)=="table" and whole(v.servings,3) and whole(v.since,999999999) and whole(v.aged,999999999)
    and whole(v.progress,999999999) and whole(v.news,3) and whole(v.mildness,255)
    and list(v.queue,0,Aprijuice.slots,BLACK) and list(v.flavors,5,5,Aprijuice.most)
end

function Aprijuice.state(p) return Profile.get(p,"aprijuice") end
function Aprijuice.owned(p,color) return (p.apricorns or {})[tostring(color)] or 0 end
function Aprijuice.hasBlender(p) return p.flags~=nil and p.flags[blender]==true end

local function clear(state)
  state.mildness,state.flavors=0,{0,0,0,0,0}
end

-- The juice in the Apriblender. Without a serving left there is none, though
-- what is being made may have aged already.
function Aprijuice.own(p)
  local state=Aprijuice.state(p)
  if state.servings==0 then return {mildness=0,flavors={0,0,0,0,0}} end
  return {mildness=state.mildness,flavors={unpack(state.flavors)}}
end

-- ------- blending

-- One Apricorn more. False when there are five already.
function Aprijuice.put(p,color)
  local state=Aprijuice.state(p)
  if #state.queue>=Aprijuice.slots or Aprijuice.owned(p,color)<1 then return false end
  local steps=Records.get(p,Aprijuice.steps)
  state.queue[#state.queue+1]=color
  state.since,state.progress=steps,0
  if state.servings==0 then state.aged=steps end
  p.apricorns[tostring(color)]=p.apricorns[tostring(color)]-1
  return true
end

-- 0 for an empty Apriblender, then 1 to 3 the nearer the juice is.
function Aprijuice.stage(p)
  local state=Aprijuice.state(p)
  if #state.queue==0 then return 0 end
  return state.progress<50 and 1 or state.progress<80 and 2 or 3
end

-- The two strongest flavors, as the original's halfway sorting has them.
local function leaders(values)
  local order={1,2,3,4,5}
  for i=1,2 do
    for j=i+1,5 do
      local a,b=values[order[i]],values[order[j]]
      if a<b or a==b and order[i]>order[j] then order[i],order[j]=order[j],order[i] end
    end
  end
  return order[1],order[2]
end

-- ApricornBox_MixQueuedApricorns. An Apricorn that adds to neither of the two
-- strongest flavors takes away from the mildness. Above 100 in all the
-- strongest that did not grow gives way, except to a white one.
local function mix(cart,state)
  local deltas,v=Data.reader(cart,"pokeathlon.flavors"),state.flavors
  for _,color in ipairs(state.queue) do
    local first,second=leaders(v)
    local total,most,index,sharp=0,0,1,false
    for i=1,5 do
      local change,old=Data.s8(deltas.u8(color*5+i-1)),v[i]
      if change>0 and v[first]~=0 and first~=i and v[second]~=0 and second~=i then sharp=true end
      local new=max(0,min(Aprijuice.most,old+change))
      if (color==BLACK or new<=old) and new>most then most,index=new,i end
      v[i],total=new,total+new
    end
    if sharp then state.mildness=max(0,state.mildness-10) end
    if color~=WHITE and total>100 then v[index]=v[index]-(total-100) end
  end
  state.servings,state.queue=Aprijuice.servings,{}
end

-- ApricornBox_UpdateSteps, after each step: a point of mildness for 100 steps,
-- and the juice is ready 100 steps after the last Apricorn went in.
function Aprijuice.step(cart,p)
  local state=p.aprijuice
  if not state or #state.queue==0 and state.servings==0 then return end
  local steps=Records.get(p,Aprijuice.steps)
  local passed=steps-state.aged
  if passed>=100 then
    state.mildness=min(255,state.mildness+floor(passed/100)%256)
    state.aged=steps-passed%100
  end
  if #state.queue==0 then return end
  state.progress=steps-state.since
  if state.progress>=100 then
    state.news=state.servings>0 and Aprijuice.changed or Aprijuice.made
    mix(cart,state)
  end
end

-- A step the player begins, on foot or on the Bicycle (PlayerAvatar_CountStep
-- in player_avatar_movement.c). The Apriblender looks at the end of it.
function Aprijuice.walked(p,riding)
  Records.add(p,Aprijuice.steps)
  if riding then Records.add(p,1) end
end

function Aprijuice.days(p,days)
  local state=p.aprijuice
  if state and state.servings>0 then state.mildness=min(255,state.mildness+10*days) end
end

function Aprijuice.serve(p)
  local state=Aprijuice.state(p)
  if state.servings==0 then return end
  state.servings=state.servings-1
  if state.servings==0 then
    clear(state)
    state.aged,state.since,state.progress=0,0,0
  end
end

-- ------- tasting

-- How strong a flavor is said to be: in the first, second and third place.
local levels={{62,50,40,30,20},{40,30,20},{20,10}}
local function strength(place,amount)
  if amount==0 then return 0 end
  for i,above in ipairs(levels[place]) do if amount>above then return #levels[place]+2-i end end
  return 1
end

-- ApricornJuice_RankFlavors: order has the flavors by strength, and each of
-- the three entries is {stat, amount, strength}, stat 0 to 4, MIXED or NONE.
function Aprijuice.rank(juice)
  local v,order,count=juice.flavors,{1,2,3,4,5},0
  for i=1,5 do if v[i]>0 then count=count+1 end end
  table.sort(order,function(a,b) return v[a]>v[b] or v[a]==v[b] and a<b end)
  local function amount(i) return v[order[i]] end
  local function flavor(place,i) return {stat=order[i]-1,amount=amount(i),strength=strength(place,amount(i))} end
  local function other(stat,i,level) return {stat=stat,amount=i and amount(i) or 0,strength=level or 0} end
  local out={order=order,count=count}
  if count==0 then out[1],out[2],out[3]=other(NONE),other(0),other(0)
  elseif count==1 then out[1],out[2],out[3]=flavor(1,1),other(NONE),other(0)
  elseif count==2 then out[1],out[2],out[3]=flavor(1,1),flavor(2,2),other(NONE)
  elseif count==3 then out[1],out[2],out[3]=flavor(1,1),flavor(2,2),flavor(3,3)
  elseif amount(1)-amount(4)<=12 then
    out[1]=other(MIXED,1,amount(1)>20 and 3 or amount(1)>7 and 2 or 1)
    out[2],out[3]=other(NONE,2),other(NONE,3)
  else
    out[1],out[2]=flavor(1,1),flavor(2,2)
    out[3]=count==4 and flavor(3,5) or other(MIXED,3,1)
  end
  return out
end

function Aprijuice.richness(juice)
  local total=0
  for i=1,5 do total=total+juice.flavors[i] end
  return min(100,total)
end

-- The line of message bank 21 with the juice's name.
function Aprijuice.name(juice)
  local rank=Aprijuice.rank(juice)
  return 19+(rank.count>0 and rank.order[1] or 0)
end

-- What it tastes of: up to three lines of bank 21, each with its row.
function Aprijuice.taste(juice)
  local rank=Aprijuice.rank(juice)
  local a,b,c=rank[1],rank[2],rank[3]
  if a.stat==NONE then return {{131,0}} end
  if a.stat==MIXED then return {{127+a.strength,0}} end
  local out={{55+a.stat*6+a.strength,0}}
  if rank.count>1 then out[2]={b.stat==NONE and 122 or 85+b.stat*4+b.strength,1} end
  if rank.count>2 then
    out[3]={c.stat==NONE and 122 or c.stat==MIXED and 121 or c.strength==0 and 123+c.stat
      or 105+c.stat*3+c.strength,2}
  else out[#out+1]={122,rank.count} end
  return out
end

-- ------- drinking

-- ApricornBox_FeedAprijuice. The strongest two flavors help and the weakest
-- gives way, less so in a mild juice. Old juice counts no more.
function Aprijuice.change(juice)
  local rank,out=Aprijuice.rank(juice),{0,0,0,0,0}
  local a=rank[1].stat>=5 and rank.order[1] or rank[1].stat+1
  local b=rank[2].stat>=5 and rank.order[2] or rank[2].stat+1
  local x,y=rank[1].amount,rank[2].amount
  out[a]=floor(1.5*x)+(x>0 and 10 or 0)
  out[b]=floor(1.5*y)
  local total,mild=x+y,juice.mildness
  local tenth=single(0.1)
  local part=mild==255 and tenth or mild>=200 and single(0.2) or single(1-single(tenth*floor(mild/25)))
  local last=rank.order[5]
  out[last]=out[last]-floor(single(total*part))
  for i=1,5 do out[i]=max(-127,min(127,out[i])) end
  return out
end

-- Gives it to one of the party. The effect stays with the Pokémon until it
-- leaves the party, see forget. It also lifts its mood (MON_MOOD_MODIFIER_7).
function Aprijuice.feed(p,slot,juice)
  local mon=p.party[slot]
  mon.juice=Aprijuice.change(juice)
  mon.mood=max(-127,min(127,(mon.mood or 0)+30))
  return mon.juice
end

-- What juice left a Pokémon: five numbers of -128 to 127, for the Pokéathlon's
-- Stats, or nil. effect asks for a place in the party.
function Aprijuice.effect(p,slot) return Aprijuice.left((p.party or {})[slot]) end
function Aprijuice.left(record)
  local juice=type(record)=="table" and record.juice
  if type(juice)~="table" or #juice~=5 then return end
  for _,n in ipairs(juice) do if type(n)~="number" or n%1~=0 or n<-128 or n>127 then return end end
  return juice
end

-- The original keeps it with the place in the party, and wipes it when the
-- Pokémon goes into a Box, to the Day Care or to someone else.
function Aprijuice.forget(record) if record then record.juice=nil end end

-- ------- the screens

local function open(game,fields,done)
  return require("src.core.game4.aprijuice.App").open(game,fields,done)
end

-- From the Bag or its button: with the Apriblender there is more to do.
function Aprijuice.open(game,done)
  return open(game,{mode=Aprijuice.hasBlender(game.player) and "blender" or "view"},done)
end
-- Kurt takes some of one color, which he then has in p.kurt.
function Aprijuice.kurt(game,done) return open(game,{mode="kurt"},done) end
-- A glass from the stand (command 740). done gets whether somebody drank it.
function Aprijuice.pour(game,juice,done)
  return open(game,{mode="stand",juice={mildness=juice.mildness,flavors={unpack(juice.flavors)}}},done)
end

return Aprijuice
