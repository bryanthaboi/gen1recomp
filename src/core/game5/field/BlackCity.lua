-- Black City (zone 0) and White Forest (zone 424) are assembled from their
-- residents. The RD blocks of a/0/0/8 hold the ground and walls. Overlay 21
-- +0xbe28 picks a building for every 8x8 cell of the 64x64 map from
-- a/1/5/4 and copies its tiles and model placement from a/1/5/6.
local Species = require("src.core.game5.Species")
local Binary=require("src.import.gen5.Binary")
local BlackCity={}
local floor=math.floor
local records,pieces="a/1/5/4","a/1/5/6"
BlackCity.zone,BlackCity.woods=0,424
BlackCity.whiteZone=BlackCity.woods
BlackCity.missing="Missing or damaged Black City data. Please re-import Black."
function BlackCity.missingFor(cart)
  return cart and cart.version=="white"
    and "Missing or damaged White Forest data. Please re-import White." or BlackCity.missing
end
-- 0x0209dfec, the maps that a resident does not leave during a visit.
local inside={[0]=true,true,true,true,true,true,[424]=true,[425]=true,[426]=true}
local capacity,types=10,30

local function read(cart,member)
  return Binary.reader(cart:member(records,member))
end

function BlackCity.available(cart)
  return (pcall(function()
    assert(cart:archive(records).count==37 and cart:archive(pieces).count==46)
  end))
end

-- 48-byte resident records, in the order used by overlay 20.
local function person(cart,id)
  local r=read(cart,id)
  return {model=r.u16(0),stay=r.u16(6),trainer=r.u16(0x18),script=r.u16(0x1e),
    forestStay=r.u16(4),forestScript=r.u16(0x1c),wild={r.u16(8),r.u16(10),r.u16(12)},
    levels={r.u8(16),r.u8(17),r.u8(18)},rates={r.u8(20),r.u8(21),r.u8(22)},
    find=r.u16(0x24),chance=r.u16(0x26),
    item=r.u16(0x28),price=r.u16(0x2a),weight=r.u16(0x2c),bonus=r.u16(0x2e)}
end
BlackCity.person=person

-- 0x02194128 steps the 64-bit generator 0x5d588b656c078965 + 0x269ec3
-- and scales its high word. Limbs of 16 bits keep the products exact.
local mul={0x8965,0x6c07,0x8b65,0x5d58}
local add={0x9ec3,0x26,0,0}
local function step(state)
  local out,carry={},0
  for i=1,4 do
    local sum=carry+add[i]
    for j=1,i do sum=sum+state[j]*mul[i-j+1] end
    out[i]=sum%65536
    carry=floor(sum/65536)
  end
  return out,out[4]*65536+out[3]
end

