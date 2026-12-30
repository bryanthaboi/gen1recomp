-- Verify fresh-profile Opening.sync and phase-specific reveal dependencies
-- for #866 default hide flags (780, 804, 759) against supplied IRBO data.
-- Reuses existing 780 migration matrix checks in test_black_scripts.lua.
local T = require("tests.harness")
local Opening = require("src.core.game5.script.Opening")
local Profile = require("src.core.game5.Profile")
local Serializer = require("src.core.SaveSerializer")

-- 1. Fresh profile Opening.sync behavior (memory-only, no ROM needed).
local fresh = Profile.new()
T.eq(fresh.stage, 0, "fresh profile starts at stage 0")
Opening.sync(fresh)
T.eq(fresh.flags[780], nil, "stage 0 does not pre-seed 780")
T.eq(fresh.flags[804], nil, "stage 0 does not pre-seed 804")
T.eq(fresh.flags[759], nil, "stage 0 does not pre-seed 759")

fresh.stage, fresh.starter = 1, 495
Opening.sync(fresh)
T.eq(fresh.flags[780], true, "stage 1 sync sets 780 pre-reveal")
T.eq(fresh.flags[804], true, "stage 1 sync sets 804 pre-reveal")
T.eq(fresh.flags[759], true, "stage 1 sync sets 759 pre-reveal")
-- Must not globally seed unrelated #866 flags.
T.eq(fresh.flags[758], nil, "does not globally seed unrelated actor flag 758")

-- Explicit false and post-reveal absent must remain untouched by Opening.sync.
local activeReveal = Profile.new()
activeReveal.stage, activeReveal.starter = 5, 495
activeReveal.vars[0x40d2] = 1
activeReveal.vars[0x4099] = 2
activeReveal.vars[0x40cf] = 1
Opening.sync(activeReveal)
T.eq(activeReveal.flags[780], nil, "sync preserves post-reveal absent 780 (0x40d2=1)")
T.eq(activeReveal.flags[804], nil, "sync preserves post-reveal absent 804 (0x4099=2)")
T.eq(activeReveal.flags[759], nil, "sync preserves post-reveal absent 759 (0x40cf=1)")

local explicitFalse = Profile.new()
explicitFalse.stage, explicitFalse.starter = 1, 495
explicitFalse.flags[780], explicitFalse.flags[804], explicitFalse.flags[759] = false, false, false
Opening.sync(explicitFalse)
T.eq(explicitFalse.flags[780], false, "sync preserves explicit false 780")
T.eq(explicitFalse.flags[804], false, "sync preserves explicit false 804")
T.eq(explicitFalse.flags[759], false, "sync preserves explicit false 759")

-- A new game takes every flag of the cartridge's setup list.
do
  local function words(...)
    local out={}
    for i=1,select("#",...) do
      local n=select(i,...)
      out[i]=string.char(n%256,math.floor(n/256)%256)
    end
    return table.concat(out)
  end
  local setup=words(8,0,0,0,0,0,0xfd13,0x04,2,0,0x02,0x23,565,0x23,0x97e,0x28,0x4116,1,0x23,566,0x05)
  local cart={member=function(_,archive,index)
    assert(archive=="a/0/5/7" and index==866,"unexpected member")
    return setup
  end}
  local new=Profile.new()
  new.stage,new.starter=1,495
  new.flags[566]=false
  Opening.begin(new,cart)
  T.eq(new.flags[565],true,"setup flag")
  T.eq(new.flags[0x97e],true,"laboratory flag before the visit")
  T.eq(new.flags[566],false,"setup keeps an explicit false")
  T.eq(new.vars[0x4116],1,"setup variable")
  T.eq(new.flags[780],true,"setup also syncs the opening")
  new.stage=4
  Opening.begin(new,cart)
  T.eq(new.flags[0x97e],nil,"laboratory visit clears its flag")
end

