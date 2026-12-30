-- WITHDRAW POKÉMON: from the Box to the end of the party, whose panel only
-- shows up while somebody goes there (pc_box_states.c, S_WithdrawInput on).
local Steps = require("src.core.game4.boxes.Steps")
local Storage = require("src.core.game4.boxes.Storage")
local Withdraw = {}
local party = Storage.party
local sounds = Steps.sounds

local function back(self,at)
  self:clear(true)
  self:sideOut()
  self:settle("side")
  self:buttonsIn()
  self:settle("back")
  self:say("side",18)
  self:target(at)
  self:button()
end

local function drag(self,place)
  local store=self.store
  self:effect(sounds.pick)
  self:look(place)
  self:hideHand()
  self.selected,self.outlined=place,true
  self:lift(place)
  self:dimmed("box","all")
  self:dimmed("party","all")
  self:single(place,false)
  self:say("side",0)
  self:say("hint",#store.p.party<6 and 37 or 39)
  if not self:menuOpen() then self:hide("back") end
  self:hide("menu")
  -- The panel comes once the stylus is further away.
  local state=0
  local u,v=self:home(place)
  local x,y=self:follow(function(x,y)
    if state==1 and not self:moving("side") then state=2
    elseif state==0 and not self:moving("menu") and not self:moving("exit") and not self:moving("back")
      and (x<u-16 or x>=u+16 or y<v-16 or y>=v+16) then
      state=1
      self:side(21)
    end
  end)
  local to=state==2 and self:dropAt("trayPartyDrops",party,x,y)
  local plan=to and not store:at(to) and store:plan(place,to)
  self.outlined=false
  self:launch(place,plan or nil)
  if plan then
    self:settle()
    self:land()
    self.selected=nil
    self:sideOut()
    self:settle("side")
    self:clear()
    self:buttonsIn()
    self:settle("back")
  else
    if state>0 then self:sideOut() end
    self:settle("side")
    self:show("menu")
    self:show("moves")
    self:settle("menu")
    self:land()
    self.outlined=true
  end
  self:dimmed("box",false)
  self:dimmed("party",false)
  self:effect(sounds.put)
  self:hush("hint")
  self:say("side",plan and 18 or 0)
  self:target(plan and place or 34)
  self:button()
end

local function take(self)
  local store,place=self.store,self.selected
  local full=#store.p.party==6
  self:effect(full and sounds.refuse or sounds.decide)
  self:press("row2")
  self:hideHand()
  if full then
    self:hide("menu",true)
    self:say("low",5)
    self:confirm()
    return self:menuAgain()
  end
  self:hush("side")
  self:hide("menu")
  self:hide("moves")
  self:settle("menu")
  self:side(21)
  self:settle("side")
  self.outlined=false
  self:launch(place,store:plan(place,party+#store.p.party))
  self:settle()
  self:effect(sounds.put)
  self:land()
  back(self,place)
end

function Withdraw:withdraw()
  while true do
    local at,touched=self:input("box")
    if touched then
      if self.store:at(at) then drag(self,at) else self:empty(at) end
    elseif at=="move" then self:passed(34,"box")
    elseif at=="left" or at=="right" then self:turnBox(at=="left" and -1 or 1)
    elseif at==31 or at==32 then self:turnBox(at==31 and -1 or 1,true)
    elseif at==30 then self:boxMenu()
    elseif at==33 or at=="back" then
      if self:leaves(at=="back") then return end
    elseif at==34 then take(self)
    elseif at==38 then self:unchoose(true)
    elseif at and at>34 then
      self:effect(sounds.decide)
      self.returnTo=at
      if at==36 then self:hush("side") end
      self:press("row"..at-32)
      if at==35 then self:openSummary() elseif at==36 then self:mark() else self:letGo() end
    elseif at and self.store:at(at) then self:choose(at,34) end
  end
end

return Withdraw
