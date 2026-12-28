-- What battles did differently from the cartridge until all of them were
-- compared: rules that only come up now and then.
-- HEARTGOLD_ROM=/path/to/your.nds luajit tests/gen4/battle_gaps_test.lua
package.path="./?.lua;./?/init.lua;"..package.path
local T=require("tests.harness").suite("HeartGold battle gaps")
local rom=os.getenv("HEARTGOLD_ROM")
if not rom or rom=="" then T.finish() return end
local file=assert(io.open(rom,"rb"))
local cart=require("src.import.gen4.Cart").open(file:read("*a"))
file:close()
local Abilities=require("src.core.game4.battle.Abilities")
local Battle=require("src.core.game4.battle.Battle")
local Damage=require("src.core.game4.battle.Damage")
local Holding=require("src.core.game4.battle.Holding")
local Roster=require("src.core.game4.battle.Roster")
local Rules=require("src.core.game4.battle.Rules")
local eq,check=T.eq,T.check
local SPLASH=150

local function squeeze(text) return (tostring(text):gsub("%s+"," "):gsub("^ ",""):gsub(" $","")) end
local function record(species,moves) return {species=species,level=50,moves=moves or {SPLASH},pid=7,ability=0,
  ivs={20,20,20,20,20,20},ot="Ethan",otId=12345} end
local function player(party)
  local p={name="Ethan",trainerId=12345,sprite=0,map=402,money=1000,party=party,box={},seen={},caught={},
    flags={},vars={},settings={1,1,1},inventory={},badges=8,badgeSet={}}
  for i=0,7 do p.badgeSet[tostring(i)]=true end
  Roster.prepare(cart,p)
  return p
end
local function teach(mon,...)
  mon.moves,mon.pp={},{}
  for i,id in ipairs({...}) do mon.moves[i]=Rules.move(cart,id,mon.pp) end
end
local function plain(b)
  for _,mon in ipairs(b:mons()) do mon.ability=0 Holding.give(cart,b,mon,nil) end
  b.random=function(n) return n>1 and 2 or 1 end
  return b
end
-- Against a wild Snorlax that only splashes about.
local function wild(...)
  local b=plain(Battle.new(cart,player({record(19,{...}),record(16)}),143,50,function() end))
  teach(b.foe,SPLASH)
  b.foe.defense,b.foe.specialDefense=60,60
  return b
end
-- Two against two of Ariana's and a Grunt's.
local function double(...)
  local b=Battle.trainer(cart,player({record(19,{...}),record(25),record(16)}),479,function() end,499)
  for _=1,60 do
    if b.phase=="choose" then break end
    b.anim,b.printer=nil,nil
    b:_advance()
  end
  plain(b)
  for _,foe in ipairs(b.foes) do teach(foe,SPLASH) end
  return b
