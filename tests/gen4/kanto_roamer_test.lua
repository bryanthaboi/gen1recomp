-- HEARTGOLD_ROM=/path/to/your.nds luajit tests/gen4/kanto_roamer_test.lua
-- Latias in Kanto: the cartridge's own list of places, Steven's scene in
-- Vermilion City, her way from Route to Route, a battle she flees from and
-- the next one, and the return of the beaten ones after the Hall of Fame.
-- Raikou and Entei are in roamer_test.lua.
local T=require("tests.harness").suite("HeartGold roamers of Kanto")
local rom=os.getenv("HEARTGOLD_ROM")
if not rom or rom=="" then return T.finish() end
local file=assert(io.open(rom,"rb"))
local Cart=require("src.import.gen4.Cart")
local cart=Cart.open(file:read("*a"))
file:close()
-- Every map, whichever regions are open by now.
local Maps=require("src.core.game4.Maps")
for id,row in pairs(Maps.all) do Maps[id]=row end
local Binary=require("src.import.gen5.Binary")
local Index=require("src.core.game4.field.ops.Index")
local Battle=require("src.core.game4.battle.Battle")
local Roamer=require("src.core.game4.field.Roamer")
local Roster=require("src.core.game4.battle.Roster")
local Rules=require("src.core.game4.battle.Rules")
local Tables=require("src.import.gen4.Tables")
local Wild=require("src.core.game4.battle.Wild")
local Run=require("tests.gen4.support.field_run")
local route33=require("tests.gen4.support.route33_save")
local check,eq,same=T.check,T.eq,T.same
local function f(id) return tostring(id) end
local latias,latios="2","3"

