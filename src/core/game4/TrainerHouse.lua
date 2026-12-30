-- The basement of Viridian City's Trainer House (overlay 25). Up to ten
-- Trainers came there from a Pokéwalker (slots 0 to 9), which the port has
-- none of. Slot 10 is the one that is always there, with a team and three
-- easy chat messages from the cartridge.
-- The battle has the rules of the Battle Frontier (BATTLE_TYPE_FRONTIER with
-- bit 13): the player's Pokémon are copies of at most level 50, so nothing
-- that happens reaches the save. There is no EXP, money or white-out, the
-- Bag stays shut, and Run gives the match up.
local Binary = require("src.import.gen5.Binary")
local Identity = require("src.core.game4.Identity")
local Roster = require("src.core.game4.battle.Roster")
local Rules = require("src.core.game4.battle.Rules")
local Theme = require("src.core.game4.battle.Theme")
local House = {default=10,level=50}
local ACE_TRAINER,NAMES,NAME = 24,726,3 -- what sprite 11 fights as (union_room_avatar.c)
-- A set is 0x30 bytes about its Trainer and six Pokémon. The messages of the
-- one that is always there stand before it.
local first,size = 0x30,0x38
local templates = {intro=0x4C4,wins=0x4CC,loses=0x4D4}
-- Where the sentences are, and the words of the easy chat groups that stand in
-- them (EasyChat_GetMsgBankForGroup).
local sentences = {[0]=294,296,292,293,295}
local words = {[4]=285,[5]=286,[6]=287,[7]=288,[8]=289,[9]=290,[10]=291}

-- What somebody says: intro, wins or loses. Also the bank and the number.
function House.message(cart,kind)
  local t=Binary.reader(cart:tableAt(25,templates[kind],8))
  local bank,number,values=sentences[t.u8(0)],t.u8(1),{"","",""}
  for i=0,1 do
    local from=words[t.u8(2+i)]
    if from then values[i+1]=Rules.message(cart,from,t.u16(4+2*i)) end
  end
  return Rules.message(cart,bank,number,values,true),bank,number
end

