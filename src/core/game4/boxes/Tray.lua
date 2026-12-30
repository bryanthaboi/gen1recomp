-- The tray with the Boxes that slides down over the party and the open Box.
-- Whoever is on the board can be carried to another Box on it. The items use
-- it too (pc_box_states.c, S_SetupBoxTrayInput on).
local Grid = require("src.core.game4.boxes.Grid")
local Steps = require("src.core.game4.boxes.Steps")
local Storage = require("src.core.game4.boxes.Storage")
local Tray = {}
local floor = math.floor
local party, row = Storage.party, Storage.row
local sounds = Steps.sounds

function Tray:column() return 37+self.store.trayBox%6 end

-- Either of the two buttons on the left.
function Tray:aside()
  if self:shown("change") then self:hide("change") elseif self:shown("summary") then self:hide("summary") end
end
local function asideNow(self)
  self:aside()
  self:settle("change","summary")
end

-- A or B with the hand: down four steps, and up again with the picture.
function Tray:grasp(thing)
  self:pose("press")
  self:wait(4,function() self.hand.y=self.hand.y+2 end)
  self:pose("hold")
  self:wait(4,function()
    self.hand.y=self.hand.y-2
    thing.y=thing.y-2
  end)
end

local function pickUp(self,place,quiet)
  self.selected,self.outlined=place,false
  self:lift(place)
  if not quiet then self:show("moves") end
  self:grasp(self.lifted)
  self.carry="mon"
end

-- Why one that was let go went back where it was: messages of bank 25. The
-- letter counts first here.
local function reason(self,place,to)
  if place>=party then
    local id=self.store:kept(place)
    if id==6 then
      local record=self.store:at(place)
      if require("src.core.game4.Mail").is(record.item) then id=30 elseif record.capsule then id=29 end
    end
    if id then return id end
  end
  if to and to>=row and to-row+floor(self.store.trayBox/6)*6~=self.store.active then return 13 end
end
local function resume(self,id)
  self:refuse(id)
  self:hush("low")
  self:button()
end

-- What is told while it falls: whoever stays under the hand.
local function dropInfo(self,to)
  local store,from=self.store,self.selected
  local gone
  if not to then
    if self.at<36 then gone=not self:look(self.at) else gone=true end
  elseif to<party then gone=false
  elseif to<row then
    local count=#store.p.party
    gone=from<party and to-party>count or from>=party and to-party>=count
  else
    store.trayBox=to-row+floor(store.trayBox/6)*6
    gone=not (from>=party and store:kept(from)) and (store.trayBox==store.active or not store:full(store.trayBox))
  end
  if gone then
    self:clear()
    self:hide("summary")
  else self:hide("moves") end
end
local function drop(self,to)
  local from=self.selected
  if to and to>=37 then to=to-37+row end
  self.lifted.x,self.lifted.y=self.hand.x,self.hand.y+4
  dropInfo(self,to)
  self.carry=nil
  self:pose("press")
  local plan=self.store:plan(from,to)
  self:launch(from,plan)
  if plan and plan[1][2]<row then self.selected=plan[1][2] end
  self:settle()
  self:land()
  self:effect(sounds.put)
  if to and not plan and self.at~=from then
    local id=reason(self,from,to)
    if id then
      self:target(from)
      self:offButton()
      self:pose("hand")
      return resume(self,id)
    end
    self:look(self.at)
  end
  self:pose(self.at>=37 and self.at<=42 and "row" or "hand")
end

-- Until it is let go: B puts it back.
local function carried(self)
  while self.carry do
    local at=self:input()
    if at=="summary" then
      self:effect(sounds.decide)
      self:press("summary")
      self:openSummary("carried")
    elseif at=="move" then
      self:effect(sounds.select)
      self:settle()
    elseif at=="back" or at==36 or at and not self.buttons then drop(self)
    elseif at then drop(self,at) end
  end
end

local function drag(self,place)
  self:effect(sounds.pick)
  self:look(place)
  self:hideHand()
  self.selected,self.outlined=place,true
  self:lift(place)
  self:aside()
  self:show("moves")
  local x,y=self:follow()
  local store=self.store
  local to=self:dropAt("trays",row,x,y) or self:slotAt(x,y) or self:dropAt("trayPartyDrops",party,x,y)
  local plan=store:plan(place,to)
  local boxed=plan and plan[1][2]>=row
  local last=place-party>=#store.p.party-1
  self.outlined=false
  if plan and not boxed then self.selected=plan[1][2] end
  self:launch(place,plan)
  self:hide("moves")
  repeat self:wait() until not self:moving("change") and not self:moving("summary")
  if not boxed or place>=party and not last then self:show("summary") end
  self:settle("summary")
  self:land()
  self:effect(sounds.put)
  self:target(self.selected)
  if not store:at(self.selected) then self:clear()
  elseif boxed then self:look(self.selected)
  elseif not plan and to~=place then
    local id=reason(self,place,to)
    if id then return resume(self,id) end
  end
  self:button()
