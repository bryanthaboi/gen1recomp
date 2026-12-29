-- DEPOSIT POKÉMON: from the party's panel to a Box of the list that unfolds
-- in the middle, or dragged into the open one (pc_box_states.c,
-- S_DepositInput on).
local Grid = require("src.core.game4.boxes.Grid")
local Mail = require("src.core.game4.Mail")
local Steps = require("src.core.game4.boxes.Steps")
local Storage = require("src.core.game4.boxes.Storage")
local Deposit = {}
local floor = math.floor
local party = Storage.party
local sounds = Steps.sounds

local function hint(self,place)
  local store,record=self.store,self.store:at(place)
  if not store:othersReady(place) then return 58
  elseif Mail.is(record.item) then return 56
  elseif record.capsule then return 57
  elseif store:full(store.active) then return 38 end
  return 36
end

local function drag(self,place)
  local store=self.store
  self:effect(sounds.pick)
  self:look(place)
  self:hideHand()
  self.selected,self.outlined=place,true
  self:lift(place)
  self:dimmed("party","all")
  self:single(place,false)
  self:say("side",0)
  self:say("hint",hint(self,place))
  if not self:menuOpen() then self:hide("back") end
  self:hide("menu")
  local each,state=self:lowering()
  local x,y=self:follow(each)
  local to=state()==2 and self:slotAt(x,y)
  -- Nobody is taken out for it here.
  local plan=to and not store:at(to) and not store:kept(place) and store:plan(place,to) or nil
  self.outlined=false
  self:launch(place,plan,plan~=nil)
  if plan then
    self:settle()
    self:land()
    self:clear(true)
    self.backLabel=62
    self:side(2)
    self:settle("side","back")
  else
    self:raise()
    self:show("menu")
    self:show("moves")
    self:settle("menu","side")
    self:land()
    self.outlined=true
  end
  self:dimmed("box","all")
  self:dimmed("party",false)
  self:effect(sounds.put)
  self:hush("hint")
  self:say("side",plan and 18 or 0)
  self:target(plan and 0 or 7)
  self:button()
  if plan then self:look(party) end
end

-- ------- the list

local function listUp(self)
  self.fold={k=10,shown=true}
  self.backLabel=76
  self:show("back")
  self:settle("back")
  self.titled=79
  self:show("title")
  self:settle("title")
  self.rowAt=self.store.trayBox%6
  self:grid(Grid.boxes,self.rowAt)
  self:pose("row")
  self:hush("low")
  self:tell("side",19)
end
local function foldUp(self)
  self.fold={closing=1}
  for i=1,4 do
    self.fold.closing=i
    self:wait()
  end
  self.fold=nil
end

-- A chooses at once, a touch only puts the hand on DEPOSIT IT HERE below.
-- True if a Box has been chosen, false after CANCEL.
local function pickBox(self)
  local store=self.store
  while true do
    local at=self:input()
    if at=="move" then
      self:effect(sounds.select)
      self:settle()
    elseif at==9 or at=="back" then
      self:pose("hand")
      self:effect(sounds.select)
      self:press("back")
      return false
    elseif at==6 or at==7 then
      self:effect(sounds.select)
      self:page(at==6 and -1 or 1)
      self:target(store.trayBox%6)
      self:button()
    elseif at then
      if at<=5 then store.trayBox=at+floor(store.trayBox/6)*6 end
      if at<=5 and self.touched then
        self:effect(sounds.decide)
        self.rowAt=at
        self:target(8,at,at)
        self:point(8)
        self:pose("hand")
      else
        self:pose("hand")
        self:effect(store:full(store.trayBox) and sounds.refuse or sounds.decide)
        if at==8 then self:press("title") end
        return true
      end
    end
  end
end

local function cancel(self)
  self:hideHand()
  self:hide("title")
  self:settle("title")
  self:hide("back")
  self:settle("back")
  foldUp(self)
  self:grid(Grid.deposit,7)
  self:pose("hand")
  self:hideHand()
  self.outlined=true
  self:dimmed("party",false)
  self:menuAgain()
end

local function store(self)
  local boxes,place=self.store,self.selected
  self:effect(sounds.decide)
  self:press("row2")
  self:hush("side")
  self:menuAway()
  local id=boxes:kept(place)
  if id then
    self:refuse(id)
    return self:menuAgain()
  end
  boxes.trayBox=boxes.active
  self:dimmed("party","all")
  self.outlined=false
  for k=0,10 do
    self.fold={k=k}
    self:wait()
  end
  while true do
    listUp(self)
    if not pickBox(self) then return cancel(self) end
    self:hideHand()
    self:hide("title")
    self:hide("back")
    self:settle("title","back")
    if not boxes:full(boxes.trayBox) then break end
    self:say("low",13)
    self:confirm()
  end
  self:dimmed("party",false)
  self:hush("side")
  foldUp(self)
  self:shift(21)
  self:settle("side")
  if boxes.trayBox~=boxes.active then
    self:offButton()
    self:roll(boxes.trayBox,boxes.active>boxes.trayBox and -1 or 1)
  end
  local _,slot=boxes:firstEmpty()
  self:launch(place,boxes:plan(place,slot))
  self.selected=nil
  self:settle()
  self:effect(sounds.put)
  self:land()
  self:dimmed("box","all")
  self:shift(2)
  self:settle("side")
  self:hide("back",true)
  self:buttonsIn()
  self:settle("back")
  self:grid(Grid.deposit,0)
  self:say("side",18)
  self:look(party)
  self:pose("hand")
end

function Deposit:deposit()
  while true do
    local at,touched=self:input("party")
    if touched then
      if self.store:at(at) then drag(self,at) else self:empty(at-party) end
    elseif at=="move" then
      if self.at<=6 then self:look(self.at+party) end
      self:effect(sounds.select)
      self:settle()
    elseif at==6 or at=="back" then
      if self:leaves(at=="back") then return end
    elseif at==7 then store(self)
    elseif at==11 then self:unchoose(true)
    elseif at and at>7 then
      self:effect(sounds.decide)
      self.returnTo=at
      if at==9 then self:hush("side") end
      self:press("row"..at-5)
      if at==8 then self:openSummary() elseif at==9 then self:mark() else self:letGo() end
    elseif at and self.store:at(at+party) then self:choose(at+party,7) end
  end
end

return Deposit
