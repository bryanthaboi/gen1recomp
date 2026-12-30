-- What each kind of battle starts with. Every function returns the fields of
-- a new battle; Encounter.lua gives them their functions.
local Abilities = require("src.core.game4.battle.Abilities")
local Identity = require("src.core.game4.Identity")
local Maps = require("src.core.game4.Maps")
local Rng = require("src.core.game4.Rng")
local Roster = require("src.core.game4.battle.Roster")
local Rules = require("src.core.game4.battle.Rules")
local Seen = require("src.core.game4.dex.Seen")
local Shiny = require("src.core.game4.battle.Shiny")
local Stats = require("src.core.game4.battle.Stats")
local Trainer = require("src.core.game4.battle.Trainer")
local Unown = require("src.core.game4.Unown")
local Modes = {}

-- ------- where it is fought

local bgTerrain = {
  [0]=0,[1]=7,[2]=9,[3]=2,[4]=4,[5]=6,[6]=9,[7]=9,[8]=9,[9]=5,[10]=5,[11]=5,
}
for i=12,22 do bgTerrain[i]=i end -- Elite Four, Lance and Frontier
local waterTiles = {[16]=true,[17]=true,[18]=true,[19]=true,[20]=true,[21]=true,[25]=true,
  [42]=true,[80]=true,[81]=true,[82]=true,[83]=true,[120]=true,[124]=true}
function Modes.backdrop(p)
  if p and p.travel == "surf" then return 1 end -- BATTLE_BG_OCEAN
  return p and Maps[p.map] and Maps[p.map].backdrop or 0
end
function Modes.terrain(tile, backdrop)
  if tile == 32 then return 8 end -- TERRAIN_ICE
  if tile == 2 or tile == 3 then return 2 end -- TERRAIN_GRASS
  if tile == 33 then return 1 end -- TERRAIN_SAND
  if tile == 168 then return 6 end -- TERRAIN_SNOW
  if tile == 164 then return 10 end -- TERRAIN_MUD
  if tile == 8 then return 5 end -- TERRAIN_CAVE
  if waterTiles[tile] then return 7 end -- TERRAIN_WATER
  return bgTerrain[backdrop] or 0
end

-- ------- who fights

-- control lists who decides for each place of a side.
local function side(control) return {control=control,state={spikes=0}} end

local function common(cart,p,ally,active,foe,onEnd)
  local backdrop=Modes.backdrop(p)
  return {
    cart=cart,player=p,ally=ally,foe=foe,onEnd=onEnd,active=active,enemyIndex=1,trainer=false,
    double=false,backdrop=backdrop,terrain=bgTerrain[backdrop] or 0,field={},
    participants={[active]=true},leveled={},actions={},random=math.random,time=0,turns=0,escapes=0,entryHP=foe.hp,
    phase="choose",menu="field",cursor=1,
  }
end

local function single(cart,p,foe,control,onEnd)
  Roster.prepare(cart,p)
  local active=assert(Roster.first(p),"No healthy party member")
  local ally=Roster.mon(cart,p.party[active])
  Seen.see(p,foe)
  local fields=common(cart,p,ally,active,foe,onEnd)
  fields.sides={side({"player"}),side({control})}
  fields.message=Rules.message(cart,197,965,foe.name) or ("A wild "..foe.name.." approaches!")
  return fields
end

-- WildMonSetRandomHeldItem: nothing, the common item or the rare one, unless
-- both are the same. Compound Eyes in front finds them more often.
local function wildItem(cart,player,foe)
  local ok,data=pcall(cart.member,cart,"a/0/0/2",foe.species)
  if not ok or type(data)~="string" or #data<16 then return nil end
  local usual,rare=data:byte(13)+data:byte(14)*256,data:byte(15)+data:byte(16)*256
  if usual==rare then return usual>0 and usual or nil end
  local lead=player.party and player.party[1]
  local eyes=lead and not lead.egg and lead.species
    and Abilities.of(Roster.mon(cart,lead))==Abilities.COMPOUND_EYES
  local chance=Rng.random(0,99)
  if chance<(eyes and 20 or 45) then return nil end
  local item=chance<(eyes and 80 or 95) and usual or rare
  return item>0 and item or nil
end

-- how is for a battle that a script starts (see StaticBattle.lua).
function Modes.wild(cart,player,species,level,onEnd,how)
  local okId,id
  if how and how.id then okId,id=true,how.id
  elseif how and how.shiny then okId,id=true,Shiny.identity(cart,player,species)
  elseif player then okId,id=pcall(Shiny.identity,cart,player,species,nil,true)
  else okId,id=pcall(Identity.new,cart,species) end
  id=okId and type(id)=="table" and id or nil
  local form=how and how.form
  if type(form)=="function" then form=form() end
  local foe=Rules.mon(cart,species,level,nil,nil,id and id.ivs,nil,form)
  if id then
    foe.pid,foe.gender,foe.female,foe.ivs=id.pid,id.gender,id.gender==1,id.ivs
    if id.pid then Stats.count(cart,foe,id.ivs,nil,id.pid%25) end
    if id.pid and foe.secondAbility~=0 and id.pid%2==1 then foe.ability=foe.secondAbility end
  end
  if player then
    foe.item=wildItem(cart,player,foe)
    Rules.hold(cart,foe,foe.item)
  end
  if player and foe.form then Unown.see(player,foe.form) end
  local fields=single(cart,player,foe,"wild",onEnd)
  -- The same words as 965. The two only differ in how the message ends.
  if how and how.scripted then
    fields.opening=1246
    fields.message=Rules.message(cart,197,1246,foe.name) or fields.message
  end
  return fields