end

-- A Box of the row is picked. Another one than the open one can be opened.
local function pickBox(self,column)
  local store=self.store
  store.trayBox=column+floor(store.trayBox/6)*6
  if store.trayBox==store.active then
    self:target(self:column())
    self:button()
    self:pose("row")
    if self:shown("change") or self:shown("summary") then asideNow(self) end
    return
  end
  self:target(45)
  self:point(45)
  self:pose("hand")
  if self:shown("change") then return end
  self:hide("summary")
  self:settle("summary")
  self:show("change")
  self:settle("change")
end
-- UpdateScrollTo...: to the Box that is picked in the list. It comes from the
-- side where it is in the list.
function Tray:jump()
  local store=self.store
  self:hideHand()
  self:roll(store.trayBox,store.active>store.trayBox and -1 or 1)
end

function Tray:page(way)
  local store=self.store
  store.trayBox=(store.trayBox+way*6)%Storage.boxes
  self.arrow={way>0 and "next" or "previous",self.tick}
end

-- Everything that is not on a slot. True when the tray is to be closed.
function Tray:trayInput(at)
  if at=="move" then
    if self.at<=36 and self:look(self.at) then
      if not self:shown("summary") then self:show("summary") end
    else
      if self.at>36 then self:clear() end
      if self:shown("summary") then self:hide("summary") end
    end
    self:effect(sounds.select)
    self:settle()
  elseif at==36 or at=="back" and not self:shown("change") then
    self:effect(1587)
    self:pose("hand")
    self:press("side")
    self:clear(true)
    return true
  elseif at=="back" then
    self:effect(sounds.select)
    self:target(self:column())
    self:button()
    asideNow(self)
  elseif at=="summary" then
    if not self.store:at(self.at) then return end
    self:effect(sounds.decide)
    self.selected=self.at
    self:press("summary")
    self:openSummary("tray")
  elseif at==45 then
    self:effect(sounds.select)
    self:target(self:column())
    self:press("change")
    self:hide("change")
    self:jump()
  elseif at>=43 then
    self:effect(sounds.select)
    self:clear(true)
    self:page(at==43 and -1 or 1)
    self:target(self:column())
    self:button()
    asideNow(self)
  else
    self:effect(sounds.decide)
    self:clear(true)
    pickBox(self,at-37)
  end
end
-- An empty slot is touched.
function Tray:trayEmpty(at)
  self:clear()
  self:target(at)
  self:button()
  asideNow(self)
end

local function open(self,from)
  local store,there=self.store,self.store:at(from)
  self:hideHand()
  if self.partyOpen then
    self.selected=nil
    self:shift(21,not self:menuOpen())
    self:hide("menu")
    self:settle("side","back","menu")
    self.sideLabel=75
    self:plain("box")
    if there then self:show("summary") end
    store.trayBox=store.active
    self:show("tray")
    self:settle("tray")
    return
  end
  if self:menuOpen() then
    self.selected=nil
    self:hide("menu")
    self:settle("menu")
  end
  self:buttonsOut()
  self:settle("party","tab","back")
  store.trayBox=store.active
  self:show("tray")
  self:settle("tray")
  self.sideLabel=75
  self:side(21)
  if there then self:show("summary") end
  self:settle("side")
end
local function close(self)
  self:pose("hand")
  self:hideHand()
  if self:shown("change") or self:shown("summary") then asideNow(self) end
  self:hide("tray")
  self:settle("tray")
  self.selected=nil
  if self.partyOpen then
    self:dimmed("box","all")
    self:shift(2,true)
    self:settle("side","back")
    self.sideLabel=74
    self:grid(self.mode==3 and Grid.partyItems or Grid.party,0)
    self:look(party)
    return
  end
  self:sideOut()
  self:settle("side")
  self:grid(self.mode==3 and Grid.items or Grid.move,34)
  self:buttonsIn()
  self:settle("party","tab","back")
end

-- from is where the hand begins. With carry it takes along who is there.
function Tray:tray(from,carry)
  open(self,from)
  self.rowAt=self:column()
  self:grid(Grid.tray,from)
  if self.mode==3 then
    self:look(from)
    self:trayItems()
    return close(self)
  end
  if carry then
    pickUp(self,from,true)
    carried(self)
  else self:look(from) end
  while true do
    local at,touched=self:input("tray")
    if touched then
      if self.store:at(at) then drag(self,at) else self:trayEmpty(at) end
    elseif type(at)=="number" and at<36 then
      if self.store:at(at) then
        self:effect(sounds.pick)
        self:look(at)
        pickUp(self,at)
        carried(self)
      end
    elseif at and self:trayInput(at) then break end
  end
  close(self)
end

return Tray
