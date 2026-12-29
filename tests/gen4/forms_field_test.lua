-- The marks in the Boxes, and a Shaymin that folds up while it follows.
local T=require("tests.harness").suite("HeartGold marks and evening Shaymin")
local rom=os.getenv("HEARTGOLD_ROM")
if not rom then T.finish() return end
local f=assert(io.open(rom,"rb"))
local cart=require("src.import.gen4.Cart").open(f:read("*a"))
f:close()
local eq,check=T.eq,T.check
local Run=require("tests.gen4.support.field_run")
local Roster=require("src.core.game4.battle.Roster")
local Shaymin=require("src.core.game4.field.Shaymin")
local PC=require("src.core.game4.field.PC")
local SaveCheck=require("src.core.game4.SaveCheck")

local p=require("tests.gen4.support.goldenrod_save")(0,155)
p.party={{species=492,level=30,form=1,fateful=true},p.party[1]}
Roster.prepare(cart,p)
local run=Run.new(cart,p)
local game,heard=run.game,{}
game.audio.effect=function(_,id) heard[#heard+1]=id end

-- MARKING is the fourth button for one of the party in MOVE POKéMON.
local Boxes=require("tests.gen4.support.boxes")
local pc=PC.new(game,function() end,2)
local function keys(list) for key in list:gmatch("%S+") do Boxes.press(pc,key) end end
local function tap(x,y)
  pc:pointer(x,y)
  Boxes.press(pc)
end
local shaymin=p.party[1]
Boxes.press(pc)
tap(40,180)
keys("z down down down z")
check(pc.marking and not pc:menuOpen(),"MARKING opens the box with the six marks")
keys("z right z down z")
eq(shaymin.markings,nil,"nothing changes yet")
heard={}
keys("x")
check(not pc.marking and not shaymin.markings,"B leaves it as it was")
eq(heard[1],1500,"with a sound")
keys("z z right z down z down down")
eq(pc.at,6,"CONFIRM")
keys("up")
eq(pc.at,5,"and back up in the same column")
heard={}
keys("down z")
eq(shaymin.markings,1+2+8,"circle, triangle and heart")
eq(heard[#heard],1501,"CONFIRM's sound")
check(SaveCheck.check(cart,p,run.w),"can be saved")
-- By finger.
keys("z")
for _,at in ipairs({{195,67},{227,67},{227,91},{195,115}}) do tap(at[1],at[2]) end
tap(200,140)
eq(shaymin.markings,16,"only the star")
keys("z")
tap(195,115) tap(200,140)
eq(shaymin.markings,nil,"none")

-- The clock turns eight while a flying Shaymin follows.
eq(shaymin.form,1,"it still flies")
game.follower={x=p.x,z=p.z-1,dir="down",mon=shaymin}
Shaymin.pass(game,1,{hour=19,min=59})
check(shaymin.form==1 and not game.flying,"not a minute early")
Shaymin.pass(game,1,{hour=20,min=0})
eq(shaymin.form,nil,"it folds up at eight")
eq(game.flying,1,"but not on the map yet")
check(Shaymin.land(game),"the scene for it starts")
run:drain()
eq(game.flying,nil,"now on the map too")
local told
for key in pairs(run.messages) do told=told or key end
check(told,"with a message")
check(not Shaymin.land(game),"only once")
shaymin.form=1
Roster.sync(p)
game.follower=nil
Shaymin.pass(game,1,{hour=20,min=0})
check(not shaymin.form and not game.flying,"without a partner outside nobody sees it")
T.finish()
