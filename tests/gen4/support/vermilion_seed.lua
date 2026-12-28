-- Turns the saves at the end of the Ice Path into one for the route leg
-- surge: the League is won, the Fast Ship has landed and the lead is Lv. 58.
-- What the story does in between is set by hand, until the legs before it can
-- be played.
--   HEARTGOLD_ROM=... HEARTGOLD_OPEN=vermilion luajit -ltests.gen4.support.regions
--     tests/gen4/support/vermilion_seed.lua <copy of a profile folder> [doll]
-- doll also repairs the Power Plant and lets the Copycat ask for her Doll.
local SaveData=require("src.core.SaveData")
local Profile=require("src.core.game4.Profile")
local folder=assert(arg[1],"Name a copy of a profile folder")
local file=folder.."/saves/heartgold/"..dofile(folder.."/options.lua").saveSlots.heartgold.active..".lua"
local p=dofile(file)
local function on(...) for _,id in ipairs({...}) do p.flags[tostring(id)]=true end end
local function off(...) for _,id in ipairs({...}) do p.flags[tostring(id)]=false end end
Profile.giveBadge(p,7)
on(0x998,0x0EA,0x103,0x108,0x10A,0x168,0x97E,0x9B5,242,528,571,572,576,577,580,2404)
off(422,521,593,607,744)
for id,value in pairs({[0x4079]=4,[0x407B]=2,[0x4081]=3,[0x408A]=1,[0x40C3]=1,[0x40C4]=1,[0x40C5]=1,
    [0x40C7]=1,[0x40CB]=7,[0x40F3]=1,[0x40FA]=2,[0x4108]=9,[0x410C]=6,[0x4110]=1,[0x411A]=0}) do
  p.vars[tostring(id)]=value
end
if arg[2]=="doll" then on(0x118,0x119,600);off(764) end
p.actors,p.y=nil,nil
p.map,p.x,p.z,p.dir,p.spawn=54,1309,339,"up",18
local rom=assert(io.open(os.getenv("HEARTGOLD_ROM"),"rb"))
local cart=require("src.import.gen4.Cart").open(rom:read("*a"))
rom:close()
local lead=p.party[1]
lead.level,lead.experience,lead.maxHp,lead.hp=58,nil,nil,nil
require("src.core.game4.battle.Roster").prepare(cart,p)
p.level,p.experience,p.maxHp,p.hp=lead.level,lead.experience,lead.maxHp,lead.hp
local r=require("tests.gen4.support.field_run").new(cart,p)
r:continue()
assert(r:continue(),"Continue changes this save")
local out=assert(io.open(file,"wb"))
out:write(r:save())
out:close()
