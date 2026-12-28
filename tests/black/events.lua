-- Operate only on a temporary QA copy. A valid card goes in the normal
-- album, survives a save and reload, and cannot be received twice.
local Gifts=require("src.core.game5.native.Gifts")
assert(os.getenv("BLACK_CONTINUE")=="1")
assert(not Gifts.valid("") and not Gifts.valid(string.rep("\0",204)))
for i=1,#Gifts.events do assert(Gifts.valid(Gifts.card(i))) end
local selected=tonumber(os.getenv("BLACK_EVENT")) or 1
local expected=assert(Gifts.events[selected])
local function offer(i)
  core:card(Gifts.card(i))
  T(0,c.BLACK_GIFT)
  print("card",i,f.gift_status)
  return f.gift_status
end
F(380)
assert(free() and f.zone==28,"use a Castelia checkpoint")
core:card(string.rep("\0",204))
T(0,c.BLACK_GIFT)
assert(f.gift_status==-1)
local size=f.party
assert(offer(selected)>=0)
assert(offer(selected)==-2)
save()
T(0,c.BLACK_LOAD)
assert(f.save_status==3)
F(380)
assert(free() and offer(selected)==-2)
T(0,c.BLACK_INSPECT)
local id=assert(core:inspect():match("object (%d+) [^\n]- Center\n"))
obj(tonumber(id),false)
F(300)
S("gift-center")
assert(free() and f.zone==41)
local function collect()
  T(0,c.BLACK_INSPECT)
  local courier=assert(core:inspect():match("object (%d+) 2 5 18 "),"missing deliveryman")
  obj(tonumber(courier))
  local log=""
  local message=f.message
  for i=1,2400 do
    T(i%16<4 and "A" or 0)
    if f.message~=message then
      message=f.message
      T(0,c.BLACK_DETAILS)
      local text=core:inspect():match("text ([^\n]*)") or ""
      print(text)
      log=log.." "..text
    end
    if free() and i>28 then break end
  end
  assert(free())
  F(40)
  return log
end
local log=collect()
assert(log:lower():find(expected.name:lower(),1,true),log)
if expected.species then
  assert(f.party==size+1)
  T(0,c.BLACK_DETAILS)
  assert(core:inspect():find("party "..size.." "..expected.species.." "..expected.level.." ",1,true))
end
S("gift-claimed")
assert(offer(selected)==-2)
save()
print("Event rejection, duplicate, save, reload and pickup passed for "..expected.name)
