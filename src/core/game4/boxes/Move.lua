-- MOVE POKÉMON: the Box, and the party on its panel. The tray that leads to
-- the other Boxes is in Tray.lua (pc_box_states.c, S_MoveModeInput on).
local Grid = require("src.core.game4.boxes.Grid")
local Mail = require("src.core.game4.Mail")
local Steps = require("src.core.game4.boxes.Steps")
local Storage = require("src.core.game4.boxes.Storage")
local Move = {}
local party = Storage.party
local sounds = Steps.sounds

-- The panels of whoever is chosen come back after a drag.
local function menuIn(self)
  self:show("menu")
  self:show("moves")
end

-- Somebody of the Box is touched and may be dragged elsewhere in it.
local function dragInBox(self,place)
  self:effect(sounds.pick)
  self:look(place)
  self:hideHand()
  self.selected,self.outlined=place,true
  self:lift(place)
  if not self:menuOpen() then self:buttonsOut() end
  self:hide("menu")
  local x,y=self:follow()
  local plan=self.store:plan(place,self:slotAt(x,y))
  self.outlined=false
  if plan then self.selected=plan[1][2] end
  self:launch(place,plan)
  menuIn(self)
  self:settle("menu","party","tab","back")
  self:effect(sounds.put)
  self:land()
  self.outlined=true
  self:target(36)
  self:button()
end

-- The panel is lowered once the stylus leaves it, and shows the Box.
function Move:lowering(first)
  local state=0
  return function(x,y)
    if state==1 and not self:moving("side") then
      state=2
      if first then first() end
    elseif state==0 and not self:moving("menu") and not self:moving("exit") and not self:moving("back")
      and (x<16 or y<48 or x>=104) then
      state=1
      self:sink()
    end
  end,function() return state end
end

local function hint(self,place)
  local record=self.store:at(place)
  if not self.store:othersReady(place) and self.store:hatched(self.store.active)==0 then return 58
  elseif Mail.is(record.item) then return 56
  elseif record.capsule then return 57 end
  return 36
end

local function dragMember(self,place)
  self:effect(sounds.pick)
  self:look(place)
  self:hideHand()
  self.selected,self.outlined=place,true
  self:lift(place)
  self:say("hint",hint(self,place))
  self:hide("menu")
  if not self:menuOpen() then self:hide("back") end
  local each,state=self:lowering(function() self:dimmed("box",false) end)
  local x,y=self:follow(each)
  local store=self.store
  local to
  if state()==2 then to=self:slotAt(x,y) else to=self:dropAt("partyDrops",party,x,y) end
  local plan=store:plan(place,to)
  local left=plan and plan[1][2]<party
  self.outlined=false
  if left then
    -- Into the Box. Alone it goes first, and the panel follows.
    local alone=not store:at(plan[1][2])
    self:launch(place,plan,alone)
    if alone then
      self:settle()
      self:land()
    end
    self:look()
    self.backLabel=76
    self:side(2)
    self:settle("side","back")
    if not alone then self:land() end
    self.selected=nil
  else
    if plan then self.selected=plan[1][2] end
    self:launch(place,plan)
    self:raise()
    menuIn(self)
    self:settle("menu","side")
    self:land()
    self.outlined=true
  end
  self:dimmed("box","all")
  self:hush("hint")
  self:effect(sounds.put)
  self:target(left and place-party or 8)
  self:button()
  if left then self:look(place) end
end

-- ------- the panel

function Move:openParty(layout)
  self:clear(true)
  self.partyOpen,self.arrows=true,false
  self:dimmed("box","all")
  self:hideHand()
  self:buttonsOut()
  self:settle("party","tab","back")
  self.sideLabel,self.backLabel=74,76
  self:side(2)
  self:settle("side","back")
  self:look(party)
  self:grid(layout,0)
end
function Move:closeParty(layout)
  self:effect(1587)
  self:press("back")
  self:clear(true)
  self.partyOpen=false
  self:hideHand()
  if self:menuOpen() then
    self:hide("menu")
    self:settle("menu")
  end
  self:sideOut()
  self:settle("side","back")
  self.arrows=true
  self:plain("box")
  self:grid(layout,33)
  self:buttonsIn()
  self:settle("party","tab","back")
end

-- What the rows of the menu do. from is the first of them.
local function row(self,at,from)
  local what=at-from+1
  self:effect(sounds.decide)
  self:press("row"..what)
  if what==1 then return true end
  self.returnTo=at
  if what==2 then self:openSummary()
  elseif what==3 then self:takeOrGive()
  elseif what==4 then self:mark()
  else self:letGo() end
end

function Move:members()
  self:openParty(Grid.party)
  while true do
    local at,touched=self:input("party")
    if touched then
      if self.store:at(at) then dragMember(self,at) else self:empty(at-party) end
    elseif at=="move" then self:passed(8,"party")
    elseif at==6 then
      self:effect(sounds.decide)
      self:press("side")
      self:clear(true)
      self:tray(0)
    elseif at==7 or at=="back" then return self:closeParty(Grid.move)
    elseif at==13 then self:unchoose(true)
    elseif at and at>=8 then
      local carry=not self.touched
      if row(self,at,8) then
        self.outlined=false
        self:tray(self.selected,carry)
      end
    elseif at and self.store:at(at+party) then self:choose(at+party,8) end
  end
end

-- S_MoveModeInput
function Move:rearrange()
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
      self:members()
    elseif at==34 then
      self:effect(1586)
      self:press("tab")
      self:clear(true)
      self:tray(0)
    elseif at==35 or at=="back" then
      if self:leaves(at=="back") then return end
    elseif at==41 then self:unchoose(true)
    elseif at and at>=36 then
      local carry=not self.touched
      if row(self,at,36) then
        self.outlined=false
        self:tray(self.selected,carry)
      end
    elseif at and self.store:at(at) then self:choose(at,36) end
  end
end

return Move
