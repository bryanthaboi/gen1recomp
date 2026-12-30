-- A Pokémon's performance: how many stars it has today for each of power,
-- skill, speed, jump and stamina (CalcBoxmonPokeathlonStars). The order is the
-- Summary's; Stats.course turns it into the one the events use.
local Binary=require("src.import.gen5.Binary")
local Data=require("src.core.game4.pokeathlon.Data")
local Identity=require("src.core.game4.Identity")
local Stats={}
Stats.names={"power","skill","speed","jump","stamina"}
-- Where each is in the file, and in a course.
local filed={0,3,4,2,1}
local limits={{-120,-4},{-80,-3},{-40,-2},{-15,-1},{14,0},{39,1},{79,2},{119,3}}

local function stars(score)
  for _,v in ipairs(limits) do if score<=v[1] then return v[2] end end
  return 4
end

-- The file of a species: base, lowest and highest stars, and its size: whether
-- it is tall, how wide it is to bump into (1 to 3), its height (1 to 3) and
-- how large its picture is (1 to 3).
function Stats.base(cart,species,form)
  local member=Data.reader(cart,"pokeathlon.records").u16(require("src.core.game4.Species").base(species)*2)+(form or 0)
  local r=Binary.reader(cart:member("a/1/6/9",member))
  local out={base={},low={},high={},course={},tall=r.u8(5)~=0,wide=r.u8(6),height=r.u8(7),size=r.u8(8)}
  for i,at in ipairs(filed) do
    out.base[i],out.low[i],out.high[i]=r.u8(at),r.u8(9+at*2),r.u8(10+at*2)
    out.course[at+1]=out.base[i]
  end
  return out
end

-- juice is what an Aprijuice left it, a number of -128 to 127 for each. One
-- that is in a Box has none. day is the day of the month.
-- Each result is {stars, change} with change -1, 0 or 1 against its usual.
function Stats.today(cart,record,juice,day)
  day=day or os.date("*t").day
  local base,out=Stats.base(cart,record.species,record.form),{file=nil}
  local natures,nature=Data.reader(cart,"pokeathlon.natures"),Identity.nature(record)
  local pid=record.pid or 0
  for i=1,5 do
    local digit=math.floor(pid/10^(i-1))%10
    local luck=(digit+(day+8-i)*(day+i+2))%10
    local score=Data.s8(natures.u8(nature*5+i-1))+2*luck-9
    local n=base.base[i]+stars(score+(juice and juice[i] or 0))
    n=math.max(base.low[i],math.min(base.high[i],n))
    out[i]={stars=n,change=n<base.base[i] and -1 or n>base.base[i] and 1 or 0}
  end
  out.file=base
  return out
end

-- Today's stars as a course has them: power, stamina, jump, skill, speed.
function Stats.course(today)
  local out={}
  for i,at in ipairs(filed) do out[at+1]=today[i].stars end
  return out
end

-- The five stars of a row as poses of their picture: 0 usual, 1 gained, 2 lost,
-- 3 empty, false for one it can never have. Even no stars at all is drawn as one.
function Stats.row(today,i)
  local out,v={},today[i]
  for n=0,4 do
    out[n+1]=n<=today.file.high[i] and (n>v.stars and 3 or v.change==0 and 0 or v.change>0 and 1 or 2)
  end
  return out
end

return Stats
