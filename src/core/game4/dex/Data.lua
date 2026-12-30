-- What the Pokédex knows: its orders, the search, where Pokémon live, their
-- measures and their forms. Nothing here draws.
local Binary = require("src.import.gen5.Binary")
local Species = require("src.core.game4.Species")
local Data = {}
Data.__index = Data
local sorted, areas = "a/2/1/4", "a/1/3/3"
local floor = math.floor

local function list(cart,path,index,size)
  local r=Binary.reader(cart:member(path,index))
  local out={}
  for i=1,r.size/size do out[i]=size==4 and r.u32((i-1)*4) or r.u16((i-1)*2) end
  return out
end

function Data.new(cart,player)
  local self=setmetatable({cart=cart,player=player,lists={}},Data)
  self.johto=list(cart,"a/1/3/8",0,2)
  local steps=Binary.reader(cart:member("a/0/7/5",0))
  self.steps={}
  for i=0,steps.size/4-1 do self.steps[i]={height=steps.u16(i*4),weight=steps.u16(i*4+2)} end
  self.regions=cart:member("a/0/7/5",1)
  -- Giratina's measures are those of its first seen form.
  if (player.caught or {})["487"] and (((player.seenForms or {})["487"] or {})[1] or 0)~=0 then self.origin=true end
  self.path=self.origin and "a/0/7/4" or sorted
  return self
end

function Data:seen(species) return (self.player.seen or {})[Species.key(species)]==true or self:caught(species) end
function Data:caught(species) return (self.player.caught or {})[Species.key(species)]==true end

