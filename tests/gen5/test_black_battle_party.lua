-- The pages of a battle's party screens, overlay 198.
local T=require("tests.harness")
local path=os.getenv("BLACK_ROM")
if not path then
  print("Black battle party skipped (set BLACK_ROM)")
  return
end
local f=assert(io.open(path,"rb"))
local cart=require("src.import.gen5.Cart").open(f:read("*a"))
f:close()
local b=require("src.core.game5.Battle").new(cart)
b.data.game={battle=b}
b.game=b.data.game
local p={name="Test",stage=0,gender="boy",seen={},caught={},party={},inventory={},balls=0,potions=0}
local hero,bench,down=b:mon(501,40,31),b:mon(506,25),b:mon(504,9)
p.party={hero,bench,down}
b:heal(p)
down.hp=0
assert(b:begin(p,"wild",{species=504,level=2}))
for _=1,100 do if b.mode=="message" then b:press("start") end end
local function press(...) for _,key in ipairs({...}) do b:press(key) end end

local function slot(battle,index)
  for i,other in ipairs(battle.roster.order) do if other==index then return i end end
end
b.cursor=3
press("a")
T.eq(b.mode,"party","the command opens the party")
local Press=require("src.core.game5.battle.Press")
T.check(Press.busy(b) and Press.screen(b).mode=="commands","the commands stay while the screen darkens")
b.age=b.age+33/60
T.check(Press.screen(b)==nil and Press.shade(b)==1,"the party appears out of black")
b.age=b.age+7/60
T.check(not Press.busy(b) and Press.shade(b)==0,"and is ready")
T.eq(b.roster.page,"party","the list comes first")
b.cursor=2
press("a")
T.eq(b.roster.page,"menu","a Pokémon opens its own page")
T.eq(b.hero,hero,"picking a Pokémon does not switch yet")
local old=Press.screen(b)
T.check(old and old.roster.page=="party" and old.roster.pressed==slot(b,2),"its button is down on the list")
b.age=b.age+6/60
T.eq(Press.screen(b).roster.pressed,nil,"then up")
b.age=b.age+7/60
T.eq(Press.screen(b),nil,"and the next page shows")
press("b")
T.eq(b.roster.page,"party","the arrow leads back to the list")
b.cursor=3
press("a","a")
T.eq(b.mode,"party","a fainted Pokémon is not sent out")
T.eq(b.hero,hero,"the battler stays")
b.roster=nil

-- A partner's team stands in the right column.
b:heal(p)
local mate={name="Mate",class=1,party={b:mon(495,9),b:mon(498,9)}}
assert(b:begin(p,"trainer",{trainerId=1,secondTrainerId=2,allyTrainer=mate}))
for _=1,100 do if b.mode=="message" then b:press("start") end end
b.cursor=3
press("a")
b.cursor=1
press("right","a")
T.eq(b.roster.index,7,"the partner's first Pokémon is beside the first")
press("a")
T.eq(b.roster.line,b:msg(18,90),"it takes no orders")
T.eq(b.mode,"party","and nobody is sent out")
T.finish("Black battle party")
