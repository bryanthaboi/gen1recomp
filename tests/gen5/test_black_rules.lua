-- Isolated party records backed by the supplied cartridge. The host test
-- uses the in-memory filesystem and walks the real field event coroutine.
local T=require("tests.harness")
local path=os.getenv("BLACK_ROM")
if not path then
  print("Black battle rules skipped (set BLACK_ROM)")
  return
end
local Battle=require("src.core.game5.Battle")
local Rules=require("src.core.game5.battle.Rules")
local file=assert(io.open(path,"rb"))
local cart=require("src.import.gen5.Cart").open(file:read("*a"))
file:close()
local b=Battle.new(cart)
local function player()
  return {name="Test",party={},money=0,balls=5,potions=1,seen={},caught={},noScene=true}
end
local function member(p,id,level,...)
  local mon=b:mon(id,level)
  if select("#",...)>0 then
    mon.moves={}
    for _,move in ipairs({...}) do mon.moves[#mon.moves+1]={id=move,pp=b:move(move).pp} end
  end
  table.insert(p.party,mon)
  return mon
end
local function advance(...)
  for _,button in ipairs({...}) do b:press(button) end
  for _=1,150 do
    if b.mode~="message" then return end
    b:press("start")
  end
  error("battle did not reach next choice")
end

local oldRandom=math.random
math.random=function(n,m) return m or n==100 and 80 or n or 0 end
local p=player()
local hero=member(p,501,40,92,347,105,182)
b:begin(p,"wild",{species=504,level=35})
advance()
b.foe.moves={{id=33,pp=5}}
advance("a","a")
T.eq(b.foe.status,6,"Toxic with escalating damage")
T.eq(b.stages[b.foe].toxic,1,"toxic counter")
advance("a","right","a")
T.eq(b.stages[hero][5],1,"special attack stage")
T.eq(b.stages[hero][6],1,"special defense stage")
T.eq(b.stages[b.foe].toxic,2,"second residual")
local hp=hero.hp
advance("a","left","a")
T.eq(hero.hp,hp,"priority protection")
T.check(not b.stages[hero].protect,"protection expires")
hero.hp=1
advance("a","down","a")
T.check(hero.hp>1,"recovery reads percentage")
b:heal(p)
hero.moves={{id=86,pp=5}}
hero.item=155
b:begin(p,"wild",{species=504,level=10})
advance()
b.foe.moves={{id=33,pp=5}}
hero.hp=math.floor(hero.maxHp/2)
hp=hero.hp
local speed=Rules.stat(b,b.foe,4)
advance("a","a")
T.eq(b.foe.status,1,"major status")
T.eq(Rules.stat(b,b.foe,4),math.floor(speed/4),"paralysis speed")
T.check(not hero.item and hero.hp>hp,"held healing berry consumed")
hero.status,hero.sleepTurns=2,2
local pp=hero.moves[1].pp
advance("a","a")
T.eq(hero.moves[1].pp,pp,"sleep does not spend PP")
T.eq(hero.sleepTurns,1,"sleep counts down")
b:heal(p)
T.check(not hero.status and not hero.sleepTurns,"party heal clears status")
hero.item=275
T.eq(Rules.limitDamage(b,hero,999),hero.maxHp-1,"Focus Sash")
T.eq(hero.item,nil,"consume Focus Sash")
hero.ability=26
T.eq(Rules.multiplier(b,b:move(89),hero,b.foe),0,"Levitate")
b.foe.ability=104
T.check(Rules.multiplier(b,b:move(89),hero,b.foe)>0,"Mold Breaker")
hero.ability=nil
b.foe.ability=nil
b.opponent={ai=1}
b.foe.moves={{id=53,pp=8},{id=85,pp=8}}
T.eq(b:enemyMove().id,85,"AI values the type matchup")

p=player()
hero=member(p,495,16,85)
hero.exp=b.data:personal(495).exp[17]-1
local reserve=member(p,506,16)
local old=reserve.exp
reserve.item=216
b:begin(p,"wild",{species=535,level=5})
advance("start")
advance("a","a")
while b.mode=="learn" do advance("b") end
T.eq(b.result,"win","experience battle")
T.check(reserve.exp>old,"Exp. Share grants reserve experience")
T.check(hero.id==495 and b.leveled[hero],"the evolution waits for the end of the battle")
require("src.core.game5.Progression").evolve(b.data,p,hero,{level=true})
T.eq(hero.id,496,"evolution after battle")
T.check(p.caught["496"] and b:valid(hero),"evolved member registers and validates")

local function team(n)
  local p=player()
  for i=1,n do member(p,501,100,129,55) end
  return p
end
for _,row in ipairs({{18,1,2},{506,2,3},{513,3,3}}) do
  p=team(row[3])
  b:begin(p,"trainer",{trainerId=row[1]})
  advance()
  T.eq(b.format,row[2],"trainer format")
  T.eq(#b.allies,row[3],"active allies")
  T.eq(#b.enemies,row[3],"active opponents")
  if b.format==3 then
    advance("a")
    b.cursor=5
    advance("a")
    T.eq(b.hero,p.party[3],"the left key brings the third to the front")
    advance("a")
  else
    advance("a","right","a")
    T.eq(b.mode,"target","choose an opponent")
    T.eq(#b.picks,3,"two adjacent opponents and one ally from left")
    T.eq(b.picks[3],b.allies[2],"Water Gun can target the adjacent ally")
    advance("right","a")
    T.eq(b.hero,p.party[2],"partner gets its own order")
    T.eq(p.party[1].moves[2].pp,b:move(55).pp,"no action until all orders entered")
    advance("b")
    T.eq(b.hero,p.party[1],"cancel partner order to return to lead")
  end
  for i=1,80 do
    if b.result then break end
    advance("a")
  end
  T.eq(b.result,"win","team victory "..row[2])
  T.check(p.money>0,"team prize")
  for _,mon in ipairs(b.foes) do T.eq(mon.hp,0,"all trainer members defeated") end
end
p=team(3)
b:begin(p,"trainer",{trainerId=1,secondTrainerId=2})
advance()
T.eq(#b.enemies,2,"two trainers contribute leads")
advance("right","a")
b.cursor=3
advance("a","a")
advance("a","a","a")
T.check(b.used[p.party[3]],"voluntary switch into a reserved lane")
for i=1,30 do
  if b.result then break end
  advance("a")
end
T.eq(p.money,4*(b.opponent.prize*7+b.partner.prize*7),"both trainers award a prize")

math.random=oldRandom
love=require("tests.love_stub")
require("src.core.GameVersion").set("black")
local g=require("src.core.Game5").new()
local options=require("src.core.SaveData").defaultOptions()
options.blackMusicVol,options.blackSfxVol=0,0
g:init(cart,options)
local story=require("src.core.game5.Story")
p=g.player
p.map,p.x,p.y,p.name,p.stage,p.starter="route",790,672,"Test",5,495
local partner=member(p,495,5,33)
partner.hp=1
g:scene("field")
g:event(story.wild,{species=506,level=90})
for _=1,1500 do
  if not g.script then break end
  if g.mode=="battle" then
    g.battle.foe.moves={{id=33,pp=10}}
    g:press(g.battle.mode=="message" and "start" or "a")
  elseif g.mode=="dialogue" then g:resume()
  elseif g.mode=="walkscene" or g.mode=="wipe" then g:step(1/60)
  else g:press("start") end
end
T.eq(g.battle.result,"lose","blackout battle finished")
T.check(g.mode=="field" and not g.script,"event returns to the field")
T.eq(p.map,"home","blackout recovery map")
T.eq(partner.hp,partner.maxHp,"blackout heals the party")
T.finish("Black battle rules")
