-- The tables in battle/effects against the cartridge's move records, and the
-- parts of a battle that later work builds on.
package.path="./?.lua;./?/init.lua;"..package.path
local T=require("tests.harness").suite("HeartGold move effects")
local rom=os.getenv("HEARTGOLD_ROM")
if not rom or rom=="" then print("SKIP battle_effects_test (set HEARTGOLD_ROM)") return end
local f=assert(io.open(rom,"rb"))
local cart=require("src.import.gen4.Cart").open(f:read("*a"))
f:close()
local Battle=require("src.core.game4.battle.Battle")
local Effects=require("src.core.game4.battle.Effects")
local Report=require("src.core.game4.battle.Report")
local Rules=require("src.core.game4.battle.Rules")

local kinds={before="function",accuracy="function",power="function",hit="function",after="function",own="function",miss="function",
  status="function",hits="function",damage="function",later="table",change="table",condition="string",
  critical="boolean",aims="boolean",asleep="boolean",thaws="boolean",silent="boolean",full="boolean",rage="boolean",chain="boolean",selfKO="boolean",
  quiet="boolean",spares="boolean",lifts="boolean",cuts="boolean",
  fails="function",missed="function",reaches="function"}
local moves,byEffect={},{}
for id=1,467 do
  local move=Rules.move(cart,id,{})
  moves[id]=move
  byEffect[move.effect]=byEffect[move.effect] or {}
  table.insert(byEffect[move.effect],move)
end
local seen={}
for _,name in ipairs({"Secondary","Drain","Critical","MultiHit","Stages","Status","Weather","Screens",
    "Hazards","Charge","LockIn","Variable","Counter","KnockOut","Items","Protect","Switch","Misc"}) do
  for number,entry in pairs(require("src.core.game4.battle.effects."..name)) do
    local label=name.." "..number
    T.check(byEffect[number]~=nil,label..": a move has this effect")
    for key,value in pairs(entry) do T.eq(type(value),kinds[key],label..": "..key) end
    for id in pairs(entry.later or {}) do T.eq(moves[id].effect,number,label..": later lists move "..id) end
    for _,move in ipairs(byEffect[number] or {}) do
      local waits=entry.later and entry.later[move.id]
      seen[move.id]=not waits
      T.eq(Effects.of(move),not waits and entry or nil,label..": move "..move.id)
      if move.category==2 and not waits then T.check(entry.status,label..": status move "..move.id.." does something") end
    end
  end
end
T.check(seen[45] and seen[33]==nil and seen[188],"Growl and Sludge Bomb have rules, Tackle needs none")
T.eq(Effects.of({name="Struggle"}),nil,"Struggle has no record")

local function player()
  return {name="Test",trainerId=1,sprite=0,map=60,x=0,z=0,seen={},caught={},inventory={},settings={1,0,1},box={},
    starter=158,badgeSet={},party={{species=158,level=30,isStarter=true},{species=16,level=30}}}
end
-- A message as a table picks the wording by side, or by both.
do
  local b=Battle.new(cart,player(),19,5)
  local mine,wild=b.ally,b.foe
  T.eq(Report.line(b,{id=750,names={wild.name,"Attack"},of=wild},{}),b:_text(751,{wild.name,"Attack"}),"about one Pokémon")
  T.eq(Report.line(b,{id=545,names={wild.name,mine.name},of={wild,mine}},{}),b:_text(548,{wild.name,mine.name}),"about both")
  T.eq(Report.line(b,{id=799},{}),b:_text(799),"about nobody")
end
-- A place the player doesn't control chooses for itself, on the player's side too.
do
  local b=Battle.trainer(cart,player(),10)
  b.sides[1].control[2]="partner"
  for _=1,20 do if b.phase=="choose" then break end b:_advance() end
  T.eq(b.commandSlot,1,"the player's own Pokémon is asked")
  local users={}
  b._advance=function(self)
    for _,action in ipairs(self.actions) do if action.move then users[action.user]=action.target or self:_target(action.user,action.move) end end
  end
  local turn=b.turns
  b:_act(b.moves[1],b.foes[1])
  T.eq(b.turns,turn+1,"the partner is not asked, the turn begins")
  T.check(users[b.allies[1]]==b.foes[1],"the player's choice counts")
  local aimed=users[b.allies[2]]
  T.check(aimed==b.foes[1] or aimed==b.foes[2],"the partner aims at an opponent")
end
T.finish()
