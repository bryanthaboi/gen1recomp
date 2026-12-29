-- MOVE ITEMS: what the Pokémon hold, in the Box and in the party. Only those
-- with something can be told apart; Items.tray for the tray is in
-- TrayItems.lua (pc_box_states.c, S_ItemModeInput on).
local Grid = require("src.core.game4.boxes.Grid")
local Inventory = require("src.core.game4.Inventory")
local Mail = require("src.core.game4.Mail")
local Steps = require("src.core.game4.boxes.Steps")
local Storage = require("src.core.game4.boxes.Storage")
local Items = {}
local party = Storage.party
local sounds = Steps.sounds

-- What somebody holds, or nothing.
function Items:heldBy(place)
  local record=self.store:at(place)
  local id=record and record.item or 0
  return id>0 and id or nil
end
function Items:aboutItem(window,id,item) self:tell(window,id,Inventory.name(self.cart,item)) end

-- The item comes out of its Pokémon, and what it is good for from below.
function Items:reveal(place)
  local item=self:heldBy(place)
  self.item=nil
  self.bagLabel=item and 80 or 81
  if not item then return end
  self:itemOut(item,place)
  self:show("item")
  return item
end
function Items:conceal()
  if not self.item then return end
  self:itemIn()
  self:hide("item")
end

-- Two change what they hold. Gives what the first one has now.
function Items:exchange(from,to)
  local item,other=self:heldBy(from),self:heldBy(to)
  self.store:hold(to,item)
  self:look(to)
  self.store:hold(from,other)
  self:single(from,nil)
  self:single(to,nil)
  return other
end
-- Where an item may be let go.
function Items:goal(from,to) return to and to~=from and self.store:canSwap(from,to) and to or from end
function Items:itemArrives(...)
  repeat self:settle(...) until not self:itemFlies()
end

-- Somebody with a menu is dragged: the menu is gone at once if there is an
-- item in it.
local function seize(self,place)
  self:effect(sounds.pick)
  self:look(place)
  self:hideHand()
  local before=self.item
  self.item,self.outlined=nil,false
  self.selected=place
  local item=self:heldBy(place)
  if self:menuOpen() then
    if before or item then self:hide("menu",true) end
  else self:buttonsOut() end
  self:reveal(place)
  if item then self:single(place,true) end
  return item
end
local function keepMenu(self,at)
  self:settle("menu","party","tab","back")
  self:target(at)
  self:button()
end

-- The other one's item flies back in exchange, or there was none.
local function swapBack(self,place,to,low)
  local other=self:exchange(place,to)
  self.selected=to
  if not other then return end
  self:effect(sounds.pick)
  self:itemOut(other,to)
  self:itemWait()
  self.item.outlined=true
  self:itemFly(place)
  if low then low() end
  self:itemArrives("side")
  self:effect(sounds.put)
  self:itemIn()
  return other
end

local function dragInBox(self,place)
  local item=seize(self,place)
  if not item then
    self:show("menu")
    return keepMenu(self,36)
  end
  self:itemWait()
  self.item.outlined=true
  local x,y=self:follow()
  local to=self:goal(place,self:slotAt(x,y))
  if to==place then self:show("menu") else self:hide("item") end
  self:itemFly(to)
  self:itemArrives("menu","party","tab","back")
  self:effect(sounds.put)
  if to==place then
    self:single(place,nil)
    return keepMenu(self,36)
  end
  self:itemIn()
  self:itemWait()
  swapBack(self,place,to)
  self:target(to)
  self:button()
  self:itemWait()
  self:buttonsIn()
  self:settle("party","tab","back")
end

