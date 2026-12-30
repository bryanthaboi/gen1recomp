-- What the 18 Boxes and the party hold, and what may go where (pc_box.c,
-- pokemon_storage_system.c). Places are numbered as in the original: 0 to 29
-- in the open Box, 30 to 35 in the party, 128 to 133 for the six Boxes of a
-- row. Boxes count from 0.
local Forms = require("src.core.game4.Forms")
local Mail = require("src.core.game4.Mail")
local Roster = require("src.core.game4.battle.Roster")
local Storage = {}
Storage.__index = Storage
local floor = math.floor
local boxes, capacity, party, row = 18, 30, 30, 128
Storage.boxes, Storage.capacity, Storage.party, Storage.row = boxes, capacity, party, row
local shaymin, giratina = 492, 487

function Storage.new(cart,p)
  Roster.prepare(cart,p)
  local slots,box=Roster.boxSlots(p)
  -- trayBox is the Box picked in a row of six. It says which row is shown.
  return setmetatable({cart=cart,p=p,slots=slots,active=box-1,trayBox=box-1},Storage)
end

function Storage:inBox(box,slot) return self.slots[box*capacity+slot+1] end
function Storage:at(place)
  if not place or place>=row then return end
  if place>=party then return self.p.party[place-party+1] end
  return self:inBox(self.active,place)
end
function Storage:count(box)
  local n=0
  for slot=0,capacity-1 do if self:inBox(box,slot) then n=n+1 end end
  return n
end
function Storage:full(box) return self:count(box)==capacity end
-- PCStorage_CountMonsInBox: without the Eggs.
function Storage:hatched(box)
  local n=0
  for slot=0,capacity-1 do
    local record=self:inBox(box,slot)
    if record and not record.egg then n=n+1 end
  end
  return n
end

-- From the open Box on, around all of them.
function Storage:firstEmpty()
  for i=0,boxes*capacity-1 do
    local slot=(self.active*capacity+i)%(boxes*capacity)
    if not self.slots[slot+1] then return floor(slot/capacity),slot%capacity end
  end
end

-- Each Box has a name and one of 24 wallpapers. The last eight have to be won.
function Storage:name(box,words)
  local own=self.p.boxNames and self.p.boxNames[tostring(box+1)]
  return own or words:message(24,6+box)
end
function Storage:rename(box,name)
  if not name or not name:find("%S") then return end
  self.p.boxNames=self.p.boxNames or {}
  self.p.boxNames[tostring(box+1)]=name
end
function Storage:wallpaper(box) return self.p.boxWallpapers and self.p.boxWallpapers[tostring(box+1)] or box%16 end
function Storage:paper(box,id)
  self.p.boxWallpapers=self.p.boxWallpapers or {}
  self.p.boxWallpapers[tostring(box+1)]=id
end
function Storage:unlocked(id) return id<16 or (self.p.wallpapers or {})[tostring(id-16)]==true end

-- PartyHasOtherUsableMon
function Storage:othersReady(place)
  for i,record in ipairs(self.p.party) do
    if i~=place-party+1 and not record.egg and (record.hp or 0)>0 then return true end
  end
  return false
end

-- Why a member of the party can't go to a Box: the ids of bank 25 for the
-- message and for the hint while it is dragged.
function Storage:kept(place)
  local record=self:at(place)
  if not self:othersReady(place) then return 6,58 end
  if Mail.is(record.item) then return 30,56 end
  if record.capsule then return 29,57 end
end

-- CanMoveMon
function Storage:canMove(from,to)
  local target
  if to>=row then
    local box=to-row+floor(self.trayBox/6)*6
    if box==self.active or self:full(box) then return false end
  else target=self:at(to) end
  local moving=self:at(from)
  if from>=party then
    if to>=party and to<row then return true end
    if not self:othersReady(from) and (not target or target.egg) then return false end
    return not Mail.is(moving.item) and not moving.capsule
  elseif to>=party and target then
    if Mail.is(target.item) or target.capsule then return false end
    return not moving.egg or self:othersReady(to)
  end
  return true
end

