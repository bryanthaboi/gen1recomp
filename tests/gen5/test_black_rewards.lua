-- LuaJIT with the supplied English cartridge, isolated in-memory player.
love=require("tests.love_stub")
local version=...=="white" and "white" or "black"
local env=version:upper().."_ROM"
local path=os.getenv(env)
if not path or path=="" then print("Battle rewards skipped (set "..env..")") return end
local Version=require("src.core.GameVersion")
Version.set(version)
local T=require("tests.harness").suite(Version.info(version).label.." battle rewards and capture")
local file=assert(io.open(path,"rb"))
local cart=require("src.import.gen5.Cart").open(file:read("*a"),version)
file:close()
local Battle=require("src.core.game5.Battle")
local Rewards=require("src.core.game5.battle.Rewards")
local Gear=require("src.core.game5.battle.Gear")
local Rules=require("src.core.game5.battle.Rules")
local Balls=require("src.core.game5.battle.Balls")
local Persistence=require("src.core.game5.Persistence")
local b=Battle.new(cart)
local d=b.data
local p=require("src.core.game5.Profile").new(version)
local g={player=p,battle=b,field=require("src.core.game5.Field").new(cart)}
p.name,p.stage,p.starter="Test",5,495
local hero=d:mon(495,100,31)
p.party[1]=hero
local foe=d:mon(504,10,5)

-- Same inputs as the six fixed opening parties, then a two-member team.
for id,nature in pairs({[53]=8,[54]=17,[55]=12,[59]=9,[60]=5,[61]=4}) do
  T.eq(d:trainer(id).party[1].nature,nature,"rival "..id)
end
local team=d:trainer(6).party
T.eq(team[1].nature,2,"trainer first")
T.eq(team[2].nature,20,"trainer second")
T.eq(d:personal(143).weight,4600,"weight in hectograms")
T.eq(d:personal(113).friendship,140,"base friendship")
T.eq(hero.friendship,70,"new member friendship")
local friend=d:mon(495,5,0)
friend.item,friend.ball=218,11
Rewards.level(b,friend)
T.eq(friend.friendship,78,"bell and luxury bonus")
friend.friendship=254
Rewards.level(b,friend)
T.eq(friend.friendship,255,"friendship cap")
friend.friendship=-1
T.check(not b:valid(friend),"invalid friendship")
local form=d:mon(386,100,31,1)
T.eq(d:stat(form,2),396,"attack form")
T.eq(d:stat(form,3),76,"form defense")
T.eq(d:personal(479,2).secondary,10,"form typing")
T.eq(d:personal(585,3),d:personal(585),"cosmetic form shares data")
T.eq(d:wild(1,84,1,4).form,3,"seasonal form")
local fish=d:wild(1,0,5,1)
local waterForm=version=="white" and 0 or 1
T.eq(fish.form,waterForm,"water form")
local own,abilities=Gear.ability(b,fish),d:personal(550,waterForm).abilities
T.check(own==abilities[1] or own==abilities[2],"form ability")
fish.form=2
T.check(b:valid(fish),"legacy encounter encoding")
fish.form=31
T.check(not b:valid(fish),"unavailable form")
fish.form=waterForm
p.boxes[1]={[1]=form,[2]=fish}

local attack=d:stat(hero,2)
hero.evs={0,253,0,0,0,0}
hero.item=215
T.eq(Rewards.effort(b,hero,foe),2,"brace to single cap")
T.eq(d:stat(hero,2),attack+63,"effort rounds down")
T.eq(Rewards.effort(b,hero,foe),0,"saturated stat")
hero.evs,hero.item,hero.pokerus={0,255,250,0,0,0},294,true
hero.hp=hero.maxHp-5
T.eq(Rewards.effort(b,hero,foe),5,"power weight and total cap")
T.eq(hero.maxHp-hero.hp,5,"preserve HP deficit")
T.eq(hero.maxHp,232,"HP including effort")
T.check(b:valid(hero),"510 effort validates")
hero.evs[3]=251
T.check(not b:valid(hero),"511 refused")
hero.evs[3],hero.evs[2]=249,256
T.check(not b:valid(hero),"256 in one stat refused")
hero.evs[2],hero.evs[3]=255,0
hero.evs[7]=0
T.check(not b:valid(hero),"extra stat refused")
hero.evs[7],hero.evs[6]=nil,nil
T.check(not b:valid(hero),"missing stat refused")
hero.evs[6]=0
b.facility=true
T.eq(Rewards.effort(b,hero,foe),0,"no facility rewards")
b.facility=false
hero.hp=0
T.eq(Rewards.effort(b,hero,foe),0,"no fainted rewards")
hero.hp,hero.item,hero.pokerus=hero.maxHp,538,nil
b.stages={[hero]={},[foe]={}}
T.eq(Rules.stat(b,hero,3),math.floor(d:stat(hero,3)*1.5),"evolution defense")
hero.ability=103
T.eq(Rules.stat(b,hero,3),d:stat(hero,3),"Klutz")
hero.ability=nil
for _,id in ipairs({220,287,297}) do
  hero.item=id
  Gear.lock(b,hero,hero.moves[1])
  T.check(b:canUse(hero,hero.moves[1]) and not b:canUse(hero,hero.moves[2]),"choice "..id)
  b.stages[hero]={}
  T.check(b:canUse(hero,hero.moves[2]),"switch clears lock")
