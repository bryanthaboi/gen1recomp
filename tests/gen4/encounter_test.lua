-- HEARTGOLD_ROM=/path/to/your.nds luajit tests/gen4/encounter_test.lua
local T = require("tests.harness").suite("HeartGold encounters")
local Battle = require("src.core.game4.battle.Battle")
local Roster = require("src.core.game4.battle.Roster")
local Capture = require("src.core.game4.battle.Capture")
local Inventory = require("src.core.game4.Inventory")
local Rules = require("src.core.game4.battle.Rules")
local Aim = require("tests.gen4.support.battle_aim")

local function first() return 1 end
local function last(n) return n end
local function middle(n) return math.ceil(n/2) end
local function keys(battle,sequence)
  for key in sequence:gmatch("%S+") do battle:keypressed(key) end
end
local function advance(battle)
  for _=1,30 do
    if battle.phase=="done" or battle.phase=="choose" then return end
    battle:keypressed("z")
  end
  error("battle did not return to a selection")
end

local trial={foe={hp=10,maxHp=10,catchRate=180},turns=0,random=last}
T.eq(Capture.roll(trial,4),0,"a bad throw at full HP can fail")
trial.foe.hp=1
trial.foe.status="sleep"
T.eq(Capture.roll(trial,4),4,"sleep and low HP can guarantee capture")
trial.foe.hp,trial.foe.status=10,nil
T.eq(Capture.roll(trial,1),4,"Master Ball")
T.eq(Rules.multiplier(12,{primary=5,secondary=4,volatile={}}),4,"dual type is applied twice")
T.eq(Rules.multiplier(0,{primary=7,secondary=3,volatile={}}),0,"ghost immunity")
T.eq(Rules.multiplier(0,{primary=7,secondary=3,volatile={identified=true}}),1,"Foresight bypasses immunity")
T.eq(Rules.multiplier(13,{primary=0,secondary=2,volatile={roost=true}}),1,"Roost temporarily removes Flying")

-- Encounter roll on a synthetic table: slot i holds species 100+i (day),
-- level 5+i. The second type byte of species 111 is Electric.
local Wild=require("src.core.game4.battle.Wild")
local table_={u8=function(at) return at==0 and 30 or at-3 end,
  u16=function(at) return 100+(at-20)/2 end}
local stats={member=function(_,_,species)
  return string.rep("\0",7)..string.char(species==135 and 13 or 0)..string.rep("\0",14).."\0"
end}
local function rolls(...)
  local list,i={...},0
  return function(n) i=i+1; return assert(list[i],"unexpected roll of "..n) end
end
local function wild(random,context,hour) return Wild.roll(stats,table_,random,hour or 12,context) end
T.eq(wild(rolls(20,30,1)),112,"walking rolls 20%, then the map's rate")
T.eq(wild(rolls(21)),nil,"walking stops above 20%")
T.eq(wild(rolls(20,31)),nil,"map rate can still refuse")
T.eq(wild(rolls(40,30,1),{running=true}),112,"running doubles the first roll")
T.eq(wild(rolls(41),{running=true}),nil,"running stops above 40%")
T.eq(wild(rolls(60,30,1),{veryTall=true}),112,"very tall grass adds 40% when walking (60%)")
T.eq(wild(rolls(61),{veryTall=true}),nil,"very tall grass walking stops above 60%")
T.eq(wild(rolls(80,30,1),{running=true,veryTall=true}),112,"very tall grass adds 40% when running (80%)")
T.eq(wild(rolls(81),{running=true,veryTall=true}),nil,"very tall grass running stops above 80%")
T.eq(wild(rolls(70,30,1),{bike=true}),112,"cycling rolls 70% on regular grass")
T.eq(wild(rolls(71),{bike=true}),nil,"cycling stops above 70% on regular grass")
T.eq(wild(rolls(80,30,1),{bike=true,veryTall=true}),112,"cycling on very tall grass rolls 80%")
T.eq(wild(rolls(81),{bike=true,veryTall=true}),nil,"cycling on very tall grass stops above 80%")
T.eq(wild(rolls(80,30,1),{turns=4}),112,"four about-faces add 60%")
T.eq(wild(rolls(1,60,1),{lead={ability=99,level=9}}),112,"No Guard doubles the map rate")
T.eq(wild(rolls(1,16),{lead={ability=1,level=9}}),nil,"Stench halves the map rate")
T.eq(wild(rolls(1,21),{lead={ability=0,level=9,item=224}}),nil,"Cleanse Tag cuts a third")
T.eq(select(2,wild(rolls(1,1,100))),16,"rarest slot is the last one")
for i,roll in ipairs({20,40,50,60,70,80,85,90,94,98,99,100}) do
  T.eq(wild(rolls(1,1,roll)),111+i,"land slot "..i.." upper bound")
end
T.eq(wild(rolls(1,1,1),nil,4),100,"morning starts at four")
T.eq(wild(rolls(1,1,1),nil,20),124,"night starts at eight")
T.eq(wild(rolls(1,1,1,1),{lead={ability=51,level=20}}),nil,"Keen Eye scares off weak Pokémon")
T.eq(wild(rolls(1,1,1,2),{lead={ability=51,level=20}}),112,"half of them stay")
T.eq(wild(rolls(1,1,1),{repel=6}),nil,"Repel blocks lower levels")
T.eq(wild(rolls(1,1,1),{repel=5}),112,"Repel allows an equal level")
T.eq(wild(rolls(1,1,1,1),{lead={ability=9,level=5}},20),135,"Static finds the Electric type")

T.check(Wild.eligible(2) and Wild.eligible(3) and Wild.eligible(8),"tall grass (2), very tall grass (3) and cave (8) are eligible")
T.check(Wild.eligible(114) and not Wild.eligible(113) and not Wild.eligible(114,true),"so is a bridge in a cave (114), but not one outside")
T.check(not Wild.eligible(0) and not Wild.eligible(6) and not Wild.eligible(nil),"road, tree and nil are not encounter tiles")
local walker={cart=stats,world={tile=function() return 8 end},
  player={map=99,x=1,z=1,dir="up",repel=0,party={{species=1,level=9,hp=5}}}}
for i=1,3 do T.eq(Wild.step(walker,false),nil,"grace period step "..i) end
local fourth=Wild.step(walker,true)
T.check(fourth and fourth.running and not fourth.veryTall,"fourth step can start a battle")
T.eq(fourth.repel,nil,"no Repel active")
walker.world.tile=function() return 3 end
local tallStep=Wild.step(walker,false)
T.check(tallStep and tallStep.veryTall,"very tall grass (tile 3) produces encounter context with veryTall")
walker.world.tile=function() return 8 end
walker.player.dir,walker.player.repel="down",5
fourth=Wild.step(walker,false)
T.eq(fourth.turns,1,"turning back is counted")
T.eq(fourth.repel,9,"Repel uses the first healthy member")
walker.world.tile=function() return 0 end
T.eq(Wild.step(walker,false),nil,"plain floor has no encounters")
walker.wild=nil
T.eq(Wild.step(walker,false),nil,"a warp restarts the grace period")
T.eq(walker.wild.steps,1,"counter restarted")
-- Slot-2 ability lead resolution via odd pid (e.g. Keen Eye / Intimidate)
local stats2={member=function() return string.rep("\0",22)..string.char(15,51) end}
local w2={cart=stats2,world={tile=function() return 3 end},wild={steps=4,turns=0,dir="up"},
  player={map=96,x=31,z=31,dir="up",repel=0,party={{species=163,level=20,hp=40,pid=1}}}}
local ctx2=Wild.step(w2,false)
T.eq(ctx2 and ctx2.lead and ctx2.lead.ability,51,"Wild.step resolves second ability from odd pid")

