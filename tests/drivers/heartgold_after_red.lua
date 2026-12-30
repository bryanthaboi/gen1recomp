-- Takes route saves from right after the Kimono Girls to right after Red, by
-- hand: what the League, Kanto, Oak and the choice of a Kanto starter leave
-- behind, as far as Johto's cliffs ask for it. A stand-in for legs that
-- nobody has played yet; the real story replaces it. Changes the folders:
--   HEARTGOLD_ROM=... luajit tests/drivers/heartgold_after_red.lua <copy of a profile>...
package.path="./?.lua;./?/init.lua;"..package.path
local Serializer=require("src.core.SaveSerializer")
local Roster=require("src.core.game4.battle.Roster")
local Profile=require("src.core.game4.Profile")
local function read(path) local f=assert(io.open(path,"rb"));local s=f:read("*a");f:close();return s end
local cart=require("src.import.gen4.Cart").open(read(assert(os.getenv("HEARTGOLD_ROM"),"Set HEARTGOLD_ROM")))
local LEVEL,TENTACOOL,MASTER_BALL=66,72,1
local set={0x108,0x964,0x97F,0x998,0x15E,0xEA}
local vars={[0x4081]=3,[0x4110]=2,[0x4121]=1,[0x4135]=8,[0x4096]=2,[0x4131]=6,[0x40F9]=1,[0x40FA]=2}
local items={[MASTER_BALL]=1,[426]=1,[427]=1,[26]=12,[25]=12,[27]=6,[28]=4}

for _,profile in ipairs(arg) do
  local slots=assert(Serializer.decode(read(profile.."/options.lua"))).saveSlots.heartgold
  local path=profile.."/saves/heartgold/"..slots.active..".lua"
  local p=assert(Serializer.decode(read(path)),"Cannot read "..path)
  assert(p.vars[tostring(0x40FA)]==1 and p.badges==8,"Not right after the Kimono Girls: "..path)
  for badge=8,15 do Profile.giveBadge(p,badge) end
  for _,id in ipairs(set) do p.flags[tostring(id)]=true end
  for id,value in pairs(vars) do p.vars[tostring(id)]=value end
  for id,count in pairs(items) do p.inventory[tostring(id)]=count end
  p.nationalDex,p.mapUnlock=true,2
  -- The climber of the way east, for whom somebody small made room.
  p.party[3]={species=TENTACOOL,level=22,pid=255,gender=0}
  for i,record in ipairs(p.party) do
    if i==1 then record.level,record.experience=math.max(record.level,LEVEL),nil end
    record.hp,record.maxHp,record.status=nil,nil,nil
  end
  Roster.prepare(cart,p)
  Roster.sync(p)
  local f=assert(io.open(path,"wb"))
  f:write(Serializer.encode(p));f:close()
  print(profile,p.map,p.party[1].species,p.party[1].level,p.party[1].hp)
end
