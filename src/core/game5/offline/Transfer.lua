-- Boxed Pokémon of a HeartGold or SoulSilver adventure on this device, for the
-- Poké Transfer Lab. Nothing is written before Transfer.commit.
local Cart4=require("src.import.gen4.Cart")
local CacheContract=require("src.import.CacheContract")
local Donor=require("src.core.game5.offline.Donor")
local BlackMon=require("src.save_convert.ds.BlackMon")
local Bag4=require("src.core.game4.Inventory")
local HeartGoldMon=require("src.save_convert.ds.HeartGoldMon")
local Identity4=require("src.core.game4.Identity")
local Mon=require("src.save_convert.ds.Mon")
local Party=require("src.core.game5.Party")
local Roster4=require("src.core.game4.battle.Roster")
local SaveData=require("src.core.SaveData")
local Serializer=require("src.core.SaveSerializer")
local Storage=require("src.core.game5.Storage")
local Text=require("src.save_convert.ds.Text")
local Transfer={versions={"heartgold","soulsilver"},size=6}
-- 0x7531 is the place that the memo reads as Poké Transfer.
local arrived=0x7531
local limits={maxBytes=Donor.limit,maxNodes=220000,maxDepth=24,maxStringBytes=16384,maxTableEntries=50000}
local dex={"seen","caught","seenLooks","seenForms","seenShinyForms","dexShown","dexLanguages"}

function Transfer.sources()
  local out={}
  for _,version in ipairs(Transfer.versions) do
    for _,slot in ipairs(SaveData.listSlots(version)) do
      if slot.exists then
        out[#out+1]={version=version,slot=slot.id,name=slot.name or "",label=slot.label,game=Cart4.labelFor(version)}
      end
    end
  end
  return out
end

local function here(p)
  local found={}
  local function note(mons)
    for _,mon in pairs(mons or {}) do
      if type(mon)=="table" and mon.pid then
        found[("%08x-%08x"):format(mon.pid,mon.otId and mon.otId%65536 or p.trainerId or 0)]=true
      end
    end
  end
  note(p.party)
  for box=1,Storage.boxes do note(p.boxes[box]) end
  note(p.battleBox and p.battleBox.mons)
  return found
end

-- Answers the adventure with its Boxes, or nil and "data" or "save".
function Transfer.open(g,source)
  if not CacheContract.isReady(source.version) then return nil,"data" end
  local bytes=SaveData.readSlotSource(source.version,source.slot)
  local p=bytes and Serializer.decode(bytes,limits)
  if not p or p.version~=source.version then return nil,"save" end
  local rows=Donor.read(g.cart,bytes,"lua",1)
  if not rows then return nil,"save" end
  local known=here(g.player)
  Roster4.boxSlots(p)
  local boxes={}
  for _,row in ipairs(rows) do
    local record=p.box[row.slot]
    row.stored=record
    row.id=record.species
    row.level=record.level
    row.nickname=record.nickname
    row.reason=row.reason or known[row.key] and "same" or nil
    row.mon={id=record.species,form=record.form,gender=record.gender,egg=record.egg}
    local at=math.floor((record.pcSlot-1)/30)+1
    boxes[at]=boxes[at] or {}
    table.insert(boxes[at],row)
  end
  local list={}
  for at=1,18 do
    if boxes[at] then
      table.sort(boxes[at],function(a,b) return a.stored.pcSlot<b.stored.pcSlot end)
      list[#list+1]={name=p.boxNames and p.boxNames[tostring(at)] or "BOX "..at,rows=boxes[at]}
    end
  end
  return {source=source,bytes=bytes,player=p,cart=Cart4.cached(source.version),boxes=list}
end

local function letters(units,most)
  local text=Text.read(units,4)
  return text and Text.write(text,5,most)
end

function Transfer.convert(g,from,row)
  Identity4.prepare(from.cart,row.stored)
  local raw,why=HeartGoldMon.toRaw(from.cart,from.player,row.stored)
  if not raw then return nil,why end
  raw=Mon.decode(Mon.encode(raw),4)
  local data=g.battle.data
  raw.nickname,raw.ot=letters(raw.nickname,10),letters(raw.ot,7)
  if not raw.nickname or not raw.ot then return nil,"name" end
  local today=os.date("*t")
  raw.generation,raw.item,raw.nature=5,0,raw.pid%25
  raw.friendship=data:personal(raw.species).friendship
  raw.metLocation,raw.metLevel,raw.metDate=arrived,row.level,{year=today.year,month=today.month,day=today.day}
  for i in ipairs(raw.moves) do raw.pp[i]=255 end
  return BlackMon.fromRaw(data,g.player,raw)
end

-- Items held go to the older Bag. False if one has no room.
local function strip(p,rows)
  for _,row in ipairs(rows) do
    local item=row.stored.item or 0
    if item~=0 then
      if not Bag4.add(p,item,1) then return false end
      row.stored.item=nil
    end
  end
  return true
end

function Transfer.space(p)
  local free=0
  for box=1,Storage.boxes do
    for slot=1,Storage.slots do if not (p.boxes[box] and p.boxes[box][slot]) then free=free+1 end end
  end
  return free
end

local function copy(v)
  if type(v)~="table" then return v end
  local out={}
  for key,value in pairs(v) do out[key]=copy(value) end
  return out
end

-- This adventure is written first, then the older one without them. If that
-- fails, this one is written again as it was.
function Transfer.commit(g,from,rows,write)
  local p,source=g.player,from.source
  if #rows==0 or Transfer.space(p)<#rows then return false,"space" end
  if SaveData.readSlotSource(source.version,source.slot)~=from.bytes then return false,"changed" end
  local mons={}
  for i,row in ipairs(rows) do
    local mon,why=Transfer.convert(g,from,row)
    if not mon then return false,why end
    mons[i]=mon
  end
  local old=assert(Serializer.decode(from.bytes,limits))
  Roster4.boxSlots(old)
  local gone,leaving={},{}
  for i,row in ipairs(rows) do
    leaving[i]={stored=old.box[row.slot]}
    gone[row.slot]=true
  end
  if not strip(old,leaving) then return false,"bag" end
  local left={}
  for slot,record in ipairs(old.box) do if not gone[slot] then left[#left+1]=record end end
  old.box=left
  old.meta=SaveData.buildMeta(nil,old.meta)

  local before,put={},{}
  for _,key in ipairs(dex) do before[key]=copy(p[key]) end
  for _,mon in ipairs(mons) do
    for box=1,Storage.boxes do
      local at=Storage.firstFree(p,box)
      if at then
        p.boxes[box]=p.boxes[box] or {}
        p.boxes[box][at]=mon
        put[#put+1]={box,at}
        Party.register(p,mon)
        break
      end
    end
  end
  local function undo()
    for _,at in ipairs(put) do p.boxes[at[1]][at[2]]=nil end
    for _,key in ipairs(dex) do p[key]=before[key] end
  end
  if not write(g) then undo() return false,"write" end
  local ran,ok=pcall(SaveData.writeSlot,source.version,source.slot,old)
  if not (ran and ok) and SaveData.readSlotSource(source.version,source.slot)==from.bytes then
    undo()
    return false,write(g) and "write" or "twice"
  end
  return true,mons
end

return Transfer
