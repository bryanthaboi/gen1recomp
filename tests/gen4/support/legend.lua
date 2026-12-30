-- What the tests of the legendary Pokémon and their caves share: a player who
-- can get anywhere, items to pick up, and real battles with four endings.
local Profile=require("src.core.game4.Profile")
local HiddenItems=require("src.core.game4.field.HiddenItems")
local Index=require("src.core.game4.field.ops.Index")
local Aim=require("tests.gen4.support.battle_aim")
local Explore=require("tests.gen4.support.explore")
local goldenrod=require("tests.gen4.support.goldenrod_save")
local Legend={}

local SURF,SMASH,CLIMB,BOLT,GROWL,POOL=57,249,431,85,45,250
local MASTER=1

-- The first Pokémon knows the field moves and wins, or loses, every battle.
local function party(weak)
  return {{species=weak and 129 or 145,level=weak and 5 or 100,moves={weak and GROWL or BOLT,SURF,SMASH,CLIMB},isStarter=true},
    {species=129,level=5,moves={GROWL,POOL}}}
end

function Legend.start(cart,map,x,z,dir,change)
  local Run=require("tests.gen4.support.field_run")
  local p=goldenrod(0,155)
  for badge=2,15 do Profile.giveBadge(p,badge) end
  p.party=party()
  p.map,p.x,p.z,p.dir=map,x,z,dir or "up"
  if change then change(p) end
  local order={}
  local r=Run.new(cart,p,{onMessage=function(_,bank,id,text)
    order[#order+1]=bank.."/"..id
    if os.getenv("TRACE") then print("",bank.."/"..id,(text:gsub("%s+"," "))) end
  end})
  -- The messages since the last question.
  function r.heard()
    local list=table.concat(order," ")
    order={}
    return list
  end
  -- Continue as the title screen does it, which leaves a surfer on the water.
  function r.continue(self,text)
    local game=self.game
    function game.place(g,_,via) return getmetatable(g).__index.place(g,true,via) end
    local same=Run.continue(self,text)
    game.place=nil
    return same
  end
  return r
end

-- The legends' scenes and the caves they are in came from different hands. A
-- test leaves out what needs a command that isn't there yet, and says so.
function Legend.can(what,...)
  for _,op in ipairs({...}) do
    if not Index.ops[op] then
      print("Left out for want of command "..op..": "..what)
      return false
    end
  end
  return true
end

-- The commands that the scripts of a map need and the port lacks.
function Legend.waits(cart,map)
  local World=require("src.core.game4.World")
  local Scripts=require("tests.gen4.support.scripts")
  local missing,list={},{}
  for _,s in ipairs(Scripts.of(World.new(cart),cart,map)) do
    if s.id>0 and s.id<65535 then
      local ops,unknown=Scripts.read(cart,map,s.id,{})
      assert(ops,"map "..map.." has no script "..s.id)
      for op in pairs(unknown or {}) do missing[op]=true end
    end
  end
  for op in pairs(missing) do list[#list+1]=op end
  table.sort(list)
  return table.concat(list," ")
end

-- Walks to every item of a map and takes it. balls and hidden are how many
-- there must be. Ledges can lead away from the rest, and then the player
-- comes in again by the door: map, x, z.
function Legend.gather(T,r,e,door,map,balls,hidden)
  local list={}
  for _,o in ipairs(r.w:allObjects(map)) do
    if o.item then list[#list+1]={x=o.x,z=o.z,id=o.id,item=o.item,n=o.quantity} end
  end
  T.eq(#list,balls,"items on map "..map)
  local found=0
  for _,ev in ipairs(r.ev:mapData(map).background) do
    if ev.kind==2 then
      found=found+1
      list[#list+1]={x=ev.x,z=ev.z,flag=ev.id-7200,item=HiddenItems[ev.id],n=1}
    end
  end
  T.eq(found,hidden,"hidden items on map "..map)
  for _,v in ipairs(list) do
    local where=("item %d at %d %d,%d"):format(v.item,map,v.x,v.z)
    local had=r:count(v.item)
    local way=e:reach(map,v.x,v.z)
    if not way then
      r.p.travel=nil
      r:go(unpack(door))
      way=e:reach(map,v.x,v.z)
    end
    T.check(way,"no way to "..where)
    if way then
      T.eq(r:count(v.item),had+v.n,where)
      if v.id then T.check(not r:shown(v.id),"still there: "..where) else T.check(r:flag(v.flag),"no flag: "..where) end
    end
  end
end

-- After another visit none of the items is back.
function Legend.nothingLeft(T,r,maps)
  T.check(r:continue(),"Continue with everything in the Bag")
  for _,map in ipairs(maps) do
    for _,o in ipairs(r.w:objects(map)) do T.check(not o.item,"an item is back on map "..map) end
  end
end

-- Plays the battle that A starts here, with the keys of a player.
local function fight(r,how)
  local update,game=r.ev.update,r.game
  local met
  r.menu=function(_,menu) menu:keypressed("z");if game.menu==menu then menu:update(0.5) end end
  function r.ev.update(ev,dt)
    local battle=game.battle
    if not battle then return update(ev,dt) end
    met=met or {battle.foe.species,battle.foe.level}
    for _=1,30000 do
      if game.battle~=battle or game.menu then return end
      if battle.phase=="choose" and battle.menu=="command" and (how=="caught" or how=="fled") then
        if how=="caught" then battle:useItem(MASTER) else battle:keypressed("x");battle:keypressed("z") end
      else
        if battle.panel and battle.panel.forced then Aim.party(battle) end
        battle:keypressed("z")
      end
      if game.battle==battle then battle:update(0.1) end
    end
    error("The battle didn't end")
  end
  return function() r.ev.update=nil;return met end
end

-- Goes to a legendary Pokémon, ends the battle one way, and looks at what is
-- left. what: name, map, object, species, level, said, the flags hide and
-- caught, and gone if hide isn't the flag to look at.
function Legend.battle(T,r,e,how,what)
  local label=what.name.." "..how
  local check,same=T.check,T.same
  check(r:shown(what.object),label..": there it is")
  if how=="lost" then r.p.party=party(true) end
  r.p.inventory[tostring(MASTER)]=1
  -- Another party has other totals, and a new visit ends on foot.
  local travel=r.p.travel
  r:load(r.p)
  r.p.travel=travel
  check(r:continue(),label..": Continue before it")
  local o=r.w:object(what.map,what.object)
  local done=fight(r,how)
  r:heard()
  check(e:reach(what.map,o.x,o.z),label..": a way to it")
  same(done(),{what.species,what.level},label..": a battle")
  if what.said then
    local said=r:heard()
    check((" "..said.." "):find(" "..what.said.." ",1,true),label..": it said "..said)
  end
  local lost=how=="lost"
  T.eq(r.blackouts,lost and 1 or 0,label..": blackouts")
  same({r:flag(what.hide),r:flag(what.caught),r:flag(0xA4)},{not lost,how=="caught",false},label..": the flags")
  if not lost then check(not r:shown(what.object),label..": it is gone at once") end
  local caught
  for _,mon in ipairs(r.p.party) do if mon.species==what.species and mon.level==what.level then caught=mon end end
  check((caught~=nil)==(how=="caught"),label..": in the party or not")
  check(r:continue(),label..": Continue after it")
end

return Legend
