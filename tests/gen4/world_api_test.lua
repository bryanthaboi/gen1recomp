-- What mod.world tells mods about the map and the party, and what they can
-- change. Needs HEARTGOLD_ROM, except for the names of the maps.
local T=require("tests.harness").suite("HeartGold mod world")
local original=love
love=love or require("tests.love_stub")
local Ids=require("src.mods.gen4.Ids")
local Maps=require("src.core.game4.Maps")
local UnifiedWorld=require("src.mods.UnifiedWorld")

local count=0
for number=0,539 do
  local name=Ids.map(number)
  if name and name:match("^[A-Z][A-Z0-9_]*$") and Ids.mapNumber(name)==number then count=count+1 end
end
T.eq(count,540,"every map has a name of its own")
T.check(Ids.map(540)==nil and Ids.mapNumber("Route 33")==nil and Ids.mapNumber(nil)==nil,"and nothing else does")
for number,name in pairs({[60]="NEW_BARK",[37]="ROUTE_33",[135]="VIOLET_GYM",[117]="ILEX_FOREST",[76]="GOLDENROD"}) do
  T.eq(Ids.map(number),name,Maps[number].name.." is "..name)
end

local rom=os.getenv("HEARTGOLD_ROM")
if rom then
  local file=assert(io.open(rom,"rb"))
  local cart=require("src.import.gen4.Cart").open(file:read("*a"))
  file:close()
  local Run=require("tests.gen4.support.field_run")
  local Scene=require("src.core.game4.Scene")
  local route33=require("tests.gen4.support.route33_save")
  local Encoder=require("src.core.SaveSerializer")

  local ids=Ids.of(cart)
  for kind,last in pairs({species=493,move=467,item=536}) do
    local named=0
    for number=1,last do
      local name=ids:name(kind,number)
      if name and ids:id(kind,name)==number then named=named+1 end
    end
    T.eq(named,kind=="item" and 513 or last,"every "..kind.." in use has a name of its own")
  end
  T.same({ids:name("species",83),ids:name("species",122),ids:name("species",29),ids:name("move",3),ids:name("item",221)},
    {"FARFETCHD","MR_MIME","NIDORAN_F","DOUBLESLAP","KINGS_ROCK"},"spelled as in the other games")

  local p=route33(97,155)
  p.party[1].nickname,p.party[1].status,p.party[1].item="ACE","paralyze",221
  local run=Run.new(cart,p)
  local game=run.game
  game.scene.world,game.scene.height=run.w,Scene.height
  -- The first way is what mod.world gives to old mods, the second to API 3.
  local old=require(UnifiedWorld.moduleFor(4)).new(game,"probe")
  local new=UnifiedWorld.new(function() return game end,4,"heartgold","probe")

  local function both(name,...)
    local a,why=old[name](old,...)
    local b,reason=new[name](new,...)
    T.same({a,why},{b,reason},name.." is the same for every API version")
    return a,why
  end
  local here=both("current")
  T.same(here,{mapId="ROUTE_33",x=448,y=470,facing="left",elevation=run.w:height(37,448,470),
    block={tileSize=16,cellSize=16,coordinateBase=0,kind="tile"}},"the player's place")

  local record=p.party[1]
  local before=Encoder.encode(p)
  record.pp[tostring(record.moves[2])]=3
  record.ppUps={[tostring(record.moves[1])]=2}
  local party=both("party")
  T.eq(#party,2,"both are in the party")
  local mon=party[1]
  T.same({mon.species,mon.name,mon.nickname,mon.level,mon.hp,mon.maxHp,mon.status,mon.item,mon.isEgg,mon.shiny},
    {"CYNDAQUIL","ACE","ACE",18,record.hp,record.maxHp,"PAR","KINGS_ROCK",false,false},"the starter")
  T.check(mon.stats.hp==mon.maxHp and mon.stats.special==mon.stats.specialAttack and mon.stats.speed>0,"its stats")
  local moves={}
  for i,move in ipairs(mon.moves) do moves[i]=move.id.." "..move.pp.."/"..move.maxPp.." "..move.ppUps end
  T.eq(table.concat(moves,", "),"LEER 30/42 2, SMOKESCREEN 3/20 0, EMBER 25/25 0, QUICK_ATTACK 30/30 0",
    "its moves with the PP they have, their limits and PP Ups")
  local egg=party[2]
  T.check(egg.isEgg and egg.species=="TOGEPI" and egg.name~="Togepi" and egg.nickname==nil,"an Egg is one, and named so: "..egg.name)

  -- Mods get copies, and looking changes nothing.
  record.pp[tostring(record.moves[2])]=nil
  local kept=Encoder.encode(p)
  T.eq(old:party()[1].moves[2].pp,20,"PP that was never used is full")
  mon.native.level,mon.native.moves[1],mon.moves[1].pp,here.x=5,1,0,0
  T.eq(Encoder.encode(p),kept,"the player is as before")
  record.pp[tostring(record.moves[2])],record.ppUps=20,nil
  T.eq(Encoder.encode(p),before,"and so is the test")

  -- Floors: the gym's moving floor is one tile with two heights.
  run:go(135,15,20,"up")
  game.scene.world=run.w
  p.liftUp=false
  local low=both("current")
  p.liftUp=true
  local high=old:current()
  T.check(low.x==high.x and low.y==high.y and high.elevation-low.elevation==464,"the elevation tells them apart")

  -- ------- flags, in a real field with real scripts and Trainers
  local State=require("src.core.game4.State")
  p.meta,p.modData={playthroughId="test"},{}
  game.mods={modSave=p.modData}
  local function refused(label,want,value,why)
    T.check(value==nil and why==want,label.." is refused: "..tostring(why))
  end
  local hiker,gift=1360+61,243
  run:go(37,448,470,"left")
  T.eq(both("getFlag",hiker),true,"the Hiker on Route 33 was beaten")
  T.eq(both("getFlag",gift),false,"the man in Cherrygrove gave nothing yet")
  local function pass()
    run.battles={}
    run:go(37,456,465):walk(37,460,465)
    return run.battles[61]
  end
  T.eq(pass(),nil,"the Hiker lets the player pass")
  T.check(old:setFlag(hiker,false)==true and p.trainers["61"]==nil,"a mod makes him forget")
  T.eq(pass(),1,"and he battles again")
  T.eq(new:getFlag(hiker),true,"which the mod can see")
  T.eq(pass(),nil,"once")

  local function ask()
    local had=run:count(243)
    run:go(67,530,407,"up")
    return run:count(243)-had
  end
  local tried={}
  run.onMessage=function()
    if #tried==0 then
      tried={{old:setFlag(gift,false)},{new:reorderParty(1,2)},{new:canReorderParty()},{old:setFlag("mod:met",true)}}
    end
  end
  T.check(new:setFlag(gift,true)==true and ask()==0,"he has nothing for someone who was there before")
  T.same(tried,{{nil,"world is busy"},{nil,"world is busy"},{false},{true}},
    "while he talks a mod can only change its own flags")
  T.check(old:setFlag(gift,false)==true and ask()==1 and new:getFlag(gift)==true,"otherwise he gives it, and sets the flag")
  run.onMessage=nil

  -- A mod's own flags are where the other games have them.
  local foreign=UnifiedWorld.new(function() return game end,4,"heartgold","other")
  T.check(old:getFlag("mod:met")==true and new:getFlag("mod.probe.met")==true and p.modData.probe.worldFlags.met==true,
    "a mod finds its own flag under both names")
  T.eq(foreign:getFlag("mod:met"),false,"another mod has its own")
  refused("another mod's flag","foreign mod flag",foreign:setFlag("mod.probe.met",false))
  T.check(new:setFlag("mod:gone",true)==true and new:setFlag("mod:gone",false)==true and old:getFlag("mod:gone")==false,
    "and it can be cleared")

  -- ------- the order of the party
  local first,second,third=p.party[1],{species=16,level=7},p.party[2]
  table.insert(p.party,2,second)
  require("src.core.game4.Identity").prepare(cart,second)
  require("src.core.game4.battle.Roster").prepare(cart,p)
  run.sounds={}
  T.check(both("canReorderParty")==true and new:reorderParty(1,3)==true,"the player stands still, so the party can change")
  T.check(p.party[1]==third and p.party[2]==second and p.party[3]==first and run.sounds[1695],
    "two change places, with the party menu's sound")
  T.check(p.hp==first.hp and p.level==first.level and State.ready(game),"and it can be saved")
  T.same({new:party()[1].isEgg,new:party()[2].species,new:party()[3].species},{true,"PIDGEY","CYNDAQUIL"},"the mod sees the new order")
  T.check(run:continue(),"Continue brings back the same game")
  p=run.p
  T.same({p.party[1].egg,p.party[3].species,new:getFlag(hiker),old:getFlag(gift),old:getFlag("mod:met"),new:getFlag("mod:gone")},
    {true,155,true,true,true,false},"with the order and all flags")
  T.check(old:reorderParty(3,1)==true and p.party[1].species==155,"and it can change again")
  T.check(first.species==155 and third.egg,"which leaves the earlier adventure alone")

  -- ------- what is refused changes nothing
  local state=Encoder.encode(p)
  run.sounds={}
  for label,slots in pairs({["slot 0"]={0,1},["an empty slot"]={1,4},["half a slot"]={1.5,2},["no slot"]={},["a name"]={"1",2}}) do
    refused(label,"invalid party slot",both("reorderParty",slots[1],slots[2]))
  end
  T.eq(old:reorderParty(1,1),true,"the same slot is no change")
  for _,flag in ipairs({0,2912,500.5,-1,"EVENT_GOT_POKEDEX","500",{}}) do
    refused("reading flag "..tostring(flag),"invalid or unknown flag",new:getFlag(flag))
    refused("setting it","invalid or unknown flag",old:setFlag(flag,true))
  end
  refused("a flag without a name","invalid or unknown flag",new:getFlag())
  refused("a flag that is a number","flag value must be boolean",both("setFlag",500,1))
  refused("a flag that is nothing","flag value must be boolean",both("setFlag","mod:met"))

  local names={"battle","dialog","namingScreen","motion","menu","fade","pc","saving"}
  for _,name in ipairs(names) do
    game[name]=name=="dialog" and "Hello" or {}
    T.eq(both("canReorderParty"),false,"with "..name.." the party stays")
    refused("changing it","world is busy",both("reorderParty",1,2))
    if name=="battle" or name=="dialog" or name=="namingScreen" then
      refused("a flag then","world is busy",both("setFlag",500,true))
    end
    game[name]=nil
  end
  -- save.new_game hands mods a copy that replaces the player afterwards.
  game.mods.modSave={}
  refused("a flag in a New Game that isn't ready","world is busy",both("setFlag",500,true))
  refused("a mod's flag then","world is busy",both("setFlag","mod:late",true))
  refused("a new order then","world is busy",both("reorderParty",1,2))
  game.mods.modSave=p.modData
  -- The last slot's player is still there while the title shows another one.
  local adopted=game.adopted
  game.adopted=nil
  for name,args in pairs({getFlag={500},setFlag={"mod:met",false},reorderParty={1,2}}) do
    refused(name.." on the title","no adventure is open",both(name,args[1],args[2]))
  end
  T.eq(both("canReorderParty"),false,"and there is no party to change")
  game.adopted={player={party={},flags={},trainers={}}}
  refused("a player who isn't playing","no adventure is open",both("setFlag",500,true))
  refused("their mod flag","no adventure is open",both("setFlag","mod:met",false))
  game.adopted=adopted
  T.check(Encoder.encode(p)==state and next(run.sounds)==nil,"nothing has changed")
  p.party[2],p.party[3]=nil,nil
  T.eq(both("canReorderParty"),false,"one Pokémon has no order")

  -- Everything else refuses, and says why.
  local works={current=true,party=true,getFlag=true,setFlag=true,canReorderParty=true,reorderParty=true}
  for _,name in ipairs(UnifiedWorld.METHODS) do
    local yes,reason=UnifiedWorld.supports(name,4,"heartgold")
    T.eq(yes,works[name]==true,name.." is announced as it is")
    if not yes then
      local value,why=both(name,"ROUTE_33",1,1)
      T.check(value==nil and why==name.." is "..reason,name.." refuses: "..tostring(why))
    end
  end
  T.eq(UnifiedWorld.supports("fly",4),false,"a method that doesn't exist is unknown")

  local open=game.adopted
  game.adopted=nil
  for _,name in ipairs({"current","party"}) do
    local value,why=both(name)
    T.check(value==nil and why=="no adventure is open","on the title "..name.." has no answer")
  end
  game.adopted=open
  local none=UnifiedWorld.new(function() end,4,"heartgold","probe")
  T.eq(select(2,none:party()),"no game","nor before the game runs")
end
love=original
T.finish()
