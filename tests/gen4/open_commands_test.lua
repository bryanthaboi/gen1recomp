-- HEARTGOLD_ROM=/path/to/your.nds luajit tests/gen4/open_commands_test.lua
-- No open map may ask for a command the port doesn't have: every script of
-- its people, signs, tiles and arrival is read in all its branches. To see
-- what a region still needs, before opening it:
--   HEARTGOLD_OPEN=olivine luajit tests/gen4/open_commands_test.lua
local T=require("tests.harness").suite("HeartGold commands on open maps")
require("tests.gen4.support.regions")
local Events=require("src.core.game4.field.Events")
local Scripts=require("tests.gen4.support.scripts")
local World=require("src.core.game4.World")

-- Branches no player can get to yet, although an open map has them: script
-- bank and address of the command, and what keeps it away. Take a row out
-- together with the thing in its way, and the rest of the branch is read too.
local away={
  ["4/0074"]="nobody comes back from the link rooms",
  ["4/014F"]="nobody comes back from the link rooms",
}
if World.names[479] then -- the Pal Park desk
  for _,at in ipairs({"053D","057E","05B9","05F2","062B"}) do
    away["812/"..at]="no cartridge of an older game is in the other slot"
  end
end
-- Commands that can be read but have no effect.
local found,Index=pcall(require,"src.core.game4.field.ops.Index")
local waiting=found and Index.waiting or {}

local rom=os.getenv("HEARTGOLD_ROM")
if not rom or rom=="" then T.finish();return end
local file=assert(io.open(rom,"rb"))
local cart=require("src.import.gen4.Cart").open(file:read("*a"))
file:close()
local world=World.new(cart)

-- Whether A gets an answer from someone, through the game's own code.
local function answers(map,o)
  local around=setmetatable({objects=function() return {o} end,level=function() return true end,
    tile=function() return 0 end},{__index=world})
  local p={map=map,x=o.x,z=o.z+1,dir="up",flags={},vars={}}
  local events=setmetatable({game={cart=cart,world=around,player=p},maps={}},Events)
  return events:ahead(p)=="npc"
end

local count,silent,idle=0,{},{}
for map in pairs(World.names) do
  local people={}
  for _,o in ipairs(world:allObjects(map)) do people["person "..o.id]=o end
  for _,s in ipairs(Scripts.of(world,cart,map)) do if s.id>0 and s.id<65535 then
    count=count+1
    local where=("map %d, %s, script %d"):format(map,s.what,s.id)
    local ops,unknown=Scripts.read(cart,map,s.id,away)
    T.check(ops,"no such script: "..where)
    local person=people[s.what]
    if next(unknown or {}) and person and not answers(map,person) then silent[s.id]=true
    else
      for op,at in pairs(unknown or {}) do
        T.check(false,("unknown command %d at %s: %s"):format(op,at,where))
      end
      for op in pairs(ops or {}) do if waiting[op] then idle[op]=idle[op] or where end end
    end
  end end
end
T.check(count>800,"scripts read ("..count..")")
for place,why in pairs(away) do T.eq(why,"seen","still a branch of an open map: "..place) end
local function names(list)
  local out={}
  for id in pairs(list) do out[#out+1]=id end
  table.sort(out)
  return table.concat(out," ")
end
print("People who don't answer yet, for want of a command: scripts "..names(silent))
for op,where in pairs(idle) do print(("Command %d has no effect yet: %s"):format(op,where)) end
T.finish()
