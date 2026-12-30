-- What a dream leaves behind: visitors in the Entree Forest (member 895) and
-- parcels at its entrance (member 885).
local Binary=require("src.import.gen5.Binary")
local Inventory=require("src.core.game5.Inventory")
local Forest={}

local deepest=281
-- Rooms of the basic forest, the entrance first.
local rooms={280,287,288,282,285,283}
Forest.parcels=20
local base,common=0x80,10480

-- Overlay 18 0x0217c37c.
local function seats(field,zone)
  return field.cart:member("forest_tables",zone==deepest and 0 or (zone==282 or zone==283 or zone==285) and 1 or 2)
end
local sizes={[281]=20,[282]=10,[283]=10,[285]=10,[280]=20,[287]=20,[288]=20}

local function integer(n,low,high) return type(n)=="number" and n%1==0 and n>=low and n<=high end

function Forest.valid(d)
  if type(d)~="table" or not integer(d.day,1,1e6) or not integer(d.area,1,7) then return false end
  for _,key in ipairs({"asleep","garden"}) do if d[key]~=nil and d[key]~=true then return false end end
  if type(d.visitors)~="table" or type(d.parcels)~="table" or #d.parcels>Forest.parcels then return false end
  local taken={}
  for key,v in pairs(d.visitors) do
    if not integer(key,1,#d.visitors) or type(v)~="table" or not integer(v.id,1,493) or not integer(v.gender,0,2)
      or not sizes[v.room] or not integer(v.seat,1,sizes[v.room]) then return false end
    local at=v.room*100+v.seat
    if taken[at] then return false end
    taken[at]=true
  end
  for key,one in pairs(d.parcels) do
    if not integer(key,1,#d.parcels) or type(one)~="table" or not integer(one.item,149,212)
      or not integer(one.count,1,99) then return false end
  end
  return true
end

local function dream(p) return p.services and p.services.dream end

local function seat(d,room)
  local used={}
  for _,v in ipairs(d.visitors) do if v.room==room then used[v.seat]=true end end
  for i=1,sizes[room] do if not used[i] then return i end end
end

local function free(d)
  for _,room in ipairs(rooms) do
    local at=seat(d,room)
    if at then return room,at end
  end
end

function Forest.room(p) local d=dream(p) return not d or free(d)~=nil end

function Forest.invite(data,p,id)
  local d=dream(p)
  local room,at=free(d)
  if not room then return false end
  local ratio=data:personal(id).genderRatio or 0
  local gender=2
  if ratio>0 and ratio<254 then gender=love.math.random(0,253)<ratio and 1 or 0 end
  d.visitors[#d.visitors+1]={id=id,gender=gender,room=room,seat=at}
  return true
end

function Forest.send(p,item,count)
  local list=dream(p).parcels
  for _,one in ipairs(list) do
    if one.item==item and one.count+count<=99 then one.count=one.count+count return true end
  end
  if #list>=Forest.parcels then return false end
  list[#list+1]={item=item,count=count}
  return true
end

-- ARM9 0x0202a1cc: species, gender or 2 for both, form and figure.
local function figure(field,id,gender)
  if not field.figures then
    local r=Binary.reader(field.cart:member("a/2/1/1",0))
    field.figures={}
    for at=0,r.size-8,8 do
      if r.u16(at+4)==0 then
        local species=r.u16(at)
        field.figures[species]=field.figures[species] or {}
        field.figures[species][r.u16(at+2)]=r.u16(at+6)
      end
    end
  end
  local row=assert(field.figures[id],"missing forest figure")
  return row[2] or row[gender] or row[0]
end

function Forest.append(field,p,zone,list)
  local d=dream(p)
  if not d or not sizes[zone] then return end
  local spots=seats(field,zone)
  for _,v in ipairs(d.visitors) do
    if v.room==zone then
      local model=figure(field,v.id,v.gender)
      local x,y=spots:byte(2*v.seat-1,2*v.seat)
      list[#list+1]={id=base+v.seat,kind="actor",model=model,texture=field.models[model],script=common,flag=0,lift=0,
        dir="down",x=x,y=y}
    end
  end
end

local function guest(s,object)
  if s.guest then return s.guest end
  local d=dream(s.g.player)
  for i,v in ipairs(d and d.visitors or {}) do
    if v.room==s.zone.id and base+v.seat==object then
      s.guest=v
      return v,i
    end
  end
  error("missing forest visitor")
end

local function forget(p,v)
  for i,one in ipairs(p.services.dream.visitors) do
    if one==v then return table.remove(p.services.dream.visitors,i) end
  end
end

-- Overlay 18 0x0217c2a0: never shiny, the first ability bit and the hidden ability.
function Forest.mon(b,p,v)
  local Identity=require("src.core.game5.Identity")
  local species=b.data:personal(v.id)
  local pid=Identity.roll(Identity.owner(p),species.genderRatio or 0,v.gender,0,0)
  local mon=b.data:mon(v.id,b.cart:member("a/2/2/7",0):byte(v.id+1),nil,nil,pid)
  mon.abilitySlot=Identity.slot(species,pid,true)
  return mon
end

local function meet(s)
  local v=guest(s,s:value())
  local dest=s:word()
  local g=s.g
  s.result=g:fight("wild",{mon=Forest.mon(g.battle,g.player,v),dream=true})
  if s.result=="lose" then
    assert(require("src.core.game5.Story").blackout(g))
    s.done=true
    return
  end
  s:write(dest,s.result=="caught" and 1 or 0)
end

local function move(s)
  local v,dest=guest(s,s:value()),s:word()
  local d=dream(s.g.player)
  local room,at
  if v.room==deepest then room,at=free(d) else room,at=deepest,seat(d,deepest) end
  if at then v.room,v.seat=room,at end
  s:write(dest,at and 1 or 0)
end

local function parcels(s)
  local mode=s:value()
  local g=s.g
  local d=dream(g.player)
  local list=d and d.parcels or {}
  local where=s:word()
  local function fits(one) return Inventory.count(g.player,one.item)+one.count<=999 end
  if mode==0 then s:write(where,#list>0 and 1 or 0)
  elseif mode==1 then
    local any=0
    for _,one in ipairs(list) do if fits(one) then any=1 end end
    s:write(where,any)
  elseif mode==2 then
    for i=#list,1,-1 do
      local one=list[i]
      if fits(one) and Inventory.add(g.player,one.item,one.count) then
        g:say(g.text:get(54,one.item)..(g.text:get(315,5,true):gsub("{0200:0}",tostring(one.count))))
        table.remove(list,i)
      end
    end
    s:write(where,1)
  elseif mode==3 then s:write(where,0)
  elseif mode==4 then s:write(where,#list)
  elseif mode==5 then s.slots[0]=g.text:get(54,assert(list[s:read(where)+1],"missing parcel").item)
  else error("unknown parcel mode "..mode) end
end

function Forest.install(C)
  C[0x1ef]=parcels
  -- Overlay 10 0x0216ad70.
  C[0x22b]=function(s)
    local mode,dest=s:value(),s:word()
    if mode==0 then return s:write(dest,1) end
    if mode==1 then return s:write(dest,s.zone.id==deepest and 1 or 0) end
    if mode==2 then return s:write(dest,s.zone.id==280 and 1 or 0) end
    assert(mode==3 or mode==4,"unknown forest question")
    s:write(dest,mode==3 and assert(s.guest,"missing forest visitor").id or 0)
  end
  C[0x22c]=move
  C[0x22d]=function(s)
    local v=guest(s,s:value())
    s.slots[s:value()]=s.g.text:get(70,v.id)
  end
  C[0x22f]=meet
  C[0x230]=function(s) forget(s.g.player,guest(s,s:value())) end
end

return Forest
