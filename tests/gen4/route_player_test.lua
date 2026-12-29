-- The route player's head: its way finding with every map open, and what it
-- decides in a battle. The full routes are played by the driver itself.
local T=require("tests.harness").suite("HeartGold route player")
local Maps=require("src.core.game4.Maps")
for id,row in pairs(Maps.all) do Maps[id]=row end
-- The ground slides here whether or not the game has its rules for it yet.
for _,name in ipairs({"Ice","Spin"}) do
  local path="src.core.game4.field.tiles."..name
  local ok,tile=pcall(require,path)
  package.loaded[path]=ok and type(tile)=="table" and tile or {}
  package.loaded[path].arrive=package.loaded[path].arrive or function() end
end
local Fighter=require("tests.drivers.heartgold_route.fighter")

-- Battles without a cartridge ------------------------------------------
local function bag(items)
  local p={inventory={},party={{maxHp=60}},money=0}
  for id,n in pairs(items) do p.inventory[tostring(id)]=n end
  return p
end
local function duel(mine,theirs,foeHp,hp,first)
  local d={mine=mine,mineLow=mine,theirs=theirs,theirsLow=theirs,foeHp=foeHp,foeThird=foeHp/3,maxHp=60,first=first}
  local turns=math.ceil(foeHp/mine)
  d.wins=(first and turns-1 or turns)*theirs<hp
  return d
end
local ally={hp=30,maxHp=60}
T.eq(Fighter.course(bag({}),ally,duel(20,9,60,30,true)),"hit","a won duel needs no medicine")
T.eq(Fighter.course(bag({}),ally,duel(10,20,60,30,true)),nil,"nothing helps without medicine")
T.eq(Fighter.course(bag({[17]=1}),ally,duel(10,20,60,30,true)),nil,"a Potion that gives less than the next blow")
T.check(Fighter.course(bag({[17]=9,[26]=3}),ally,duel(20,20,60,30,true)),"three hits are possible with medicine")
T.eq(Fighter.course(bag({[17]=9}),{hp=9,maxHp=60},duel(20,12,40,9,false)),17,"drink before the blow that would tell")
T.eq(Fighter.sip(bag({[17]=1,[26]=1}),25),17,"a Potion for a small wound")
T.eq(Fighter.sip(bag({[17]=1,[26]=1}),55),26,"a Super Potion for a big one")
T.eq(Fighter.cure(bag({[27]=1,[22]=1}),"paralyze"),22,"the plain cure first")
T.eq(Fighter.supply(bag({[17]=2,[26]=1,[22]=5})),3,"only what gives HP is counted")

local rom=os.getenv("HEARTGOLD_ROM")
if not rom then T.finish();return end
local file=assert(io.open(rom,"rb"))
local cart=require("src.import.gen4.Cart").open(file:read("*a"))
file:close()
local Rules=require("src.core.game4.battle.Rules")

-- Battles with real numbers --------------------------------------------
local function mon(species,level,...)
  return Rules.mon(cart,species,level,nil,{...},15)
