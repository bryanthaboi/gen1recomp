-- HEARTGOLD_ROM=/path/to/your.nds luajit tests/gen4/gamecorner_test.lua
-- The Game Corners of Goldenrod and Celadon and the Prize Corner, with their
-- real scripts: the Coin Case, a visit to the table, every prize, and the man
-- who tells the type of Hidden Power. The region is opened here, in memory.
local T=require("tests.harness").suite("HeartGold Game Corners")
local rom=os.getenv("HEARTGOLD_ROM")
if not rom or rom=="" then T.finish();return end
local file=assert(io.open(rom,"rb"))
local cart=require("src.import.gen4.Cart").open(file:read("*a"))
file:close()
local Maps=require("src.core.game4.Maps")
for id,row in pairs(Maps.all) do if Maps.region[id]=="gamecorner" then Maps[id]=row end end
local Run=require("tests.gen4.support.field_run")
local Scripts=require("tests.gen4.support.scripts")
local goldenrod=require("tests.gen4.support.goldenrod_save")
local Index=require("src.core.game4.field.ops.Index")
local Script=require("src.core.game4.field.Script")
local Roster=require("src.core.game4.battle.Roster")
local Records=require("src.core.game4.Records")
local check,eq=T.check,T.same
local case=444

-- ------- every command is known

for map,scripts in pairs({[536]=5,[537]=4,[382]=5}) do
  for id=1,scripts do
    local _,unknown=Scripts.read(cart,map,id)
    check(not next(unknown),("map %d, script %d has no unknown command"):format(map,id))
  end
end

local function start(coins,hasCase)
  local p=goldenrod(0,155)
  p.coins=coins or 0
  if hasCase~=false then p.inventory[tostring(case)]=1 end
  local r=Run.new(cart,p)
  Roster.prepare(cart,p)
  return r
end
local function said(r,...)
  for _,id in ipairs({...}) do if not r.messages[id] then return false end end
  return true
end

-- ------- the way in

local r=start(0,false)
local door
r.w:allObjects(76)
for _,w in ipairs(r.w.events[76].warps) do if w.map==536 then door=w end end
check(door,"Goldenrod has a door to the Game Corner")
r:walk(76,door.x,door.z+1)
r:press("up")
eq(r.p.map,536,"it leads inside")
for _=1,3 do r:press("up") end
check(r:reaches(536,7,6) or r:reaches(536,6,5),"Mr. Game can be reached")

-- ------- the Coin Case and the table

-- Where to stand for each script, and which way to look.
local spots={
  [536]={{7,8,"up"},{5,6,"right"},{7,4,"down"},{13,6,"up"},{11,6,"up"}},
  [537]={{7,8,"up"},{4,8,"down"},{5,6,"right"},{7,4,"down"}},
  [382]={{1,5,"up"},{5,6,"right"},{6,3,"right"},{3,3,"up"},{6,3,"up"}},
}
local function visit(run,map,script)
  local at=spots[map][script]
  run.w:object(map,0).dir="down"
  return run:walk(map,at[1],at[2],at[3])
end
for map,bank in pairs({[536]=603,[537]=511}) do
  local goldenrodCorner=map==536
  local ids=goldenrodCorner and {no={28,33},again={37,31,32},table={38,39},own={34,35},play={40},after=36}
    or {no={0,5},again={9,3,4},table={10,11},own={6,7},play={12},after=8}
  local function all(run,list)
    for _,id in ipairs(list) do if not run.messages[bank.."/"..id] then return false end end
    return true
  end
  local giver=goldenrodCorner and 3 or 4
  r=start(0,false)
  r:go(map,7,10)
  visit(r,map,1)
  check(all(r,ids.table),map.." nobody plays without a Coin Case")
  r.refuse[giver]=true
  visit(r,map,giver)
  check(all(r,ids.no) and r:count(case)==0,map.." the Coin Case can be refused")
  r.refuse[giver]=nil
  visit(r,map,giver)
  check(all(r,ids.again) and r:count(case)==1,map.." and taken after all")
  -- He says something else each time until the player has played.
  r=start(7)
  r:go(map,7,10)
  visit(r,map,giver);visit(r,map,giver)
  check(all(r,ids.own),map.." he has two more things to say")
  visit(r,map,goldenrodCorner and 2 or 3)
  check(r.messages[bank.."/"..(goldenrodCorner and 41 or 13)],map.." from the side of the table he asks for a better place")
  local opened,black
  r.menu=function(_,panel)
    if not opened then
      opened,black=panel,panel.fade
      check(r.game.fieldPanel,map.." the game has the lower screen")
    end
    if panel.menu then panel:keypressed("x") end
    panel:update(1/30)
  end
  visit(r,map,1)
  check(all(r,ids.play) and opened and opened.board,map.." the table opens the game")
  eq({black,r.p.coins,r.game.menu,r.game.fieldPanel,Records.get(r.p,2)},{1,7,nil,nil,1},map.." it starts dark and leaves nothing behind")
  eq(r:var(0x4001),2,map.." he remembers the game")
  visit(r,map,giver)
  check(r.messages[bank.."/"..ids.after],map.." and is pleased")
