-- What the Pokéathlon remembers, all in p.pokeathlon:
--   points     what the player can spend at the Dome, up to 99999
--   medals     by species: 1 Speed, 2 Power, 4 Skill, 8 Stamina, 16 Jump
--   courses    by course: total, scores (its three events) and the three mons
--   events     by event: times played and top, up to five {score,mons}
--   best       by event: the points of the best result, for the trophies
--   counts     by name, see Save.counts
--   cards      Data Cards bought, by number 0 to 26
--   daily      day, and what was bought on it by place in the list
--   statues    the winners standing in the Friendship Room
-- Every member but points may be missing. Lists by number have text keys, as
-- everywhere in a save.
local Data=require("src.core.game4.pokeathlon.Data")
local Species=require("src.core.game4.Species")
local Save={}
local max=math.max
local min=math.min

-- In the order the game keeps them. The first is in minutes.
Save.counts={"playTime","joined","first","last","bonuses","instructions","failures","jumps","points","tackles",
  "falls","dashes","switches","selfImpedes","linkJoined","linkFirst","linkLast","event0","event1","event2","event3",
  "event4","event5","event6","event7","event8","event9","eventLast","fans"}
-- What a Pokémon does in an event, each kept as a count too.
Save.deeds={"failures","jumps","points","tackles","falls","dashes","switches","selfImpedes"}

local function part(p,name)
  local all=p.pokeathlon
  if not all then all={points=0};p.pokeathlon=all end
  if not all[name] then all[name]={} end
  return all[name]
end

local function read(p,name) return p.pokeathlon and p.pokeathlon[name] or {} end

function Save.points(p) return p.pokeathlon and p.pokeathlon.points or 0 end
function Save.addPoints(p,n)
  if not p.pokeathlon then p.pokeathlon={points=0} end
  p.pokeathlon.points=max(0,min(Data.maxPoints,p.pokeathlon.points+n))
end

function Save.count(p,name) return read(p,"counts")[name] or 0 end
function Save.add(p,name,n)
  if n==0 then return end
  local counts=part(p,"counts")
  counts[name]=max(0,min(name=="playTime" and 59999 or Data.maxCount,(counts[name] or 0)+n))
end
-- The number of fans is raised and lowered by scripts, within 65535.
function Save.fans(p,n) part(p,"counts").fans=max(0,min(65535,Save.count(p,"fans")+n)) end

function Save.medals(p,species) return read(p,"medals")[tostring(species)] or 0 end
function Save.hasMedal(p,species,course) return math.floor(Save.medals(p,species)/2^course)%2==1 end
function Save.addMedal(p,species,course)
  if not Save.hasMedal(p,species,course) then
    part(p,"medals")[tostring(species)]=Save.medals(p,species)+2^course
  end
end
function Save.medalCount(p)
  local n=0
  for _,bits in pairs(read(p,"medals")) do
    for i=0,4 do n=n+math.floor(bits/2^i)%2 end
  end
  return n
end

function Save.course(p,course) return read(p,"courses")[tostring(course)] end
function Save.setCourse(p,course,record) part(p,"courses")[tostring(course)]=record end

function Save.event(p,event) return read(p,"events")[tostring(event)] or {times=0,top={}} end
function Save.record(p,event)
  local best=Save.event(p,event).top[1]
  return best and best.score
end
function Save.best(p,event) return read(p,"best")[tostring(event)] or 0 end
function Save.setBest(p,event,points) part(p,"best")[tostring(event)]=points end

-- A result as good as the one it meets goes below it.
function Save.addResult(p,event,score,mons)
  local events=part(p,"events")
  local record=events[tostring(event)] or {times=0,top={}}
  events[tostring(event)]=record
  record.times=min(Data.maxCount,record.times+1)
  local at=#record.top+1
  while at>1 and Save.beats(event,record.top[at-1].score,score) do at=at-1 end
  if at<=5 then table.insert(record.top,at,{score=score,mons=mons});record.top[6]=nil end
end
-- Whether score is better than an earlier one, or the first.
function Save.beats(event,old,score)
  if not old or old==Data.noRecord then return true end
  if Data.lowest(event) then return score<old end
  return score>old