end
hero.item=548
local fire=d:move(53)
b.stages[hero].action=fire
T.eq(Rules.power(b,hero,foe,fire,1),math.floor(fire.power*1.5),"gem boost")
T.eq(hero.item,nil,"gem spent")
T.eq(Rules.power(b,hero,foe,fire,1),math.floor(fire.power*1.5),"gem across hits of one action")
b.stages[hero]={}
hero.item=298
T.eq(Rules.power(b,hero,foe,fire,1),math.floor(fire.power*1.2),"plate boost")
T.eq(hero.item,298,"plate retained")
hero.item=nil
foe.ability=136
T.eq(Rules.power(b,hero,foe,fire,1),math.floor(fire.power/2),"full health defense")

local function play(...)
  for _,button in ipairs({...}) do b:press(button) end
  for _=1,100 do
    if b.mode~="message" then return end
    b:press("start")
  end
  error("battle failed to finish messages")
end
local random=math.random
math.random=function(n,m) return m or n or 0 end
hero.item=287
hero.moves={{id=45,pp=12},{id=33,pp=12}}
b:begin(p,"wild",{species=504,level=2})
play()
play("a","a")
T.eq(b.stages[hero].choice,45,"held choice set on action")
local turn=b.turn
play("a","right","a")
T.eq(b.turn,turn,"locked move rejected before spending turn")
T.eq(hero.moves[2].pp,12,"unavailable move retains PP")
play("down","a")
T.eq(b.result,"run","exit after locked move")
hero.item=294
hero.moves={{id=33,pp=12}}
local share=d:mon(501,30,12)
share.item=216
p.party[2]=share
b:begin(p,"wild",{species=504,level=2})
play()
T.check(not b.stages[hero].choice,"new battle clears choice")
play("a","a")
T.eq(b.result,"win","ordinary battle")
T.eq(hero.evs[1],9,"level 100 still gains effort")
T.eq(share.evs[2],1,"share earns full effort")

p.inventory[1],p.inventory[3]=1,2
b:begin(p,"wild",{species=535,level=12,method=4,cave=true})
play()
T.eq(b.ballId,3,"nonstandard supply")
T.eq(Balls.bonus(b,6),3,"net")
T.eq(Balls.bonus(b,7),3.5,"dive")
T.eq(Balls.bonus(b,8),2.9,"nest")
T.eq(Balls.bonus(b,13),3.5,"cave")
T.eq(Balls.bonus(b,15),5,"quick on first turn")
b.turn=11
T.eq(Balls.bonus(b,10),4,"timer cap")
T.eq(Balls.bonus(b,15),1,"quick expires")
local function throw(id)
  play("left","a")
  require("src.core.game5.battle.BattleBag").show(b,id)
  play("a")
end
throw(1)
T.eq(b.result,"caught","guaranteed capture")
T.eq(p.party[3].ball,1,"captured ball retained")
T.check(not p.inventory[1] and p.inventory[3]==2 and p.balls==0,"only selected supply spent")

p.inventory[14]=1
b:begin(p,"wild",{species=535,level=12})
play()
T.eq(Balls.bonus(b,9),3,"repeat")
b.foe.hp,b.foe.status,b.foe.sleepTurns=1,2,2
throw(14)
T.eq(b.result,"caught","heal ball")
T.eq(b.foe.hp,b.foe.maxHp,"capture restores HP")
T.check(not b.foe.status and not b.foe.sleepTurns and b.foe.ball==14,"capture clears sleep")
math.random=function(n,m) return m or n or 0.99999 end
b:begin(p,"wild",{species=150,level=50})
play()
local previous=p.inventory[3]
throw(3)
T.eq(p.inventory[3],previous-1,"failed throw spends one")
T.check(b.mode=="commands" and not b.foe.ball,"breakout leaves target wild")
play("down","a")
math.random=random
require("src.core.game5.Identity").restore(g.battle.data,p)
-- Bag item 17 is a Potion. Stored ball codes also cover gifts and
-- transfers, including Fast Ball (17) and Dream Ball (25).
T.check(not Balls.valid(17),"a Potion cannot be thrown as a ball")
form.ball,fish.ball=17,25
T.check(Persistence.write(g,"slot1"),"save new party and forms")
T.same(Persistence.read(g,"slot1"),p,"party, inventory, effort and boxed form round trip")
local slot="saves/"..version.."/slot1.lua"
local saved=assert(love.filesystem.read(slot))
p.boxes[1][1].evs={255,255,1,0,0,0}
T.check(not Persistence.write(g,"slot1"),"reject invalid boxed effort")
p.boxes[1][1].evs=nil
for _,invalid in ipairs({0,26,17.5,"17"}) do
  p.party[4].ball=invalid
  local ok,reason=Persistence.write(g,"slot1")
  T.check(not ok and reason=="invalid","reject invalid stored ball "..type(invalid).." "..tostring(invalid))
  T.check(love.filesystem.read(slot)==saved,"invalid ball leaves the committed bytes intact")
end
p.party[4].ball=14
T.same(Persistence.read(g,"slot1"),p,"failed writes leave saved party intact")
T.finish()
