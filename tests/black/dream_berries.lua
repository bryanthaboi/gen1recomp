-- Validate the whole Berry pocket and the actual twenty delivery slots.
-- Use a disposable checkpoint with no unclaimed Dream World parcels.
assert(home:match("/dream%-") and os.getenv("BLACK_CONTINUE")=="1")
local function offer(id,expected)
  r.dream_species=-id
  T(0,c.BLACK_DREAM)
  assert(f.dream_status==expected,("item %d returned %d"):format(id,f.dream_status))
end
local function reload()
  T(0,c.BLACK_LOAD)
  assert(f.save_status==3)
  F(355)
  assert(free())
end
F(355)
assert(free() and has(c.BLACK_CGEAR))
for _,item in ipairs({1,148,213,574,65536+149,2147483648}) do offer(item,-1) end
for first=149,212,20 do
  local last=math.min(first+19,212)
  for item=first,last do offer(item,0x10000+item) end
  if last<212 then
    offer(last+1,-9)
    for item=first,last do offer(item,-8) end
    reload()
  end
end
save()
reload()
for item=209,212 do offer(item,-8) end
print("All 64 Berries, duplicate, full queue, save and reload passed")
