-- What the Frontier keeps in p.frontier (frontier_save.c, frontier_data.c):
--   points     Battle Points
--   stats      the records of all five places, by the original's number
--   flags      0, 1, 13 trophies taken, 4 losses at a Wi-Fi rank, 5 Battle Room, 8 to 14 a streak goes on
--              in the Tower, 16 to 35 in the other places (Save.going)
--   rounds     sets of seven won in a row in the Tower, by mode
--   seed       the Tower's number of the day
--   species    the Hall's records with each species, by kind of challenge
--   wifi       the Wi-Fi Battle Rooms, see Wifi.lua
--   challenge  the one that was broken off by saving. The five places share it.
local Profile = require("src.core.game4.Profile")
local Records = require("src.core.game4.Records")
local Save = {most=9999}
local max, min = math.max, math.min

function Save.of(p) return Profile.get(p,"frontier") end

local function part(p,name)
  local saved=Save.of(p)
  if type(saved[name])~="table" then saved[name]={} end
  return saved[name]
end

-- a*b+c with 32 bits, as the original's generators need it.
function Save.step(value,factor,add)
  local low=value%65536
  return (((value-low)/65536*factor)%65536*65536+low*factor+add)%4294967296
end

-- ------- Battle Points

function Save.points(p) return Save.of(p).points end
function Save.give(p,n)
  local saved=Save.of(p)
  saved.points=min(Save.most,saved.points+n)
  return saved.points
end
function Save.take(p,n)
  local saved=Save.of(p)
  saved.points=max(0,saved.points-n)
  return saved.points
end

-- ------- records

function Save.stat(p,id) return part(p,"stats")[tostring(id)] or 0 end
function Save.setStat(p,id,value)
  value=max(0,min(Save.most,value))
  part(p,"stats")[tostring(id)]=value>0 and value or nil
  return value
end
function Save.addStat(p,id,n) return Save.setStat(p,id,Save.stat(p,id)+n) end
function Save.raiseStat(p,id,value)
  if Save.stat(p,id)<value then Save.setStat(p,id,value) end
end

function Save.flag(p,n) return part(p,"flags")[tostring(n)]==true end
function Save.setFlag(p,n,on) part(p,"flags")[tostring(n)]=on and true or nil end

-- Whether a streak goes on in "factory" (level*4+type, level 1 is open),
-- "hall", "castle" or "arcade" (type).
local streaks={factory=16,hall=24,castle=28,arcade=32}
function Save.going(p,place,index) return Save.flag(p,streaks[place]+index) end
function Save.setGoing(p,place,index,on) Save.setFlag(p,streaks[place]+index,on) end

-- The streak and what counts only as long as it goes on. The records stay.
local lost={
  factory=function(index) local at=10+index%4*8+math.floor(index/4)*4 return {at+1,at+3} end,
  hall=function(type) return {35+type*12} end,
  castle=function(type) return {71+type*8,72+type*8} end,
  arcade=function(type) return {95+type*2} end,
}
function Save.stop(p,place,index)
  Save.setGoing(p,place,index,false)
  if index%4==3 then return end -- with a friend on another system
  for _,id in ipairs(lost[place](index)) do Save.setStat(p,id,0) end
  if place=="castle" then for i=0,2 do Save.setStat(p,75+index*8+i,1) end end
end

-- kind is 0 single, 1 double or 2 with a partner.
function Save.species(p,kind,species)
  local best=part(p,"species")[kind.."/"..species]
  return type(best)=="number" and best or 0
end
function Save.raiseSpecies(p,kind,species,value)
  value=min(Save.most,value)
  if Save.species(p,kind,species)>=value then return false end
  part(p,"species")[kind.."/"..species]=value
  return true
end

-- ------- the Tower's rounds and its number

function Save.round(p,mode) return part(p,"rounds")[tostring(mode)] or 0 end
function Save.setRound(p,mode,value)
  part(p,"rounds")[tostring(mode)]=value>0 and min(65534,value) or nil
end

-- BattleTower_InitSeed: a new number each day. The original takes it from the
-- friend group's, which this port doesn't count up.
function Save.seed(p)
  local saved=Save.of(p)
  local today=tostring(p.day or 0)
  if not saved.seed or saved.seedDay~=today then
    local group=math.random(0,65535)*65536+math.random(0,65535)
    saved.seed,saved.seedDay=Save.step(group,0x5D588B65,1),today
  end
  return saved.seed
end
function Save.nextSeed(p)
  local seed=Save.step(Save.seed(p),0x5D588B65,1)
  Save.of(p).seed=seed
  return seed
end

-- ------- the challenge that waits

-- What was kept for a place, or nil. data has only numbers and lists of them.
function Save.challenge(p,place)
  local kept=Save.of(p).challenge
  return type(kept)=="table" and kept.place==place and kept or nil
end
function Save.keep(p,place,data)
  data.place=place
  Save.of(p).challenge=data
end
function Save.drop(p) Save.of(p).challenge=nil end

-- ------- the counts on the Trainer Card

Save.count=Records.add

return Save
