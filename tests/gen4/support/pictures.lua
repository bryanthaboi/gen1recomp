-- Runs the scripts of moves without a battle, for the picture suites.
local System=require("src.core.game4.battle.anim.System")
require("src.core.game4.battle.anim.Effects")
local Pictures={}
-- HEARTGOLD_PICTURES=all tries every place of a double battle. Otherwise each
-- move is tried from one place on both sides. All of it takes over a minute.
Pictures.every=os.getenv("HEARTGOLD_PICTURES")=="all"

function Pictures.ctx(attacker,double,variant,weather)
  local places=double and {[0]={type=2,x=44,y=112},{type=3,x=212,y=50},{type=4,x=84,y=120},{type=5,x=172,y=42}}
    or {[0]={type=0,x=64,y=112},{type=1,x=192,y=50}}
  return {battlers=places,attacker=attacker,defender=1-attacker%2,double=double,variant=variant,weather=weather}
end
-- The numbers that failed.
function Pictures.sweep(cart,archive,first,last,double,variant,weather)
  local broken={}
  for id=first,last do
    for attacker=0,double and 3 or 1 do
      if not double or Pictures.every or math.floor(attacker/2)==id%2 then
        local ok,record=pcall(System.run,cart,archive,id,Pictures.ctx(attacker,double,variant,weather))
        if not ok or next(record.missing) then broken[#broken+1]=id..":"..attacker end
      end
    end
  end
  return broken
end

return Pictures
