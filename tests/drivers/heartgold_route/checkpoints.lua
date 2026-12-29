-- Only clean route profiles are reusable. Read the persisted registry, not
-- the cached active slot. Recovery from damaged saves is a separate test.
local Serializer=require("src.core.SaveSerializer")
local M={}
local GameVersion=require("src.core.GameVersion")

function M.read(fs)
  local version=GameVersion.get()=="soulsilver" and "soulsilver" or "heartgold"
  local dir="saves/"..version
  local flat="save_"..version..".lua"
  local function read(path)
    local bytes=assert(fs.read(path),"Cannot read "..path)
    return bytes,assert(Serializer.decode(bytes),"Invalid "..path)
  end
  local options={}
  if fs.getInfo("options.lua") then local _,o=read("options.lua");options=o end
  local reg=options.saveSlots and options.saveSlots[version] or {list={}}
  local slots={}
  for _,id in ipairs(reg.list) do
    assert(id:match("^slot%d+$") and not slots[id],"Invalid checkpoint id "..id)
    slots[id]=read(dir.."/"..id..".lua")
  end
  for _,name in ipairs(fs.getDirectoryItems(dir)) do
    -- A phase may write its own save more than once.
    local id=name:match("^(slot%d+)%.lua$") or name:match("^(slot%d+)%.lua%.bak$")
    assert(id and slots[id],"Refusing to overwrite or recover "..dir.."/"..name)
  end
  assert(not fs.getInfo(flat..".bak") and not fs.getInfo(flat..".tmp"),"Unexpected flat save recovery")
  local first
  if fs.getInfo(flat) then
    assert(#reg.list==0,"Mixed flat and numbered checkpoints")
    first=read(flat)
  end
  assert(#reg.list==0 and not reg.active or slots[reg.active],"Missing active checkpoint")
  return {list=reg.list,active=reg.active,slots=slots,flat=first}
end

function M.verify(before,after,phase)
  if phase=="gym" then
    assert(not before.flat and #before.list==0 and after.flat,"Expected a fresh Gym save")
    return
  end
  -- The first Continue moves exactly the Gym save to slot1.
  if before.flat then
    assert(phase=="south" and after.slots.slot1==before.flat,"Gym migration changed the save")
    assert(after.list[1]=="slot1","Gym must be the first checkpoint")
  end
  assert(not after.flat,"Unexpected flat checkpoint")
  for i,id in ipairs(before.list) do
    assert(after.list[i]==id,"Checkpoint order changed at "..id)
    assert(after.slots[id]==before.slots[id],"Changed earlier save "..id)
  end
  if phase=="return" then
    assert(#after.list==#before.list and after.active==before.active,"F6 changed the selected save")
  else
    assert(#after.list==(before.flat and 2 or #before.list+1) and after.active==after.list[#after.list],
      phase.." did not leave one new active save")
  end
end

return M
