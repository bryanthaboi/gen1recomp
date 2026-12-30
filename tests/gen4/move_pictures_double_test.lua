-- Every move in a double battle: from its four places, and with one of them
-- empty.
-- HEARTGOLD_ROM=/path/to/your.nds luajit tests/gen4/move_pictures_double_test.lua
package.path="./?.lua;./?/init.lua;"..package.path
local T=require("tests.harness").suite("HeartGold move pictures in double battles")
local rom=os.getenv("HEARTGOLD_ROM")
if not rom or rom=="" then print("SKIP move_pictures_double_test (set HEARTGOLD_ROM)") return end
local file=assert(io.open(rom,"rb"))
local cart=require("src.import.gen4.Cart").open(file:read("*a"))
file:close()
local System=require("src.core.game4.battle.anim.System")
local Pictures=require("tests.gen4.support.pictures")
local ctx=Pictures.ctx

T.same(Pictures.sweep(cart,"a/0/1/0",1,467,true),{},"double battles")
-- One of the four has fallen. Each move is tried from one place, with its
-- partner gone and with the target's gone.
do
  local broken,every={},Pictures.every
  for gone=0,3 do
    for id=1,467 do
      for attacker=0,3 do
        -- The one across, or its partner.
        local defender=attacker%2==0 and 1 or 0
        if defender==gone then defender=defender+2 end
        if attacker~=gone and (every or attacker==id%4 and gone~=(attacker%2==0 and 1 or 0)) then
          local c=ctx(attacker,true)
          c.battlers[gone],c.defender=nil,defender
          local ok,record=pcall(System.run,cart,"a/0/1/0",id,c)
          if not ok or next(record.missing) then broken[#broken+1]=id..":"..gone end
        end
      end
    end
  end
  T.same(broken,{},"double battles with an empty place")
end
T.finish()