-- Where everybody goes when one is moved: a list of {from, to}, the one that
-- is moved first, or nothing if it stays (SetupMonMove).
function Storage:plan(from,to)
  if not to or from==to or not self:canMove(from,to) then return end
  local count=#self.p.party
  if to>=party and to<row then
    if from<party then to=math.min(to,party+count)
    elseif to>=party+count then
      local list={{from,party+count-1}}
      for i=from+1,party+count-1 do list[#list+1]={i,i-1} end
      return list
    end
  end
  if from>=party and (to>=row or to<party and not self:at(to)) then
    local list={{from,to}}
    for i=from+1,party+count-1 do list[#list+1]={i,i-1} end
    return list
  end
  if to>=row or not self:at(to) then return {{from,to}} end
  return {{from,to},{to,from}}
end

-- Leaving the party ends what only counts there.
local function rest(self,record)
  record.status,record.sleep,record.hp,record.pp,record.counted,record.juice,record.mood=nil,nil,nil,{},nil,nil,nil
  Forms.fold(self.cart,record)
  Roster.store(record,Roster.mon(self.cart,record))
end
Storage.rest=rest
local function put(self,box,slot,record)
  local at=box*capacity+slot+1
  self.slots[at]=record
  if record then record.pcSlot=at end
end
local function forget(self,record)
  for i,other in ipairs(self.p.box) do
    if other==record then return table.remove(self.p.box,i) end
  end
end

-- ApplyMonMove, for what plan allowed.
function Storage:move(from,to)
  local p=self.p
  local moving,target=self:at(from),self:at(to)
  if to>=row then
    local box=to-row+floor(self.trayBox/6)*6
    local slot=0
    while self:inBox(box,slot) do slot=slot+1 end
    if from<party then put(self,self.active,from)
    else
      table.remove(p.party,from-party+1)
      rest(self,moving)
      table.insert(p.box,moving)
    end
    put(self,box,slot,moving)
    if moving.species==shaymin then Forms.fold(self.cart,moving) end
  elseif from<party and to<party then
    put(self,self.active,to,moving)
    put(self,self.active,from,target)
  elseif from>=party and to>=party then
    if target then p.party[from-party+1],p.party[to-party+1]=target,moving
    else table.insert(p.party,table.remove(p.party,from-party+1)) end
  else
    -- One goes in, and one may come out for it.
    local member,slot=math.max(from,to),math.min(from,to)
    local going,coming=self:at(member),self:at(slot)
    if coming then
      forget(self,coming)
      coming.pcSlot=nil
      Forms.fold(self.cart,coming)
    end
    if going then
      rest(self,going)
      table.insert(p.box,going)
    end
    put(self,self.active,slot,going)
    if coming then p.party[going and member-party+1 or #p.party+1]=coming
    else table.remove(p.party,member-party+1) end
  end
  Roster.sync(p)
end

-- CanSwapHeldItems
function Storage:canSwap(from,to)
  local a,b=self:at(from),self:at(to)
  if not b or b.egg or Mail.is(a.item) or Mail.is(b.item) then return false end
  local orb=Forms.GRISEOUS_ORB
  return not (a.item==orb and b.species~=giratina or b.item==orb and a.species~=giratina)
end
function Storage:hold(place,item)
  local record=self:at(place)
  record.item=item
  Forms.held(self.cart,record)
end

-- The one that alone knows Surf, Rock Climb, Waterfall or Fly comes back.
-- Only the first of these among its moves is asked for.
function Storage:needed(place)
  local record,move=self:at(place),nil
  local hidden=self.hidden
  if not hidden then
    hidden={}
    local data=self.cart:tableAt(14,0x122C0,8)
    for i=1,7,2 do hidden[data:byte(i)+data:byte(i+1)*256]=true end
    self.hidden=hidden
  end
  local function moves(other) return other.moves or Roster.mon(self.cart,other).moves or {} end
  local function id(entry) return type(entry)=="table" and entry.id or entry end
  for _,entry in ipairs(moves(record)) do
    if hidden[id(entry)] then move=id(entry);break end
  end
  if not move then return false end
  for _,list in ipairs({self.p.box,self.p.party}) do
    for _,other in ipairs(list) do
      if other~=record then
        for _,entry in ipairs(moves(other)) do if id(entry)==move then return false end end
      end
    end
  end
  return true
end
function Storage:release(place)
  if place>=party then table.remove(self.p.party,place-party+1)
  else
    forget(self,self:at(place))
    put(self,self.active,place)
  end
  Roster.sync(self.p)
end

return Storage
