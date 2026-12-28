-- HEARTGOLD_ROM=/path/to/your.nds luajit tests/gen4/gate_test.lua
-- The friend catches up with the player in the gate to Violet City and hands
-- over the Vs. Recorder.
local T=require("tests.harness").suite("HeartGold Route 31 gate")
local rom=os.getenv("HEARTGOLD_ROM")
if not rom or rom=="" then T.finish();return end
local file=assert(io.open(rom,"rb"))
local cart=require("src.import.gen4.Cart").open(file:read("*a"))
file:close()
local Run=require("tests.gen4.support.field_run")
local Profile=require("src.core.game4.Profile")
local SaveData=require("src.core.SaveData")
for _,sprite in ipairs({0,97}) do
  for row=6,8 do
    local label=(sprite==97 and "Lyra" or "Ethan").." row "..row..": "
    local p=Profile.new(sprite,"Player")
    p.map,p.x,p.z,p.dir=97,8,row,"left"
    p.starter,p.level,p.dex,p.delivered,p.eggReturned=155,12,true,true,true
    local seen=0
    local r=Run.new(cart,p,{onMessage=function(self,bank,id)
      if bank~=379 then return end
      seen=seen+1
      local friend,cast=self.w:object(97,1),self.game:cast()
      T.check(self:shown(1) and self:shown(2),label.."the friend and Marill are there")
      T.check(friend.sprite==(sprite==97 and 0 or 97) and friend.x==7 and friend.z==row,label.."next to the partner")
      T.check(p.dir=="right" and cast[2] and cast[2].dir=="right",label.."player and partner turn around")
    end})
    T.check(not r:shown(1) and not r:shown(2),label.."nobody before the scene")
    for _=1,3 do r:press("left") end
    T.eq(seen,3,label.."the whole talk")
    T.eq(r:count(465),1,label.."Vs. Recorder")
    T.check(not r:shown(1) and not r:shown(2) and r:var(0x4132)==1,label.."they have left")
    local saved=assert(SaveData.decode(r:save()))
    r:load(saved)
    T.check(not r:shown(1) and not r:shown(2),label.."and stay away after Continue")
    r:press("left")
    T.eq(r.game.follower.turned,nil,label.."the partner follows again")
  end
end
T.finish()