end
local function shown(b)
  local lines={}
  for _=1,200 do
    if b.phase=="choose" and not b.resume then break end
    if b.message and b.message~="" then lines[#lines+1]=squeeze(b.message) end
    if b.phase=="result" then break end
    b.anim,b.printer=nil,nil
    b:_advance()
  end
  return lines
end
local function turn(b,index) b:_act(b.ally.moves[index or 1]) return shown(b) end
local function text(b,id,...) return squeeze(b:_text(id,{...})) end
local function has(lines,line)
  for i,said in ipairs(lines) do if said:find(line,1,true) then return i end end
  return false
end
local function says(lines,line,name) check(has(lines,line),name.." (wanted '"..line.."' in '"..table.concat(lines," / ").."')") end
local function silent(lines,line,name) check(not has(lines,line),name) end

-- ------- Soundproof

local PERISH,BELL,GROWL=195,215,45
do
  local b=wild(PERISH)
  b.foe.ability=Abilities.SOUNDPROOF
  says(turn(b),text(b,822),"a Soundproof opponent doesn't stop Perish Song")
  check(b.ally.volatile.perish and not b.foe.volatile.perish,"it only spares itself")
  b=wild(PERISH)
  b.ally.ability=Abilities.SOUNDPROOF
  turn(b)
  check(b.foe.volatile.perish and not b.ally.volatile.perish,"so does the singer")
  b=wild(BELL)
  b.foe.ability,b.ally.status=Abilities.SOUNDPROOF,"burn"
  says(turn(b),text(b,821),"or Heal Bell")
  eq(b.ally.status,nil)
  b=wild(GROWL)
  b.foe.ability=Abilities.SOUNDPROOF
  turn(b)
  eq(b.foe.stages.attack or 0,0,"Growl is still kept off")
end

-- ------- Volt Absorb and Motor Drive

local CHARGE,MAGNET_RISE,THUNDER_WAVE=268,393,86
for _,ability in ipairs({Abilities.VOLT_ABSORB,Abilities.MOTOR_DRIVE}) do
  local b=wild(CHARGE,MAGNET_RISE,THUNDER_WAVE)
  b.foe.ability=ability
  b.foe.hp=100
  turn(b)
  eq(b.foe.hp,100,"the opponent gets nothing out of Charge")
  eq(b.foe.stages.speed or 0,0)
  eq(b.ally.stages.specialDefense,1,"which does its work")
  turn(b,2)
  check(b.ally.volatile.risen,"and neither does Magnet Rise")
  turn(b,3)
  check(b.foe.hp>100 or b.foe.stages.speed==1,"but Thunder Wave")
  eq(b.foe.status,nil)
end

-- ------- hurting oneself in confusion

local SASH,BAND=275,230
local function confused(item,hp,roll)
  local b=wild(SPLASH)
  Holding.give(cart,b,b.ally,item)
  b.ally.maxHp=hp or 5
  b.ally.hp,b.ally.volatile.confused=b.ally.maxHp,3
  b.random=function(n) return n==100 and (roll or 1) or n==2 and 1 or n end
  return b,turn(b)
end
do
  local b,lines=confused(SASH)
  eq(b.ally.hp,1,"a Focus Sash leaves 1 HP")
  local line=text(b,912,b.ally.name,Holding.name(cart,SASH))
  says(lines,line,"and says so")
  eq(has(lines,line),has(lines,text(b,797))+1,"right after the message about the confusion")
  eq(Holding.of(b,b.ally),nil,"it is used up")
  b=confused(BAND)
  eq(b.ally.hp,1,"a Focus Band by chance")
  eq(Holding.of(b,b.ally),BAND,"and stays")
  b=confused(BAND,5,100)
  eq(b.ally.hp,0,"or not")
  b,lines=confused(SASH,300)
  check(b.ally.hp>1 and Holding.of(b,b.ally)==SASH,"nothing happens to a Focus Sash that isn't needed")
  silent(lines,Holding.name(cart,SASH),"nor is it said")
  b=wild(SPLASH)
  Holding.give(cart,b,b.ally,SASH)
  b.ally.maxHp,b.ally.hp,b.ally.volatile.confused=6,5,3
  b.random=function(n) return n==2 and 1 or n end
  turn(b)
  eq(b.ally.hp,0,"it takes full HP")
end

-- ------- a Substitute

local DREAM_EATER,PAY_DAY=138,6
do
  local b=wild(DREAM_EATER,PAY_DAY)
  b.foe.status,b.foe.sleep,b.foe.volatile.substitute="sleep",5,80
  b.ally.hp=10
  local lines=turn(b)
  says(lines,text(b,60+1,b.foe.name),"Dream Eater does nothing to a Substitute")
  eq(b.ally.hp,10)
  eq(b.foe.volatile.substitute,80)
  lines=turn(b,2)
  check(b.foe.volatile.substitute==nil or b.foe.volatile.substitute<80,"Pay Day hits it")
  silent(lines,text(b,818),"without any coins")
  eq(b.payDay,nil)
  b.foe.volatile.substitute=nil
  says(turn(b,2),text(b,818),"the Pokémon itself brings some")
  eq(b.payDay,250)
end

-- ------- Beat Up

do
  local b=wild(251)
  local asked={}
  local function crit(prepare)
    asked={}
    local a={user=b.ally,target=b.foe,effect={},random=function(n) asked[#asked+1]=n return 1 end}
    prepare(a)
    return Damage.critical(a)
  end
  check(crit(function() end))
  eq(asked[1],16)
  crit(function() b.ally.volatile.focus=true b.ally.ability=Abilities.SUPER_LUCK end)
  eq(asked[1],3,"Focus Energy and Super Luck count together")
  b.ally.volatile.focus,b.ally.ability=nil,Abilities.SUPER_LUCK
  local rolls={}
  b.random=function(n) rolls[n]=(rolls[n] or 0)+1 return n==8 and 1 or n end
  local before=b.foe.hp
  local lines=turn(b)
  eq(rolls[8],2,"both of the party roll for a critical hit by the same rules")
  says(lines,text(b,774),"and it is one")
  local twice=before-b.foe.hp
  b.foe.hp,b.ally.ability=before,Abilities.SNIPER
  b.ally.volatile.focus=true
  b.random=function(n) return n==4 and 1 or n end
  turn(b)
  check(before-b.foe.hp>twice,"Sniper makes more of it")
end

-- ------- the Griseous Orb and Soul Dew

local ORB,SOUL_DEW=112,225
for _,move in ipairs({285,272}) do -- Skill Swap, Role Play
  for _,holder in ipairs({"ally","foe"}) do
    local b=wild(move)
    b.ally.ability,b.foe.ability=Abilities.STATIC,Abilities.LEVITATE
    Holding.give(cart,b,b[holder],ORB)
    says(turn(b),text(b,796),"fails with the orb: "..move.." "..holder)
    eq(b.ally.ability,Abilities.STATIC)
    eq(b.foe.ability,Abilities.LEVITATE)
  end
end
do
  local b=wild(388) -- Worry Seed
  b.foe.ability=Abilities.STATIC
  Holding.give(cart,b,b.foe,ORB)
  turn(b)
  eq(b.foe.ability,Abilities.STATIC,"Worry Seed does nothing to the orb's holder")
  b=wild(388)
  b.foe.ability=Abilities.STATIC
  Holding.give(cart,b,b.ally,ORB)
  turn(b)
  eq(b.foe.ability,Abilities.INSOMNIA,"but its user may hold one")

  b=wild(94)
  b.ally.species=381
  Holding.give(cart,b,b.ally,SOUL_DEW)
  local function hurt(frontier)
    b.frontier=frontier
    b.foe.hp,b.foe.stages=b.foe.maxHp,{}
    turn(b)
    return b.foe.maxHp-b.foe.hp
  end
  local dewy=hurt(nil)
  local dry=hurt(true)
  check(dewy>dry*1.4,"Soul Dew is worth nothing in the Battle Frontier ("..dewy..", "..dry..")")
  b.ally.species=19
  eq(hurt(true),hurt(nil))
end

-- ------- Mirror Move in a double battle

do
  local b=double(119,SPLASH)
  local user=b.allies[1]
  user.volatile.copied={by={[b.foes[1]]=33,[b.foes[2]]=52},last=33}
  b:_forget(b.foes[1])
  eq(user.volatile.copied.last,nil)
  local copy=require("src.core.game4.battle.effects.Misc")[9].status
  local _,kind,_,id=copy({user=user,battle=b,opts={cart=cart},random=b.random})
  eq(kind=="metronome" and id,52,"it falls back on what the other one used")
  b:_forget(b.foes[2])
  _,kind=copy({user=user,battle=b,opts={cart=cart},random=b.random})
  eq(kind,798,"and fails when both are gone")
end

-- ------- Bide

local BIDE=117
do
  local b=double(BIDE)
  local user=b.allies[1]
  user.volatile.rolling={kind="bide",turn=1,left=1,stored=20,move=user.moves[1],by=b.foes[2],from={2,2}}
  local other=b.trainer.party[4] or b.trainer.party[3]
  local gone=b.foes[2]
  b.foes[2].hp=0
  eq(b:_resolveTarget(user,user.moves[1]),b.foes[1],"whoever still stands when the attacker is gone")
  gone.hp=1
  b.foes[2]=other
  eq(b:_resolveTarget(user,user.moves[1]),b:monAt(2,2),"whoever stands in the attacker's place")
  for _,foe in ipairs(b.foes) do foe.hp=0 end
  b.log={}
  local display=b._display
  b._display=function(self,said,...) self.log[#self.log+1]=squeeze(said) return display(self,said,...) end
  local pp=user.pp[user.moves[1].key]
  b.actions={{kind="residual"}}
  b:_useMove({user=user,move=user.moves[1],skipStatus=true,skipDisobey=true})
  b.resume()
  eq(b.log[1],text(b,335,user.name),"with nobody left the energy is let go")
  eq(b.log[2],text(b,1234),"for nothing")
  eq(user.volatile.rolling,nil)
  eq(user.pp[user.moves[1].key],pp)
end

-- ------- Baton Pass hands on an aim, which starts anew

do
  local Carry=require("src.core.game4.battle.Carry")
  local b=wild(SPLASH)
  b.foe.volatile.aim={at=b.ally,turns=1}
  local kept=Carry.pass(b,b.ally)
  local new={volatile={}}
  Carry.receive(new,kept)
  eq(b.foe.volatile.aim.at,new)
  eq(b.foe.volatile.aim.turns,2)
end

-- ------- Fling

local FLING,WHITE_HERB,LEPPA,IRON_BALL=374,214,154,278
do
  local b=wild(FLING)
  Holding.give(cart,b,b.ally,WHITE_HERB)
  b.foe.stages.defense=-2
  local lines=turn(b)
  eq(b.foe.stages.defense,0)
  says(lines,text(b,905+1,b.foe.name,Holding.name(cart,WHITE_HERB)),"a White Herb helps whom it hits")
  local soft=b.foe.maxHp-b.foe.hp
  b=wild(FLING)
  Holding.give(cart,b,b.ally,WHITE_HERB)
  turn(b)
  eq(b.foe.maxHp-b.foe.hp,soft,"and already does before the damage")
  b=wild(FLING)
  Holding.give(cart,b,b.ally,WHITE_HERB)
  b.foe.stages.defense,b.foe.volatile.substitute=-2,300
  lines=turn(b)
  eq(b.foe.stages.defense,0,"even behind a Substitute")
  silent(lines,text(b,905+1,b.foe.name,Holding.name(cart,WHITE_HERB)),"without a word")
  b=wild(FLING)
  Holding.give(cart,b,b.ally,LEPPA)
  teach(b.foe,SPLASH,33)
  b.foe.pp[b.foe.moves[2].key]=5
  lines=turn(b)
  check(b.foe.pp[b.foe.moves[2].key]>=14,"a Leppa Berry fills up the move that lacks most")
  says(lines,text(b,902+1,b.foe.name,Holding.name(cart,LEPPA),b.foe.moves[2].name),"and says which")
  b=wild(FLING)
  Holding.give(cart,b,b.ally,IRON_BALL)
  b.ally.ability=Abilities.KLUTZ
  turn(b)
  eq(Holding.of(b,b.ally),nil,"Klutz can throw what it can't use")
  check(b.foe.hp<b.foe.maxHp)
  b=wild(FLING)
  Holding.give(cart,b,b.ally,IRON_BALL)
  b.ally.volatile.embargo=3
  says(turn(b),text(b,796),"an Embargo keeps it")
  eq(Holding.of(b,b.ally),IRON_BALL)
end

T.finish()
