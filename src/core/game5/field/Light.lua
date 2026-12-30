-- Overlay 21 0x021a0458 moves the light of the area through the day. a/0/1/3
-- names a table of a/0/6/1 per area, with 15 records of 52 bytes.
local Binary=require("src.import.gen5.Binary")
local Clock=require("src.core.game5.Clock")
local Light={areas="area_tables",tables="a/0/6/1"}
local floor,min=math.floor,math.min

-- ARM9 0x0209e054.
local hours={{5,10,17,20,0},{4,9,19,21,0},{6,10,17,20,0},{7,11,17,19,0}}
local function rgb(c) return {c%32,floor(c/32)%32,floor(c/1024)%32} end

local function record(r,at)
  local lamps={}
  for i=0,3 do
    local x,y,z=r.s16(at+16+i*6),r.s16(at+18+i*6),r.s16(at+20+i*6)
    local len=math.sqrt(x*x+y*y+z*z)
    lamps[i+1]={on=r.u8(at+4+i)~=0,color=rgb(r.u16(at+8+i*2)),
      dir=len>0 and {x/len,y/len,z/len} or {0,0,0}}
  end
  return lamps
end

function Light.table(cart,path,member)
  local r=Binary.reader(cart:member(path,member))
  assert(r.size>0 and r.size%52==0,"Invalid light table")
  local list={member=member}
  for i=0,r.size/52-1 do
    list[i+1]={zone=r.u16(i*52),minutes=r.s16(i*52+2),fog=rgb(r.u16(i*52+48)),lamps=record(r,i*52)}
  end
  return list
end

-- 0x021a07b4: the first record that ends after now.
function Light.pick(list,season,now)
  local before=0
  for i,entry in ipairs(list) do
    local limit=hours[season][entry.zone+1]*60+entry.minutes
    if before<=now and limit>now then return i end
    before=limit
  end
  return 1
end

local function area(field,zone,season,byte)
  if not field.lightAreas then field.lightAreas=field.cart:member(Light.areas,0) end
  return field.lightAreas:byte((zone.area+(zone.indoor and 0 or season-1))*10+byte+1)
end

function Light.member(field,zone,season)
  return assert(area(field,zone,season,7),"Missing area light")
end

-- ARM9 0x020140d8.
function Light.outdoors(field,zone,season) return area(field,zone,season,6)~=0 end

local function step(a,b,t)
  local v=(b-a)*t
  return a+(v<0 and -floor(-v+1e-6) or floor(v+1e-6))
end

-- 0x021a0980 blends the old record into the new one over 60 ticks.
function Light.mix(from,to,t)
  if t>=1 then return to end
  local out={}
  for i=1,4 do
    local a,b=from[i],to[i]
    local lamp={on=b.on,color={},dir={}}
    local len=0
    for k=1,3 do
      lamp.color[k]=step(a.color[k],b.color[k],t)
      lamp.dir[k]=a.dir[k]+(b.dir[k]-a.dir[k])*t
      len=len+lamp.dir[k]^2
    end
    len=math.sqrt(len)
    if len>0 then for k=1,3 do lamp.dir[k]=lamp.dir[k]/len end end
    out[i]=lamp
  end
  return out
end

-- 0x021a0a50 gives all four lights one color and keeps their directions.
function Light.paint(lamps,color)
  local out={}
  for i,lamp in ipairs(lamps) do out[i]={on=lamp.on,color=color,dir=lamp.dir} end
  return out
end

function Light.current(field,p,season,time)
  local zone=field:zone(p.map)
  local member=Light.member(field,zone,season)
  local date=Clock.date(p)
  local now=date.hour*60+date.min
  local s=field.dayLight
  if s then s.time=time end
  if not s or s.list.member~=member then
    s={list=Light.table(field.cart,Light.tables,member)}
    s.time,s.season,s.minute,s.index=time,season,now,Light.pick(s.list,season,now)
    s.shown=s.list[s.index].lamps
    field.dayLight=s
    return s.shown
  end
  if s.minute~=now or s.season~=season then
    s.season,s.minute=season,now
    local index=Light.pick(s.list,season,now)
    if index~=s.index then s.index,s.from,s.at=index,s.shown,time end
  end
  if s.from then
    local t=min(1,math.max(0,floor((time-s.at)*30+1e-6))/60)
    s.shown=Light.mix(s.from,s.list[s.index].lamps,t)
    if t==1 then s.from=nil end
  end
  return s.shown
end

-- ARM9 0x0204fbc4 draws people with one material: diffuse 31, ambient and
-- specular 16, emission 9, light 0 and a normal 50 degrees up.
function Light.person(lamps)
  local lamp,out=lamps[1],{}
  local dot=lamp.on and math.max(0,-(0.7656*lamp.dir[2]+0.6426*lamp.dir[3])) or 0
  for k=1,3 do
    local c=lamp.on and lamp.color[k] or 0
    out[k]=min(31,9+floor((c*31*dot+c*16+c*16*0.64)/32+1e-3))
  end
  return out
end

-- The geometry engine's vertex color, one of 32 levels per channel.
-- It adds every light before dropping the fraction.
function Light.level(lamps,mask,diffuse,ambient,emission,n)
  local out={}
  for k=1,3 do
    local c=emission[k]
    for i,lamp in ipairs(lamps) do
      if floor(mask/2^(i-1))%2==1 and lamp.on then
        local dot=math.max(0,-(n[1]*lamp.dir[1]+n[2]*lamp.dir[2]+n[3]*lamp.dir[3]))
        c=c+lamp.color[k]*(diffuse[k]*dot+ambient[k])/32
      end
    end
    out[k]=min(31,floor(c+1e-3))
  end
  return out
end

return Light