end
-- A record keeps species and form in one number. A species of a mod has no
-- forms there, and is above all others.
local own=32768
function Save.packed(mon) return mon.species>=Species.FIRST and own+mon.species or (mon.form or 0)*1024+mon.species end
function Save.unpacked(n)
  if n>own then return n-own,0 end
  return n%1024,math.floor(n/1024)
end

function Save.card(p,n) return read(p,"cards")[tostring(n)]==true end
function Save.buyCard(p,n) part(p,"cards")[tostring(n)]=true end
-- Cards are sold in order, so the next one tells what is on offer.
function Save.nextCard(p)
  local n=0
  while n<27 and Save.card(p,n) do n=n+1 end
  return n
end

-- What was bought today, by place in the list from 0. A new day clears it.
local function today() return os.date("%Y%m%d") end
function Save.bought(p,place)
  local daily=read(p,"daily")
  return daily.day==today() and daily.bought[tostring(place)]==true
end
function Save.buyToday(p,place)
  local daily=part(p,"daily")
  if daily.day~=today() then daily.day,daily.bought=today(),{} end
  daily.bought[tostring(place)]=true
end

function Save.statues(p) return read(p,"statues") end
function Save.setStatues(p,mons)
  local list={}
  for i,mon in ipairs(mons) do list[i]={species=mon.species,form=mon.form,gender=mon.gender} end
  part(p,"statues")
  p.pokeathlon.statues=list
end

-- ------- whether a save can be read

local function whole(v,low,high) return type(v)=="number" and v%1==0 and v>=low and v<=high end
local function each(v,count,check)
  if type(v)~="table" or #v~=count then return false end
  for i=1,count do if not check(v[i]) then return false end end
  return true
end
local function keyed(v,low,high,check)
  if v==nil then return true end
  if type(v)~="table" then return false end
  for key,value in pairs(v) do
    local n=type(key)=="string" and tonumber(key)
    if not n or tostring(n)~=key or not whole(n,low,high) or not check(value) then return false end
  end
  return true
end
local function mon(v)
  return type(v)=="table" and Species.stored(v.species) and whole(v.form or 0,0,31) and whole(v.gender or 0,0,2)
    and whole(v.pid or 0,0,4294967295) and (v.shiny==nil or type(v.shiny)=="boolean")
end
local function packed(v) return whole(v,1,own+Species.MAX) and Species.stored((Save.unpacked(v))) end
local function score(v) return whole(v,0,Data.maxTotal) end
local named={}
for _,name in ipairs(Save.counts) do named[name]=true end

function Save.valid(v)
  if type(v)~="table" or not whole(v.points,0,Data.maxPoints) then return false end
  if v.counts~=nil and type(v.counts)~="table" then return false end
  for name,n in pairs(v.counts or {}) do
    if named[name] and not whole(n,0,Data.maxCount) then return false end
  end
  if v.statues~=nil and not (type(v.statues)=="table" and (#v.statues==0 or each(v.statues,3,mon))) then return false end
  if v.daily~=nil and not (type(v.daily)=="table" and type(v.daily.day)=="string"
      and type(v.daily.bought)=="table" and keyed(v.daily.bought,0,15,function(b) return b==true end)) then return false end
  for key in pairs(type(v.medals)=="table" and v.medals or {}) do
    if not Species.stored(tonumber(key)) then return false end
  end
  return keyed(v.medals,1,Species.MAX,function(n) return whole(n,0,31) end)
    and keyed(v.courses,0,4,function(r)
      return type(r)=="table" and score(r.total) and each(r.scores,3,score) and each(r.mons,3,mon)
    end)
    and keyed(v.events,0,9,function(r)
      return type(r)=="table" and whole(r.times,0,Data.maxCount) and type(r.top)=="table" and #r.top<=5
        and each(r.top,#r.top,function(e)
          return type(e)=="table" and whole(e.score,0,Data.noRecord-1) and each(e.mons,3,packed)
        end)
    end)
    and keyed(v.best,0,9,score) and keyed(v.cards,0,26,function(b) return b==true end)
end

return Save