end
local quilava,geodude=mon(156,20,33,52),mon(74,12,33)
local before=geodude.hp
local ember=Fighter.damage(quilava,geodude,quilava.moves[2])
T.check(ember>0 and geodude.hp==before and quilava.pp["52"]==quilava.moves[2].maxPP,"a forecast changes nobody")
T.eq(Fighter.best(mon(156,20,33,52),mon(43,12,33)),2,"Ember against Grass")
T.eq(Fighter.best(mon(156,20,33,120),mon(43,12,33)),1,"no Selfdestruct while something else works")
T.eq(select(3,Fighter.best(mon(92,20,95,138),quilava)),0,"Dream Eater does nothing to somebody awake")
T.check(Fighter.threat(mon(92,20,95,138),quilava)>0,"but Hypnosis may come first")
local weak,strong=mon(16,5,33),mon(74,25,33,88)
T.check(Fighter.rate(strong,mon(16,15,33))>1 and Fighter.rate(weak,mon(16,15,33))<1,"who does better")
local rich=bag({})
rich.money=5000
local list=Fighter.basket(cart,rich,{4,17,18,22,26},{drinks=5,cures={"paralyze"}})
T.eq(list[1][1]..":"..list[1][2],"22:2","two cures first")
T.eq(list[2][1]..":"..list[2][2],"26:5","then the drinks that give the most")
rich.money=900
list=Fighter.basket(cart,rich,{17,26},{drinks=5})
T.eq(list[1][1]..":"..list[1][2],"17:3","Potions when the money is short")
rich.inventory["26"]=5
T.eq(#Fighter.basket(cart,rich,{17,26},{drinks=5}),0,"enough in the Bag")

-- Ways ------------------------------------------------------------------
local world=require("src.core.game4.World").new(cart)
local p={starter=155,eggReturned=true,towerCleared=true,dex=true,flags={},vars={},badgeSet={},
  party={{species=158,moves={15,57,249,250}}}}
world:setPlayer(p)
local steps,plain=0,world.step
world.step=function(...) steps=steps+1;return plain(...) end
local P={player=p}
require("tests.drivers.heartgold_route.walker")({world=world,player=p,events={data={tiles={}}}},P)
local function way(from,to,travel)
  p.map,p.x,p.z,p.travel=from[1],from[2],from[3],travel
  p.y=world:height(p.map,p.x,p.z)
  steps=0
  return P.path(to[1],to[2],to[3])
end
local function acts(path)
  local list={}
  for _,s in ipairs(path or {}) do if s.act then list[#list+1]=s.act end end
  return table.concat(list," ")
end
local function letters(path)
  local out={}
  for _,s in ipairs(path or {}) do out[#out+1]=s.dir:sub(1,1) end
  return table.concat(out)
end
local rock,behind={73,503,262},{73,503,260}
T.eq(way(rock,behind),nil,"a rock in the way")
p.badgeSet["0"]=true
T.eq(acts(way(rock,behind)),"clear","smashed with the Zephyr Badge")
p.party[1].moves={15,57}
T.eq(way(rock,behind),nil,"but not without the move")
local bank,pond={73,483,232},{73,476,236}
T.eq(way(bank,pond),nil,"water in the way")
p.badgeSet["3"]=true
local path=way(bank,pond)
T.eq(acts(path),"ride","Surf from the bank")
T.eq(path[#path].to.travel,"surf","still on the water")
T.eq(P.reachable(unpack(pond)),false,"P.reachable is about walking")
path=way(pond,bank,"surf")
T.check(path and acts(path)=="" and not path[#path].to.travel,"ashore without a move")
-- Slides: every step ends off the ice or against something.
path=way({397,4,18},{397,3,3})
T.check(path and #path<=12,"across the first room of Mahogany Gym")
for _,s in ipairs(path or {}) do
  local n=s.to
  T.check(world:tile(n.map,n.x,n.z)%256~=32 or not plain(world,n.map,n.x,n.z,s.dir,155,nil,n),"slid to the end")
end
T.eq(letters(way({120,11,57},{120,55,8})):match("^u"),"u","through the ice of the Ice Path")
-- Spinners carry the player from arrow to arrow, up to a plate or a wall.
path=way({496,5,46},{496,5,5})
T.check(path,"through Viridian Gym to its Leader")
local carried=0
for i,s in ipairs(path or {}) do
  local from=i>1 and path[i-1].to or p
  if math.abs(s.to.x-from.x)+math.abs(s.to.z-from.z)>1 then
    carried=carried+1
    local kind=world:tile(496,s.to.x,s.to.z)%256
    T.check(kind==77 or not plain(world,496,s.to.x,s.to.z,s.to.dir,155,nil,s.to),"carried to the end")
  end
end
T.check(carried>=3,"by "..carried.." slides")
-- Across a good part of Johto, looking only at the maps on the way.
path=way({33,665,403},{76,366,336})
T.check(path and #path>500,"New Bark Town to Goldenrod City")
T.check(steps<150000,"looked at "..steps.." steps")
way({33,665,403},{490,1,1})
T.check(steps<2000000,"gives up on a place nobody can reach after "..steps.." steps")
T.finish()