local function dragMember(self,place)
  local item=seize(self,place)
  if not item then
    self:show("menu")
    return keepMenu(self,8)
  end
  local mail=Mail.is(item)
  self:aboutItem("hint",mail and 59 or 60,item)
  self:itemWait()
  self.item.outlined=true
  local each,state=self:lowering(function() self:plain("box") end)
  local x,y=self:follow(each)
  local dropped
  if state()==2 then dropped=self:slotAt(x,y) else dropped=self:dropAt("partyDrops",party,x,y) end
  local low=state()>0
  local to=self:goal(place,dropped)
  if to==place then
    self:show("menu")
    if low then
      self:raise()
      self:dimmed("box","all")
    end
  else self:hide("item") end
  self:itemFly(to)
  self:itemArrives("menu","side")
  if to==place then
    self:single(place,nil)
    if mail and not low and dropped~=place then
      -- Without the row, the message has the room it needs.
      self:effect(sounds.refuse)
      self:hide("menu",true)
      self:show("exit",true)
      self.hinted=true
      self:confirm()
      self.hinted=nil
      self:show("menu",true)
    else self:effect(sounds.put) end
    self:hush("hint")
    return keepMenu(self,8)
  end
  self:hush("hint")
  self:effect(sounds.put)
  self:itemIn()
  self:itemWait()
  local function up()
    if not low then return end
    self:raise()
    self:dimmed("box","all")
  end
  if not swapBack(self,place,to,up) then up() end
  -- The hand stays with the party.
  if to<party then self.selected=place end
  self:target(self.selected-party)
  self:itemWait()
  self:buttonsIn()
  self:settle("side","back")
  self:look(self.selected)
  self:button()
end

-- ------- BAG and GIVE

-- S_CloseItemMessage
local function over(self)
  self:conceal()
  self.outlined=false
  self:hush("low")
  self:buttonsIn()
  self:plain(self.selected<party and "box" or "party")
  self:settle("party","tab","back")
  self:itemWait()
  self:target(Steps.spotOf(self.selected))
  self:button()
end

local function useBag(self,at)
  local place=self.selected
  local record,item=self.store:at(place),self:heldBy(place)
  self:effect(sounds.decide)
  self:press("row5")
  if not item and not record.egg then
    self:hideHand()
    local id,wrong=self:fromBag()
    self:look(place)
    self:plain(place<party and "box" or "party")
    if not id then
      self:target(at)
      self:button()
      return self:veil(0)
    end
    self:hide("menu",true)
    self:target(Steps.spotOf(self.selected))
    if not wrong then
      self:reveal(place)
      self.item.grow,self.item.outlined=0,true
      self:show("item",true)
    end
    self:veil(0)
    self:nowHolds(id,wrong)
    return over(self)
  end
  self:hideHand()
  self:hide("menu")
  self:settle("menu")
  if not item then
    self:refuse(34)
    return over(self)
  elseif place>=party and Mail.is(item) then
    self:refuse(24)
    return over(self)
  end
  self:aboutItem("low",26,item)
  if not self:ask() then return over(self) end
  if not Inventory.add(self.player,item) then
    self:refuse(14)
    return over(self)
  end
  self.store:hold(place,nil)
  self:look(place)
  self:hush("low")
  self:conceal()
  self:itemWait()
  self.bagLabel=81
  self:aboutItem("low",27,item)
  self:confirm()
  over(self)
end

-- ------- the two boards

function Items:memberItems()
  self:plain("party")
  self:openParty(Grid.partyItems)
  while true do
    local at,touched=self:input("party")
    if touched then
      if self.store:at(at) then dragMember(self,at) else self:empty(at-party) end
    elseif at=="move" then self:passed(8,"party")
    elseif at==6 then
      self:effect(sounds.decide)
      self:press("side")
      self:clear(true)
      self.item=nil
      self:tray(0)
    elseif at==7 or at=="back" then
      self.item=nil
      return self:closeParty(Grid.items)
    elseif at==9 then self:unchoose(true)
    elseif at==8 then useBag(self,8)
    elseif at and self.store:at(at+party) then self:choose(at+party,8) end
  end
end

function Items:handOut()
  while true do
    local at,touched=self:input("box")
    if touched then
      if self.store:at(at) then dragInBox(self,at) else self:empty(at) end
    elseif at=="move" then self:passed(36,"box")
    elseif at=="left" or at=="right" then self:turnBox(at=="left" and -1 or 1)
    elseif at==31 or at==32 then self:turnBox(at==31 and -1 or 1,true)
    elseif at==30 then self:boxMenu()
    elseif at==33 then
      self:effect(1586)
      self:press("party")
      self.item=nil
      self:memberItems()
    elseif at==34 then
      self:effect(1586)
      self:press("tab")
      self:clear(true)
      self.item=nil
      self:plain("party")
      self:tray(0)
    elseif at==35 or at=="back" then
      if self:leaves(at=="back") then return end
    elseif at==37 then self:unchoose(true)
    elseif at==36 then useBag(self,36)
    elseif at and self.store:at(at) then self:choose(at,36) end
  end
end

return Items