-- 0x021869e0 draws each newcomer by weight from the unused types. Ten
-- move in and three wait in the visitor list. Flag bits 0..2 are the
-- resident's battle, the visit bonus and the talk bonus.
function BlackCity.new(cart,seed,day,forest)
  if forest==nil then forest=cart.version=="white" or cart.edition==20 end
  local state={seed%65536,floor(seed/65536),day%65536,0}
  local people,total={},0
  for id=0,types-1 do
    people[id]=person(cart,id)
    total=total+people[id].weight
  end
  local city={seed=seed,day=day,wins=0,goal=10,forest=forest or nil,residents={},visitors={}}
  for i=1,capacity+3 do
    local pick,roll
    state,roll=step(state)
    roll=floor(roll*total/4294967296)
    for id=0,types-1 do
      local entry=people[id]
      if entry then
        if roll<entry.weight then pick=id break end
        roll=roll-entry.weight
      end
    end
    local entry=people[assert(pick,"invalid Black City weights")]
    local list=i<=capacity and city.residents or city.visitors
    list[#list+1]={id=pick,stay=forest and entry.forestStay or entry.stay,flags=7}
    total,people[pick]=total-entry.weight,nil
  end
  if forest then BlackCity.grow(cart,city) end
  return city
end

-- 0x02186396 and 0x02161f14. White Forest puts down up to ten items a day
-- and one resident decides which rare species its researcher expects.
function BlackCity.grow(cart,city)
  local count=#city.residents
  city.finds,city.species={},nil
  for _,resident in ipairs(city.residents) do
    local entry=person(cart,resident.id)
    if math.random(0,99)<entry.chance then
      local spot=math.random(10)
      city.finds[spot]=city.finds[spot] or entry.find
    end
  end
  if count==0 then return end
  local roll=math.random(0,3*count-1)
  city.species=person(cart,city.residents[floor(roll/3)+1].id).wild[roll%3+1]
end

-- Unlike routes with static encounter tables, the forest uses the current
-- resident count for its rate and each resident's own land and Surf slots.
local methodSlot={[1]=1,[2]=2,[4]=3}
function BlackCity.encounterRate(cart,city)
  if not city or not city.forest or #city.residents==0 then return 0 end
  return read(cart,36).u16(2*#city.residents)
end

function BlackCity.encounterSlot(cart,city,method)
  local slot=methodSlot[method]
  if not slot or not city or not city.forest then return end
  local entries,total={},0
  for i,resident in ipairs(city.residents) do
    local entry=person(cart,resident.id)
    entries[i]=entry
    total=total+entry.rates[slot]
  end
  if total==0 then return end
  local roll=math.random(total)
  for _,entry in ipairs(entries) do
    roll=roll-entry.rates[slot]
    if roll<=0 then return entry.wild[slot],entry.levels[slot],0 end
  end
end

local function leave(city,resident)
  table.insert(city.visitors,1,resident)
  city.visitors[capacity+1]=nil
end

-- 0x021862a8. A day costs every resident five points of their stay. They
-- move out below zero while the visitor list has room, or after the
-- player goes when the day turns over during a visit.
function BlackCity.daily(city,days,zone)
  days=math.max(1,math.min(21,days))
  local waiting,left,staying=#city.visitors,0,{}
  for _,resident in ipairs(city.residents) do
    resident.flags=7
    local stay=resident.stay-5*days
    resident.stay=math.max(0,stay)
    if stay<0 and waiting+left>=capacity then resident.stay=1
    elseif stay<0 then
      left=left+1
      if inside[zone] then resident.flags=1
      else
        leave(city,resident)
        resident=nil
      end
    end
    staying[#staying+1]=resident
  end
  city.residents=staying
end

-- 0x02186470 clears out the departed on every other map. 0x021864dc adds
-- three points for a visit, once a day.
function BlackCity.enter(city,zone)
  if not inside[zone] then
    local staying={}
    for _,resident in ipairs(city.residents) do
      if resident.stay==0 then leave(city,resident) else staying[#staying+1]=resident end
    end
    if #staying<#city.residents then city.residents=staying end
  elseif zone==BlackCity.home(city) then
    for _,resident in ipairs(city.residents) do
      if floor(resident.flags/2)%2==1 then
        resident.stay=math.min(100,resident.stay+3)
        resident.flags=resident.flags-2
      end
    end
  end
end

function BlackCity.find(city,object)
  for _,resident in ipairs(city.residents) do
    if resident.id==object-0x80 then return resident end
  end
end

-- 0x02193b40
function BlackCity.talk(resident)
  if floor(resident.flags/4)%2==1 then
    resident.stay=math.min(100,resident.stay+10)
    resident.flags=resident.flags-4
  end
end

-- 0x02186c44
function BlackCity.defeat(city,resident)
  if resident.flags%2==1 then
    resident.flags=resident.flags-1
    city.wins=math.min(65535,city.wins+1)
  end
end

-- 0x02186670. Two residents supply each of the market's five clerks.
function BlackCity.stock(cart,city,shop)
  local stock,prices={},{}
  for i=1,2 do
    local resident=city.residents[2*(shop-0xf7)+i]
    if resident then
      local entry=person(cart,resident.id)
      stock[#stock+1]=entry.item
      prices[entry.item]=entry.price
    end
  end
  return stock,prices
end

-- The layout has eight rows of eight cells. An offset selects the part of
-- a wider building, which shares the model chosen at its first cell.
local function layout(cart,city,member)
  local r=read(cart,member)
  local count,sum,range=#city.residents,0,0
  for _,resident in ipairs(city.residents) do
    sum=sum+resident.id
    range=range+person(cart,resident.id).bonus
  end
  range=count==0 and 1 or range+2
  local cells,state={},{city.seed%65536,floor(city.seed/65536),0,0}
  for y=0,7 do
    for x=0,7 do
      local at=16*y+2*x
      local offset,kind=r.u8(at),r.u8(at+1)
      if kind~=255 then
        local dx,dy=offset%16,floor(offset/16)
        local cell={kind=kind,dx=dx,dy=dy}
        if dx>0 or dy>0 then cell.model=cells[(y-dy)*8+x-dx].model
        else
          local high
          state,high=step(state)
          local side=floor((sum+x+y)%256/(x+y+4))%2
          local level=math.min(7,floor(count*8/10)+floor(high*range/4294967296))
          cell.model=r.u32(128+64*kind+4*(8*side+level))
        end
        cells[y*8+x]=cell
      end
    end
  end
  return cells
end

local function u16(n) return string.char(n%256,floor(n/256)) end
local function u32(n) return u16(n%65536)..u16(floor(n/65536)) end

-- RD and a/1/5/6 store tiles as 24-byte height records with the attribute
-- last. Every one of them is level ground at height zero. Write them as
-- an ordinary WB block for the readers of a/0/0/8.
local function assemble(cart,cells,index,base)
  local r=Binary.reader(cart:member("a/0/0/8",index))
  assert(r.sub(0,2)=="RD" and r.u16(2)==3,"Invalid Black City block")
  local grid=r.u32(8)
  assert(r.u16(grid)==32 and r.u16(grid+2)==32 and grid+4+1024*24<=r.u32(12),"Invalid Black City grid")
  local tiles={}
  for i=0,1023 do tiles[i]=r.sub(grid+24+24*i,4) end
  local props,count={},r.u32(r.u32(12))
  r.bounds(r.u32(12)+4,count*16)
  if count>0 then props[1]=r.sub(r.u32(12)+4,count*16) end
  local ox,oy=(index-base)%2*4,floor((index-base)/2)*4
  for cy=0,3 do
    for cx=0,3 do
      local cell=cells[(cy+oy)*8+cx+ox]
      if cell then
        local piece=Binary.reader(cart:member(pieces,cell.model))
        local at,list=piece.u16(0),piece.u16(2)
        local width,height=piece.u16(at),piece.u16(at+2)
        assert(8*cell.dx+8<=width and 8*cell.dy+8<=height and at+4+width*height*24<=list,
          "Invalid Black City building")
        for y=0,7 do
          for x=0,7 do
            tiles[(8*cy+y)*32+8*cx+x]=piece.sub(at+24+24*((8*cell.dy+y)*width+8*cell.dx+x),4)
          end
        end
        if cell.dx==0 and cell.dy==0 then
          for i=1,piece.u32(list) do
            local prop=list+4+(i-1)*16
            props[#props+1]=u32((piece.s32(prop)+8*cx*65536)%4294967296)..piece.sub(prop+4,4)
              ..u32((piece.s32(prop+8)-8*cy*65536)%4294967296)..piece.sub(prop+12,4)
            count=count+1
          end
        end
      end
    end
  end
  local level={}
  for i=0,1023 do level[i+1]="\0\0\0\0"..tiles[i] end
  local model=r.sub(r.u32(4),grid-r.u32(4))
  local floorAt=20+#model
  local propsAt=floorAt+4+1024*8
  local list=u32(count)..table.concat(props)
  return "WB"..u16(3)..u32(20)..u32(floorAt)..u32(propsAt)..u32(propsAt+#list)
    ..model..u16(32)..u16(32)..table.concat(level)..list
end

local empty={seed=0,residents={}}
local built=setmetatable({},{__mode="k"})
local function plan(field,city,base)
  local cache=built[field]
  if not cache then
    cache={next=0}
    built[field]=cache
  end
  local key=base..":"..city.seed
  for _,resident in ipairs(city.residents) do key=key..":"..resident.id end
  if not cache[key] then
    -- Blocks beyond 0xffff belong to one arrangement of the city.
    cache.next=cache.next+1
    cache[key]={first=65536+4*cache.next,cells=layout(field.cart,city,base==232 and 30 or 31),
      shut={},base=base}
    local r=read(field.cart,base==232 and 32 or 33)
    for at=0,r.size-8,8 do
      local open=cache[key].shut[r.u32(at+4)]==false
      for _,cell in pairs(cache[key].cells) do
        if cell.kind==r.u16(at) and cell.model==r.u16(at+2) then open=true end
      end
      cache[key].shut[r.u32(at+4)]=not open
    end
  end
  return cache[key]
end

function BlackCity.home(city) return city.forest and BlackCity.woods or BlackCity.zone end

local function state(p,zone)
  local city=p.services and p.services.city
  return city and zone==BlackCity.home(city) and city or empty
end

function BlackCity.uses(index) return index>=228 and index<=235 end

-- Returns the number under which this arrangement's block is stored.
function BlackCity.block(field,p,zone,index)
  local base=index<232 and 228 or 232
  local ok,id=pcall(function()
    local city=plan(field,state(p,zone),base)
    local number=city.first+index-base
    if field.blocks[number]==nil then
      field.blocks[number]=require("src.core.game5.field.Maps").parse(
        assemble(field.cart,city.cells,index,base),number)
    end
    return number
  end)
  if ok then return id end
  field.lastError=id
  return index
end

-- 0x021939c0 removes the doors of buildings that are not standing.
function BlackCity.shut(field,p,zone,warp)
  if zone~=BlackCity.zone then return false end
  local ok,city=pcall(plan,field,state(p,zone),232)
  return ok and city.shut[warp]==true
end

-- 0x02186538. The template faces down and has no hide flag. 0x021868b8
-- adds the items of White Forest on the last ten places.
function BlackCity.append(field,p,zone,list)
  local city=p.services and p.services.city
  if not city or zone~=BlackCity.home(city) or not BlackCity.available(field.cart) then return end
  local spots=read(field.cart,city.forest and 35 or 34)
  for i=1,capacity do
    local find=city.finds and city.finds[i]
    if find and not p.flags[0xa9f+i] then
      list[#list+1]={id=0x9f+i,kind="actor",model=110,texture=field.models[110],script=find,flag=0xa9f+i,
        lift=0,dir="down",x=spots.u8(18+2*i),y=spots.u8(19+2*i)}
    end
  end
  for i,resident in ipairs(city.residents) do
    local entry=person(field.cart,resident.id)
    list[#list+1]={id=0x80+resident.id,kind="actor",model=entry.model,texture=field.models[entry.model],
      script=city.forest and entry.forestScript or entry.script,flag=0,lift=0,dir="down",x=spots.u8(2*i-2),y=spots.u8(2*i-1)}
  end
end

local function integer(x,low,high)
  return type(x)=="number" and x%1==0 and x>=low and x<=high
end

function BlackCity.valid(city,version)
  if type(city)~="table" or not integer(city.seed,0,4294967295) or not integer(city.wins,0,65535)
    or not integer(city.goal,10,65535) or not integer(city.day,0,1000000) then return false end
  if version and (version=="white")~=(city.forest==true) then return false end
  if city.forest then
    if city.forest~=true or (version or city.finds~=nil) and type(city.finds)~="table" then return false end
    if city.species==nil then
      if type(city.residents)~="table" or next(city.residents) then return false end
    elseif not Species.stored(city.species) then return false end
    for i,find in pairs(city.finds or {}) do
      if not integer(i,1,capacity) or not integer(find,7051,7080) then return false end
    end
  elseif city.forest~=nil or city.species~=nil or city.finds~=nil then
    return false
  end
  local used={}
  for _,name in ipairs({"residents","visitors"}) do
    local list=city[name]
    if type(list)~="table" or #list>capacity then return false end
    local count=0
    for i,resident in pairs(list) do
      if not integer(i,1,#list) or type(resident)~="table" or not integer(resident.id,0,types-1)
        or not integer(resident.stay,0,100) or not integer(resident.flags,0,7)
        or resident.from~=nil and type(resident.from)~="string" or used[resident.id] then
        return false
      end
      count,used[resident.id]=count+1,true
    end
    if count~=#list then return false end
  end
  return true
end

-- The calendar and the clock guard belong to Services.
function BlackCity.visit(g,zone,date)
  local s=g.player.services
  local day=floor(os.time({year=date.year,month=date.month,day=date.day,hour=12})/86400)
  if not s.city then
    if not BlackCity.available(g.cart) then return end
    s.city=BlackCity.new(g.cart,g.player.trainerId,day)
  elseif day>s.city.day then
    BlackCity.daily(s.city,day-s.city.day,zone)
    if s.city.forest then BlackCity.grow(g.cart,s.city) end
    s.city.day=day
  end
  BlackCity.enter(s.city,zone)
end

return BlackCity