end

-- ------- the prizes

-- The choices are made by number, as they come.
local function choices(run,list)
  local n=0
  run.choose=function(_,l)
    n=n+1
    return list[n] or #l.items
  end
end
local function buy(map,script,coins,list,before)
  local run=start(coins)
  run:go(map,map==536 and 7 or 4,map==536 and 10 or 6)
  if before then before(run) end
  choices(run,list)
  visit(run,map,script)
  return run
end
local machines={
  [536]={{417,2000},{402,4000},{371,6000},{362,10000},{340,10000},{351,10000}},
  [382]={{385,2000},{359,4000},{337,6000},{356,10000},{401,10000},{395,15000}},
}
local held={{251,1000},{265,1000},{276,1000},{277,1000}}
local mons={[536]={{63,200},{23,700},{147,2100}},[382]={{122,3333},{133,6666},{137,9999}}}
local places={[536]={bank=603,items=4,mons=5,poor=2,full=5,party=6,put=10},
  [382]={bank=509,items=4,mons=5,poor=11,full=14,party=15,put=19}}
for map,place in pairs(places) do
  for kind,list in ipairs({machines[map],held}) do
    for i,prize in ipairs(list) do
      local item,price=prize[1],prize[2]
      local name=("%d item %d"):format(map,item)
      local run=buy(map,place.items,price+5,{kind,i})
      eq({run:count(item),run.p.coins,said(run,place.bank.."/"..place.put)},{1,5,true},name.." costs "..price)
      run=buy(map,place.items,price-1,{kind,i})
      eq({run:count(item),run.p.coins,said(run,place.bank.."/"..place.poor)},{0,price-1,true},name.." isn't sold for less")
    end
  end
  local run=buy(map,place.items,9999,{1,1},function(x) x.p.inventory[tostring(machines[map][1][1])]=99 end)
  eq({run.p.coins,said(run,place.bank.."/"..place.full)},{9999,true},map.." a full pocket costs nothing")
  for i,prize in ipairs(mons[map]) do
    local species,price=prize[1],prize[2]
    local name=("%d Pokémon %d"):format(map,species)
    local bought=buy(map,place.mons,price,{i})
    local mon=bought.p.party[#bought.p.party]
    eq({mon.species,mon.level,bought.p.coins},{species,15,0},name.." comes at level 15")
    bought=buy(map,place.mons,price-1,{i})
    eq({#bought.p.party,bought.p.coins,said(bought,place.bank.."/"..place.poor)},{#start().p.party,price-1,true},
      name.." isn't sold for less")
  end
  run=buy(map,place.mons,9999,{1},function(x)
    for i=#x.p.party+1,6 do
      local copy={}
      for k,v in pairs(x.p.party[1]) do copy[k]=v end
      x.p.party[i]=copy
    end
  end)
  eq({#run.p.party,run.p.coins,said(run,place.bank.."/"..place.party)},{6,9999,true},map.." a full party costs nothing")
  check(run:continue(),map.." can be saved")
end

-- ------- the man with the hidden power

local function hidden(mon,refuse)
  local run=start()
  run:go(382,4,6)
  for k,v in pairs(mon or {}) do run.p.party[1][k]=v end
  run.menu=function(_,panel) if refuse then panel:keypressed("x") else panel:keypressed("z");panel:keypressed("z") end end
  visit(run,382,3)
  return run
end
local function told(run,id,name)
  local text=run.messages["509/"..id]
  return text and (not name or text:find(name,1,true)~=nil)
end
local function mon(species,ivs,moves) return {species=species,ivs=ivs,moves=moves or {33}} end
local odd,even={31,31,31,31,31,31},{30,30,30,30,30,30}
check(told(hidden(mon(155,odd)),4,"DARK"),"all odd values would make it Dark")
check(told(hidden(mon(155,even)),4,"FIGHTING"),"all even ones Fighting")
-- 8*15/63 is 1: Flying. 34*15/63 is 8, and 9 is no type, so that is Fire.
check(told(hidden(mon(155,{30,30,30,31,30,30},{237})),5,"FLYING"),"for a Pokémon that knows the move he says so")
check(told(hidden(mon(155,{30,31,30,30,30,31})),4,"FIRE"),"Fire comes after Steel")
check(told(hidden(mon(129,odd)),8),"Magikarp can't learn it")
check(told(hidden({egg=5}),7),"nor can an Egg")
check(told(hidden(nil,true),6),"he waits when nobody is chosen")
T.finish()
