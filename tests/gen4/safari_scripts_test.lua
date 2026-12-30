-- HEARTGOLD_ROM=/path/to/your.nds luajit tests/gen4/safari_scripts_test.lua
-- Every script of the Safari Zone, its gate and its Pokémon Center is known,
-- and so are the shared ones about objects, Balls and the way out.
local T=require("tests.harness").suite("HeartGold Safari Zone scripts")
local rom=os.getenv("HEARTGOLD_ROM")
if not rom or rom=="" then T.finish();return end
require("tests.gen4.support.regions")
local Maps=require("src.core.game4.Maps")
for id,name in pairs(Maps.region) do if name=="safari" then Maps[id]=Maps.all[id] end end
local file=assert(io.open(rom,"rb"))
local cart=require("src.import.gen4.Cart").open(file:read("*a"))
file:close()
local Scripts=require("tests.gen4.support.scripts")
local World=require("src.core.game4.World")
local world=World.new(cart)
local maps,seen=0,0
local all={}
for id,name in pairs(Maps.region) do
  if name=="safari" then
    maps=maps+1
    for _,script in ipairs(Scripts.of(world,cart,id)) do
      if script.id>0 and not Scripts.builtin[script.id] then
        local ops,unknown=Scripts.read(cart,id,script.id)
        T.check(ops~=nil,"map "..id.." "..script.what.." has script "..script.id)
        for op,place in pairs(unknown or {}) do T.check(false,("map %d %s: op %d at %s"):format(id,script.what,op,place)) end
        for op in pairs(ops or {}) do all[op]=true end
        seen=seen+1
      end
    end
  end
end
T.eq(maps,19,"the region's maps")
T.check(seen>30,seen.." scripts")
for id=8800,8806 do
  local ops,unknown=Scripts.read(cart,357,id)
  T.check(ops~=nil,"shared script "..id)
  T.eq(next(unknown or {}),nil,"script "..id.." is known")
  for op in pairs(ops or {}) do all[op]=true end
end
for _,op in ipairs({447,716,717,718,719,720,721,791,792,822,823,824}) do T.check(all[op],"op "..op.." is used") end
T.finish()