-- Surf encounter eligibility, rate/slot/level/ability/Repel rolls, and silent steps while mounted.
do
  for _,k in ipairs({16,18,21,42}) do
    T.check(Wild.eligible(k,true),"water kind "..k.." is Surf-eligible")
    T.check(not Wild.eligible(k,false),"water kind "..k.." is not land-eligible")
  end
  for _,k in ipairs({2,3,8,17,19,20,25,80,120}) do
    T.check(not Wild.eligible(k,true),"kind "..k.." is not Surf-eligible")
  end
  local surfWalk={cart=stats2,world={tile=function() return 21 end},wild={steps=4,turns=0,dir="up"},
    player={map=36,x=468,z=356,dir="up",travel="surf",repel=0,party={{species=156,level=20,hp=60}}}}
  local sctx=Wild.step(surfWalk,false)
  T.check(sctx and sctx.surf and not sctx.bike and not sctx.veryTall,"Wild.step returns surf=true on water")
  surfWalk.world.tile=function() return 2 end
  T.eq(Wild.step(surfWalk,false),nil,"Wild.step ignores land grass while surfing")
  -- Build a synthetic a/0/3/7 table: land rate=0, surf rate=15, 5 surf slots at offset 100 (0x64).
  local sb={}
  for i=1,0xC4 do sb[i]=0 end
  sb[2]=15 -- encounterRate_surfing
  local sslots={{72,10,20},{195,15,25},{73,15,25},{81,20,24},{179,30,36}}
  for i,s in ipairs(sslots) do
    local off=100+(i-1)*4
    sb[off+1],sb[off+2],sb[off+3],sb[off+4]=s[2],s[3],s[1]%256,math.floor(s[1]/256)
  end
  local stbl=require("src.import.gen5.Binary").reader(string.char(unpack(sb)))
  local spCart={member=function(_,path,id)
    if path=="a/0/0/2" then
      local t1,t2=11,11
      if id==81 then t1,t2=13,8 elseif id==179 then t1,t2=13,13 end
      return string.rep("\0",6)..string.char(t1,t2)..string.rep("\0",36)
    end
  end}
  local function sseq(v) local i=0 return function() i=i+1 return v[i] or 1 end end
  T.same({Wild.roll(spCart,stbl,sseq({40,15,1,1}),12,{surf=true})},{72,10},"Surf first roll 40 and rate 15 hit")
  T.eq(Wild.roll(spCart,stbl,sseq({41,1,1,1}),12,{surf=true}),nil,"Surf first roll misses at 41")
  T.eq(Wild.roll(spCart,stbl,sseq({1,16,1,1}),12,{surf=true}),nil,"Surf rate 15 misses at 16")
  for _,b in ipairs({{1,72,10},{60,72,10},{61,195,15},{90,195,15},{91,73,15},{95,73,15},{96,81,20},{99,81,20},{100,179,30}}) do
    T.same({Wild.roll(spCart,stbl,sseq({1,1,b[1],1}),12,{surf=true})},{b[2],b[3]},"Surf 60/30/5/4/1 threshold "..b[1])
  end
  T.same({Wild.roll(spCart,stbl,sseq({1,1,100,7}),12,{surf=true})},{179,36},"Surf max level in slot range")
  T.same({Wild.roll(spCart,stbl,sseq({1,1,1,1,2}),12,{surf=true,lead={ability=55,level=20}})},{72,20},
    "Hustle raises Surf level to maxLevel on coin flip")
  T.same({Wild.roll(spCart,stbl,sseq({1,30,1,1}),12,{surf=true,lead={ability=71,level=20}})},{72,10},
    "Arena Trap doubles Surf encounter rate 15 -> 30")
  T.eq(Wild.roll(spCart,stbl,sseq({1,8,1,1}),12,{surf=true,lead={ability=1,level=20}}),nil,
    "Stench halves Surf encounter rate 15 -> 7")
  T.eq(Wild.roll(spCart,stbl,sseq({1,11,1,1}),12,{surf=true,lead={ability=0,level=20,item=224}}),nil,
    "Cleanse Tag reduces Surf rate 15 -> 10")
  T.same({Wild.roll(spCart,stbl,sseq({1,1,1,1,1}),12,{surf=true,lead={ability=42,level=20}})},{81,20},
    "Magnet Pull coerces Steel slot on Surf")
  T.same({Wild.roll(spCart,stbl,sseq({1,1,1,2,1}),12,{surf=true,lead={ability=9,level=20}})},{179,30},
    "Static coerces Electric slot on Surf")
  T.eq(Wild.roll(spCart,stbl,sseq({1,1,1,1,1}),12,{surf=true,lead={ability=51,level=20}}),nil,
    "Keen Eye suppresses low-level Surf encounter")
  T.eq(Wild.roll(spCart,stbl,sseq({1,1,1,1}),12,{surf=true,repel=11}),nil,"Repel suppresses lower-level Surf mon")
  T.same({Wild.roll(spCart,stbl,sseq({1,1,1,1}),12,{surf=true,repel=10})},{72,10},"Repel allows equal-level Surf mon")
  -- Sound.step emits no footsteps while mounted (bike or surf), but plays on foot.
  local Sound=require("src.core.game4.field.Sound")
  local function stepEffects(travel)
    local played={}
    local sg={player={map=36,x=467,z=356,travel=travel},time=1,motion={duration=0.2},
      world={tile=function() return 0 end},effect=function(_,id) played[#played+1]=id end}
    Sound.step(sg,{map=36,x=468,z=356},false)
    return #played
  end
  T.check(stepEffects(nil)>0,"Sound.step plays footstep on foot")
  T.eq(stepEffects("bike"),0,"Sound.step is silent on Bicycle")
  T.eq(stepEffects("surf"),0,"Sound.step is silent while Surfing")
end

local rom=os.getenv("HEARTGOLD_ROM")
if not rom or rom=="" then return T.finish() end
local f=assert(io.open(rom,"rb"))
local cart=require("src.import.gen4.Cart").open(f:read("*a"))
f:close()

local oldLove,oldHud=love,package.loaded["src.core.game4.Hud"]
package.loaded["src.core.game4.Hud"]=nil
local function noop() end
local function data(w,h,_,bytes)
  if bytes then assert(#bytes==w*h*4) end
  return {bytes=bytes,release=noop,setFilter=noop,setPixel=noop}
end
love={image={newImageData=data},graphics={newImage=function(image) return image end,
  draw=function(image) assert(image) end,newQuad=function(...) return {...} end,
  getColor=function() return 1,1,1,1 end,setColor=noop,rectangle=noop,push=noop,pop=noop,scale=noop,
  setBlendMode=noop}}

-- The passerby fights have their own class and names. The later rival
-- teams are different trainer IDs even where their first species matches.
for _,pair in ipairs({{152,496,155},{155,497,158},{158,495,152}}) do
  local p={starter=pair[1],sprite=pair[1]==155 and 97 or 0,level=9,money=0}
  local b=Battle.trainer(cart,p,pair[2])
  T.eq(b.foe.species,pair[3],"type advantage for Passerby")
  T.eq(b.foe.level,5,"rival starts at level five")
  T.eq(b.trainer.class,119,"Passerby class")
  T.check(b.message:find(b.trainer.name,1,true),"challenge uses the ROM trainer name")
  b:draw()
  T.check(b.trainer.frames[1][1].bytes:find("[^%z]"),"trainer picture contains visible pixels")
  T.check(b.playerPose.frames[1][1].bytes:find("[^%z]"),"player back picture contains visible pixels")
  keys(b,"z z")
  b:update(0.35)
  b:draw()
  advance(b)
  b.random=middle
  for _=1,20 do
    if b.phase=="done" then break end
    keys(b,"z z z")
    advance(b)
  end
  T.eq(b.result,"won","Passerby resolves")
  T.eq(p.money,500,"Passerby prize")
end

local p={starter=155,level=5,hp=8,pp={["33"]=3},inventory={["4"]=5,["17"]=1},money=0}
Roster.prepare(cart,p)
Roster.prepare(cart,p)
T.eq(#p.party,1,"legacy save migrates once")
T.eq(p.party[1].hp,8,"existing HP retained")
T.eq(p.party[1].pp["33"],3,"existing PP retained")
T.check(p.seen["155"] and p.caught["155"],"starter registered")
local callbacks,received=0,nil
local b=Battle.tutorial(cart,p,function(result)
  callbacks=callbacks+1
  T.eq(result,"caught","tutorial success")
end)
for _=1,60 do b:update(2); b:draw() end
T.eq(callbacks,1,"demonstration ends once")
T.eq(#p.party,1,"tutorial did not transfer helper's Pokémon")
T.eq(Inventory.count(p,4),5,"tutorial uses a separate inventory")
T.eq(p.hp,8,"tutorial does not damage player")

b=Battle.new(cart,p,16,3,function(_,record) received=record end)
local cues={}
local sound={
  effect=noop,
  play=function(_,id) cues[#cues+1]=id end,
  fanfare=function(_,id) cues[#cues+1]=id end,
  fanfarePlaying=function(self) return self.active end,
}
b.audio=sound
b.random=first
keys(b,"z left z right z")
b:draw()
T.eq(b.panel.page,"pocket","ball pocket")
keys(b,"z")
b:draw()
T.eq(b.panel.page,"item","confirm the ball")
keys(b,"z")
b:update(0.2)
b:draw()
b:update(0.6)
b:draw()
sound.active=true
keys(b,"z z")
b:update(3)
T.check(b.phase=="result" and not received,"confirm and timer wait for the catch jingle")
sound.active=false
advance(b)
T.eq(b.result,"caught","wild catch via nested Bag UI")
T.same(cues,{1129,1187},"a successful catch queues the victory music and plays the catch jingle")
T.eq(Inventory.count(p,4),4,"one ball consumed")
T.eq(received,p.party[2],"callback receives new party slot")
T.check(p.seen["16"] and p.caught["16"],"captured species registered")

b=Battle.new(cart,p,19,2)
b.random=last
keys(b,"left z z z z")
b:draw()
T.eq(b.panel.page,"party","target a medicine")
keys(b,"z")
T.eq(p.hp,p.maxHp,"Potion restores HP")
T.eq(Inventory.count(p,17),0,"one Potion consumed")
advance(b)
local turns=b.turns
keys(b,"right z right z")
b:draw()
T.eq(b.panel.page,"shift","reserve is switchable")
keys(b,"z")
advance(b)
T.eq(b.active,2,"active party member changes")
T.eq(p.party[1].species,155,"battle switch leaves field order alone")
T.eq(b.turns,turns+1,"switch costs a turn")
T.check(not b:useItem(17,1),"cannot use nonexistent items")
T.check(b:useItem(4),"ball can be thrown at a wild opponent")
advance(b)
T.eq(#p.party,2,"failed catch does not recruit")
T.eq(Inventory.count(p,4),3,"failed throw spends its ball")
T.eq(b.turns,turns+2,"failed throw allows retaliation")
T.check(not p.caught["19"] and p.seen["19"],"seen but not caught")

p.party[1].hp=1
b=Battle.new(cart,p,19,15)
b.random=first
keys(b,"z z z")
advance(b)
T.eq(b.options.first,1217,"wild faint offers use next Pokémon or flee")
b:draw()
b:keypressed("z")
T.check(b.panel and b.panel.forced,"fainted lead forces a replacement")
b:keypressed("x")
T.check(b.panel and b.panel.forced,"cannot dismiss mandatory replacement")
T.eq(b.panel.cursor,1,"the cursor is on the one that fell")
keys(b,"z z")
T.eq(b.panel.notice,77,"which can't come in again")
keys(b,"z x")
Aim.party(b)
keys(b,"z z")
advance(b)
T.eq(b.active,2,"next healthy member sent out")
T.eq(p.party[1].hp,0,"original slot remains fainted")
Roster.heal(cart,p)
T.eq(p.party[1].hp,p.party[1].maxHp,"party heal restores lead")
T.eq(p.party[2].hp,p.party[2].maxHp,"party heal restores reserve")

local function defeatLead(style,reserve)
  local team={starter=158,settings={[3]=style},party={{species=158,level=18},reserve}}
  local fight=Battle.trainer(cart,team,20)
  advance(fight)
  fight.foe.hp=1
  fight.random=middle
  keys(fight,"z z z")
  advance(fight)
  return fight
end
local shifted=defeatLead(0,{species=16,level=6})
T.eq(shifted.options.first,1215,"Shift offers switch or keep battling")
T.check(not shifted.player.seen["17"],"announced Pidgeotto not yet seen")
shifted:draw()
shifted:mousepressed(256,134,1)
keys(shifted,"right z z")
T.eq(shifted.message,Rules.message(cart,197,984,shifted.ally.name,true),"recall before free switch")
advance(shifted)
T.eq(shifted.active,2,"Shift selected reserve")
T.eq(shifted.enemyIndex,2,"Falkner sends out his ace after the switch")
T.eq(shifted.turns,1,"between-opponent switch costs no turn")
T.eq(shifted.ally.hp,shifted.ally.maxHp,"no free retaliation")
local kept=defeatLead(0,{species=16,level=6})
keys(kept,"z x")
advance(kept)
T.eq(kept.enemyIndex,2,"cancel in party advances send-out")
T.eq(kept.active,1,"cancel leaves active Pokémon alone")
local touch=defeatLead(0,{species=16,level=6})
touch:mousepressed(256,200,1)
T.check(touch.options,"gap between options ignores touch")
touch:mousepressed(256,278,1)
advance(touch)
T.eq(touch.enemyIndex,2,"keep battling via touch")
T.eq(defeatLead(1,{species=16,level=6}).enemyIndex,2,"Set skips Shift prompt")
T.eq(defeatLead(0,{species=175,egg=true,level=1}).enemyIndex,2,"no Shift for Egg")
T.eq(defeatLead(0,{species=16,level=3,hp=0}).enemyIndex,2,"no Shift for fainted reserve")

for _,species in ipairs({19,10,69,41}) do Roster.catch(p,Rules.mon(cart,species,3),4) end
b=Battle.new(cart,p,163,3)
b.random=first
T.check(b:useItem(4),"throw with a full team")
advance(b)
T.eq(#p.party,6,"party size capped")
T.eq(p.box[1].species,163,"seventh goes to storage")
T.eq(p.box[1].pcSlot,1,"first available cell in active Box")
local boxes={party=p.party,activeBox=18,box={},seen={},caught={}}
for i=511,540 do boxes.box[#boxes.box+1]={pcSlot=i} end
local caught=Rules.mon(cart,19,4)
caught.hp,caught.status=1,"poison"
caught.pp[caught.moves[1].key]=0
local sent=Roster.catch(boxes,caught,4)
T.eq(sent.pcSlot,1,"first free slot after wrapping past the last full Box")
T.eq(boxes.activeBox,1,"destination becomes active Box")
T.eq(sent.status,nil,"Box cures poison")
T.eq(sent.hp,sent.maxHp,"Box restores HP")
T.eq(sent.pp[caught.moves[1].key],caught.moves[1].maxPP,"Box restores PP")
local notice=false
b:nickname(function(yes)
  T.check(not yes,"declined nickname")
  b:boxNotice(18,function() notice=true end)
end)
advance(b)
T.eq(b.options.first,940,"battle nickname choices")
keys(b,"x")
T.check(b.message:find("BOX 18",1,true),"first line names the full Box")
keys(b,"z")
T.check(b.message:find("BOX 1 ",1,true),"second line names the destination")
keys(b,"z")
T.check(notice,"Box transfer completes after both messages")
do
  -- Bill's PC wording once FLAG_SYS_MET_BILL (2422) is set, Friend Ball friendship,
  -- held item retention on catch, and Compound Eyes wild held-item odds.
  local billDone=false
  b.player.flags={["2422"]=true}
  b:boxNotice(18,function() billDone=true end)
  T.check(b.message:find("BOX 18 in Bill",1,true),"full Box notice names Bill's PC once he has been met")
  keys(b,"z")
  T.check(b.message:find("BOX 1 ",1,true),"second Bill's PC line names destination Box")
  keys(b,"z")
  T.check(billDone,"Bill's PC Box transfer completes")
  -- Game4:capture shows the same notice after a nickname, with the new name.
  local Game4,named=require("src.core.Game4"),false
  local quiet=setmetatable({},{__index=function() return function() end end})
  local field=setmetatable({player=b.player,battle=b,audio=quiet,world=quiet,
    naming=function(_,_,_,after) after("NICK") end},{__index=Game4})
  field:capture(sent,false,18,function() named=true end)
  advance(b)
  keys(b,"z z")
  T.check(sent.nickname=="NICK" and field.battle==b and b.message:find("NICK",1,true),"a nicknamed catch names its Box")
  keys(b,"z")
  T.check(named and not field.battle,"and goes back to the field")
  local ball=Rules.mon(cart,19,4)
  ball.item=149
  local friend=Roster.catch({party={},box={},seen={},caught={}},ball,497)
  T.check(friend.friendship==200 and friend.item==149,"Friend Ball sets friendship 200 and keeps held item")
  -- Pikachu holds an Oran Berry or a Light Ball (20/60/20 with Compound Eyes, 45/50/5 without).
  local Rng=require("src.core.game4.Rng")
  local random,found,lead=Rng.random,{},{party={{species=12,level=20,hp=50}},seen={},caught={},box={}}
  for roll=0,99 do
    Rng.random=function(low,high) if low==0 and high==99 then return roll end return random(low,high) end
    local item=Battle.new(cart,lead,25,5).foe.item or 0
    found[item]=(found[item] or 0)+1
  end
  Rng.random=random
  local data=cart:member("a/0/0/2",25)
  T.check(found[0]==20 and found[data:byte(13)+data:byte(14)*256]==60 and found[data:byte(15)+data:byte(16)*256]==20,
    "Compound Eyes finds more held items (20/60/20)")
end
for i=2,540 do p.box[i]=p.box[1] end
b=Battle.new(cart,p,19,3)
local remaining=Inventory.count(p,4)
b:useItem(4)
advance(b)
T.eq(#p.box,540,"full PC cannot overflow")
T.eq(Inventory.count(p,4),remaining,"no throw without storage space")
T.eq(b.turns,0,"checking available space costs no turn")

local route={starter=158,level=18,money=0,name="Test",saveMoney=true,inventory={["4"]=2}}
local earned=0
cues={}
for _,id in ipairs({8,47,249,4,43,51,52,53,54,55,290,50,29,20}) do
  Roster.heal(cart,route)
  route.map=id==20 and 135 or 110
  b=Battle.trainer(cart,route,id)
  b.audio=sound
  b.random=middle
  b:draw()
  advance(b)
  if id==20 then
    T.eq(#b.trainer.party,2,"Falkner has two Pokémon")
    T.eq(b.trainer.party[2].species,17,"Pidgeotto is the ace")
    T.eq(b.trainer.party[2].level,13,"Pidgeotto's level")
    T.eq(b.trainer.party[2].moves[2].id,355,"custom moves include Roost")
    T.eq(b.trainer.prize,1560,"Falkner prize")
    keys(b,"x z")
    advance(b)
    T.eq(b.turns,0,"cannot run from trainer battles")
    b:useItem(4)
    keys(b,"z")
    T.eq(b.message,Rules.message(cart,197,859),"trainer deflects the ball")
    keys(b,"z")
    T.eq(b.message,Rules.message(cart,197,860),"trainer warning follows")
    advance(b)
    T.eq(Inventory.count(route,4),2,"cannot take trainer Pokémon")
    T.eq(b.turns,1,"trainer can respond to a blocked throw")
  end
  for _=1,40 do
    if b.phase=="done" then break end
    keys(b,"z z")
    for i,m in ipairs(b.moves) do
      if m.power>0 and b.ally.pp[m.key]>0 then b.cursor=i; break end
    end
    keys(b,"z")
    advance(b)
  end
  T.eq(b.result,"won","trainer "..id.." resolves")
  T.eq(b.enemyIndex,#b.trainer.party,"all opponents defeated")
  earned=earned+b.trainer.prize
  T.eq(route.money+route.savings,earned,"payout credited exactly once")
end
T.eq(route.savings,earned/4,"quarter of earnings deposited")
T.check(route.seen["17"] and not route.caught["17"],"opponent registered as seen only")
T.eq(route.party[1].species,159,"level evolution updates party species")
-- Without a game there is no scene. evolution_test.lua plays it.
for _,id in ipairs(cues) do T.check(id~=1188,"nothing plays the jingle during the battle") end
T.eq(route.starter,158,"original choice retained")
local p2={starter=152,level=11}
Roster.prepare(cart,p2)
local record=p2.party[1]
record.ppUps={["33"]=3,["45"]=1}
Roster.heal(cart,p2)
T.eq(record.pp["33"],56,"PP Ups increase the limit on heal")
record.experience=Roster.mon(cart,record).growth.u32(48)-1
local b2=Battle.new(cart,p2,16,2)
cues={}
b2.audio=sound
b2.random=first
b2.foe.hp=1
keys(b2,"z z z")
advance(b2)
T.eq(b2.options.first,1181,"level-up offers to forget a move")
T.same(cues,{1129,1184},"play the level-up jingle before choosing a move")
keys(b2,"x")
advance(b2)
T.eq(b2.options.first,1186,"decline asks whether to give up")
b2:draw()
keys(b2,"down z")
advance(b2)
T.eq(b2.options.first,1181,"can reconsider a new move")
keys(b2,"z")
advance(b2)
T.eq(b2.panel.page,"learn","choose a slot when learning a fifth move")
b2:draw()
keys(b2,"right z")
b2:draw()
keys(b2,"z")
advance(b2)
T.eq(record.moves[2],235,"Synthesis replaces selected move")
T.same(cues,{1129,1184,1184},"play the learned-move jingle on acceptance only")
T.eq(record.ppUps["45"],nil,"forgotten move loses its PP bonus")
local egg={species=175,egg=true,level=1}
local eggs={starter=152,party={egg,{species=152,level=5,hp=1}},inventory={["17"]=1}}
local b3=Battle.new(cart,eggs,19,15)
b3.random=first
T.eq(b3.active,2,"lead Egg cannot battle")
T.check(not eggs.seen["175"] and not eggs.caught["175"],"eggs never register as seen or caught")
T.check(not b3:useItem(17,1),"cannot use a Potion on an Egg")
T.check(not b3:switch(1),"cannot switch to an Egg")
keys(b3,"right z")
T.eq(b3.panel:place(1),2,"the one that is out comes first in the list")
keys(b3,"right z z")
b3:draw()
T.eq(b3.panel.notice,79,"Egg rejection uses battle party dialog")
keys(b3,"z x x up z z")
advance(b3)
T.eq(b3.result,"lost","Egg alone cannot prevent a blackout")
T.eq(Roster.first(eggs),nil,"no usable party members")
Roster.heal(cart,eggs)
T.eq(Roster.first(eggs),2,"after healing skip unhatched Egg")

-- Use neutral rolls to isolate effects from crits and accuracy checks.
local function hit(species,move,target,roll,hp)
  local user=Rules.mon(cart,species,14,nil,{move})
  if hp then user.hp=hp end
  local old=target.hp
  local _,id=Rules.attack(user,target,user.moves[1],roll or middle)
  return old-target.hp,id,user
end
for _,pair in ipairs({{152,75},{155,52},{158,55},{15,41}}) do
  local function power(hp)
    return hit(pair[1],pair[2],Rules.mon(cart,19,30),middle,hp)
  end
  T.check(power(1)>power(),"low HP boosts the matching type for species "..pair[1])
end
local bird=Rules.mon(cart,16,14)
local _,notice=hit(155,108,bird)
T.eq(notice,704,"Keen Eye ability message")
T.eq(bird.stages.accuracy,nil,"Keen Eye blocks Smokescreen")
local owl=Rules.mon(cart,163,14)
hit(92,95,owl)
T.eq(owl.status,nil,"Insomnia blocks Hypnosis")
local ghost=Rules.mon(cart,92,14)
T.eq(hit(194,341,ghost),0,"Levitate avoids Ground damage")
T.eq(hit(152,33,ghost),0,"Gastly is normally immune to Tackle")
hit(161,193,ghost)
T.check(hit(152,33,ghost)>0,"Foresight reveals a Ghost")
local tadpole=Rules.mon(cart,60,14)
tadpole.hp=1
T.check(hit(158,55,tadpole)<0,"Water Absorb heals")
local bug=Rules.mon(cart,10,40)
hit(13,40,bug,first)
T.eq(bug.status,nil,"Shield Dust prevents Poison Sting secondary effect")
local cocoon=Rules.mon(cart,11,14)
cocoon.status="poison"
Rules.residual(cocoon,first)
T.eq(cocoon.status,nil,"Shed Skin can remove poison")
local _,_,contact=hit(158,10,Rules.mon(cart,179,30),first)
T.eq(contact.status,"paralyze","Static can trigger on contact")
local bat=Rules.mon(cart,41,40)
hit(19,44,bat,first)
T.eq(bat.volatile.flinch,nil,"Inner Focus prevents flinching")
local ace=Rules.mon(cart,17,13,nil,{33,355,16})
local grass=Rules.mon(cart,152,13)
ace.hp=1
Rules.attack(ace,bird,ace.moves[2],middle)
T.eq(Rules.multiplier(13,ace),1,"Roost removes Flying this turn")
Rules.residual(ace,middle)
T.eq(Rules.multiplier(13,ace),2,"end of turn restores Flying")
local flee=Battle.new(cart,{starter=19,level=2},16,30)
flee.random=last
flee.ally.volatile.trapped=true
keys(flee,"x z")
T.eq(flee.result,"fled","Run Away overrides trapping in a wild battle")
local storedStarter={starter=152,level=11}
Roster.prepare(cart,storedStarter)
storedStarter.box[1]=table.remove(storedStarter.party,1)
Roster.prepare(cart,storedStarter)
T.eq(#storedStarter.party,0,"boxed starter is not duplicated")
storedStarter.party[1]={species=152,level=4}
storedStarter.box[1].hp=7
Roster.prepare(cart,storedStarter)
T.check(not storedStarter.party[1].isStarter,"a same-species party member is not the starter")
T.eq(storedStarter.hp,7,"boxed starter remains the source of legacy HP")
T.eq(storedStarter.level,11,"boxed starter remains the source of legacy level")

-- Land tables south of Violet: level, then morning, day and night species.
local south={
  [8]={25,{{6,69,69,194},{4,19,19,19},{6,69,69,194},{4,19,19,19},{6,179,179,69},{6,179,179,69},
    {6,187,187,179},{6,187,187,179},{6,19,19,194},{4,41,19,41},{6,19,19,194},{4,41,19,41}}},
  [14]={10,{{6,74,74,74},{6,27,27,27},{6,74,74,74},{6,27,27,27},{5,41,41,41},{5,41,41,41},
    {4,19,19,19},{4,19,19,19},{7,41,41,41},{6,95,95,95},{7,41,41,41},{6,95,95,95}}},
  [17]={25,{{6,187,187,41},{7,19,19,19},{6,187,187,41},{7,19,19,19},{6,21,21,19},{6,21,21,19},
    {6,19,19,19},{6,19,19,19},{8,187,187,41},{4,41,19,41},{8,187,187,41},{4,41,19,41}}},
}
local upper={20,40,50,60,70,80,85,90,94,98,99,100}
for bank,expected in pairs(south) do
  local reader=Wild.table(cart,bank)
  T.eq(Wild.roll(cart,reader,rolls(1,expected[1]+1),12),nil,"bank "..bank.." rate ceiling")
  for period,hour in ipairs({6,12,22}) do
    for slot,row in ipairs(expected[2]) do
      local species,level=Wild.roll(cart,reader,rolls(1,expected[1],upper[slot]),hour)
      T.same({species,level},{row[1+period],row[1]},("bank %d hour %d slot %d"):format(bank,hour,slot))
    end
  end
end

-- Every wild Pokémon there can be beaten, fled from and caught.
for _,species in ipairs({19,21,27,41,69,74,95,179,187,194}) do
  local function start(level)
    local p={starter=158,level=level or 20,inventory={["4"]=1}}
    return Battle.new(cart,p,species,6),p
  end
  local fight=start()
  fight.random=middle
  for _=1,40 do
    if fight.phase=="done" then break end
    keys(fight,"z z")
    for i,m in ipairs(fight.moves) do if m.power>0 and m.key and fight.ally.pp[m.key]>0 then fight.cursor=i end end
    keys(fight,"z")
    advance(fight)
  end
  T.eq(fight.result,"won","win against species "..species)
  fight=start(60)
  keys(fight,"x z")
  advance(fight)
  T.eq(fight.result,"fled","flee from species "..species)
  local caughtBy
  fight,caughtBy=start()
  fight.random=first
  fight:useItem(4)
  advance(fight)
  T.eq(fight.result,"caught","catch species "..species)
  T.eq(caughtBy.party[2].species,species,"caught species joins the party")
end

-- Route 32's Lure Balls. They help only while fishing, so on land they
-- match a Poké Ball, but keep their own picture, burst and record.
do
  local odds={foe={hp=20,maxHp=20,catchRate=120,level=6},turns=0}
  local seen={}
  for value=1,65536,257 do
    odds.random=function() return value end
    local plain,lure=Capture.roll(odds,4),Capture.roll(odds,494)
    seen[plain]=true
    if plain~=lure then T.eq(lure,plain,"Lure Ball odds at roll "..value) end
  end
  T.check(seen[0] and seen[4],"rolls cover both a failure and a catch")
  local Animation=require("src.core.game4.battle.Animation")
  local Particles=require("src.core.game4.battle.Particles")
  local function banks(id,shakes)
    local scene={animated=true,cart=cart,player={},foe=Rules.mon(cart,19,6),ally=Rules.mon(cart,158,20)}
    Animation.throw(scene,id,shakes)
    local used={}
    for _,cloud in ipairs(scene.anim.clouds) do used[cloud.set]=true end
    return used,#scene.anim.clouds
  end
  local used,clouds=banks(494,4)
  T.check(clouds>0 and used[Particles.bank(cart,2045)],"Lure Ball burst")
  T.check(not used[Particles.bank(cart,2030)],"not the Poké Ball's burst")
  T.check(banks(494,1)[Particles.bank(cart,2019)],"Lure Ball breakout")
  local p={starter=158,level=20,inventory={["494"]=2}}
  local fight=Battle.new(cart,p,194,6)
  fight.random=first
  T.eq(Inventory.battlePocket(494),2,"Lure Ball is in the battle Ball pocket")
  T.check(fight:useItem(494),"throw a Lure Ball")
  advance(fight)
  T.eq(fight.result,"caught","catch with a Lure Ball")
  T.eq(p.inventory["494"],1,"one Lure Ball spent")
  T.eq(p.party[2].ball,494,"caught Pokémon keeps its Lure Ball")
end

-- Rosters: species, level, ability. The byte before the level selects the
-- second ability slot; prizes come from the class factor.
for _,row in ipairs({
  {49,128,{{19,6,50},{41,8,39}}}, {27,128,{{29,8,79}}}, {60,256,{{60,8,11},{60,8,6}}},
  {18,160,{{129,5,33},{129,5,33},{129,15,33},{129,5,33}}}, {57,320,{{118,10,33}}},
  {26,144,{{32,9,79}}}, {56,160,{{194,10,11}}}, {383,256,{{16,6,51},{16,6,77},{21,8,51}}},
  {384,352,{{95,11,5}}}, {25,256,{{74,4,5},{74,6,5},{74,8,5}}}, {319,192,{{109,6,26},{109,6,26}}},
  {390,288,{{37,9,18}}}, {23,704,{{79,11,20}}}, {61,352,{{74,11,69},{66,11,99}}},
}) do
  local p={starter=158,level=26,money=0,name="Test",settings={[3]=1}}
  local fight=Battle.trainer(cart,p,row[1])
  local roster={}
  for i,mon in ipairs(fight.trainer.party) do roster[i]={mon.species,mon.level,mon.ability} end
  T.same(roster,row[3],"roster of trainer "..row[1])
  T.eq(fight.trainer.prize,row[2],"prize of trainer "..row[1])
  advance(fight)
  fight.random=middle
  for _=1,120 do
    if fight.phase=="done" then break end
    if fight.options or fight.panel then keys(fight,"x")
    else
      keys(fight,"z z")
      for i,m in ipairs(fight.moves) do if m.power>0 and m.key and fight.ally.pp[m.key]>0 then fight.cursor=i end end
      keys(fight,"z")
    end
    advance(fight)
  end
  T.eq(fight.result,"won","trainer "..row[1].." resolves")
  T.eq(p.money,row[2],"trainer "..row[1].." pays once")
end
T.eq(Rules.mon(cart,95,11).weight,2100,"weight in tenths of a kilogram")
T.check(require("src.core.game4.battle.Trainer").load(cart,{},27).party[1].female,"Nidoran♀ is female")

local rat,onix=Rules.mon(cart,19,30),Rules.mon(cart,95,30)
local light,heavy=hit(66,67,rat),hit(66,67,onix)
T.check(heavy>light,"Low Kick scales with weight")
local victim=Rules.mon(cart,79,30)
local _,bound,binder=hit(95,20,victim)
T.eq(bound,235,"Bind has its own message")
T.eq(victim.volatile.wrapMove,20,"binding move remembered")
local squeezes=0
for _=1,8 do
  local _,id=Rules.residual(victim,middle)
  if id==262 then squeezes=squeezes+1 elseif id==265 then break end
end
T.eq(squeezes,3,"Bind hurts each turn until release")
T.eq(victim.volatile.wrap,nil,"target is released")
T.eq(binder.volatile.wrap,nil,"user is not bound")
local _,wrapped=hit(69,35,Rules.mon(cart,79,30))
T.eq(wrapped,248,"Wrap has its own message")
local slow=Rules.mon(cart,79,30)
local dealt,late=hit(106,389,slow)
T.same({dealt,late},{0,796},"Sucker Punch fails without a pending attack")
slow.volatile.pending=Rules.move(cart,45,slow.pp)
dealt,late=hit(106,389,slow)
T.same({dealt,late},{0,796},"Sucker Punch fails against a status move")
slow.volatile.pending=Rules.move(cart,33,slow.pp)
T.check(hit(106,389,slow)>0,"Sucker Punch hits before an attack")
-- Learned by level 25 by Spearow, Wooper and Pidgey.
for _,row in ipairs({{21,97,"speed",2},{194,133,"specialDefense",2},{16,297,"attack",-2}}) do
  local target=Rules.mon(cart,79,30)
  local _,_,user=hit(row[1],row[2],target)
  local changed=row[4]>0 and user or target
  T.eq(changed.stages[row[3]],row[4],"stat stages after move "..row[2])
end
local double,shown=hit(32,24,Rules.mon(cart,95,40))
T.eq(shown.lines[#shown.lines][2],46,"Double Kick reports its hits")
T.eq(double%2,0,"Double Kick hits twice")
local smog=Rules.mon(cart,19,40)
hit(109,123,smog,function(n) return n==100 and 1 or middle(n) end)
T.eq(smog.status,"poison","Smog can poison")
local gas=Rules.mon(cart,19,40)
hit(109,139,gas,function(n) return n==100 and 1 or middle(n) end)
T.eq(gas.status,"poison","Poison Gas poisons")
local sleepy=Rules.mon(cart,19,20)
local _,drowsy=hit(79,281,sleepy)
T.eq(drowsy,545,"Yawn")
Rules.residual(sleepy,middle)
T.eq(sleepy.status,nil,"awake through the turn it was used")
local _,slept=Rules.residual(sleepy,middle)
T.same({slept,sleepy.status},{47,"sleep"},"asleep at the end of the next turn")
local fox=Rules.mon(cart,37,20)
local burnt,first714=hit(155,52,fox)
T.same({burnt,first714},{0,656},"Flash Fire absorbs Ember")
local _,again=hit(155,52,fox)
T.eq(again,714,"a second hit has no further effect")
local cold=Rules.mon(cart,37,20)
local a1,b1=Rules.mon(cart,95,40),Rules.mon(cart,95,40)
Rules.attack(cold,a1,Rules.move(cart,52,cold.pp),middle)
Rules.attack(fox,b1,Rules.move(cart,52,fox.pp),middle)
T.check(b1.hp<a1.hp,"Flash Fire strengthens its owner's Ember")
local spiky=Rules.mon(cart,29,30)
spiky.ability=38
local _,sting,puncher=hit(19,33,spiky,first)
T.same({sting.lines[1][2],sting.lines[2][2],puncher.status},{774,66,"poison"},"Poison Point on contact")
local calm=Rules.mon(cart,79,20)
calm.ability=20
local _,steady=hit(41,48,calm,first)
T.same({steady.id,calm.volatile.confused},{653},"Own Tempo prevents confusion")
local machop=Rules.mon(cart,66,20)
machop.ability=99
T.check(hit(95,20,machop,function(n) return n==100 and 100 or middle(n) end)>0,"No Guard never misses")
local bomb,damp=Rules.mon(cart,74,30,nil,{120}),Rules.mon(cart,60,30)
damp.ability=6
local _,prevented=Rules.attack(bomb,damp,bomb.moves[1],middle)
T.same({prevented,bomb.hp==bomb.maxHp,damp.hp==damp.maxHp},{628,true,true},"Damp stops Selfdestruct")
Rules.attack(bomb,rat,bomb.moves[1],middle)
T.eq(bomb.hp,0,"Selfdestruct faints its user")
local ball,wall=Rules.mon(cart,183,30,nil,{205}),Rules.mon(cart,19,30)
wall.maxHp,wall.hp=5000,5000
local power={}
for i=1,5 do
  local old=wall.hp
  Rules.attack(ball,wall,ball.moves[1],middle)
  power[i]=old-wall.hp
end
T.check(power[2]>power[1] and power[5]>power[4],"Rollout grows")
T.eq(ball.volatile.rolling,nil,"Rollout stops after five hits")
T.eq(ball.pp["205"],ball.moves[1].maxPP-1,"Rollout spends one PP")

-- Bind blocks a wild escape. Roar ends a wild battle and swaps a trainer's.
local trappedFight=Battle.new(cart,{starter=158,level=30},95,6)
trappedFight.ally.volatile.wrap=3
trappedFight.random=last
keys(trappedFight,"x z")
T.check(trappedFight.result==nil,"cannot flee while bound")
local function roar(fight)
  fight.ally.moves={Rules.move(cart,46,fight.ally.pp)}
  fight.moves=fight.ally.moves
  fight.random=middle
  keys(fight,"z z z")
end
local away=Battle.new(cart,{starter=158,level=30},19,4)
roar(away)
advance(away)
T.eq(away.result,"fled","Roar ends a wild battle")
local pack=Battle.trainer(cart,{starter=158,level=30,settings={[3]=1}},25)
advance(pack)
local before=pack.foe
roar(pack)
advance(pack)
T.check(pack.foe~=before and pack.enemyIndex==1,"Roar drags out a reserve")
T.eq(#pack.trainer.party,3,"nobody leaves the roster")
local foxFight=Battle.trainer(cart,{starter=158,level=30,party={{species=158,level=30},{species=19,level=9}}},390)
advance(foxFight)
foxFight.foe.moves={Rules.move(cart,46,foxFight.foe.pp)}
foxFight.foe.maxHp,foxFight.foe.hp=500,500
foxFight.foe.level=40
foxFight.random=middle
keys(foxFight,"z z z")
advance(foxFight)
T.eq(foxFight.active,2,"an opposing Roar forces out the reserve")
T.eq(foxFight.player.party[1].species,158,"field order is unchanged")
local alone=Battle.trainer(cart,{starter=158,level=30},390)
advance(alone)
alone.foe.moves,alone.foe.level={Rules.move(cart,46,alone.foe.pp)},40
alone.foe.maxHp,alone.foe.hp=500,500
alone.random=middle
keys(alone,"z z z")
advance(alone)
T.same({alone.active,alone.phase},{1,"choose"},"Roar fails without a reserve")
local dusk={foe={hp=10,maxHp=10,catchRate=100},turns=1,tile=8,player={caught={}},random=function(n)
  return n==65536 and 40000 or 1 end}
local dim=Capture.roll(dusk,13)
dusk.tile=2
T.check(dim>=Capture.roll(dusk,4),"Dusk Ball works on cave floor")

-- Held Miracle Seed and Poison Barb: 20% more move power for one type.
do
  local function damage(species,move,item,weather,ability)
    local user=Roster.mon(cart,{species=species,level=30,moves={move},item=item})
    local target=Rules.mon(cart,143,60)
    target.ability=ability or 0
    local full=target.hp
    Rules.attack(user,target,user.moves[1],middle,weather)
    return full-target.hp,user
  end
  local function expected(species,move,scale,rain)
    local user,target=Rules.mon(cart,species,30,nil,{move}),Rules.mon(cart,143,60)
    local m=user.moves[1]
    local special=m.category==1
    local base=math.floor((math.floor(2*30/5)+2)*math.floor(m.power*scale)*(special and user.specialAttack or user.attack)
      /(50*(special and target.specialDefense or target.defense)))
    base=math.floor(math.floor((math.floor(base*(rain or 1))+2)*(84+middle(16))/100))
    if m.type==user.primary or m.type==user.secondary then base=math.floor(base*1.5) end
    return base
  end
  for _,row in ipairs({{69,22,239,"Miracle Seed"},{109,123,245,"Poison Barb"}}) do
    local species,move,item,name=row[1],row[2],row[3],row[4]
    T.eq(damage(species,move),expected(species,move,1),name.." control")
    T.eq(damage(species,move,item),expected(species,move,1.2),name.." adds 20% move power")
    T.check(damage(species,move,item)>damage(species,move),name.." does more damage")
    T.eq(damage(species,33,item),damage(species,33),name.." leaves Tackle alone")
    T.eq(damage(species,move,155),damage(species,move),"an Oran Berry adds nothing to move "..move)
  end
  T.eq(damage(69,22,245),damage(69,22),"Poison Barb leaves Vine Whip alone")
  local p={party={{species=69,level=20,moves={22},item=239,isStarter=true}},starter=69}
  local fight=Battle.new(cart,p,19,2)
  fight.random=middle
  T.same(fight.ally.holds,{id=239,effect=74,amount=20},"the lead's held item reaches the battle")
  keys(fight,"z z z")
  advance(fight)
  T.eq(fight.result,"won","win while holding the seed")
  T.same({p.party[1].item,fight.ally.holds},{239,{id=239,effect=74,amount=20}},"the seed is kept and still active after EXP")

  -- Rain changes Fire, Water, Synthesis and Swift Swim's turn order.
  T.eq(damage(158,55,nil,"rain"),expected(158,55,1,1.5),"rain strengthens Water Gun")
  T.eq(damage(155,52,nil,"rain"),expected(155,52,1,.5),"rain weakens Ember")
  T.eq(damage(69,22,nil,"rain"),damage(69,22),"rain leaves Vine Whip alone")
  T.eq(damage(158,55,nil,"rain",13),damage(158,55),"Cloud Nine suppresses rain")
  local function synthesis(weather)
    local user=Rules.mon(cart,187,40,nil,{235})
    user.hp=1
    Rules.attack(user,Rules.mon(cart,19,5),user.moves[1],middle,weather)
    return user.hp-1,user.maxHp
  end
  local dry,most=synthesis()
  T.same({dry,(synthesis("rain"))},{math.floor(most/2),math.floor(most/4)},"Synthesis heals less in rain")
  local carp=Rules.mon(cart,129,20)
  T.eq(carp.ability,33,"Magikarp has Swift Swim")
  T.same({Rules.turnSpeed(carp,"rain"),Rules.turnSpeed(carp)},{carp.speed*2,carp.speed},"Swift Swim doubles speed in rain")
end

-- The map header decides, once per battle, and nothing is stored.
do
  local World=require("src.core.game4.World")
  local world=World.new(cart)
  local function open(map,trainer)
    local p={map=map,x=448,z=470,starter=158,level=30,name="Test",settings={[3]=1},money=0}
    local seen={}
    local fight=trainer and Battle.trainer(cart,p,trainer) or Battle.new(cart,p,19,4)
    fight.random=middle
    fight:start({player=p,world=world,followerVisible=function() return true end,
      audio=setmetatable({},{__index=function() return noop end})})
    local function run(turns)
      for _=1,6000 do
        fight:update(1/60)
        seen[fight.message or ""]=true
        if (fight.phase=="choose" or fight.phase=="done") and fight.turns>=(turns or 0) then return end
      end
      error("battle stalled in "..tostring(fight.phase))
    end
    run()
    return fight,seen,run,p
  end
  local starts,falls=Rules.message(cart,197,799),Rules.message(cart,197,801)
  local function has(seen,line)
    line=line:gsub("[\r\f]+$",""):gsub("[\r\f]"," ")
    return seen[line]~=nil
  end
  local dealt={}
  for _,trainer in ipairs({false,61}) do
    local kind=trainer and "trainer" or "wild"
    local fight,seen,run,p=open(37,trainer)
    T.check(fight.weather=="rain" and has(seen,starts),kind.." battle on Route 33 starts in rain")
    T.check(not has(seen,falls),"no reminder before the first turn")
    fight.foe.maxHp,fight.foe.hp,fight.foe.specialDefense=900,900,10
    fight.ally.moves={Rules.move(cart,55,fight.ally.pp)}
    fight.moves=fight.ally.moves
    keys(fight,"z z z")
    run(1)
    if not fight.trainer then dealt[fight.player.map]=900-fight.foe.hp end
    T.eq(fight.turns,1,"one turn taken on map "..fight.player.map)
    T.check(has(seen,falls),kind.." turn ends with the rain reminder")
    T.eq(fight.phase,"choose","rain returns to the menu")
    T.check(p.rain==nil and p.weather==nil,"rain is not saved")
  end
  for _,map in ipairs({36,99}) do
    local fight,seen,run=open(map)
    T.check(not fight.weather and not has(seen,starts),"dry battle on map "..map.." after Route 33")
    fight.foe.maxHp,fight.foe.hp,fight.foe.specialDefense=900,900,10
    fight.ally.moves={Rules.move(cart,55,fight.ally.pp)}
    fight.moves=fight.ally.moves
    keys(fight,"z z z")
    run(1)
    if not fight.trainer then dealt[fight.player.map]=900-fight.foe.hp end
    T.eq(fight.turns,1,"one turn taken on map "..fight.player.map)
    T.check(not has(seen,falls),"no rain reminder on map "..map)
  end
  T.eq(dealt[36],dealt[99],"Water Gun is the same on both dry maps")
  T.check(dealt[37]>dealt[36]*1.3,"Water Gun is stronger in a Route 33 battle")
end
love,package.loaded["src.core.game4.Hud"]=oldLove,oldHud

-- Walk Union Cave through Game4's own update loop. Only the dice are fixed.
do
  local Game=require("src.core.Game4")
  local World=require("src.core.game4.World")
  local game=Game.new()
  game.input:init(true)
  game.cart,game.world=cart,World.new(cart)
  game.audio=setmetatable({},{__index=function() return noop end})
  local p=require("src.core.game4.Profile").new(0,"Ethan")
  game.player=p
  for key,value in pairs({starter=158,map=99,badges=1,shoes=true,dex=true,gear=true,eggReturned=true,
    delivered=true,towerCleared=true,party={{species=158,level=20,isStarter=true}}}) do p[key]=value end
  game.scene={lifting=noop,update=noop,height=function() return 16 end,world=game.world}
  game.events={thread=nil,enter=noop,update=noop,step=function() end,begin=noop,sight=noop,spotted=noop}
  Roster.prepare(cart,p)
  -- A straight corridor of cave floor, found in the imported terrain.
  local function corridor()
    for z=1,95 do
      for x=1,24 do
        local open=true
        for i=0,6 do
          if (game.world:tile(99,x+i,z) or 0)%0x8000%256~=8 or not game.world:canStand(99,x+i,z) then open=false break end
        end
        if open then return x,z end
      end
    end
  end
  local x,z=corridor()
  T.check(x,"cave floor to walk on")
  local met
  game.startBattle=function(_,species,level) met={species,level} end
  local function walk(run,dice)
    p.map,p.x,p.z,p.dir,p.run,p.repel=99,x,z,"right",run,0
    game:place()
    met=nil
    game.world.random=dice
    for i=1,6 do
      game:walk("right")
      for _=1,20 do
        if not game.motion then break end
        game:update(1/30)
      end
      if met then return i end
    end
  end
  T.eq(walk(false,first),4,"three quiet steps after entering, then an encounter")
  T.check(met and (met[1]==74 or met[1]==27),"species from Union Cave's table")
  T.eq(met and met[2],6,"level from Union Cave's table")
  T.eq(walk(false,first),4,"every warp restarts the quiet steps")
  -- 30 fails the 20% walking roll, passes the 40% running roll, and as a
  -- map rate it is replaced by the lowest value.
  local function thirty()
    local calls=0
    return function(n)
      calls=calls+1
      return n==100 and calls%2==1 and 30 or 1
    end
  end
  T.eq(walk(false,thirty()),nil,"walking fails a roll of 30")
  T.eq(walk(true,thirty()),4,"running reaches the encounter roll")
  p.party[1].level=20
  p.x,p.z,p.repel=x,z,50
  game:place()
  met,game.world.random=nil,first
  for _=1,6 do
    game:walk("right")
    for _=1,20 do if game.motion then game:update(1/30) end end
  end
  T.eq(met,nil,"Repel holds in the cave")
end

-- Azalea, Slowpoke Well, Azalea Gym, Ilex Forest and Route 34 (#309 & #363).
do
  local Trainer = require("src.core.game4.battle.Trainer")
  local Profile = require("src.core.game4.Profile")
  local Binary = require("src.import.gen5.Binary")
  local SaveSerializer = require("src.core.SaveSerializer")

  -- 1. Wild encounter banks 18 (Slowpoke Well B1F), 20 (Ilex Forest), 21 (Route 34).
  local azaleaBanks={
    [18]={5,{{5,41,41,41},{6,41,41,41},{5,41,41,41},{6,41,41,41},{7,41,41,41},{7,41,41,41},
      {6,79,79,79},{6,79,79,79},{8,41,41,41},{8,79,79,79},{8,41,41,41},{8,79,79,79}}},
    [20]={5,{{5,10,10,43},{6,11,10,43},{5,10,10,43},{6,11,10,43},{6,10,11,41},{6,10,11,41},
      {5,46,11,46},{5,46,11,46},{5,41,41,41},{6,46,46,46},{5,41,41,41},{6,46,46,46}}},
    [21]={25,{{10,96,96,96},{11,19,19,19},{10,96,96,96},{11,19,19,19},{12,96,96,96},{12,96,96,96},
      {10,63,63,63},{10,63,63,63},{13,19,19,19},{10,132,132,132},{13,19,19,19},{10,132,132,132}}},
  }
  for bank,expected in pairs(azaleaBanks) do
    local reader=Wild.table(cart,bank)
    T.eq(Wild.roll(cart,reader,rolls(1,expected[1]+1),12),nil,"bank "..bank.." rate ceiling")
    for period,hour in ipairs({6,12,22}) do
      for slot,row in ipairs(expected[2]) do
        local species,level=Wild.roll(cart,reader,rolls(1,expected[1],upper[slot]),hour)
        T.same({species,level},{row[1+period],row[1]},("bank %d hour %d slot %d"):format(bank,hour,slot))
      end
    end
  end

  -- Win, flee and capture for every newly reachable wild species.
  for _,species in ipairs({79,10,11,43,46,96,63,132}) do
    local function start(level)
      local wp={starter=158,level=level or 25,inventory={["4"]=1}}
      return Battle.new(cart,wp,species,8),wp
    end
    local fight=start()
    fight.random=middle
    for _=1,40 do
      if fight.phase=="done" then break end
      keys(fight,"z z")
      for i,m in ipairs(fight.moves) do if m.power>0 and m.key and fight.ally.pp[m.key]>0 then fight.cursor=i; break end end
      keys(fight,"z")
      advance(fight)
    end
    T.eq(fight.result,"won","win against wild species "..species)
    fight=start(60)
    keys(fight,"x z")
    advance(fight)
    T.eq(fight.result,"fled","flee from wild species "..species)
    local caughtBy
    fight,caughtBy=start()
    fight.random=first
    fight:useItem(4)
    advance(fight)
    T.eq(fight.result,"caught","catch wild species "..species)
    T.eq(caughtBy.party[2].species,species,"caught species "..species.." joins party")
  end

  -- Wild Abra Teleport ends the encounter; wild Ditto Transform copies stats/moves
  -- while catching a transformed Ditto preserves Ditto (132) and Transform (144).
  do
    local abraFight=Battle.new(cart,{starter=158,level=5},63,10)
    abraFight.random=middle
    abraFight.ally.moves={Rules.move(cart,45,abraFight.ally.pp)}
    abraFight.moves=abraFight.ally.moves
    keys(abraFight,"z z z")
    advance(abraFight)
    T.eq(abraFight.result,"fled","wild Abra Teleport ends encounter")

    local dittoPlayer={starter=158,level=18,inventory={["4"]=1}}
    local dittoFight=Battle.new(cart,dittoPlayer,132,10)
    dittoFight.random=first
    dittoFight.ally.moves={Rules.move(cart,45,dittoFight.ally.pp)}
    dittoFight.moves=dittoFight.ally.moves
    keys(dittoFight,"z z z")
    advance(dittoFight)
    T.eq(dittoFight.foe.species,158,"transformed Ditto adopts opponent species")
    T.check(dittoFight.foe.volatile.original and dittoFight.foe.volatile.original.species==132,"original Ditto state saved")
    dittoFight.random=first
    T.check(dittoFight:useItem(4),"catch transformed Ditto")
    advance(dittoFight)
    T.eq(dittoFight.result,"caught","transformed Ditto caught")
    T.eq(dittoPlayer.party[2].species,132,"caught Ditto keeps species 132")
    T.same(dittoPlayer.party[2].moves,{144},"caught Ditto keeps Transform move")
  end

  -- 2. All Azalea -> Route 34 trainers: exact rosters, genders, prizes, BGM and resolution.
  local corridorTrainers={
    -- Slowpoke Well B1F: Team Rocket Grunts & Executive Proton (SEQ_GS_VS_ROCKET = 1120)
    {101,360,1120,1128,{{19,9,62,false},{19,9,62,false}}},
    {12,360,1120,1128,{{19,7,62,false},{41,9,39,false},{41,9,39,false}}},
    {13,440,1120,1128,{{41,9,39,true},{23,11,22,true}}}, -- Team Rocket F: female mons!
    {486,480,1120,1128,{{41,8,39,false},{109,12,26,false}}}, -- Executive Proton
    -- Azalea Gym: Bug Catchers & Gym Leader Bugsy (SEQ_GS_VS_GYMREADER = 1118, WIN3 = 1131)
    {68,192,1117,1128,{{10,12,19,false},{13,12,19,false}}},
    {67,192,1117,1128,{{13,7,19,false},{14,9,61,false},{15,12,68,false}}},
    {69,208,1117,1128,{{46,13,27,false}}}, -- Paras with Effect Spore
    {21,1800,1118,1131,{{123,17,101,true,158},{14,15,61,true,0},{11,15,61,true,0}}}, -- Bugsy!
    -- Azalea Town Rival Silver (all 3 starter branches, SEQ_GS_VS_RIVAL = 1119)
    {1,1152,1119,1128,{{92,14,26,false},{41,16,39,false},{153,18,65,false}}},
    {266,1152,1119,1128,{{92,14,26,false},{41,16,39,false},{156,18,66,false}}},
    {269,1152,1119,1128,{{92,14,26,false},{41,16,39,false},{159,18,67,false}}},
    -- Route 34 on-foot trainers
    {62,128,1117,1128,{{19,7,62,false},{27,10,8,false},{21,8,51,false},{21,8,51,false}}},
    {65,192,1117,1128,{{187,9,34,true},{187,9,34,true},{1,12,65,false}}}, -- Bulbasaur Leech Seed
    {64,192,1117,1128,{{56,10,72,false},{50,12,8,false}}},
    {6,680,1117,1128,{{58,17,22,false}}}, -- Policeman Keith
    {66,224,1117,1128,{{54,14,6,false}}}, -- Camper Todd (Disable)
    {409,832,1117,1128,{{209,13,22,true},{179,13,9,false}}}, -- Pokéfan Brandon
  }
  for _,row in ipairs(corridorTrainers) do
    local id,prize,bgm,winBgm,expected=row[1],row[2],row[3],row[4],row[5]
    local tp={starter=158,level=32,money=0,name="Test",rivalName="Silver",settings={[3]=1}}
    local cuesPlayed={}
    local fight=Battle.trainer(cart,tp,id)
    fight.audio={effect=noop,play=function(_,s) cuesPlayed[#cuesPlayed+1]=s end,fanfare=noop,fanfarePlaying=function() return false end}
    T.eq(fight.trainer.prize,prize,"prize of trainer "..id)
    T.eq(fight.trainer.battleMusic,bgm,"battle BGM of trainer "..id)
    T.eq(fight.trainer.victoryMusic,winBgm,"victory BGM of trainer "..id)
    local roster={}
    for i,mon in ipairs(fight.trainer.party) do
      if expected[i][5]~=nil then
        roster[i]={mon.species,mon.level,mon.ability,mon.female,mon.item or 0}
      else
        roster[i]={mon.species,mon.level,mon.ability,mon.female}
      end
    end
    T.same(roster,expected,"roster of trainer "..id)
    advance(fight)
    fight.random=middle
    for _=1,120 do
      if fight.phase=="done" then break end
      if fight.options or fight.panel then keys(fight,"x")
      else
        keys(fight,"z z")
        for i,m in ipairs(fight.moves) do if m.power>0 and m.key and fight.ally.pp[m.key]>0 then fight.cursor=i; break end end
        keys(fight,"z")
      end
      advance(fight)
    end
    T.eq(fight.result,"won","trainer "..id.." resolves")
    T.eq(tp.money,prize,"trainer "..id.." pays exact prize once")
    T.eq(cuesPlayed[#cuesPlayed],winBgm,"trainer "..id.." plays expected victory music")
  end

  -- Bugsy-specific checks: Technician Quick Attack (40->60), Sitrus Berry heal at <=50%,
  -- U-turn pivot to Kakuna (Scyther stays alive in party to return later), and Super Potion.
  do
    local scyther=Trainer.load(cart,{},21).party[1]
    T.eq(scyther.ability,101,"Bugsy's Scyther has Technician")
    T.eq(scyther.item,158,"Bugsy's Scyther holds Sitrus Berry")
    local noTech=Rules.mon(cart,123,17,nil,{98})
    noTech.ability=68 -- Swarm
    local dummy1,dummy2=Rules.mon(cart,143,40),Rules.mon(cart,143,40)
    Rules.attack(noTech,dummy1,noTech.moves[1],middle)
    Rules.attack(scyther,dummy2,scyther.moves[1],middle)
    T.check((dummy2.maxHp-dummy2.hp)>(dummy1.maxHp-dummy1.hp)*1.3,"Technician boosts Scyther's Quick Attack")

    -- Bugsy Scyther Sitrus Berry & Super Potion & U-turn pivot in live battle.
    local bp={starter=158,level=18,money=0,name="Test",settings={[3]=1}}
    local bf=Battle.trainer(cart,bp,21)
    advance(bf)
    T.same(bf.trainer.items,{26},"Bugsy carries a Super Potion")
    -- Knock Scyther to <=50% HP and verify Sitrus Berry heals 25% maxHp and is consumed.
    bf.foe.hp=math.floor(bf.foe.maxHp/2)+2
    local hpBefore=bf.foe.hp
    bf.ally.moves={Rules.move(cart,33,bf.ally.pp)}
    bf.moves=bf.ally.moves
    bf.foe.moves={Rules.move(cart,43,bf.foe.pp)} -- Leer so it doesn't U-turn yet
    bf.random=middle
    keys(bf,"z z z")
    advance(bf)
    T.eq(bf.foe.item,nil,"Bugsy's Scyther consumed its Sitrus Berry")
    T.check(bf.foe.hp>hpBefore-10,"Sitrus Berry restored HP after hit")

    -- Now force Scyther to use U-turn (369) and verify pivot to Metapod while Scyther survives in reserves.
    local bugsy2=Battle.trainer(cart,{starter=158,level=30,money=0,name="Test",settings={[3]=1}},21)
    advance(bugsy2)
    bugsy2.trainer.items={} -- isolate U-turn return from Super Potion
    local scy=bugsy2.foe
    scy.moves={Rules.move(cart,369,scy.pp)}
    bugsy2.ally.moves={Rules.move(cart,45,bugsy2.ally.pp)}
    bugsy2.moves=bugsy2.ally.moves
    bugsy2.random=middle
    keys(bugsy2,"z z z")
    advance(bugsy2)
    T.eq(bugsy2.foe.species,11,"Bugsy's Scyther U-turned out to Metapod")
    T.check(scy.hp>0,"Scyther remains alive in Bugsy's party")
    T.check(bugsy2.trainer.party[2]==scy or bugsy2.trainer.party[3]==scy,"Scyther is one of those to come")
    -- Knock out Metapod and verify Scyther returns!
    bugsy2.foe.hp=1
    bugsy2.ally.moves={Rules.move(cart,33,bugsy2.ally.pp)}
    bugsy2.moves=bugsy2.ally.moves
    keys(bugsy2,"z z z")
    advance(bugsy2)
    T.eq(bugsy2.foe,scy,"Scyther returns after Metapod faints")

    -- Bugsy uses Super Potion when active mon is <=25% HP.
    local bugsy3=Battle.trainer(cart,{starter=158,level=30,money=0,name="Test",settings={[3]=1}},21)
    advance(bugsy3)
    bugsy3.foe.item=nil
    bugsy3.foe.hp=5
    bugsy3.ally.moves={Rules.move(cart,45,bugsy3.ally.pp)}
    bugsy3.moves=bugsy3.ally.moves
    bugsy3.random=middle
    keys(bugsy3,"z z z")
    advance(bugsy3)
    T.same(bugsy3.trainer.items,{0},"Bugsy spent his Super Potion")
    T.eq(bugsy3.foe.hp,bugsy3.foe.maxHp,"Super Potion healed Scyther")
  end

  -- 3. Mandatory Double Battle: Azalea Gym Twins Amy & Mimi (Trainer 10, double=2).
  do
    T.check(Trainer.isDouble(cart,10),"Twins Amy & Mimi flagged as double battle")
    T.check(not Trainer.isDouble(cart,21),"Bugsy is a single battle")
    local dp={starter=158,money=0,name="Test",party={
      {species=158,level=20,isStarter=true},{species=16,level=18},{species=19,level=15}
    }}
    local df=Battle.trainer(cart,dp,10)
    T.check(df.double,"Twins starts in 2v2 double mode")
    T.eq(df.trainer.prize,320,"Twins double prize is level * 4 * 2 * 4 = 320")
    T.eq(#df.allies,2,"two player Pokémon sent out")
    T.eq(#df.foes,2,"both Spinarak and Ledyba sent out")
    T.same({df.foes[1].species,df.foes[2].species,df.foes[1].female,df.foes[2].female},
      {167,165,true,true},"Twins roster and female genders")
    advance(df)
    -- Render double battle headless (top + lower + target menu) with real NARC graphics!
    local oldLove2,oldHud2=love,package.loaded["src.core.game4.Hud"]
    package.loaded["src.core.game4.Hud"]=nil
    love={image={newImageData=data},graphics={newImage=function(img) return img end,
      draw=function(img) assert(img) end,newQuad=function(...) return {...} end,
      getColor=function() return 1,1,1,1 end,setColor=noop,rectangle=noop,push=noop,pop=noop,scale=noop,
      setBlendMode=noop}}
    df.game={dualScreen=true,screen=noop}
    df:draw()
    -- Slot 1 selects a single-target move -> enters "target" menu, right switches target, confirm queues slot 1 and advances to slot 2!
    keys(df,"z z")
    for i,m in ipairs(df.moves) do if m.power>0 and (m.target or 0)==0 then df.cursor=i; break end end
    keys(df,"z")
    T.eq(df.menu,"target","single-target move in doubles opens target selector")
    df:draw()
    keys(df,"right z")
    T.eq(df.commandSlot,2,"confirming slot 1 advances to slot 2")
    -- Cancel from slot 2 backs up to slot 1!
    keys(df,"z x x")
    T.eq(df.commandSlot,1,"cancel on slot 2 returns to slot 1")
    -- Play Twins to completion!
    df.random=middle
    for _=1,60 do
      if df.phase=="done" then break end
      if df.panel then keys(df,"z")
      elseif df.menu=="target" then
        -- It comes back to the last one, who may be gone.
        if df.cursor%2==0 and df.foes[df.cursor/2].hp<=0 then keys(df,df.cursor==2 and "left" or "right") end
        keys(df,"z")
      elseif df.menu=="moves" then
        for i,m in ipairs(df.moves) do if m.power>0 and m.key and df.ally.pp[m.key]>0 then df.cursor=i; break end end
        keys(df,"z")
      else keys(df,"z") end
      advance(df)
    end
    T.eq(df.result,"won","Twins double battle resolves with victory")
    T.eq(dp.money,320,"Twins pays double prize once")
    -- Test Twins blackout (loss) with weak pair!
    local weakP={starter=152,money=0,party={{species=152,level=2,hp=1,isStarter=true},{species=16,level=2,hp=1}}}
    local loseF=Battle.trainer(cart,weakP,10)
    advance(loseF)
    loseF.allies[1].moves={Rules.move(cart,45,loseF.allies[1].pp)}
    loseF.allies[2].moves={Rules.move(cart,45,loseF.allies[2].pp)}
    loseF.moves=loseF.allies[1].moves
    loseF.random=middle
    for _=1,40 do
      if loseF.phase=="done" then break end
      keys(loseF,"z")
      advance(loseF)
    end
    T.eq(loseF.result,"lost","double battle ends in loss when all party faint")
    T.eq(Roster.first(weakP),nil,"no healthy Pokémon after double blackout")
    -- Test two-trainer tag double battle (Ace Trainers Jenn 417 + Irene 120).
    local tagF=Battle.trainer(cart,{starter=158,level=35,party={{species=158,level=35,isStarter=true},{species=16,level=30}}},417,nil,120)
    T.check(tagF.double,"tag trainer battle starts in 2v2 doubles")
    T.eq(tagF.trainer.prize,1560+1440,"tag battle combines both trainers' prizes")
    T.eq(#tagF.trainer.party,4,"tag battle combines both parties")
    love,package.loaded["src.core.game4.Hud"]=oldLove2,oldHud2
  end

  -- 4. New moves, abilities & held items: Charcoal, SilverPowder, Leech Seed, Disable,
  -- Curse (non-Ghost Slowpoke), Effect Spore, Dry Skin, Limber, Arena Trap, Pursuit.
  do
    local function dmg(sp,mv,item,targetSp,targetAb,opts)
      local u=Roster.mon(cart,{species=sp,level=25,moves={mv},item=item})
      local t=Rules.mon(cart,targetSp or 143,40)
      if targetAb then t.ability=targetAb end
      local before=t.hp
      Rules.attack(u,t,u.moves[1],middle,opts)
      return before-t.hp,u,t
    end
    T.check(dmg(155,52,249)>dmg(155,52,nil),"Charcoal boosts Ember by 20%")
    T.check(dmg(123,369,222)>dmg(123,369,nil),"SilverPowder boosts U-turn by 20%")
    -- Leech Seed drains target and heals opponent; fails on Grass.
    local seedTarget=Rules.mon(cart,143,30)
    local bulb=Rules.mon(cart,1,20,nil,{73})
    bulb.hp=10
    local _,seeded=Rules.attack(bulb,seedTarget,bulb.moves[1],middle)
    T.eq(seeded,290,"Leech Seed seeds non-Grass target")
    local stBefore=seedTarget.hp
    Rules.residual(seedTarget,middle,bulb,false)
    T.check(seedTarget.hp<stBefore and bulb.hp>10,"Leech Seed drains target and heals opponent")
    local _,grassFail=Rules.attack(bulb,Rules.mon(cart,69,20),bulb.moves[1],middle)
    T.eq(grassFail,27,"Leech Seed doesn't affect a Grass type")
    -- Non-Ghost Curse on Slowpoke: Speed -1, Attack +1, Defense +1.
    local sp=Rules.mon(cart,79,15,nil,{174})
    Rules.attack(sp,Rules.mon(cart,19,15),sp.moves[1],middle)
    T.same({sp.stages.speed,sp.stages.attack,sp.stages.defense},{-1,1,1},"non-Ghost Curse adjusts Speed/Attack/Defense")
    -- Disable blocks lastMove.
    local victim=Rules.mon(cart,19,20,nil,{33,45})
    victim.volatile.lastMove="33"
    local psy=Rules.mon(cart,54,20,nil,{50})
    local _,disId=Rules.attack(psy,victim,psy.moves[1],middle)
    T.same({disId,victim.volatile.disabled},{366,"33"},"Disable locks target's last move")
    T.eq(Rules.moveBlocked(victim,victim.moves[1]),609,"disabled move is blocked")
    -- Effect Spore on Paras triggers on contact.
    local paras=Rules.mon(cart,46,20); paras.ability=27
    local attacker=Rules.mon(cart,19,30,nil,{33})
    local _,spId=Rules.attack(attacker,paras,attacker.moves[1],function(n) return n==100 and 5 or n==3 and 3 or middle(n) end)
    T.same({spId,attacker.status},{50,"sleep"},"Effect Spore can inflict sleep on contact")
    -- Dry Skin absorbs Water and takes 1.25x Fire and heals in rain.
    local dryParas=Rules.mon(cart,46,30); dryParas.ability=87; dryParas.hp=20
    local waterDmg=Rules.attack(Rules.mon(cart,158,20,nil,{55}),dryParas,Rules.move(cart,55,{}),middle)
    T.check(waterDmg and dryParas.hp>20,"Dry Skin heals from Water Gun")
    local dryFire=dmg(155,52,nil,46,87)
    local normFire=dmg(155,52,nil,46,27)
    T.check(dryFire>normFire,"Dry Skin increases Fire damage taken")
    -- Limber prevents paralysis on Ditto.
    local ditto=Rules.mon(cart,132,15)
    local _,limberId=Rules.attack(Rules.mon(cart,46,15,nil,{78}),ditto,Rules.move(cart,78,{}),middle)
    T.same({limberId.id,ditto.status},{644,nil},"Limber prevents paralysis")
    -- Arena Trap blocks fleeing/switching for grounded mons, not Flying/Levitate.
    local diglett=Rules.mon(cart,50,15); diglett.ability=71
    T.check(Rules.trappedBy(Rules.mon(cart,158,15),diglett,false),"Arena Trap traps grounded Totodile")
    T.check(not Rules.trappedBy(Rules.mon(cart,16,15),diglett,false),"Arena Trap does not trap Flying Pidgey")
    T.check(not Rules.trappedBy(Rules.mon(cart,92,15),diglett,false),"Arena Trap does not trap Levitate Gastly")
    -- Headbutt (29) can flinch.
    local flinched=Rules.mon(cart,143,40)
    Rules.attack(Rules.mon(cart,158,20,nil,{29}),flinched,Rules.move(cart,29,{}),first)
    T.check(flinched.volatile.flinch,"Headbutt can flinch")
  end

  -- 5. New battle backgrounds & terrains decode cleanly via Maps.lua (Slowpoke Well, Azalea Gym, Ilex Forest, Route 34, Goldenrod).
  do
    local oldLove3,oldHud3=love,package.loaded["src.core.game4.Hud"]
    package.loaded["src.core.game4.Hud"]=nil
    local drawnBgs=0
    love={image={newImageData=data},graphics={newImage=function(img) return img end,
      draw=function(img) assert(img); if img.w==256 and img.h==192 then drawnBgs=drawnBgs+1 end end,
      newQuad=function(...) return {...} end,getColor=function() return 1,1,1,1 end,
      setColor=noop,rectangle=noop,push=noop,pop=noop,scale=noop,setBlendMode=noop}}
    local World=require("src.core.game4.World")
    local world=World.new(cart)
    for _,spec in ipairs({
      {177,42,27,10,5}, -- Slowpoke Well B1F (CAVE_2, TERRAIN_CAVE)
      {180,9,35,8,9},   -- Azalea Gym (BUILDING_3, TERRAIN_BUILDING)
      {117,15,80,3,2},  -- Ilex Forest entrance tile 108 (BATTLE_BG_FOREST -> TERRAIN_GRASS)
      {117,32,10,3,5},  -- Ilex Forest encounter floor tile 8 (BATTLE_BG_FOREST, TERRAIN_CAVE)
      {38,372,445,0,0}, -- Route 34 plain tile (GENERAL, TERRAIN_PLAIN)
      {76,352,370,2,9}, -- Goldenrod City (CITY, TERRAIN_BUILDING)
    }) do
      local bp={map=spec[1],x=spec[2],z=spec[3],starter=158,level=20,settings={1,0,0}}
      local b=Battle.new(cart,bp,41,6)
      b:start({player=bp,world=world,followerVisible=function() return false end,
        audio=setmetatable({},{__index=function() return noop end})})
      T.eq(b.backdrop,spec[4],"backdrop for map "..spec[1])
      T.eq(b.terrain,spec[5],"terrain for map "..spec[1])
      b.transition=nil; b:intro(); b:draw()
    end
    -- Dusk Ball gets cave bonus in Slowpoke Well B1F & Ilex Forest (tile 8 -> terrain 5).
    local duskIlex={foe={hp=10,maxHp=10,catchRate=100},turns=1,terrain=5,tile=8,player={caught={}},
      random=function(n) return n==65536 and 40000 or 1 end}
    T.check(Capture.roll(duskIlex,13)>=Capture.roll(duskIlex,4),"Dusk Ball cave bonus on TERRAIN_CAVE")
    love,package.loaded["src.core.game4.Hud"]=oldLove3,oldHud3
  end

  -- 6. Real-ROM Rocky the Violet Onix obedience (#363), Hive Badge transition, save reload, and doubles.
  do
    local tr=Binary.reader(cart:member("a/1/1/2",0))
    local rockyRecord={
      species=tr.u32(0),level=21,
      ivs={tr.u32(4),tr.u32(8),tr.u32(12),tr.u32(16),tr.u32(20),tr.u32(24)},
      nickname=Rules.message(cart,200,0),ot=Rules.message(cart,200,13),
      otId=tr.u32(32),pid=tr.u32(56),item=tr.u32(60),ability=tr.u32(28),otGender=tr.u32(64),
    }
    T.same({rockyRecord.species,rockyRecord.ot,rockyRecord.otId,rockyRecord.ability},
      {95,"Rudy",48926,5},"Rocky trade data decoded from US ROM")
    local rp=Profile.new(0,"Ethan")
    Profile.prepare(rp)
    Profile.giveBadge(rp,0) -- Zephyr only -> cap Lv20
    rp.party={rockyRecord,{species=158,level=25,isStarter=true}}
    Roster.prepare(cart,rp)
    local rockyMon=Roster.mon(cart,rp.party[1])
    T.eq(rockyMon.ability,5,"Rocky keeps Sturdy ability")
    T.check(not Rules.isPlayerOT(rp,rockyMon),"Rocky is recognized as traded")
    T.check(Rules.isPlayerOT(rp,Roster.mon(cart,rp.party[2])),"starter is recognized as player-owned")

    -- Pre-Hive Badge: Lv21 Rocky disobeys (loaf -> 0 PP spent), then after Hive Badge obeys!
    local rf=Battle.new(cart,rp,19,5)
    local pp0=rp.party[1].pp[tostring(rp.party[1].moves[1])]
    rf.random=function(n) return n==256 and 256 or 1 end
    keys(rf,"z z z")
    T.eq(rp.party[1].pp[tostring(rp.party[1].moves[1])],pp0,"disobeying Rocky spends no PP")
    advance(rf)
    T.eq(rf.phase,"choose","Rocky battle returns cleanly to prompt")

    -- Grant Hive Badge (badge 1), serialize/reload save via JSON, verify Lv21..30 Rocky obeys!
    Profile.giveBadge(rp,1)
    local savedRp=assert(SaveSerializer.decode(SaveSerializer.encode(rp)))
    Profile.prepare(savedRp)
    Roster.prepare(cart,savedRp)
    T.eq(Rules.obedienceLevel(savedRp),30,"reloaded Zephyr+Hive profile obeys up to Lv30")
    local rf2=Battle.new(cart,savedRp,19,5)
    rf2.random=function(n) return n end
    keys(rf2,"z z z")
    advance(rf2)
    T.eq(savedRp.party[1].pp[tostring(savedRp.party[1].moves[1])],pp0-1,"reloaded Lv21 Rocky obeys after Hive Badge")

    -- Double battle disobedience: Lv35 Rocky in Twins battle choosing "other" move resolves a valid living target!
    savedRp.party[1].level=35
    Roster.heal(cart,savedRp)
    local dfRocky=Battle.trainer(cart,savedRp,10)
    advance(dfRocky)
    -- Knock out foe 1 first so only foe 2 is alive; verify disobey "other" never targets fainted foe 1!
    dfRocky.foes[1].hp=0; dfRocky.foes[1].fainted=true
    dfRocky:_syncActive()
    local move1Key=tostring(savedRp.party[1].moves[1])
    local move1PP=savedRp.party[1].pp[move1Key]
    keys(dfRocky,"z z z") -- slot 1: only 1 living foe -> auto-targets foe 2
    keys(dfRocky,"z z z") -- slot 2: only 1 living foe -> auto-targets foe 2
    dfRocky.random=function(n) return n==256 and 256 or 1 end
    advance(dfRocky)
    T.check(dfRocky.phase=="choose" or dfRocky.phase=="done","double battle with traded Rocky never stalls")
    T.check(savedRp.party[1].pp[move1Key]<=move1PP,"double battle never double-consumes PP")

    -- Disobey exemptions & edge cases: Insomnia immune to nap, 0-other-move falls back to loaf, hurt fainting.
    local owl=Rules.mon(cart,163,25,nil,{33,45})
    owl.ot,owl.otId,owl.ability="Rudy",48926,15 -- Insomnia
    local disOwl=Rules.disobey({name="Ethan",trainerId=12345,badgeSet={["0"]=true}},owl,owl.moves[1],
      function(n) return n==256 and 256 or 1 end)
    T.check(disOwl and disOwl.kind~="nap" and owl.status==nil,"Insomnia prevents disobedience nap")
    local oneMove=Rules.mon(cart,95,25,nil,{33})
    oneMove.ot,oneMove.otId="Rudy",48926
    local idx256=0
    local disOne=Rules.disobey({name="Ethan",trainerId=12345,badgeSet={["0"]=true}},oneMove,oneMove.moves[1],
      function(n) if n==256 then idx256=idx256+1; return idx256==1 and 256 or 1 end; return 1 end)
    T.eq(disOne and disOne.kind,"loaf","disobey with no other usable move falls back to loaf")
    -- Hurt self fainting the last traded Pokémon cleanly ends in loss (no stuck prompt).
    local frailP=Profile.new(0,"Ethan"); Profile.prepare(frailP); Profile.giveBadge(frailP,0)
    frailP.party={{species=95,level=25,hp=1,isStarter=true,ot="Rudy",otId=48926}}
    Roster.prepare(cart,frailP)
    local frailB=Battle.new(cart,frailP,19,2)
    local hIdx=0
    frailB.random=function(n)
      if n==256 then hIdx=hIdx+1; return hIdx<=2 and 256 or 6 end -- diff=5 -> r3=5 >= diff (skip nap), r3-diff=0 < diff -> hurt!
      return 1
    end
    keys(frailB,"z z z")
    advance(frailB)
    T.eq(frailB.result,"lost","fainting from disobedience self-hit resolves cleanly to loss")
  end

  -- 7. Player U-turn pivot, Pursuit switch-intercept, and Doubles spread / replacement / Helping Hand.
  do
    -- Player U-turn (TM89, 369) opens forced switch panel without losing a turn; foe hits incoming reserve.
    local up={starter=158,party={{species=123,level=20,moves={369},isStarter=true},{species=19,level=15}}}
    Roster.prepare(cart,up)
    local uf=Battle.new(cart,up,143,30)
    uf.random=middle
    keys(uf,"z z z")
    advance(uf)
    T.check(uf.panel and uf.panel.forced and uf.pivotSlot==1,"player U-turn opens forced pivot switch")
    keys(uf,"right z z") -- selects reserve slot 2 (Rattata)
    advance(uf)
    T.eq(uf.active,2,"player U-turn switched in reserve")
    T.eq(uf.phase,"choose","battle resumes cleanly after U-turn pivot")

    -- Pursuit (228) intercepts a voluntary switch at double power.
    local pp={starter=158,party={{species=158,level=12,isStarter=true},{species=16,level=12}}}
    Roster.prepare(cart,pp)
    local pf=Battle.new(cart,pp,19,15)
    pf.foe.moves={Rules.move(cart,228,pf.foe.pp)}
    pf.random=middle
    local hpBeforeSwitch=pf.ally.hp
    T.check(pf:switch(2,false),"voluntary switch allowed")
    advance(pf)
    T.check(pp.party[1].hp<hpBeforeSwitch,"Pursuit damaged outgoing Pokémon before switch")
    T.eq(pf.active,2,"switch still completes when outgoing Pokémon survives Pursuit")

    -- Doubles spread move (Razor Leaf, target=4) hits both foes and spends only 1 PP,
    -- plus Helping Hand (270) boosts partner's attack damage by 1.5x,
    -- plus forced replacement excludes still-active partner!
    local spP={starter=152,party={
      {species=153,level=18,moves={75},isStarter=true},
      {species=58,level=18,moves={270,33}},
      {species=16,level=18},
    }}
    local spF=Battle.trainer(cart,spP,10)
    advance(spF)
    spF.foes[1].maxHp,spF.foes[1].hp=300,300
    spF.foes[2].maxHp,spF.foes[2].hp=300,300
    local rlPP=spP.party[1].pp["75"]
    spF.random=middle
    -- Slot 1 picks Razor Leaf (both foes at once), Slot 2 picks Helping Hand (only slot 1).
    keys(spF,"z z z") -- slot 1 Razor Leaf
    T.same({spF.menu,spF.commandSlot},{"target",1},"a spread move shows whom it reaches")
    keys(spF,"z")
    T.eq(spF.commandSlot,2,"which is one choice")
    keys(spF,"z z z z") -- slot 2 Helping Hand
    advance(spF)
    T.eq(spP.party[1].pp["75"],rlPP-1,"spread Razor Leaf spends exactly 1 PP across both targets")
    T.check(spF.foes[1].hp<300 and spF.foes[2].hp<300,"spread Razor Leaf hits both opposing slots")
    -- Forced replacement in doubles: faint slot 1 and the reserve in slot 3 takes its place.
    spF.allies[1].hp=0
    spF:_advance()
    advance(spF)
    T.check(spF.panel and spF.panel.forced and spF.panel.cursor==1,"double forced replacement starts at the one that fell")
    keys(spF,"down z z")
    advance(spF)
    T.eq(spF.activeSlots[1],3,"reserve replaces fainted slot 1 while partner remains in slot 2")
    T.eq(spF.activeSlots[2],2,"surviving partner stays in slot 2")

    -- Egg leading in party is skipped by eligibleCount and Twins double battle;
    -- losing one of two able allies continues 1v2 without sending out the Egg;
    -- X Attack chosen by slot 1 boosts slot 1 (not slot 2).
    local eggP={starter=158,inventory={["57"]=2},party={
      {species=175,level=1,egg=true},
      {species=158,level=18,isStarter=true},
      {species=16,level=18},
    }}
    Roster.prepare(cart,eggP)
    T.eq(Roster.eligibleCount(eggP),2,"eligibleCount excludes an Egg")
    local eggF=Battle.trainer(cart,eggP,10)
    advance(eggF)
    T.same(eggF.activeSlots,{2,3},"double battle skips leading Egg and sends slots 2 and 3")
    eggF.random=middle
    T.check(eggF:useItem(57),"slot 1 uses X Attack in doubles")
    advance(eggF) -- it works at once, before slot 2 gets its command
    T.eq(eggF.commandSlot,2,"command advances to slot 2 after slot 1 X Attack")
    keys(eggF,"z z z z") -- slot 2 attacks foe 1
    advance(eggF)
    T.eq(eggF.allies[1].stages.attack or 0,1,"slot 1 X Attack boosts slot 1")
    T.eq(eggF.allies[2].stages.attack or 0,0,"slot 1 X Attack does not boost slot 2")
    eggF.allies[1].hp=0
    eggF:_save()
    eggF:_advance()
    advance(eggF)
    T.check(not eggF.panel and eggF.phase=="choose" and eggF.commandSlot==2,
      "fainting with only an Egg in reserve continues 1v2 cleanly on surviving ally")

    -- Verify Trainer.battleMusic matches sndseq.h for Champion/Red (1124), Kanto Leaders (1127), Kimono Girl (1117).
    T.eq(Trainer.battleMusic(86),1124,"Champion battle music is SEQ_GS_VS_CHAMP (1124)")
    T.eq(Trainer.battleMusic(109),1124,"Red battle music is SEQ_GS_VS_CHAMP (1124)")
    for _,cls in ipairs({98,103,104,105,106,107,108,110}) do
      T.eq(Trainer.battleMusic(cls),1127,"Kanto Leader class "..cls.." uses SEQ_GS_VS_GYMREADER_KANTO (1127)")
    end
    T.eq(Trainer.battleMusic(47),1117,"Kimono Girl uses default trainer battle music (1117)")

    -- Mean Look (212, Silver's Gastly) blocks voluntary Switch as well as Flee.
    local mlP={starter=158,party={{species=158,level=18,isStarter=true},{species=16,level=18}}}
    Roster.prepare(cart,mlP)
    local mlF=Battle.trainer(cart,mlP,1)
    advance(mlF)
    mlF.ally.volatile.trapped=true
    T.eq(mlF:switch(2,false),false,"Mean Look trapped status blocks voluntary Switch")

    -- Wild battles assign Identity (pid, gender, 6 IVs) and catching preserves them.
    local idP={starter=158,level=18,inventory={["4"]=1}}
    local idF=Battle.new(cart,idP,19,4)
    T.check(type(idF.foe.pid)=="number" and idF.foe.pid>=0,"wild foe has pid")
    T.check(idF.foe.gender==0 or idF.foe.gender==1,"wild Rattata has binary gender")
    T.check(type(idF.foe.ivs)=="table" and #idF.foe.ivs==6,"wild foe has 6 IVs")
    idF.random=first
    T.check(idF:useItem(4),"catch wild foe with identity")
    advance(idF)
    T.eq(idF.result,"caught","caught wild foe with identity")
    T.eq(idP.party[2].pid,idF.foe.pid,"caught record preserves wild pid")
    T.eq(idP.party[2].gender,idF.foe.gender,"caught record preserves wild gender")
    T.same(idP.party[2].ivs,idF.foe.ivs,"caught record preserves wild IVs")
  end

  -- 8. Goldenrod -> Ecruteak wild encounters (incl. tile 3 very tall grass), lead/repel,
  --    real backdrops/terrain, and route 35..Burned Tower trainer mechanics.
  do
    local World=require("src.core.game4.World")
    local Maps=require("src.core.game4.Maps")
    local world=World.new(cart)

    -- Verify Wild.step + World:encounter on grass (2), very tall grass (3), cave (8),
    -- and refusal on adjacent road tiles across Route 35, National Park, Route 36,
    -- Route 37, Ecruteak City, Burned Tower 1F and B1F.
    local function stepAt(mapId,x,z,hour,running,party,repel,rng)
      world.random=rng or rolls(1,1,1)
      local g={cart=cart,world=world,wild={steps=4,turns=0,dir="up"},
        player={map=mapId,x=x,z=z,dir="up",repel=repel or 0,
          party=party or {{species=156,level=20,hp=50,isStarter=true}}}}
      local ctx=Wild.step(g,running or false)
      if not ctx then return nil,nil,nil end
      local sp,lv=world:encounter(mapId,x,z,hour or 12,ctx)
      return sp,lv,ctx
    end

    -- Route 35 (map 39, land bank 22): grass (370,266) vs adjacent road (369,266)
    T.eq(Maps[39].land,22,"Route 35 uses land bank 22")
    local sp35,lv35,c35=stepAt(39,370,266,12,false,nil,0,rolls(20,25,1))
    T.same({sp35,lv35},{32,12},"Route 35 grass spawns NidoranM Lv12 from bank 22")
    T.check(c35 and not c35.veryTall,"Route 35 tile 2 is regular tall grass")
    T.eq(stepAt(39,369,266,12),nil,"Route 35 adjacent road (tile 0) has no encounters")

    -- National Park (map 96, land bank 23): tile 2 grass (31,42), tile 3 very tall grass (31,31), adjacent road (30,31)
    T.eq(Maps[96].land,23,"National Park uses land bank 23")
    T.eq(world:tile(96,31,31)%256,3,"National Park (31,31) is very tall grass (tile 3)")
    local spP2,lvP2=stepAt(96,31,42,12,false,nil,0,rolls(20,25,1))
    T.same({spP2,lvP2},{10,10},"National Park tile 2 day spawns Caterpie Lv10")
    local spP3,lvP3,cP3=stepAt(96,31,31,12,false,nil,0,rolls(60,25,1))
    T.same({spP3,lvP3},{10,10},"National Park tile 3 very tall grass triggers at 60% walking roll")
    T.check(cP3 and cP3.veryTall,"Wild.step sets veryTall on National Park tile 3")
    T.eq(stepAt(96,31,31,12,false,nil,0,rolls(61)),nil,"National Park tile 3 walking stops above 60%")
    local spP3r,lvP3r=stepAt(96,31,31,21,true,nil,0,rolls(80,25,1))
    T.same({spP3r,lvP3r},{163,10},"National Park tile 3 night running triggers at 80% -> Hoothoot Lv10")
    T.eq(stepAt(96,30,31,12),nil,"National Park adjacent road has no encounters")

    -- Route 36 (map 40, land bank 25): tile 2 (355,240), tile 3 very tall grass (357,224), adjacent road (358,224)
    T.eq(Maps[40].land,25,"Route 36 uses land bank 25")
    T.eq(world:tile(40,357,224)%256,3,"Route 36 (357,224) is very tall grass (tile 3)")
    local sp36,lv36,c36=stepAt(40,357,224,12,false,nil,0,rolls(60,25,85))
    T.same({sp36,lv36},{58,13},"Route 36 very tall grass rolls Growlithe Lv13 from bank 25")
    T.check(c36 and c36.veryTall,"Wild.step sets veryTall on Route 36 tile 3")
    T.eq(stepAt(40,358,224,12),nil,"Route 36 adjacent road has no encounters")

    -- Route 37 (map 41, land bank 26): grass (389,196) vs road (388,196)
    T.eq(Maps[41].land,26,"Route 37 uses land bank 26")
    local sp37,lv37=stepAt(41,389,196,12,false,nil,0,rolls(20,25,21))
    T.same({sp37,lv37},{234,15},"Route 37 grass spawns Stantler Lv15 from bank 26")
    T.eq(stepAt(41,388,196,12),nil,"Route 37 adjacent road has no encounters")

    -- Ecruteak City (map 78, land bank 27 has landRate=0): no land encounters on road
    T.eq(Maps[78].land,27,"Ecruteak City uses bank 27 (landRate=0)")
    T.eq(stepAt(78,370,142,12),nil,"Ecruteak City road has no land encounters")

    -- Burned Tower 1F (map 7, bank 28) and B1F (map 217, bank 29): cave floor (8) vs adjacent non-encounter tiles
    T.eq(Maps[7].land,28,"Burned Tower 1F uses land bank 28")
    local spB1,lvB1=stepAt(7,5,6,12,false,nil,0,rolls(20,10,1))
    T.same({spB1,lvB1},{19,13},"Burned Tower 1F cave floor spawns Rattata Lv13")
    T.eq(stepAt(7,15,26,12),nil,"Burned Tower 1F exit tile (101) has no encounters")
    T.eq(stepAt(7,14,15,12),nil,"Burned Tower 1F plain floor (0) has no encounters")
    T.eq(Maps[217].land,29,"Burned Tower B1F uses land bank 29")
    local spB2,lvB2=stepAt(217,9,6,12,false,nil,0,rolls(20,10,21))
    T.same({spB2,lvB2},{109,14},"Burned Tower B1F cave floor spawns Koffing Lv14")
    T.eq(stepAt(217,23,15,12),nil,"Burned Tower B1F stairs tile (61) has no encounters")

    -- Lead effects & Repel on real very tall grass (National Park) and Burned Tower 1F
    -- Illuminate/No Guard (Machop ab 99) doubles National Park base rate 25 -> 50
    local ngParty={{species=66,level=15,hp=40,ability=99,isStarter=true}}
    T.eq(stepAt(96,31,31,12,false,ngParty,0,rolls(60,50,1)),10,"No Guard doubles National Park tile 3 rate (25->50)")
    -- Cleanse Tag (224) cuts rate 25 -> floor(25*2/3)=16
    local ctParty={{species=156,level=15,hp=40,item=224,isStarter=true}}
    T.eq(stepAt(96,31,31,12,false,ctParty,0,rolls(60,17)),nil,"Cleanse Tag lowers National Park tile 3 rate (25->16)")
    -- Slot-2 Keen Eye (Hoothoot #163, odd pid -> ab 51) scares off weak Lv10 Caterpie when lead is Lv20
    local keParty={{species=163,level=20,hp=50,pid=1,isStarter=true}}
    T.eq(stepAt(96,31,31,12,false,keParty,0,rolls(60,25,1,1)),nil,"Slot-2 Keen Eye suppresses Lv10 on National Park tile 3")
    -- Repel on Route 35 blocks Lv12 Nidoran when lead is Lv13, allows Lv14 Drowzee (slot 5, roll 61)
    local repParty={{species=156,level=13,hp=40,isStarter=true}}
    T.eq(stepAt(39,370,266,12,false,repParty,10,rolls(20,25,1)),nil,"Repel blocks Lv12 on Route 35 with Lv13 lead")
    local spR,lvR=stepAt(39,370,266,12,false,repParty,10,rolls(20,25,61))
    T.same({spR,lvR},{96,14},"Repel allows Lv14 Drowzee on Route 35 with Lv13 lead")
    -- Repel on Burned Tower 1F blocks Lv13 Rattata with Lv14 lead, allows Lv14 Koffing
    local rep14={{species=156,level=14,hp=40,isStarter=true}}
    T.eq(stepAt(7,5,6,12,false,rep14,10,rolls(20,10,1)),nil,"Repel blocks Lv13 Rattata in Burned Tower 1F")
    T.eq(stepAt(7,5,6,12,false,rep14,10,rolls(20,10,21)),109,"Repel allows Lv14 Koffing in Burned Tower 1F")

    -- Real backdrops & terrain render cleanly on all new Goldenrod -> Ecruteak areas
    for _,case in ipairs({
      {39,370,266,0,2,"Route 35 grass"},
      {96,31,31,0,2,"National Park very tall grass"},
      {40,357,224,0,2,"Route 36 very tall grass"},
      {41,389,196,0,2,"Route 37 grass"},
      {78,370,142,2,9,"Ecruteak City"},
      {7,5,6,8,5,"Burned Tower 1F cave"},
      {217,9,6,8,5,"Burned Tower B1F cave"},
      {86,6,6,6,9,"Ecruteak Dance Theater"},
    }) do
      local mid,x,z,wantBg,wantTer,label=unpack(case)
      local bp={starter=156,level=20,map=mid,x=x,z=z,party={{species=156,level=20,isStarter=true}}}
      Roster.prepare(cart,bp)
      local bf=Battle.new(cart,bp,19,14)
      bf:start({cart=cart,world=world,player=bp,audio={play=noop,effect=noop},hud=nil,followerVisible=function() return false end})
      bf:draw()
      T.eq(bf.backdrop,wantBg,label.." backdrop")
      T.eq(bf.terrain,wantTer,label.." terrain")
    end

    -- All new route trainers (Route 35, National Park, Route 36, Route 37, Burned Tower, Dance Theater)
    -- load cleanly, and Route 37 Twins (81) start 2v2 doubles.
    for _,trId in ipairs({80,77,75,76,74,7,78,72,388,182,184,181,178,395,24,81,386,679,680,281,282,263,267,270,601}) do
      local tr=Trainer.load(cart,{name="ETHAN"},trId)
      T.check(tr and #tr.party>0 and tr.prize>0,"new route trainer TR["..trId.."] loads cleanly")
    end
    local twP={starter=156,party={{species=156,level=20,isStarter=true},{species=159,level=20}}}
    Roster.prepare(cart,twP)
    local twB=Battle.trainer(cart,twP,81)
    T.check(twB.double and #twB.foes==2,"Route 37 Twins Tori & Til (TR 81) start 2v2 doubles")

    -- Route trainer battle effects: SonicBoom (20 HP, Ghost immune), Dragon Rage (40 HP),
    -- Charge (+1 Sp.Def + 2x Electric), Kinesis (-1 acc), Spark/Thunderbolt paralyze,
    -- Bone Club flinch, Thick Fat (0.5x Fire), Flame Body (30% burn), Teleport fails in trainer battle.
    local vol=Rules.mon(cart,100,14,nil,{49,268,209,85})
    local ratt=Rules.mon(cart,19,20); ratt.maxHp,ratt.hp=80,80
    local gast=Rules.mon(cart,92,20); gast.maxHp,gast.hp=60,60
    Rules.attack(vol,ratt,vol.moves[1],first) -- SonicBoom
    T.eq(ratt.hp,60,"SonicBoom deals fixed 20 HP damage")
    local _,sbGhost=Rules.attack(vol,gast,vol.moves[1],first)
    T.eq(gast.hp,60,"SonicBoom respects Ghost immunity")
    T.eq(sbGhost,27,"SonicBoom on Ghost returns immune message 27")

    local char=Rules.mon(cart,5,18,nil,{82})
    Rules.attack(char,ratt,char.moves[1],first) -- Dragon Rage
    T.eq(ratt.hp,20,"Dragon Rage deals fixed 40 HP damage")

    local _,chId=Rules.attack(vol,ratt,vol.moves[2],first) -- Charge
    T.same({chId.id,chId.lines[2][2]},{487,750},"Charge says 487, then that Sp. Def rose")
    T.eq(vol.stages.specialDefense,1,"Charge raises Sp.Def by +1")
    T.eq(vol.volatile.charged,2,"Charge sets charged timer")
    Rules.residual(vol,first,ratt)
    T.eq(vol.volatile.charged,1,"Charge stays active for the next turn")
    local t1,t2=Rules.mon(cart,19,20),Rules.mon(cart,19,20)
    t1.maxHp,t1.hp,t2.maxHp,t2.hp=200,200,200,200
    local uncharged=Rules.mon(cart,100,14,nil,{209})
    Rules.attack(uncharged,t1,uncharged.moves[1],function(n) return n==16 and 16 or 100 end)
    Rules.attack(vol,t2,vol.moves[3],function(n) return n==16 and 16 or 100 end)
    T.check((200-t2.hp)>(200-t1.hp)*1.7,"Charge doubles next Electric move damage")
    Rules.residual(vol,first,ratt)
    T.eq(vol.volatile.charged,nil,"Charge expires after next turn")

    local paraTarget=Rules.mon(cart,19,20); paraTarget.maxHp,paraTarget.hp=200,200
    Rules.attack(vol,paraTarget,vol.moves[3],function(n) return n==100 and 1 or 2 end) -- Spark 30%
    T.eq(paraTarget.status,"paralyze","Spark inflicts paralysis")
    local paraTarget2=Rules.mon(cart,19,20); paraTarget2.maxHp,paraTarget2.hp=200,200
    Rules.attack(vol,paraTarget2,vol.moves[4],function(n) return n==100 and 1 or 2 end) -- Thunderbolt 10%
    T.eq(paraTarget2.status,"paralyze","Thunderbolt inflicts paralysis")

    local kad=Rules.mon(cart,64,16,nil,{134,100})
    local _,kinId=Rules.attack(kad,ratt,kad.moves[1],first) -- Kinesis
    T.eq(ratt.stages.accuracy,-1,"Kinesis lowers accuracy by 1")
    T.eq(kinId,762,"Kinesis returns stat-drop message 762")
    local _,tpId=Rules.attack(kad,ratt,kad.moves[2],first,{trainer=true}) -- Teleport in trainer battle
    T.eq(tpId,796,"Teleport fails in trainer battles (Psychic Mark)")

    local cub=Rules.mon(cart,104,17,nil,{125})
    local flTarget=Rules.mon(cart,19,20); flTarget.maxHp,flTarget.hp=200,200
    Rules.attack(cub,flTarget,cub.moves[1],function(n) return n==100 and 1 or 2 end) -- Bone Club 10%
    T.eq(flTarget.volatile.flinch,true,"Bone Club triggers flinch")

    local marill=Rules.mon(cart,183,15); marill.ability,marill.maxHp,marill.hp=47,200,200
    local plainWater=Rules.mon(cart,183,15); plainWater.ability,plainWater.maxHp,plainWater.hp=0,200,200
    local magmar=Rules.mon(cart,126,16,nil,{52}); magmar.ability,magmar.maxHp,magmar.hp=49,200,200
    Rules.attack(magmar,marill,magmar.moves[1],function(n) return n==16 and 16 or 100 end)
    Rules.attack(magmar,plainWater,magmar.moves[1],function(n) return n==16 and 16 or 100 end)
    T.check((200-marill.hp)<(200-plainWater.hp)*0.6,"Thick Fat halves Fire damage on Marill")
    local contactAttacker=Rules.mon(cart,19,20,nil,{33}); contactAttacker.maxHp,contactAttacker.hp=100,100
    local _,fbId=Rules.attack(contactAttacker,magmar,contactAttacker.moves[1],function(n) return n==100 and 1 or 2 end)
    T.eq(contactAttacker.status,"burn","Flame Body burns contact attacker on Magmar")
    T.eq(fbId,88,"Flame Body returns message 88")
  end

  -- 10. Surf encounters on open maps (Route 32 sea, Violet City pond), dry/shore controls, Repel,
  --     water battle backdrop/terrain (wild & trainer), and SEQ 1014 Surf audio from current cache.
  do
    local World=require("src.core.game4.World")
    local world=World.new(cart)
    local function seq(v) local i=0 return function() i=i+1 return v[i] or 1 end end

    -- Real Route 32 (36) sea at (468,356) (kind 21) and dry shore at (467,356).
    local sp= {map=36,x=468,z=356,dir="right",travel="surf",repel=0,starter=156,
      party={{species=156,level=25,hp=70,isStarter=true}}}
    Roster.prepare(cart,sp)
    local sg={cart=cart,world=world,player=sp,wild={steps=4,turns=0,dir="right"}}
    local ctx=Wild.step(sg,false)
    T.check(ctx and ctx.surf,"Route 32 sea (468,356) produces surf context")
    world.random=seq({1,1,1,1})
    local s1,l1=world:encounter(36,468,356,12,ctx)
    T.same({s1,l1},{72,10},"Route 32 sea yields Tentacool Lv 10")
    world.random=seq({1,1,61,1})
    local s2,l2=world:encounter(36,468,356,12,ctx)
    T.same({s2,l2},{195,15},"Route 32 sea slot 2 yields Quagsire Lv 15")
    world.random=seq({1,1,100,1})
    local s3,l3=world:encounter(36,468,356,12,ctx)
    T.same({s3,l3},{73,36},"Route 32 sea slot 5 yields Tentacruel Lv 36")

    -- Real Violet City (73) pond at (482,232) (kind 16) and dry island/shore at (483,232).
    -- Nobody walked there, so the edge of the map doesn't count.
    sp.map,sp.x,sp.z,sg.wild.map=73,482,232,nil
    local vctx=Wild.step(sg,false)
    T.check(vctx and vctx.surf,"Violet City pond (482,232) produces surf context")
    world.random=seq({1,1,1,1})
    local vs,vl=world:encounter(73,482,232,12,vctx)
    T.same({vs,vl},{60,15},"Violet City pond yields Poliwag Lv 15")

    -- Dry controls: plain shore (467,360, kind 0) and Violet shore (483,232, kind 0) return nil both on foot
    -- and with surf context; grassy shore (467,356, kind 2) returns nil in Wild.step while surfing; water
    -- without surf returns nil.
    world.random=seq({1,1,1,1})
    T.eq(world:encounter(36,467,360,12,ctx),nil,"Route 32 dry shore (467,360) never rolls water encounter")
    T.eq(world:encounter(73,483,232,12,vctx),nil,"Violet City dry shore (483,232) never rolls water encounter")
    T.eq(world:encounter(36,468,356,12,{running=true}),nil,"water tile without context.surf returns nil")
    sp.map,sp.x,sp.z,sp.travel=36,467,356,"surf"
    T.eq(Wild.step(sg,false),nil,"Wild.step returns nil on Route 32 grassy shore (467,356) while surfing")
    sp.map,sp.x,sp.z,sp.travel=36,467,360,nil
    T.eq(Wild.step(sg,false),nil,"Wild.step returns nil on Route 32 plain dry shore (467,360)")

    -- Repel on real Route 32 sea: Lv 25 lead repels Lv 10 Tentacool; Lv 10 lead allows it.
    sp.map,sp.x,sp.z,sp.travel,sp.repel,sg.wild.steps=36,468,356,"surf",100,4
    local rctx=Wild.step(sg,false)
    T.eq(rctx and rctx.repel,25,"Surf Wild.step carries Repel threshold")
    world.random=seq({1,1,1,1})
    T.eq(world:encounter(36,468,356,12,rctx),nil,"Repel Lv 25 suppresses Lv 10 Tentacool on Route 32 sea")
    sp.party[1].level=10
    local rctx10=Wild.step(sg,false)
    world.random=seq({1,1,1,1})
    T.same({world:encounter(36,468,356,12,rctx10)},{72,10},"Repel Lv 10 allows Lv 10 Tentacool on Route 32 sea")

    -- Water battle backdrop (1 ocean) and terrain (7 water) for wild & trainer battles while surfing,
    -- reverting to land backdrop when dismounted on shore.
    local oldLove4,oldHud4=love,package.loaded["src.core.game4.Hud"]
    package.loaded["src.core.game4.Hud"]=nil
    love={image={newImageData=data},graphics={newImage=function(img) return img end,draw=noop,
      newQuad=function(...) return {...} end,getColor=function() return 1,1,1,1 end,
      setColor=noop,rectangle=noop,push=noop,pop=noop,scale=noop,setBlendMode=noop}}
    for _,spot in ipairs({{36,468,356,"Route 32 sea"},{73,482,232,"Violet pond"}}) do
      local wp={map=spot[1],x=spot[2],z=spot[3],travel="surf",starter=156,settings={1,0,0},
        party={{species=156,level=20,isStarter=true}}}
      Roster.prepare(cart,wp)
      local wb=Battle.new(cart,wp,72,15)
      T.same({wb.backdrop,wb.terrain},{1,7},spot[4].." wild Battle.new uses ocean backdrop & water terrain")
      wb:start({cart=cart,world=world,player=wp,audio={play=noop,effect=noop},followerVisible=function() return false end})
      T.same({wb.backdrop,wb.terrain},{1,7},spot[4].." wild Battle:start keeps ocean backdrop & water terrain")
      wb.transition=nil; wb:intro(); wb:draw()
      local tb=Battle.trainer(cart,wp,4)
      T.same({tb.backdrop,tb.terrain},{1,7},spot[4].." trainer battle while surfing uses ocean backdrop & water terrain")
      tb:start({cart=cart,world=world,player=wp,audio={play=noop,effect=noop},followerVisible=function() return false end})
      T.same({tb.backdrop,tb.terrain},{1,7},spot[4].." trainer Battle:start keeps ocean backdrop & water terrain")
    end
    local dryP={map=36,x=467,z=360,starter=156,settings={1,0,0},party={{species=156,level=20,isStarter=true}}}
    Roster.prepare(cart,dryP)
    local db=Battle.new(cart,dryP,19,10)
    db:start({cart=cart,world=world,player=dryP,audio={play=noop,effect=noop},followerVisible=function() return false end})
    T.same({db.backdrop,db.terrain},{0,0},"dismounted Route 32 plain shore (467,360) uses land backdrop 0 & terrain 0")
    local grassP={map=36,x=467,z=356,starter=156,settings={1,0,0},party={{species=156,level=20,isStarter=true}}}
    Roster.prepare(cart,grassP)
    local gb=Battle.new(cart,grassP,19,10)
    gb:start({cart=cart,world=world,player=grassP,audio={play=noop,effect=noop},followerVisible=function() return false end})
    T.same({gb.backdrop,gb.terrain},{0,2},"dismounted Route 32 grassy shore (467,356) uses land backdrop 0 & grass terrain 2")
    love,package.loaded["src.core.game4.Hud"]=oldLove4,oldHud4

    -- SEQ 1014 (SEQ_GS_NAMINORI / Surf music) renders non-silent audio from current cache.
    local Archive=require("src.core.game4.audio.Archive")
    local Sequence=require("src.core.game4.audio.Sequence")
    local arch=Archive.new(cart:readSound())
    local seq1014,l,r,peak=Sequence.new(arch,1014),{},{},0
    for _=1,4 do
      for i=1,4096 do l[i],r[i]=0,0 end
      seq1014:render(l,r,4096)
      for i=1,4096 do peak=math.max(peak,math.abs(l[i]),math.abs(r[i])) end
    end
    T.check(peak>0.05,"SEQ 1014 (Surf music) decodes and renders non-silent audio")
  end
end
T.finish()
