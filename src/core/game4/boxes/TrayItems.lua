-- Items beside the tray: from anybody in the Box to anybody in the party, and
-- with the list to the other Boxes (pc_box_states.c, S_ItemModeBoxTrayInput
-- on). What was there before stays in the hand.
local Mail = require("src.core.game4.Mail")
local Steps = require("src.core.game4.boxes.Steps")
local Storage = require("src.core.game4.boxes.Storage")
local TrayItems = {}
local party = Storage.party
local sounds = Steps.sounds

-- A letter can't be moved.
local function refuseMail(self)
  self:offButton()
  self:pose("hand")
  self:refuse(54)
  self:hush("low")
  self:button()
end

local function drag(self,place)
  self:look(place)
  self:hideHand()
  self.selected=place
  local item=self:heldBy(place)
  if not item then
    self:target(place)
    self:button()
    if self:shown("summary") then return end
    self:hide("change")
    self:settle("change")
    self:show("summary")
    return self:settle("summary")
  end
  self:effect(sounds.pick)
  self:reveal(place)
  self:single(place,true)
  self:aside()
  self:itemWait()
  self.item.outlined=true
  local x,y=self:follow()
  local dropped=self:slotAt(x,y) or self:dropAt("trayPartyDrops",party,x,y)
  local to=self:goal(place,dropped)
  self:itemFly(to)
  self:itemArrives("change","summary")
  self:effect(sounds.put)
  self:show("summary")
  self:itemIn()
  self:itemWait()
  self:hide("item")
  self:settle("item")
  if to==place then
    self:single(place,nil)
    self:target(place)
    if Mail.is(item) and dropped~=place then return refuseMail(self) end
    return self:button()
  end
  local other=self:exchange(place,to)
  self:target(to)
  self.selected=to
  if other then
    self:itemOut(other,to)
    self:effect(sounds.pick)
    self:itemWait()
    self:itemFly(place)
    self:itemArrives()
    self:effect(sounds.put)
    self:itemIn()
    self:itemWait()
  end
  self:button()
end

-- ------- with the hand

-- The item is taken up. It lies a little lower than with the stylus.
local function takeUp(self,place,item)
  self:itemOut(item,place,true)
  self:show("item")
  self:hide("summary")
  self:itemWait()
  self:grasp(self.item)
  self.carry="item"
end

-- Back to whom it came from. True when nothing is in the hand any more.
local function giveBack(self,from,to)
  local at=self.at
  if at<36 then
    if self:look(at) then self:show("summary") end
  else self:clear() end
  self:pose("press")
  local mail=Mail.is(self.item.id)
  self:itemFly(from,true)
  self:itemArrives()
  self:itemIn()
  self:itemWait()
  self:pose("hand")
  self:single(from,nil)
  self.selected=from
  if mail and to~=from then
    self:target(from)
    refuseMail(self)
  else self:button() end
  return true
end
local function letGo(self,from,to)
  self:effect(sounds.put)
  self.carry=nil
  self.item.x,self.item.y=self.hand.x,self.hand.y+8
  if not to or not self.store:canSwap(from,to) then return giveBack(self,from,to) end
  self:hide("item")
  self:pose("press")
  self:wait(4,function() self.item.y=self.item.y+2 end)
  self:pose("hand")
  self:itemIn()
  self:itemWait()
  local other
  if to==from then
    self:single(from,nil)
    self:look(to)
  else other=self:exchange(from,to) end
  if not other then
    self:show("summary")
    self:settle("summary")
    return true
  end
  -- What was there comes along instead. It belongs to the first one until it
  -- finds another place.
  self:single(from,true)
  takeUp(self,to,other)
end

local function carried(self,from)
  local item=self:heldBy(from)
  self.selected=from
  if not item then return end
  self:effect(sounds.pick)
  self:single(from,true)
  takeUp(self,from,item)
  local over
  while not over do
    local at=self:input()
    if at=="move" then
      self:effect(sounds.select)
      self:settle()
    elseif at=="back" or at==36 or at and not self.buttons then over=letGo(self,from)
    elseif at then over=letGo(self,from,at) end
  end
end

function TrayItems:trayItems()
  while true do
    local at,touched=self:input("tray")
    if touched then
      if self.store:at(at) then drag(self,at) else self:trayEmpty(at) end
    elseif type(at)=="number" and at<36 then
      if self:look(at) then carried(self,at) end
    elseif at and self:trayInput(at) then return end
  end
end

return TrayItems
