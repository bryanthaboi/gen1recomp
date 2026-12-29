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

b.cursor=3
press("a")
T.eq(b.mode,"party","the command opens the party")
T.eq(b.roster.page,"party","the list comes first")
b.cursor=2
press("a")
T.eq(b.roster.page,"menu","a Pokémon opens its own page")
T.eq(b.hero,hero,"picking a Pokémon does not switch yet")
press("b")
T.eq(b.roster.page,"party","the arrow leads back to the list")
b.cursor=3
press("a","a")
T.eq(b.mode,"party","a fainted Pokémon is not sent out")
T.eq(b.hero,hero,"the battler stays")
b.roster=nil
T.finish("Black battle party")