-- 2. Phase-specific Opening.restore round-trip matrix for 804 and 759
-- (780's nine migration checks are covered in test_black_scripts.lua).
for _, spec in ipairs({
  {map = "zone:107", flag = 804, var = 0x4099, reveal = 2, max = 3},
  {map = "zone:214", flag = 759, var = 0x40cf, reveal = 1, max = 1},
}) do
  for progress = 0, spec.max do
    for _, value in ipairs({true, false, "absent"}) do
      local old = {stage = 5, map = spec.map, flags = {}, vars = {[spec.var] = progress}}
      if value ~= "absent" then old.flags[spec.flag] = value end
      local loaded = Opening.restore(Serializer.decode(Serializer.encode(old)))
      local expected = value
      if value == "absent" then expected = progress < spec.reveal and true or nil end
      T.eq(loaded.flags[spec.flag], expected,
        ("%s flag %d var 0x%x=%d val=%s"):format(spec.map, spec.flag, spec.var, progress, tostring(value)))
    end
  end
end

-- 3. Verify directly against supplied IRBO #866 defaults, field visibility and pre-reveal Script.enter.
local path = os.getenv("BLACK_ROM")
if not path then
  T.finish("Black story visibility (memory-only; set BLACK_ROM for IRBO checks)")
  return
end

local f = assert(io.open(path, "rb"))
local cart = require("src.import.gen5.Cart").open(f:read("*a"))
f:close()

local Binary = require("src.import.gen5.Binary")
local Field = require("src.core.game5.Field")
local Script = require("src.core.game5.script.Script")
local field = Field.new(cart)

-- Confirm supplied #866 sets 780, 759 and 804 at their exact verified offsets.
local r866 = Binary.reader(cart:member("a/0/5/7", 866))
for _, pair in ipairs({{0x0138, 780}, {0x0194, 759}, {0x01e4, 804}}) do
  T.eq(r866.u16(pair[1]), 0x0023, ("#866 +0x%x SET opcode"):format(pair[1]))
  T.eq(r866.u16(pair[1] + 2), pair[2], ("#866 +0x%x flag %d"):format(pair[1], pair[2]))
end

-- The whole list, not only the flags with a known reveal point.
do
  local new=Profile.new()
  new.stage,new.starter=1,495
  Opening.begin(new,cart)
  local count=0
  for _,on in pairs(new.flags) do if on then count=count+1 end end
  T.check(count>=134,"every setup flag is set, got "..count)
  T.eq(new.flags[0x23c],true,"Route 3 event flag")
  T.eq(new.vars[0x4116],1,"setup variable from the cartridge")
end

-- Check actual Field actor visibility on a fresh synced profile!
local p = Profile.new()
p.stage, p.starter, p.townMap = 5, 495, true
Opening.sync(p)

-- zone:342 Actor 1 (16,11, flag=780) is hidden on fresh profile -> bell tile walkable.
p.map, p.x, p.y = "zone:342", 16, 12
T.eq(field:objectAt(p, 16, 11), nil, "zone:342 actor 1 hidden on fresh profile")
T.eq(field:tile(p, 16, 11), "floor", "zone:342 (16,11) walkable on fresh profile")

-- zone:107 Actor 13 (76,269, flag=804) is hidden pre-badge-6 -> tile clear!
p.map, p.x, p.y = "zone:107", 76, 270
T.eq(field:objectAt(p, 76, 269), nil, "zone:107 actor 13 hidden pre-reveal")
T.eq(field:tile(p, 76, 269), "floor", "zone:107 (76,269) clear pre-reveal")
-- Once #216 e5 clears 804 and sets 0x4099=2, Actor 13 becomes visible!
p.vars[0x4099], p.flags[804] = 2, false
local rival = field:objectAt(p, 76, 269)
T.check(rival and rival.id == 13, "zone:107 actor 13 visible at 0x4099=2 reveal")

-- zone:214 Actor 0 (flag=759) hidden pre-0x40cf=1 while Actor 5 (flag=758) stays visible!
p.map = "zone:214"
local function actorVisible(id)
  for _, a in ipairs(field:actors(p)) do
    if a.id == id then return true end
  end
  return false
end
T.eq(actorVisible(0), false, "zone:214 actor 0 (flag 759) hidden pre-reveal")
T.eq(actorVisible(5), true, "zone:214 actor 5 (flag 758) visible pre-reveal")
-- After #428 e4 (0x40cf=1, SET 758, CLEAR 759), Actor 0 becomes visible and Actor 5 hides!
p.vars[0x40cf], p.flags[758], p.flags[759] = 1, true, false
T.eq(actorVisible(0), true, "zone:214 actor 0 visible post-reveal")
T.eq(actorVisible(5), false, "zone:214 actor 5 hidden post-reveal")

-- Pre-reveal Script.enter on zone:107 reconstructs missing flag 804 on older save,
-- and leaves explicit false / post-reveal absent untouched.
local g = {
  cart = cart, field = field,
  player = {stage = 5, map = "zone:107", x = 100, y = 300, dir = "up", flags = {}, vars = {[0x4099] = 1}},
  audio = {effect = function() end}, say = function() end, music = function() end,
}
local ok, err = Script.enter(g, field:zone("zone:107"))
T.check(ok, err or "zone:107 pre-reveal Script.enter")
T.eq(g.player.flags[804], true, "Script.enter restores absent 804 pre-reveal")

g.player.flags = {[804] = false}
ok, err = Script.enter(g, field:zone("zone:107"))
T.check(ok, err or "zone:107 explicit false Script.enter")
T.eq(g.player.flags[804], false, "Script.enter preserves explicit false 804")

T.finish("Black story visibility")
