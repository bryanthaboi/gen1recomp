-- HEARTGOLD_ROM=/path/to/your.nds luajit tests/gen4/summit_look_test.lua
-- What is only seen at the Summit of Mt. Silver: the sparkles of the diamond
-- dust, no shadows on the snow, and Red's own way into the battle.
local T=require("tests.harness").suite("HeartGold Summit look")
local rom=os.getenv("HEARTGOLD_ROM")
if not rom then T.finish();return end
local Maps=require("src.core.game4.Maps")
local SUMMIT,SNOW,RED=465,168,260
for id,row in pairs(Maps.all) do if Maps.region[id]=="silver" then Maps[id]=row end end
local file=assert(io.open(rom,"rb"))
local cart=require("src.import.gen4.Cart").open(file:read("*a"))
file:close()
local Battle=require("src.core.game4.battle.Battle")
local Grass=require("src.core.game4.field.Grass")
local Movement=require("src.core.game4.field.Movement")
local RedIntro=require("src.core.game4.battle.RedIntro")
local Run=require("tests.gen4.support.field_run")
local Weather=require("src.core.game4.field.Weather")
local goldenrod=require("tests.gen4.support.goldenrod_save")
local check,eq=T.check,T.eq

-- 1. The sparkles: no more than 64, none longer than 22 updates.
local state,most,oldest,ages=nil,0,0,{}
for tick=1,600 do
  state=Weather.dust(state,tick,tick*3,-tick)
  most=math.max(most,#state)
  local alive={}
  for _,s in ipairs(state) do
    alive[s]=(ages[s] or 0)+1
    oldest=math.max(oldest,alive[s])
    assert(s.x>=-64 and s.x<319 and s.y>=-64 and s.y<256 and s.frame>=0 and s.frame<20)
  end
  ages=alive
end
check(most<=64 and most>50 and oldest>14 and oldest<=22,"sparkles: "..most.." at once, "..oldest.." updates")
local jump=Weather.dust(state,9000,0,0)
check(#jump>0 and #jump<=20,"it starts again after a while elsewhere")

-- 2. Snow hides the shadows of people standing on it.
local p=goldenrod(0,155)
p.map,p.x,p.z,p.dir=SUMMIT,30,13,"up"
local r=Run.new(cart,p)
local grass=Grass.new(cart,r.w)
local snowy,bare
for z=0,40 do for x=0,40 do
  if r.w:canStand(SUMMIT,x,z) then
    if (r.w:tile(SUMMIT,x,z) or 0)%256==SNOW then snowy=snowy or {x=x,z=z} else bare=bare or {x=x,z=z} end
  end
end end
check(snowy and grass:cover(SUMMIT,snowy) and bare and not grass:cover(SUMMIT,bare),"no shadow in the snow")
check(not grass:cover(SUMMIT,{x=snowy.x+0.5,z=snowy.z}),"halfway between two tiles nothing is asked")

-- 3. The way into the battle. Other trainers don't get it.
local function fight(id)
  local b=Battle.trainer(cart,r.p,id,function() end)
  r.game.battle=b
  b:start(r.game)
  return b
end
local b=fight(RED)
check(getmetatable(b.transition)==RedIntro,"his own way into the battle")
local ticks=0
while b.transition do b:update(1/Movement.rate);ticks=ticks+1;assert(ticks<200) end
eq(ticks,77,"77 updates of it")
check(getmetatable(fight(261).transition)~=RedIntro,"Blue has another")

T.finish()
