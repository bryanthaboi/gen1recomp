-- Items the player uses in battle, and catching.
-- These functions belong to every battle (see Encounter.lua).
local ItemList = require("src.core.game4.ItemList")
local DSMechanics = require("src.mods.DSMechanics")
local DSMenus = require("src.mods.DSMenus")
local Animation = require("src.core.game4.battle.Animation")
local Carry = require("src.core.game4.battle.Carry")
local Capture = require("src.core.game4.battle.Capture")
local Inventory = require("src.core.game4.Inventory")
local Lifecycle = require("src.core.game4.Lifecycle")
local Medicine = require("src.core.game4.battle.Medicine")
local Pages = require("src.core.game4.battle.Pages")
local Roster = require("src.core.game4.battle.Roster")
local Rules = require("src.core.game4.battle.Rules")
local BagUse = {}

-- The item each player used last in a battle, which its button in the Bag
-- keeps until the game is turned off.
local lastUsed=setmetatable({},{__mode="k"})

local function item(battle,id) return Rules.message(battle.cart,222,id) or ("Item %d"):format(id) end

-- ------- catching

-- The host shows the Pokédex and keyboard between these battle scenes.
function BagUse:register(after)
  self:_display(self:_text(871,self.foe.name),after)
end

function BagUse:nickname(after)
  self.nicknaming=true
  self:_display(self:_text(868,self.foe.name),function() self:_options(940,after) end)
end