-- TrainerHouse_CopyToPokemon. A species without a nickname has its own name.
local function member(cart,t,at)
  local species=t.u16(at)%2048
  if species==0 then return end
  local form,bits,record=math.floor(t.u16(at)/2048),t.u32(at+20)%2^30,{species=species,moves={},ppUps={},ivs={},evs={}}
  for i=0,3 do
    local move=t.u16(at+4+2*i)
    if move>0 then
      record.moves[#record.moves+1]=move
      record.ppUps[tostring(move)]=math.floor(t.u8(at+30)/4^i)%4
    end
  end
  for i=1,6 do
    record.ivs[i],bits=bits%32,math.floor(bits/32)
    record.evs[i]=t.u8(at+23+i)
  end
  record.item,record.otId,record.pid=t.u16(at+2),t.u32(at+12),t.u32(at+16)
  record.form=form>0 and form or nil
  record.ability,record.friendship=t.u8(at+32),t.u8(at+33)
  record.level=math.min(House.level,t.u8(at+34))
  record.gender=Identity.gender(cart,species,record.pid)
  local mon=Roster.mon(cart,record)
  mon.item=record.item -- an opponent has no record to keep it in (Holding.lua)
  return mon
end

function House.trainer(cart)
  local t=Binary.reader(cart:table("house.default"))
  local trainer={id=0,class=ACE_TRAINER,name=Rules.message(cart,NAMES,NAME),title=Rules.message(cart,730,ACE_TRAINER),
    party={},items={},prize=0,double=false,flags=7,battleMusic=1117,victoryMusic=1128,
    wins=(House.message(cart,"wins")),loses=(House.message(cart,"loses"))}
  for i=0,5 do
    local mon=member(cart,t,first+size*i)
    if not mon then break end
    trainer.party[#trainer.party+1]=mon
  end
  return trainer
end

local function copy(value)
  if type(value)~="table" then return value end
  local out={}
  for key,inner in pairs(value) do out[key]=copy(inner) end
  return out
end

-- Lowered to level 50, with the stats that belong to that.
local function lent(cart,record)
  local mon=copy(record)
  mon.counted,mon.isStarter=nil,nil
  if not mon.egg and mon.level>House.level then
    mon.level,mon.experience=House.level,Roster.mon(cart,record).growth.u32(House.level*4)
    mon.maxHp=nil
    mon.maxHp=Roster.mon(cart,mon).maxHp
    mon.hp=math.min(mon.hp or mon.maxHp,mon.maxHp)
  end
  return mon
end

-- Who the player is in there. The style is always "set", everybody obeys, and
-- the Pokédex of the save doesn't notice.
function House.guest(cart,p)
  local out={party={},box={},seen={},caught={},inventory={},flags={},vars={},badges=16,money=0,settings=copy(p.settings or {})}
  for _,key in ipairs({"name","sprite","trainerId","secretId","map","friendName","rivalName"}) do out[key]=p[key] end
  out.settings[3]=1
  for i,record in ipairs(p.party) do out.party[i]=lent(cart,record) end
  return out
end

-- What is different from any other trainer's battle.
local rules={}
function rules:_spoils() return {} end
function rules:_mourn() end

-- The Bag is refused, and Run asks first.
function rules:_select()
  if self.menu=="command" and self.cursor==2 then
    return self:_display(self:_text(593),function() self:_choose() end)
  end
  return getmetatable(self)._select(self)
end
function rules:_act(move,target)
  if move then return getmetatable(self)._act(self,move,target) end
  self:_display(self:_text(955),function()
    self:_options(940,function(yes)
      if not yes then return self:_choose() end
      self.actions={}
      self:_finish("lost",self:_text(956,self.player.name))
    end)
  end)
end

function rules:_victory(lines)
  local who=self.trainer
  if self.audio and self.audio.play then self.audio:play(who.victoryMusic,true) end
  lines[#lines+1]=self:_text(839,{who.title,who.name},"Defeated "..who.name..".")
  lines[#lines+1]=self:_visits({{text=who.loses,who=1}})[1]
  self:_messages(lines,function() self:_finish("won",who.loses) end)
end

-- What still stands is called back before the opponent steps in.
function rules:_beaten()
  self.actions,self.called={},{}
  local lines={}
  for _,place in ipairs(self:living(2)) do
    lines[#lines+1]={run=function(_,done)
      self.phase,self.actor,self.timer="action",nil,1/30
      self.resume=function() self.called[place.mon]=true;done() end
      require("src.core.game4.battle.Animation").recall(self,place.mon)
    end}
  end
  lines[#lines+1]=self:_visits({{text=self.trainer.wins,who=1}})[1]
  self:_messages(lines,function() self:_finish("lost",self.trainer.wins) end)
end

-- Calls done with "won" or "lost" once the field is back.
function House.fight(game,done)
  local Battle=require("src.core.game4.battle.Battle")
  local p,audio=game.player,game.audio
  if audio.ambient then audio:ambient(nil) end
  local battle=Battle.trainer(game.cart,House.guest(game.cart,p),House.trainer(game.cart),function(result)
    game.battle=nil
    audio:play(p.map)
    require("src.core.game4.field.Sound").ambient(game)
    done(result)
  end)
  for name,rule in pairs(rules) do battle[name]=rule end
  -- lastStand: nobody says anything about their last Pokémon.
  battle.frontier,battle.lastStand=true,true
  battle.tally=p
  battle.game,battle.audio,battle.hud=game,audio,game.hud
  battle.tile,battle.backdrop,battle.terrain=0,6,9 -- BATTLE_BG_BUILDING_1, TERRAIN_BUILDING
  game.battle=battle
  Theme.start(audio,Theme.here(p,battle.trainer.battleMusic))
  battle:intro()
  return battle
end

return House
