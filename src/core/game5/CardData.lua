-- What the Trainer Card keeps besides the adventure itself, save block 0x21.
local Base64=require("src.core.Base64")
local Clock=require("src.core.game5.Clock")
local Card={size=0x600,shine=240,most=0x23f}
local floor,max,min=math.floor,math.max,math.min

-- ARM9 0x0209fb1a, text bank 191. The first eight are for boys.
Card.classes={2,50,24,17,52,74,57,15,3,49,25,18,46,65,62,14}

function Card.state(p)
  local services=require("src.core.game5.Services").care(p)
  services.card=services.card or {}
  return services.card
end

function Card.read(p) return p.services and p.services.card or {} end

local function integer(n,low,high) return type(n)=="number" and n%1==0 and n>=low and n<=high end

local function date(t)
  return type(t)=="table" and integer(t.year,2000,2099) and integer(t.month,1,12) and integer(t.day,1,31)
    and (t.hour==nil and t.min==nil or integer(t.hour,0,23) and integer(t.min,0,59))
end

local function eight(t,check)
  if t==nil then return true end
  if type(t)~="table" then return false end
  for id,v in pairs(t) do if not integer(id,1,8) or not check(v) then return false end end
  return true
end

function Card.valid(c)
  if type(c)~="table" then return false end
  if c.class~=nil and not integer(c.class,1,8) or c.nature~=nil and not integer(c.nature,0,24)
    or c.moving~=nil and c.moving~=true or c.seen~=nil and not integer(c.seen,0,8589934591)
    or c.began~=nil and not date(c.began) or c.debut~=nil and not date(c.debut)
    or not eight(c.dates,date)
    or not eight(c.shine,function(n) return integer(n,0,Card.most) end) then return false end
  if c.signature~=nil then
    if type(c.signature)~="string" or #c.signature~=2048 then return false end
    local ok,bytes=pcall(Base64.decode,c.signature)
    if not ok or type(bytes)~="string" or #bytes~=Card.size then return false end
  end
  return true
end

local function today(p)
  local d=Clock.date(p)
  return {year=max(2000,min(2099,d.year)),month=d.month,day=d.day,hour=d.hour,min=d.min}
end

function Card.begin(p) Card.state(p).began=today(p) end
-- Overlay 205 0x021b9b04, only from the second ending.
function Card.famed(p)
  local c=Card.state(p)
  c.debut=c.debut or today(p)
end

function Card.badge(p,id)
  local c=Card.state(p)
  c.dates,c.shine=c.dates or {},c.shine or {}
  if not c.dates[id] then c.dates[id]=today(p) end
  c.dates[id].hour,c.dates[id].min=nil,nil
  c.shine[id]=Card.shine
  -- ARM9 0x02008a7c
  c.seen=Card.now(p)
end

function Card.debut(p)
  local log=p.services and p.services.postgame and p.services.postgame.hallOfFame
  return Card.read(p).debut or log and log[1] or nil
end

function Card.now(p) return max(0,os.time()+(p.clock and p.clock.offset or 0)) end

-- Overlay 111 0x021c8208. A Badge loses two points an hour.
function Card.fade(p)
  local c=Card.read(p)
  local hours=c.seen and max(0,floor((Card.now(p)-c.seen)/3600)) or 0
  local out={}
  for id=1,8 do out[id]=max(0,(c.shine and c.shine[id] or 0)-2*hours) end
  return out
end

function Card.polished(p,shine)
  local c=Card.state(p)
  c.shine,c.seen={},Card.now(p)
  for id=1,8 do c.shine[id]=shine[id]>0 and shine[id] or nil end
end

-- One bit for each pixel in rows of 24 tiles, overlay 111 0x021c5958.
local function spot(x,y)
  return (floor(y/8)*24+floor(x/8))*8+y%8,x%8
end

function Card.ink(c)
  local ink,bytes={},c.signature and Base64.decode(c.signature)
  if not bytes then return ink end
  for y=0,63 do
    for x=0,191 do
      local at,bit=spot(x,y)
      if floor(bytes:byte(at+1)/2^bit)%2==1 then ink[y*192+x]=true end
    end
  end
  return ink
end

function Card.sign(p,ink)
  local bytes={}
  for i=1,Card.size do bytes[i]=0 end
  for at in pairs(ink) do
    local byte,bit=spot(at%192,floor(at/192))
    bytes[byte+1]=bytes[byte+1]+2^bit
  end
  for i,b in ipairs(bytes) do bytes[i]=string.char(b) end
  Card.state(p).signature=next(ink) and Base64.encode(table.concat(bytes)) or nil
end

local function record(p,...)
  local all=p.services and p.services.postgame and p.services.postgame.records or {}
  local sum=0
  for _,id in ipairs({...}) do sum=sum+(all[id] or 0) end
  return min(999999999,sum)
end

-- Overlay 10 0x0216f40c, record numbers from 0x02172620.
function Card.records(p)
  local institute=p.services and p.services.activities and p.services.activities.institute or {}
  return {linked=record(p,12,13,16,17,36,37,90),battles=record(p,13,17,37),wins=record(p,14,18,38),
    losses=record(p,15,19,39),trades=record(p,12,16,36,90),wild=record(p,5),trainers=record(p,6),
    feelings=min(9999,record(p,113)),shows=min(9999,record(p,114,116)),transfer=min(999,record(p,120)),
    score=min(9999,institute.score or 0),tested=record(p,121)>0 or (institute.score or 0)>0}
end

-- ARM9 0x0200d0ac
function Card.seen(p)
  local n=0
  for id,seen in pairs(p.seen) do if seen and (p.nationalDex or tonumber(id)>=494) then n=n+1 end end
  return n
end

-- Overlay 10 0x0216f830. The Entralink's levels would add a sixth color.
function Card.rank(g)
  local p=g.player
  local activities=p.services and p.services.activities or {}
  local best,rank=activities.best or {},0
  if p.flags[0x960] then rank=1 end
  if select(3,require("src.core.game5.DexEvaluation").report(g,1)) then rank=rank+1 end
  if (best[68] or 0)>=49 and (best[70] or 0)>=49 then rank=rank+1 end
  if #require("src.core.game5.activities.MusicalRecords").owned(activities)==100 then rank=rank+1 end
  return rank
end

return Card