-- 1. The places and what lies next to what, as in the program itself.
do
  local data=cart:member(Cart.tables,#Tables.files)
  local places,near={},{}
  for i,map in ipairs(Roamer.ROUTES) do
    places[i]=string.char(map,0,0,0)
    local next=Roamer.ADJACENT[i]
    local row=string.char(#next,0)
    for j=1,6 do row=row..(next[j] and string.char(next[j]-1,0) or i==37 and j==6 and "\0\0" or "\255\255") end
    near[i]=row
    check(#next>0 and #next<=6,"neighbours of place "..i)
  end
  eq(#places,41,"forty-one places")
  check(data:find(table.concat(places),1,true),"are the cartridge's")
  check(data:find(table.concat(near),1,true),"and so are their neighbours")
end

local function player(change)
  local p=route33(0,155)
  p.badges,p.badgeSet=16,{}
  for i=0,15 do p.badgeSet[f(i)]=true end
  p.party[1].level=60
  if change then change(p) end
  return p
end

-- 2. Steven's scene. As long as a later piece still owes a scene one of its
-- commands, that is said and the scene left out.
local function scene(fn)
  local ok,err=pcall(fn)
  if ok then return true end
  local op=tostring(err):match("field opcode (%d+)") or tostring(err):match("[Uu]nknown command (%d+)")
  if not op then error(err) end
  return false,op
end
do
  local vermilion=54
  local r=Run.new(cart,player())
  r.p.vars[f(0x4130)]=1
  local ok,op=scene(function()
    r.p.map,r.p.x,r.p.z,r.p.y=vermilion,1297,310,nil
    r:load(r.p) -- outside the Pokémon Fan Club, where he waits
  end)
  if ok then
    local one=r.p.roamers and r.p.roamers[latias]
    check(one and one.species==380 and one.level==35 and one.gender==1,"Latias, level 35")
    check(one.loc>=17 and one.loc<=41 and one.map==Roamer.ROUTES[one.loc],"is somewhere in Kanto")
    eq(r.p.roamers[latios],nil,"without Latios")
    eq(r:var(0x4130),2,"and Steven is done")
    check(r.messages["483/17"] and r.messages["483/21"] and r.messages["483/23"],"after his words")
    check(not r.messages["483/18"],"those of this game")
    check(r:continue(),"Continue brings her back")
  else print("Steven's scene waits for command "..op) end
end

-- 3. Around Kanto.
local function game(p)
  return {cart=cart,player=p,world={random=math.random}}
end
do
  math.randomseed(5)
  local p=player(function(q) q.map=54;q.roamers=nil end)
  local g=game(p)
  Roamer.create(g,2)
  Roamer.create(g,0)
  local one,johto,seen,moved=p.roamers[latias],p.roamers["0"],{},0
  for i=1,4000 do
    local before=one.loc
    -- Between Vermilion City and Route 6 all day long.
    Roamer.move(p,i%2==0 and 54 or 14,"step",math.random)
    seen[one.map]=true
    if one.loc~=before then moved=moved+1 end
    check(johto.loc<=16 and one.loc>=17,"both keep to their own side")
  end
  local count=0
  for loc=17,41 do if seen[Roamer.ROUTES[loc]] then count=count+1 end end
  check(count>=24,"she gets everywhere, also over water")
  check(moved>3900,"and hardly ever stays")
  local loc=one.loc
  Roamer.move(p,54,"warp",math.random)
  eq(one.loc,loc,"a door moves nobody")
  local spread={}
  for _=1,400 do Roamer.move(p,54,"fly",math.random);spread[one.loc]=true end
  count=0
  for i=17,41 do if spread[i] then count=count+1 end end
  eq(count,24,"flying sends her anywhere but where the player just was")
end

-- 4. She meets the player on land and on the water. A Repel keeps her away from
-- a leader above her level.
do
  local p=player()
  Roamer.create(game(p),2)
  local one=p.roamers[latias]
  -- Route 1 and Route 20
  for _,at in ipairs({{17,{}},{36,{surf=true}}}) do
    one.loc,one.map=at[1],Roamer.ROUTES[at[1]]
    local wild=Wild.table(cart,Maps.all[one.map].land)
    local context={roamers=Roamer.atMap(p,one.map),surf=at[2].surf}
    local met=0
    for _=1,400 do
      local species,level,record,id=Wild.roll(cart,wild,math.random,12,context)
      if species==380 then
        met=met+1
        check(level==35 and record==one and id==2,"it is herself")
      end
    end
    check(met>0,"on map "..one.map)
    context.repel=36
    for _=1,200 do check(Wild.roll(cart,wild,math.random,12,context)~=380,"kept away") end
  end
end

-- 5. She flees at once and keeps her wounds. The next battle goes on with them.
local function fight(p)
  local battle=Battle.roamer(cart,p,p.roamers[latias],2)
  battle.random=function(n) return n==16 and 16 or 1 end
  for _=1,80 do
    if battle.phase=="choose" then break end
    battle:_advance()
  end
  return battle
end
local function finish(battle)
  for _=1,200 do
    if battle.phase=="done" or battle.phase=="choose" then return battle end
    battle:_advance()
  end
end
do
  local p=player(function(q)
    q.party[1]={species=94,level=60,isStarter=true,moves={86,33}} -- Thunder Wave first
    q.inventory["1"]=3
  end)
  Roster.prepare(cart,p)
  Roamer.create(game(p),2)
  local one=p.roamers[latias]
  one.loc,one.map=17,9
  local pid,full=one.pid,one.maxHp
  local battle=fight(p)
  check(battle.foe.species==380 and battle.foe.ability==26 and battle.foe.level==35,"Latias with Levitate")
  battle.foe.hp=full-20
  battle:_act(battle.ally.moves[1])
  finish(battle)
  eq(battle.result,"fled","she is gone after one turn")
  Roamer.afterBattle(p,9,battle,battle.result,math.random)
  eq(one.hp,full-20,"her HP are remembered")
  eq(one.status,"paralyze","and that she is paralyzed")
  check(one.map~=9 and one.loc>=17,"somewhere else in Kanto")
  local r=Run.new(cart,p)
  check(r:continue(),"Continue")
  one=r.p.roamers[latias]
  battle=fight(r.p)
  check(battle.foe.hp==full-20 and battle.foe.status=="paralyze" and battle.foe.pid==pid,"the same one next time")
  -- A lost battle: the player is carried off before anything is written down.
  battle.foe.hp=5
  Roamer.afterBattle(r.p,9,battle,"lost",math.random)
  eq(one.hp,full-20,"a loss keeps nothing")
  -- Beaten, then caught.
  battle.foe.hp=0
  Roamer.afterBattle(r.p,9,battle,"won",math.random)
  eq(r.p.roamers[latias],nil,"beaten")
  eq(r:var(0x4047),2,"which is remembered")
  Roamer.create(r.game,2)
  battle=fight(r.p)
  battle:useItem(1)
  finish(battle)
  eq(battle.result,"caught","a Master Ball")
  Roamer.afterBattle(r.p,9,battle,"caught",math.random)
  check(not Roamer.active(r.p) and r:var(0x4047)==1,"and she doesn't come back")
end

-- 6. The end of the Hall of Fame. Only the beaten ones return. The show and
-- the credits are left out here.
do
  local r=Run.new(cart,player())
  -- The credits end the game there, and Continue starts elsewhere.
  local over={}
  local p,kept=r.p,{[514]=Index.ops[514] or false,[163]=Index.ops[163] or false}
  for op in pairs(kept) do Index.ops[op]={"Show","h",run=function() if op==163 then error(over) end end} end
  p.vars[f(0x4045)],p.vars[f(0x4046)],p.vars[f(0x4047)],p.vars[f(0x4048)]=1,2,2,0
  p.map,p.x,p.z,p.y=306,8,20,nil
  local _,why=pcall(r.load,r,p)
  for op,entry in pairs(kept) do Index.ops[op]=entry or nil end
  check(tostring(why):find(tostring(over),1,true),"up to the credits")
  check(p.roamers and p.roamers["1"] and p.roamers[latias] and not p.roamers["0"] and not p.roamers[latios],
    "Entei and Latias are back, Raikou was caught")
  check(r:var(0x4046)==0 and r:var(0x4047)==0 and r:var(0x4045)==1,"and that is settled")
  eq(p.roamers[latias].hp,p.roamers[latias].maxHp,"in good health")
end

-- 7. Pewter City: 0 says that the twin was caught.
do
  local said
  local s={outcome=4,set=function(_,_,value) said=value end}
  for outcome,free in pairs({[1]=true,[4]=false,[5]=true}) do
    s.outcome=outcome
    Index.ops[588].run(s,0x800C)
    eq(said,free,"after "..outcome)
  end
end

-- 8. A save from before she had a place.
do
  local p=player(function(q) q.roamers={["2"]={active=true,hp=9999}} end)
  Roamer.prepare(cart,p)
  local one=p.roamers[latias]
  check(one.species==380 and one.level==35 and one.map==Roamer.ROUTES[one.loc] and one.hp==one.maxHp,"is given one")
  p.roamers[latias].loc=3
  p.roamers[latias].map=35
  Roamer.prepare(cart,p)
  check(p.roamers[latias].loc>=17,"and never one in Johto")
end
T.finish()