function BagUse:boxNotice(previous,after)
  local current=self.player.activeBox
  local own=self.player.boxNames or {}
  local function box(i) return own[tostring(i)] or Rules.message(self.cart,24,5+i) end
  local values={self.foe.name,box(previous),box(current)}
  local bill=self.player.flags and self.player.flags["2422"] and 1 or 0 -- whose PC, FLAG_SYS_MET_BILL
  local text=Rules.message(self.cart,197,(current==previous and 1174 or 1176)+bill,values,true)
  local pages={}
  for page in text:gmatch("[^\r]+") do pages[#pages+1]=page end
  self:_messages(pages,after)
end

-- The turn of a Ball that was thrown at a trainer's Pokémon.
function BagUse:_blocked(id)
  self:_messages({self:_text(857,{self.player.name or "Trainer",item(self,id)}),self:_text(859),self:_text(860)},
    function() self:_advance() end)
end

function BagUse:_throw(id,name)
  -- One that is out of sight or behind a substitute can't be aimed at. The
  -- Bag says so, and neither the Ball nor the turn is lost.
  local refused=not self.trainer and (Carry.away(self.foe) and 47 or self.foe.volatile.substitute and 48)
    or not Roster.hasSpace(self.player) and 45
  if refused then
    if self.panel then self.panel.notice=refused
    else self:_display(refused==45 and self:_text(874) or Rules.message(self.cart,5,refused),function() self:_choose() end) end
    return true
  end
  local player=self.player.name or "Trainer"
  if self.trainer then
    self.panel=nil
    local action={kind="item",slot=self.commandSlot or 1,item=id}
    if self.double then self:_queueDouble(action) return true end
    -- Of two items the faster one's comes first.
    local other=self:_enemyTurn()
    Lifecycle.turnStarted(self,"item",id)
    table.insert(self.actions,other.kind=="trainerItem" and self:_faster(self.foe,self.ally) and 2 or 1,action)
    self:_advance()
    return true
  end
  if not Inventory.remove(self.player,id,1) then return false end
  if not self.tutorialMode then self:_spent(id) end
  local shakes=Capture.roll(self,id)
  local ball=ItemList.base(id) -- how it looks, and what the Pokémon stays in
  self.ball={id=ball,shakes=shakes,start=self.time}
  local text=self.tutorialMode and self:_text(1228,player)
    or self:_text(857,{player,name},"Threw a "..name.."!")
  self:_display(text,function()
    self.ball=nil
    if shakes==4 then
      self.caughtBall=ball
      -- STATE_GET_POKEMON_GOTCHA switches to the wild victory music at the click.
      if self.audio and self.audio.play then self.audio:play(1129,true) end
      local spoils=self:_catchSpoils()
      if not self.tutorialMode then
        if ball==14 then self.foe.hp,self.foe.status,self.foe.sleep=self.foe.maxHp,nil,nil end
        self.captured=Roster.keep(self,ball)
      end
      local caught=self:_text(867,self.foe.name,"Caught "..self.foe.name.."!")
      self:_gotcha(caught,spoils)
    else
      self:_enemyTurn()
      Lifecycle.turnStarted(self,"item",id)
      self:_display(self:_text(863+shakes,nil,"The Pokémon escaped."))
    end
  end,0.8+math.min(3,shakes)*0.45)
  Animation.throw(self,ball,shakes)
  return true
end

-- ------- other items

function BagUse:_spent(id)
  local pocket=self.panel and self.panel.pocket
  for i=1,4 do if not pocket and Medicine.listed(self.cart,id,i) then pocket=i end end
  lastUsed[self.player]={id=id,pocket=pocket}
end

-- With its pocket, as long as there is another one.
function BagUse:lastItem()
  local last=lastUsed[self.player]
  if last and Inventory.count(self.player,last.id)<1 then lastUsed[self.player],last=nil,nil end
  if last then return last.id,last.pocket end
end

-- Party member index if it is on the field.
local function out(battle,index)
  for _,place in ipairs(battle:places(1)) do
    if battle:indexAt(1,place.slot)==index then return place.mon end
  end
end

-- What medicine does to a member of the party, and to what is of it on the
-- field (BattleSystem_RecoverStatus). Without player it is only tried. Returns
-- whether there was anything to do.
-- move is the one that gets its PP back.
local function treat(battle,player,id,record,mon,move)
  local used=Inventory.use(player or {inventory={[tostring(id)]=1}},id,record,battle.cart,move)
  local heals=Medicine.heals(battle.cart,id)
  local more=heals.sleep and record.status=="sleep"
  if more then record.status=nil end
  local volatile=mon and mon.hp>0 and mon.volatile
  if volatile then
    local confused,love=heals.confusion and (volatile.confused or 0)>0,heals.love and volatile.infatuated
    more=more or confused or love
    if player then
      if confused then volatile.confused=nil end
      if love then volatile.infatuated=nil end
    end
  end
  -- The Bag knows nothing of these, so it has not taken the item.
  if more and not used and player then
    Inventory.regard(battle.cart,player,id,record)
    if not Medicine.lasts(id) then Inventory.remove(player,id) end
  end
  return used or more or false
end

-- Whether an item would do anything, which is found out on a copy.
local function useful(battle,id,index,move)
  local ally=battle.ally
  if Medicine.listed(battle.cart,id,4) then
    if ally.hp<=0 then return false end
    local stat=Inventory.boostStat(id)
    if stat then return (ally.stages[stat] or 0)<6 end
    id=ItemList.base(id)
    return id==55 and (ally.side.state.mist or 0)<=0 or id==56 and not ally.volatile.focus
  end
  local record=battle.player.party[index]
  if not record or record.egg then return false end
  local copy={hp=record.hp,maxHp=record.maxHp,status=record.status,sleep=record.sleep,pp={},ppUps=record.ppUps}
  for k,v in pairs(record.pp or {}) do copy.pp[k]=v end
  return treat(battle,nil,id,copy,out(battle,index),move)
end

-- One of those that only help in battle. The steps are the messages, and what
-- is seen between them.
local function strengthen(battle,id)
  local mon,stat,kind=battle.ally,Inventory.boostStat(id),ItemList.base(id)
  if stat then Rules.boost(mon,stat,1)
  elseif kind==55 then mon.side.state.mist=5 -- Guard Spec. is Mist
  else mon.volatile.focus=true end
  local player=battle.player
  local record=player.party[battle:indexAt(1,select(2,battle:position(mon)))]
  Inventory.remove(player,id,1)
  if record and battle.cart.archive then
    Inventory.regard(battle.cart,player,id,record)
    mon.friendship=record.friendship
  end
  local move=kind==55 and 54 or kind==56 and 116 or nil -- Mist, Focus Energy
  return mon,battle:_text(stat and 1203 or kind==55 and 1204 or 1205,
    {mon.name,stat and Rules.statName(battle.cart,stat)}),
    {item=kind~=55 and {9,mon} or nil,effect=stat and {12,mon} or nil},
    move and {pictures=true,move=Rules.move(battle.cart,move,{})}
end

local function restored(battle,record,mon)
  mon.hp,mon.status,mon.sleep,mon.friendship=record.hp,record.status,record.sleep,record.friendship
  if not record.status then mon.volatile.nightmare,mon.volatile.toxic=nil,nil end
  -- Its own moves get their PP, not those of Transform or Mimic.
  local known,mimic=mon.volatile.original or mon,mon.volatile.mimic
  for key,pp in pairs(record.pp or {}) do
    if mimic and mimic.key==key and not mon.volatile.original then mimic.pp=pp
    elseif known.pp and known.pp[key] then known.pp[key]=pp end
  end
end

-- The steps for medicine. mon is nil if whoever got it isn't on the field, or
-- if there is nothing to be seen there.
local function nurse(battle,id,index,move)
  local record,mon=battle.player.party[index],out(battle,index)
  local hp=record.hp
  treat(battle,battle.player,id,record,mon,move)
  if not record.status then record.sleep=nil end
  if mon then restored(battle,record,mon) end
  battle:_sync()
  local name,healed=Roster.mon(battle.cart,record).name,record.hp-hp
  local heals,here,there=Medicine.heals(battle.cart,id)
  if mon and (next(heals) or Medicine.restoresHP(battle.cart,id)) then
    if healed>0 then return mon,battle:_text(1214,{name,tostring(healed)}),{item={9,mon},also={14,mon},bars={{mon=mon,hp=mon.hp}}} end
    if ItemList.base(id)==23 then here=1250 end -- a Full Restore that only healed its status
    return mon,battle:_text(here,name),{item={9,mon},also={14,mon}}
  end
  if hp==0 and record.hp>0 then there=88 elseif healed>0 then there=82 elseif not next(heals) then there=87 end
  return nil,{id=there,values={name,tostring(healed)}}
end

-- After the item has done what it does comes what is told about it: on the
-- field, or on the screen of the party.
function BagUse:_tellItem(id,index,after,move)
  local before=self.animated and Pages.look(self) or nil
  local mon,text,first,second
  if Medicine.listed(self.cart,id,4) then mon,text,first,second=strengthen(self,id)
  else mon,text,first=nurse(self,id,index,move) end
  self:_spent(id)
  if not mon then
    local words=Rules.message(self.cart,6,text.id,text.values,true)
    if self.audio then self.audio:effect("heal") end
    if not self.animated or not self.panel then
      return words and self:_display(words,after) or after()
    end
    return self.panel:_raise(self.player.party[index],text.id,{name=text.values},after)
  end
  self.held,self.panel=before,nil
  if self.audio and not (self.animated and Animation.enabled(self)) then self.audio:effect("heal") end
  local function part(p)
    return {run=function(_,done)
      if not p then return done() end
      p.user,p.target,p.move=mon,mon,p.move or {}
      p.blows,p.bars=p.blows or {},p.bars or {}
      if not Animation.part(self,p) then return done() end
      self.phase,self.actor,self.resume,self.timer="action",nil,done,1/30
    end}
  end
  self:_messages({self:_text(1206,item(self,id),"Used the "..item(self,id).."!"),part(first),part(second),
    {run=function(_,done) self.held=nil done() end},text},after)
end

-- Embargo keeps items from those that are out, but not Guard Spec. or what
-- one gets away with. The Bag or the party's screen tells why.
function BagUse:barred(id,index)
  local bag=Medicine.listed(self.cart,id,4)
  local kind=ItemList.base(id)
  if bag and (kind==55 or kind==63 or kind==64) or Medicine.listed(self.cart,id,2) then return false end
  local mon=self.ally
  if not bag then mon=out(self,index) end
  if not mon or not mon.volatile.embargo then return false end
  if self.panel then
    self.panel.notice,self.panel.named=bag and 46 or 95,{name={mon.name,Rules.message(self.cart,750,373)}}
  end
  return true
end

-- A Ball in a battle with a trainer is only thrown when its turn comes. All
-- other items work while the commands are given, after the others have made
-- up their minds.
function BagUse:useItem(id,index,move)
  if Inventory.count(self.player,id)<1 then return false end
  local target=not Medicine.listed(self.cart,id,2) and self.player.party[index or self.active] or nil
  local used,claimed=DSMenus.useItem(self.game,self,id,target,function(item) return self:_useItem(item,index,move) end)
  if claimed and self.panel and self.panel.page then self.panel:_openBag() end
  return used or claimed
end

function BagUse:_ownItem(id,record,index,move)
  local target=record.needsTarget and self.player.party[index or self.active] or nil
  if target and target.egg then return false end
  local result,texts=DSMechanics.useItem(id,{target=target,slot=target and (index or self.active),battle=self,move=move})
  if not result then
    if self.panel or #texts==0 then return false end
    self:_messages(texts,function() self:_choose() end)
    return true
  end
  if result=="consumed" then Inventory.remove(self.player,id,1) end
  local mon=target and out(self,index or self.active)
  if mon then restored(self,target,mon) end
  self:_sync()
  if not self.double then
    self:_enemyTurn()
    Lifecycle.turnStarted(self,"item",id,index)
  end
  self:_spent(id)
  self.panel=nil
  table.insert(texts,1,self:_text(1206,item(self,id),"Used the "..item(self,id).."!"))
  self:_messages(texts,function()
    if self.double then self:_queueDouble({kind="item",slot=self.commandSlot,item=id,targetIndex=index,used=true}) else self:_advance() end
  end)
  return true
end

function BagUse:_useItem(id,index,move)
  if Inventory.count(self.player,id)<1 then return false end
  local effect=DSMechanics.itemEffect(id)
  if effect and effect.battle~=false then return self:_ownItem(id,effect,index,move) end
  if Medicine.listed(self.cart,id,2) then return self:_throw(id,item(self,id)) end
  local kind=ItemList.base(id)
  if kind==63 or kind==64 then
    if self.trainer then
      if not self.panel then return false end
      -- There is a time and place for everything.
      self.panel.notice,self.panel.bank,self.panel.named=37,40,{name=self.player.name or "Trainer"}
      return true
    end
    Inventory.remove(self.player,id,1)
    self:_spent(id)
    self:_finish("fled",self:_text(781,nil,"You slipped away safely."))
    return true
  end
  index=index or self.active
  if self:barred(id,index) then return self.panel~=nil end
  if not useful(self,id,index,move) then return false end
  if not self.double then
    self:_enemyTurn()
    Lifecycle.turnStarted(self,"item",id,index)
  end
  self:_tellItem(id,index,function()
    if self.double then self:_queueDouble({kind="item",slot=self.commandSlot,item=id,targetIndex=index,used=true}) else self:_advance() end
  end,move)
  return true
end

return BagUse
