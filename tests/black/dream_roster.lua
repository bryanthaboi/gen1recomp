-- Run only against an isolated field checkpoint with an empty Entree Forest.
assert(home:match("/dream%-") and os.getenv("BLACK_CONTINUE")=="1")
local Dream=require("src.core.game5.native.Dream")
local function check(duplicate)
  local count=0
  local unique={}
  for _,area in ipairs(Dream.areas) do
    for _,id in ipairs(area.ids) do
      assert(not unique[id],id)
      unique[id]=true
      count=count+1
      r.dream_species=id
      T(0,c.BLACK_DREAM)
      assert(f.dream_status==(duplicate and -6 or id),("species %d returned %d"):format(id,f.dream_status))
    end
  end
  assert(count==140)
end
F(355)
assert(free())
if not has(c.BLACK_CGEAR) then
  r.dream_species=133
  T(0,c.BLACK_DREAM)
  assert(f.dream_status==-2)
  print("Invitations unavailable before getting the C-Gear")
  return
end
check(false)
save()
T(0,c.BLACK_LOAD)
assert(f.save_status==3)
F(355)
assert(free())
check(true)
print("All local visitors accepted and all duplicates rejected after save and reload")
