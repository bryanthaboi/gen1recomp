-- Black and White saves share the launcher's slot selection and portable storage root.
-- The cartridge image directories are outside this module's namespace.
local SaveData = require("src.core.SaveData")
local Serializer = require("src.core.SaveSerializer")
local Profile = require("src.core.game5.Profile")
local Persistence = {}
-- Missing map resources can make a valid save temporarily unreadable.
-- Use the same codes for copy protection, Continue and trainer cards.
Persistence.missingData = {rail="rail",lift="lift",ice="Gym switch",cannon="cannon",dragon="dragon puzzle"}
local legacy = "save_black.lua"
local limits = {maxBytes=8*1024*1024, maxNodes=500000}
local copies = {"",".tmp",".bak"}

-- The session and the field's cartridge must agree. Never derive paths
-- from decoded save data or from the launcher's mutable selection.
local function version(g)
  local cart=g.cart or (g.field and g.field.cart)
  local id=g.version or (cart and cart.version) or "black"
  if id~="white" and id~="black" then return end
  if cart and cart.version and cart.version~=id then return end
  if g.field and g.field.cart and g.field.cart.version and g.field.cart.version~=id then return end
  return id
end

local function filename(fs,slot,id)
  if not id then return end
  if slot==nil then
    -- Resolving an unregistered legacy slot via activeSlot can move the
    -- original before validation. Keep it in place until the launcher adopts it.
    if id=="black" and not SaveData.getCart() and #SaveData.live.registry(id,fs)==0 then
      for _,suffix in ipairs(copies) do
        if fs.getInfo(legacy..suffix) then return legacy end
      end
    end
    slot=SaveData.live.activeSlot(id) or "slot1"
  end
  if type(slot)~="string" or not slot:match("^slot%d+$") then return nil end
  return "saves/"..SaveData.live.key(id).."/"..slot..".lua"
end

-- Prefer a valid committed save. If interrupted after truncation, the staged
-- copy is newer than the backup. Inspect every copy before replacing any:
-- an unreadable or newer-version file may hold progress we cannot reproduce.
local function inspect(g,fs,main,writing)
  local best,exists
  for _,suffix in ipairs(copies) do
    local path=main..suffix
    local info=fs.getInfo(path)
    if info then
      exists=true
      if info.size and info.size>limits.maxBytes then return nil,"damaged" end
      local bytes=fs.read(path)
      if type(bytes)~="string" or info.size and #bytes~=info.size then return nil,"io" end
      local data=Serializer.decode(bytes,limits)
      -- A misplaced save is not a damaged copy. Keep it intact even if
      -- the same slot also has a recoverable backup for this edition.
      if type(data)=="table" and data.engine=="game5" and data.version~=version(g)
          and (data.version=="black" or data.version=="white") then return nil,"slot" end
      local p,reason=Profile.restore(data,g.field,g.battle)
      -- Missing map resources cannot justify rollback or replacement.
      -- An unavailable older backup still permits reading a good main.
      local unavailable=Persistence.missingData[reason]
      if reason=="future" or unavailable and (writing or not best) then return nil,reason end
      if p and not best then best={player=p,bytes=bytes,suffix=suffix} end
    end
  end
  if exists and not best then return nil,"damaged" end
  return best
end

local function leaveCounter(field,p)
  if field.room and p.rail==nil and field:room(p)==489 and p.x>=5 and p.x<=9 and p.y>=7 and p.y<=10 then
    p.x,p.y,p.dir=7,12,"up"
  end
end

-- Title Continue and quick load: player, hasFile, recovered, errorCode.
local function read(g,slot)
  local fs=SaveData.persistenceFs()
  local id=version(g)
  local main=filename(fs,slot,id)
  if not main then return nil,true,false,"slot" end
  local best,err=inspect(g,fs,main)
  if not best then return nil,err~=nil,false,err end
  if best.player.version~=id then return nil,true,false,"damaged" end
  leaveCounter(g.field,best.player)
  return best.player,true,best.suffix~=""
end

function Persistence.read(g,slot)
  local ok,p,exists,recovered,err=pcall(read,g,slot)
  if not ok then return nil,true,false,"io" end
  return p,exists,recovered,err
end

local function verified(fs,path,bytes)
  return fs.write(path,bytes) and fs.read(path)==bytes
end

local function write(g,slot)
  local p=g.player
  local accepted,reason=Profile.valid(p,g.field,g.battle)
  if not accepted then return false,reason or "invalid" end
  local fs=SaveData.persistenceFs()
  local id=version(g)
  local main=filename(fs,slot,id)
  if not main or p.version~=id then return false,"slot" end
  local best,err=inspect(g,fs,main,true)
  if err then return false,err end

  -- Check the exact serialized form before writing. Update the session
  -- timestamp only once the main file has been read back successfully.
  local body={}
  for k,v in pairs(p) do if k~="options" then body[k]=v end end
  body.meta=SaveData.buildMeta(nil,p.meta)
  SaveData.stampCart(body.meta)
  body.contentEdited=g.cart and g.cart.edits and true or nil
  local ok,bytes=pcall(Serializer.encode,body)
  if not ok then return false,"invalid" end
  accepted,reason=Profile.valid(Serializer.decode(bytes,limits),g.field,g.battle)
  if not accepted then return false,reason or "invalid" end

  if main~=legacy and fs.createDirectory and not fs.createDirectory(main:match("^(.*)/")) then return false,"io" end
  local tmp,bak=main..".tmp",main..".bak"
  if best and best.suffix~=".bak" and not verified(fs,bak,best.bytes) then return false,"io" end
  if not verified(fs,tmp,bytes) then
    -- If the very first write failed, don't leave a partial file that would
    -- permanently block a retry in this previously empty slot.
    if not best then fs.remove(tmp) end
    return false,"io"
  end
  if not verified(fs,main,bytes) then return false,"io" end
  p.meta=body.meta
  pcall(fs.remove,tmp)
  -- A direct launch can create slot1 before the launcher has a registry.
  if not best and not slot then
    SaveData.refreshSlotResolution(SaveData.live.key(id))
    if SaveData.getCart() then SaveData.live.activeSlot(id) end
  end
  if not slot then pcall(SaveData.stampCartSlot,fs) end
  return true
end

function Persistence.write(g,slot)
  local ok,saved,err=pcall(write,g,slot)
  if not ok then return false,"io" end
  return saved,err
end

function Persistence.importSave(g,file)
  g:notice("Import .sav files from the launcher.")
  return false,"unsupported"
end

function Persistence.exportSave(g)
  local ok,path=require("src.import.SaveFileIO").exportActiveSlot(version(g))
  g:notice(ok and "Exported "..(path:match("[^/\\]+$") or path) or path)
  return ok,not ok and path or nil
end

return Persistence
