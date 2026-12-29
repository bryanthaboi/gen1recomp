-- Both setup hooks allocate a manager. The field releases its managers
-- separately when a map is torn down. No manager belongs in player data.
local Binary=require("src.import.gen5.Binary")
local Logger=require("src.core.Logger")
local Crowd=require("src.core.game5.field.StreetCrowd")
local Streets={}
local pairsByZone={
  [32]={entry=1,first=0x16,start=0x1c,resume=0x20},
  [33]={entry=2,first=0xd3,start=0xfc,resume=0x100},
  [34]={entry=1,first=0x0e,start=0x0e,resume=0x12},
  [254]={entry=3,first=0xf6,start=0x151,resume=0x21d,restore=0x1d4},
}

local function check(g,z)
  local pair=assert(pairsByZone[z.id],"unsupported street")
  assert(z.script==2*z.id and z.init==z.script+1,"unknown street member")
  local cart=g.cart or g.field.cart
  local hooks=Binary.reader(cart:member("a/0/5/7",z.init))
  local r=Binary.reader(cart:member("a/0/5/7",z.script))
  for i,at in ipairs({pair.start,pair.resume}) do
    local offset=(i-1)*6
    local entry=pair.entry+i-1
    assert(hooks.u16(offset)==5-i and hooks.u16(offset+2)==entry,
      "unmatched street setup hooks")
    local target=entry*4+r.s32(entry*4-4)
    local nextOp=z.id==254 and i==1 and 9 or 2
    assert(target==(i==1 and pair.first or pair.restore or pair.resume)
      and r.u16(at)==0x134 and r.u16(at+2)==nextOp,"invalid street setup")
  end
  return pair
end

function Streets.command(s)
  local pair=check(s.g,s.zone)
  assert(s.member==s.zone.script and s.hook==4 and s.entry==pair.entry
    and s.at==pair.start,"unexpected street setup")
  -- Defer allocation until all entry scripts have succeeded. A failed
  -- landing keeps the old field and all of its actors intact.
  s.street=s.zone.id
end

function Streets.clear(g)
  local f=g.field
  if not f then return end
  for _,street in ipairs(f.streetManagers or {}) do
    Crowd.release(f,street)
    for i=1,32 do street.slots[i]=nil end
  end
  f.activeStreet,f.street,f.streetManagers,f.streetDiagnostic=nil,nil,nil,nil
end

function Streets.open(g,id,resume)
  local f=g.field
  if not resume and id==f.activeStreet then return true end
  Streets.clear(g)
  if not id then return true end
  local pair=pairsByZone[id]
  local street={id=id,slots={},elapsed=0}
  for i=1,32 do street.slots[i]={} end
  f.street,f.activeStreet,f.streetManagers=street,id,{street}
  local ok,loaded,err=pcall(Crowd.init,f,street,g.player)
  if ok and loaded then return true end
  Streets.clear(g)
  local location=("Zone %d, a/0/5/7 #%d entry %d +0x%X cmd 0x0134"):format(
    id,2*id,pair.entry+(resume and 1 or 0),resume and pair.resume or pair.start)
  f.streetDiagnostic=location.." "..tostring(ok and err or loaded)
  Logger.warn(f.streetDiagnostic)
  if not resume and g.notice then g:notice("Missing or damaged street data. Please re-import Black.") end
  return nil,f.streetDiagnostic
end

function Streets.update(g,dt)
  for _,street in ipairs(g.field.streetManagers or {}) do
    Crowd.update(g,street,dt)
  end
end

-- A loaded save already has its story variables. Validate the paired
-- setup without replaying the arrival script's variable assignments.
function Streets.restore(g)
  local f=g.field
  local z=f and f.zone and f:zone(g.player.map)
  if not z or not pairsByZone[z.id] then Streets.clear(g) return true end
  -- Member 508 e4 checks the weekday and time band stored by e5 on
  -- entry. A reload must not run e5 and reset the trainer pair.
  if z.id==254 then
    local vars=g.player.vars
    if (vars[0x40a4] or 0)==0 or vars[0x4000]~=5 or
        (vars[0x4001]~=2 and vars[0x4001]~=3) then
      Streets.clear(g)
      return true
    end
  end
  local ok,err=pcall(check,g,z)
  if not ok then
    Streets.clear(g)
    local pair=pairsByZone[z.id]
    return nil,("Zone %d, a/0/5/7 #%d entry %d +0x%X cmd 0x0134: %s"):format(
      z.id,z.script,pair.entry+1,pair.resume,err)
  end
  return Streets.open(g,z.id,true)
end

return Streets
