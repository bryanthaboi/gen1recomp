-- What can be done with whoever is chosen, apart from going elsewhere: the
-- summary, the held item, the marks, and letting it go (pc_box_states.c).
local Bag = require("src.core.game4.Bag")
local Forms = require("src.core.game4.Forms")
local Grid = require("src.core.game4.boxes.Grid")
local Inventory = require("src.core.game4.Inventory")
local Mail = require("src.core.game4.Mail")
local Markings = require("src.core.game4.Markings")
local Steps = require("src.core.game4.boxes.Steps")
local Storage = require("src.core.game4.boxes.Storage")
local Summary = require("src.core.game4.Summary")
local Actions = {}
local party, sounds = Storage.party, Steps.sounds

-- Another screen takes over. It fades by itself or is faded here.
function Actions:visit(open)
  self:veil(16)
  self.detail=open(function() self.detail=nil end)
  self.detail.audio,self.detail.game=self.game.audio,self.game
  repeat self:wait() until not self.detail
end

-- From the menu, from the tray, or while somebody is carried on it.
function Actions:openSummary(from)
  local store,place=self.store,self.selected
  local boxed,list=place<party,store.p.party
  if boxed then
    list={}
    for slot=0,Storage.capacity-1 do list[slot+1]=store:at(slot) end
  end
  local shown=place
  self:visit(function(done)
    return Summary.new(self.cart,store.p,list,place%party+1,function(slot)
      shown=slot-1+(boxed and 0 or party)
      done()
    end,{boxed=boxed,count=boxed and Storage.capacity or #list})
  end)
  if from~="carried" then self.selected=shown end
  self:look(shown)
  if from=="tray" then
    self.selected=nil
    self:grid(self.layout,shown)
    self:show("summary",true)
  else
    self:show("moves",true)
    if not from then
      self:target(self.returnTo)
      self:button()
      if self.mode<2 then self:say("side",0) end
    end
  end
  self:veil(0)
end

-- S_ReturnToActionMenu. restore ends what faded the others.
function Actions:menuAgain(restore)
  self:hush("low")
  if self.mode<2 then self:say("side",0) end
  if restore then
    if self.selected>=party then self:dimmed("party",false)
    else
      self.arrows=true
      self:dimmed("box",false)
    end
  end
  self:show("menu")
  self:settle("menu")
  self:button()
end
function Actions:menuAway()
  self:hideHand()
  self:hide("menu")
  self:settle("menu","moves")
end

-- The Bag only gives back what was picked: the messages are the Box's. See
-- Bag.taker.
function Actions:fromBag()
  local id
  local record=self.store:at(self.selected)
  self:visit(function(done)
    local bag=Bag.new(self.cart,self.player,done,record)
    bag.taker=function(item)
      id=item
      done()
    end
    return bag
  end)
  if not id then return end
  local wrong=id==Forms.GRISEOUS_ORB and record.species~=487
  if not wrong then
    Inventory.remove(self.player,id)
    self.store:hold(self.selected,id)
  end
  return id,wrong
end
function Actions:nowHolds(id,wrong)
  self:tell("low",wrong and 55 or 16,Inventory.name(self.cart,id))
  self:confirm()
end

-- HELD ITEM in MOVE POKÉMON: it goes to the Bag, or one comes from there.
function Actions:takeOrGive()
  local store,place=self.store,self.selected
  local record=store:at(place)
  local item=(record.item or 0)>0 and record.item
  if record.egg or item and Mail.is(item) then
    self:menuAway()
    self:refuse(record.egg and 34 or 24)
    return self:menuAgain()
  elseif not item then
    local id,wrong=self:fromBag()
    self:look(place)
    self:show("moves",true)
    if id then
      self:hide("menu",true)
      self:hideHand()
    end
    self:veil(0)
    if not id then return end
    self:nowHolds(id,wrong)
    return self:menuAgain()
  end
  self:hideHand()
  self:hide("menu",true)
  local name=Inventory.name(self.cart,item)
  self:tell("low",23,name)
  if self:ask() then
    if Inventory.add(self.player,item) then
      self:tell("low",15,name)
      store:hold(place,nil)
      -- Only the item's name is written anew.
      self.shownAt=self.tick
    else
      self:effect(sounds.refuse)
      self:tell("low",14)
    end
    self:confirm()
  end
  self:menuAgain()
end

-- MARKING has a panel of its own, see Markings.lua for what it holds.
function Actions:mark()
  local place,layout,at=self.selected,self.layout,self.returnTo
  if self.mode<2 then self:hush("side") end
  self:menuAway()
  self.marking=Markings.menu(self.store:at(place))
  self:show("marks")
  self:settle("marks")
  self:grid(Grid.marks,0)
  self:dimmed("box","all")
  self:dimmed("party","all")
  self:single(place,false)
  self:tell("top",35)
  while true do
    local to=self:input()
    if to=="move" then
      self:effect(sounds.select)
      self:settle()
    elseif to==7 or to=="back" then
      self:effect(sounds.select)
      self:press("cancel")
      break
    elseif to then
      self:effect((self.marking:pick(to)))
      if to==6 then
        self:press("confirm")
        break
      end
    end
  end
  self:grid(layout,at)
  self:hideHand()
  self:hush("top")
  -- Beside the party's panel the Box stays faint.
  if place<party then self:dimmed("box",false) end
  self:dimmed("party",false)
  self:hide("marks")
  self:settle("marks")
  self.marking=nil
  self:menuAgain()
end

-- ------- RELEASE

local function gone(self)
  local place=self.selected
  self:say("low",3)
  self:confirm()
  self:say("low",4)
  self:confirm()
  self.shrink=nil
  if place<party then
    self.store:release(place)
    self:stale()
    self:hush("low")
    self:clear(true)
    if self.mode==1 then self:say("side",18) end
    self:buttonsIn()
    self:target(place)
    self:button()
    self.arrows=true
    self:dimmed("box",false)
    self:settle("party","tab","back")
    return
  end
  -- The others close the gap.
  local plan={}
  for i=place+1,party+#self.store.p.party-1 do plan[#plan+1]={i,i-1} end
  self:launch(place,plan)
  self.store:release(place)
  self:hush("low")
  self:clear()
  self:buttonsIn()
  self:dimmed("party",false)
  self:settle()
  self.flight=nil
  self:look(place)
  self:target(place-party)
  self:button()
  self.selected=nil
  self:settle("back")
  if self.mode==0 then self:say("side",18) end
end

function Actions:letGo()
  local place=self.selected
  local record=self.store:at(place)
  self:menuAway()
  local id
  if place>=party then
    self:dimmed("party","all")
    id=self.store:kept(place)
  else
    self.arrows=false
    self:dimmed("box","all")
  end
  self:single(place,false)
  if not id and record.egg then id=31 end
  if id then
    self:refuse(id)
    return self:menuAgain(true)
  end
  self:say("low",2)
  if not self:ask(true) then return self:menuAgain(true) end
  self.outlined=false
  self:hush("low")
  self:hide("moves")
  -- It gets smaller while the others are looked through for its moves.
  self.shrink={record=record,scale=1}
  for i=1,40 do
    self.shrink.scale=1-i/40
    self:wait()
  end
  if not self.store:needed(place) then return gone(self) end
  for i=1,20 do
    self.shrink.scale=i/20
    self:wait()
  end
  self.shrink=nil
  self.outlined=true
  self:show("moves")
  self:say("low",32)
  self:confirm()
  self:say("low",33)
  self:confirm()
  self:settle("moves")
  self:menuAgain(true)
end

return Actions