end

function Modes.roamer(cart,player,record,roamerId,onEnd)
  local foe=Rules.mon(cart,record.species,record.level,nil,nil,record.ivs)
  foe.pid,foe.ivs=record.pid,record.ivs
  if record.pid then Stats.count(cart,foe,record.ivs,nil,record.pid%25) end
  if record.gender==0 or record.gender==1 or record.gender==2 then
    foe.gender,foe.female=record.gender,record.gender==1
  end
  if record.pid and foe.secondAbility~=0 and record.pid%2==1 then foe.ability=foe.secondAbility end
  if record.hp then foe.hp=math.max(1,math.min(foe.maxHp,record.hp)) end
  foe.status,foe.sleep=record.status,record.sleep
  local fields=single(cart,player,foe,"wild",onEnd)
  fields.roamerRecord,fields.roamerId=record,roamerId
  return fields
end

-- A partner has the second place for one of their own Pokémon.
local function double(cart,p,trainer,onEnd,partner)
  Roster.prepare(cart,p)
  local slot1=assert(Roster.first(p),"No healthy party member")
  local slot2=not partner and Roster.first(p,{[slot1]=true}) or nil
  local allies={Roster.mon(cart,p.party[slot1])}
  if partner then
    allies[2]=partner.party[1]
    Seen.see(p,allies[2])
  elseif slot2 then allies[2]=Roster.mon(cart,p.party[slot2]) end
  local foes={trainer.party[1],trainer.party[2]}
  for _,foe in ipairs(foes) do
    Seen.see(p,foe)
  end
  local fields=common(cart,p,allies[1],slot1,foes[1],onEnd)
  fields.double,fields.allies,fields.activeSlots=true,allies,{slot1,partner and 7 or slot2}
  fields.foes,fields.enemySlots=foes,{1,2}
  -- Who shares in the EXP, for each opponent.
  fields.foeParticipants={{[slot1]=true},{[slot1]=true}}
  if slot2 then
    for _,set in ipairs(fields.foeParticipants) do set[slot2]=true end
  end
  fields.participants=fields.foeParticipants[1]
  fields.commandSlot,fields.pendingCommands=1,{}
  fields.partner=partner
  fields.sides={side({"player",partner and "partner" or "player"}),side({"trainer","trainer"})}
  return fields
end

-- Two trainers side by side. The first of each comes first. owner says whose
-- the others are. Their prize money is not doubled (CalcPrizeMoney).
local function pair(one,two)
  local party,owner={one.party[1],two.party[1]},{1,2}
  for whose,trainer in ipairs({one,two}) do
    for i=2,#trainer.party do party[#party+1],owner[#owner+1]=trainer.party[i],whose end
  end
  one.prize=one.prize/(one.double and 2 or 1)+two.prize/(two.double and 2 or 1)
  one.party,one.owner,one.double,one.partnerTrainer=party,owner,true,two
end

-- With a second trainer two of them fight side by side. That can also be a
-- table: trainer is the second one's number, partner that of the trainer who
-- helps the player, and beside says that the partner's first Pokémon walks
-- with them (MultiBattle). In place of a number the Battle Frontier gives a
-- trainer it has made itself.
function Modes.trainer(cart,player,id,onEnd,second)
  local function load(who) return type(who)=="table" and who or Trainer.load(cart,player,who) end
  local trainer=load(id)
  local with=type(second)=="table" and second or {trainer=second}
  local partner
  if with.trainer and with.trainer~=0 then pair(trainer,load(with.trainer)) end
  if with.partner then
    partner=load(with.partner)
    partner.beside=with.beside
  end
  -- The whole team is proud to face a Gym Leader or the League.
  if Trainer.league(trainer.class) or trainer.partnerTrainer and Trainer.league(trainer.partnerTrainer.class) then
    for _,record in ipairs(player.party or {}) do Roster.befriend(cart,player,record,"league") end
  end
  local fields=trainer.double and #trainer.party>=2 and double(cart,player,trainer,onEnd,partner)
    or single(cart,player,trainer.party[1],"trainer",onEnd)
  fields.trainer,fields.trainerPose=trainer,true
  fields.playerPose={class=player.sprite==97 and 1 or 0}
  -- Nobody uses items beside a partner (InitTrainerAIData).
  if partner then trainer.items,trainer.partnerTrainer.items,partner.items={},{},{} end
  return fields
end

-- The friend's party, lent for the catching demonstration.
function Modes.demo(player)
  return {map=player.map,starter=183,level=5,name=player.friendName,settings=player.settings,
    sprite=player.sprite==97 and 0 or 97,
    inventory={["4"]=20}}
end

return Modes