function Data:order(index)
  if not self.lists[index] then
    local out=list(self.cart,self.path,index,2)
    -- The National order and those the search sorts by.
    if index==11 or index>=13 and index<=17 then
      for _,id in ipairs(Species.list(self.cart)) do if Species.page(id)==id then out[#out+1]=id end end
    end
    self.lists[index]=out
  end
  return self.lists[index]
end

function Data:measure(name,species)
  self.sizes=self.sizes or {height=list(self.cart,self.path,0,4),weight=list(self.cart,self.path,1,4)}
  return self.sizes[name][Species.base(species)+1]
end

function Data:number(national,species)
  return national and Species.national(self.cart,species) or self.johto[species+1] or 0
end

-- The orders behind the search's body styles, as they stand on its page.
local styles={[0]=91,87,88,89,83,82,86,79,92,85,90,81,84,80}
Data.anyLetter,Data.anyType,Data.anyArea,Data.anyBody,Data.lastStep=26,17,3,14,152

function Data.criteria()
  return {order=0,letter=26,type1=17,type2=17,heightMin=0,heightMax=152,weightMin=0,weightMax=152,area=3,body=14}
end

-- PokedexApp_RunSearch. Everything seen is narrowed step by step. What a
-- Pokémon weighs or of which type it is counts only once it has been caught.
function Data:search(national,want)
  local found={}
  for _,id in ipairs(self:order(national and 11 or 12)) do if self:seen(id) then found[#found+1]=id end end
  -- Those of the longer list that are also in the other, in its order.
  local function both(keep,other,caught)
    local known,out={},{}
    for _,id in ipairs(other) do known[id]=true end
    for _,id in ipairs(keep) do if known[id] and (not caught or self:caught(id)) then out[#out+1]=id end end
    return out
  end
  if want.order>0 then found=both(self:order(12+want.order),found,want.order>1) end
  if want.letter~=26 then found=both(found,self:order(18+want.letter)) end
  for _,kind in ipairs({want.type1,want.type2}) do
    if kind~=17 then found=both(found,self:order(62+kind),true) end
  end
  if want.body~=14 then found=both(found,self:order(styles[want.body])) end
  local function keep(check)
    local out={}
    for _,id in ipairs(found) do if check(id) then out[#out+1]=id end end
    found=out
  end
  if want.area~=3 then
    -- Without the National Pokédex, Kanto counts as unknown.
    local hidden=want.area==2 and not self.player.nationalDex
    keep(function(id)
      local mask=(self.regions:byte(id+1) or 0)
      if hidden then return mask%8>=2 and mask%2==0 end
      return floor(mask/2^want.area)%2==1
    end)
  end
  for _,name in ipairs({"height","weight"}) do
    local low,high=want[name.."Min"],want[name.."Max"]
    if low~=0 or high~=152 then
      low,high=self.steps[low][name],self.steps[high][name]
      keep(function(id) local n=self:measure(name,id); return n>=low and n<=high and self:caught(id) end)
    end
  end
  return found
end

function Data:count(species)
  local n=0
  for _,id in ipairs(species) do if self:caught(id) then n=n+1 end end
  return n
end

-- The slots of the list, from 1. In the usual list each Pokémon stands at its
-- number and slots between are empty. Results follow each other and leave the
-- first slot to what was asked for.
function Data:entries(national,found,results)
  local out={}
  for i,id in ipairs(found) do out[results and i+1 or self:number(national,id)]=id end
  if results then out.last=#found
  else
    out.last=0
    local last=found[#found]
    if last then out.last=self:number(national,last) end
  end
  out.pages=results and floor(out.last/15) or floor(math.max(0,out.last-1)/15)
  return out
end

-- Map numbers of the two tables of places, and the order in which the game
-- lists them.
local overworld={[0]=0xffff,60,33,67,34,35,73,36,37,38,39,40,41,78,42,43,77,94,95,75,44,45,88,46,89,47,48,151,90,20,91,92,
  49,50,52,54,55,56,57,152,30,31,32,9,10,11,12,13,14,15,16,17,18,19,21,22,23,422,25,26,93,27,28,29,414,51,74,174,24}
local dungeon={[0]=0xffff,155,113,99,177,117,96,7,332,121,119,120,253,176,449,146,462,279,342,240,108,124,126,106,147,145}
local place={}
for i,map in ipairs({9,10,414,11,12,13,14,15,16,17,18,19,20,21,22,23,422,24,25,26,91,92,93,27,28,29,30,31,32,33,34,35,36,
  37,38,39,40,41,42,43,94,95,44,45,46,47,48,151,152,74,332,333,334,335,336,337,338,339,341,89,7,217,55,145,450,451,52,67,
  75,57,342,279,106,123,176,253,78,56,120,237,238,239,117,88,107,448,449,513,119,250,251,252,90,122,459,460,461,462,463,
  464,96,487,60,240,77,49,51,108,452,113,315,490,491,492,177,181,357,174,146,453,454,455,456,155,156,126,298,99,153,154,
  54,124,178,179,73,50,147,121,242,243,486,244}) do place[map]=i end
local joined={}
for index,map in pairs(overworld) do if map==10 then joined[414]=index elseif map==24 then joined[422]=index end end

local function tables(self)
  if self.places then return self.places end
  local near,far=Binary.reader(self.cart:member(areas,1)),Binary.reader(self.cart:member(areas,0))
  self.places={overworld={},dungeon={}}
  for i=0,near.size/36-1 do
    local p=i*36
    self.places.overworld[i]={x=near.u8(p),y=near.u8(p+1),w=near.u8(p+2),h=near.u8(p+3)}
  end
  for i=0,far.size/4-1 do self.places.dungeon[i]={x=far.u8(i*4),y=far.u8(i*4+1)} end
  return self.places
end

-- Where a species lives in region 0, Johto, or 1, Kanto. time is 0 to 2 for
-- morning, day and night. Each place says whether it is found there then
-- (timed) and whether it is found in some other way (other).
function Data:areas(species,time,region)
  if Species.added(species) then return {} end
  local places,out=tables(self),{}
  local function add(kind,maps,base,flag)
    local r=Binary.reader(self.cart:member(areas,base+species))
    for i=0,r.size/4-2 do
      local index=r.u32(i*4)
      local at=places[kind][index]
      if at and (at.x>=22)==(region==1) then
        -- Route 2 and Route 16 are two maps each but one place.
        if kind=="overworld" and joined[maps[index]] then index=joined[maps[index]] end
        local found
        for _,area in ipairs(out) do if area.kind==kind and area.index==index then found=area end end
        if not found then
          found={kind=kind,index=index,map=maps[index],at=places[kind][index]}
          out[#out+1]=found
        end
        found[flag]=true
      end
    end
  end
  add("overworld",overworld,1487+495*time,"timed")
  add("overworld",overworld,3467,"other")
  add("dungeon",dungeon,2+495*time,"timed")
  add("dungeon",dungeon,2972,"other")
  table.sort(out,function(a,b)
    local x,y=place[a.map] or 0,place[b.map] or 0
    return x<y or x==y and a.index<b.index
  end)
  return out
end

-- The shapes a species can be listed in. Of Castform and Cherrim all are
-- shown. Those with a row of names below have one name each.
local always={[351]=4,[421]=2}
local names={[386]=145,[412]=118,[413]=118,[422]=116,[423]=116,[492]=149,[487]=151,[479]=153,[351]=160,[421]=164}

function Data:ratio(species) return self.cart:member("a/0/0/2",species):byte(17) end

-- What an entry shows of a species: the sex and the form seen first.
function Data:first(species)
  local ratio=self:ratio(species)
  local genders=(self.player.seenGenders or {})[tostring(species)]
  local sex=genders and genders[1] or ratio==254 and 1 or 0
  if ratio==255 then sex=0 end
  local forms=(self.player.seenForms or {})[tostring(species)]
  return forms and forms[1] or 0,sex==1
end

function Data:forms(species)
  local id=tostring(species)
  local out={}
  local seen=(self.player.seenForms or {})[id]
  if always[species] then
    for i=0,always[species]-1 do out[i+1]={form=i,name=names[species]+i} end
  elseif names[species] then
    for i,form in ipairs(seen or {0}) do out[i]={form=form,name=names[species]+form} end
  elseif species==201 then
    for i,form in ipairs(seen or {0}) do out[i]={form=form,name=121} end
  elseif species==172 then
    -- The one with a spiky ear is a form of its own beside the two sexes.
    for i,form in ipairs(seen or {0}) do
      out[i]={form=form==2 and 1 or 0,female=form>0,name=({[0]=114,115,166})[form]}
    end
  else
    local ratio=self:ratio(species)
    local sexes=(self.player.seenGenders or {})[id] or {ratio==254 and 1 or 0}
    if ratio==255 then out[1]={form=0,name=159}
    else for i,sex in ipairs(sexes) do out[i]={form=0,female=sex==1,name=114+sex} end end
  end
  return out
end

-- Feet and inches of a height, tens of pounds of a weight, as the search
-- shows its sliders.
function Data:slider(name,step)
  local n=self.steps[step][name]
  if name=="height" then
    if n==999 then return 99,0 end
    local inches=floor((floor(10000*n/254)+5)/10)
    return floor(inches/12),inches%12
  end
  if n==9999 then return 9999,0 end
  local tenth=floor((220462*n+50000)/100000)
  return floor(tenth/10),tenth%10
end

return Data
