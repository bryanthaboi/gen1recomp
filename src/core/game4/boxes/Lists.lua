-- The menu of a Box, from its name: another Box, a wallpaper or a name
-- (pc_box_states.c, S_BoxMenuInput on). The list lies on the tray.
local Grid = require("src.core.game4.boxes.Grid")
local Naming = require("src.core.game4.field.Naming")
local Steps = require("src.core.game4.boxes.Steps")
local Lists = {}
local floor = math.floor
local sounds = Steps.sounds

local function openOptions(self,at)
  self.titled=77
  self:show("options")
  self:settle("options")
  self:grid(Grid.menu,at)
  self:pose(at<=5 and "row" or "hand")
  self:tell("side",7)
end

local function open(self)
  local store=self.store
  self:hideHand()
  local at=store.active%6
  self.rowAt=at
  if self:menuOpen() then
    self:hide("menu")
    self:settle("menu")
  end
  self:buttonsOut()
  self:settle("party","tab","back")
  store.trayBox=store.active
  self:show("tray")
  self:settle("tray")
  self.backLabel=76
  self:show("back")
  self:settle("back")
  openOptions(self,at)
end
local function close(self)
  self:hideHand()
  self:hush("side")
  self:hide("back")
  self:settle("back")
  self:hide("options")
  self:settle("options")
  self:hide("tray")
  self:settle("tray")
  self:pose("hand")
  self:grid(self.mode==1 and Grid.withdraw or self.mode==3 and Grid.items or Grid.move,30)
  self:hideHand()
  self:buttonsIn()
  self:settle("party","tab","back")
  if self.mode==1 then self:say("side",18) end
  self.hand.shown=true
end

-- Somebody touched one, or pressed A on it: the hand goes on to the button
-- beneath, and comes back to the same place.
local function taken(self,at,to)
  self.rowAt=at
  self:target(to,at,at)
  self:point(to)
  self:pose("hand")
end

-- ------- wallpapers

local function putUp(self)
  -- Everything of the Box turns white, and comes back with the new one.
  for i=1,16 do
    self.white=i
    self:wait()
  end
  local store=self.store
  store:paper(store.active,self.paper)
  self:stale()
  for i=15,0,-1 do
    self.white=i
    self:wait()
  end
  self.white=nil
end
local function confirmPaper(self)
  local store=self.store
  self:pose("hand")
  if not store:unlocked(self.paper) or self.paper==store:wallpaper(store.trayBox) then
    self:effect(sounds.refuse)
    return self:press("title")
  end
  local other=store.trayBox~=store.active
  self:effect(other and sounds.select or sounds.decide)
  self:press("title")
  if other then self:jump() end
  putUp(self)
  self:button()
end

local function wallpapers(self)
  local store=self.store
  self:hush("side")
  self:hideHand()
  self:dimmed("box","all")
  self:hide("tray")
  self:settle("tray")
  self.paper=store:wallpaper(store.trayBox)
  self:hide("options")
  self:settle("options")
  self:show("papers")
  self:settle("papers")
  self.titled=78
  self:show("title")
  self:settle("title")
  self.rowAt=self.paper%4
  self:grid(Grid.papers,self.rowAt)
  self:pose("row")
  self:tell("side",10)
  while true do
    local at=self:input()
    if at=="move" then
      self:effect(sounds.select)
      self:settle()
    elseif at==7 or at=="back" then
      self:effect(sounds.select)
      self:pose("hand")
      self:press("back")
      break
    elseif at==6 then confirmPaper(self)
    elseif at==4 or at==5 then
      self:effect(sounds.select)
      self.paper=(self.paper+(at==4 and -4 or 4))%24
      self.arrow={at==4 and "previous" or "next",self.tick}
      self:target(self.paper%4)
      self:button()
    elseif at then
      self:effect(sounds.decide)
      self.paper=at+floor(self.paper/4)*4
      taken(self,at,6)
    end
  end
  self:hush("side")
  self:hideHand()
  self:plain("box")
  self:hide("title")
  self:settle("title")
  self:hide("papers")
  self:settle("papers")
  self:show("tray")
  self:settle("tray")
  openOptions(self,9)
  self.rowAt=store.trayBox%6
end

-- ------- names

-- Without a name the old one stays.
local function rename(self)
  local game,box=self.game,self.store.trayBox
  self:visit(function(done)
    local screen=Naming.new(game,"rival",nil,function() end)
    -- A Box may have eight letters, and its own question and picture.
    screen.kind="box"
    screen.prompt=game.dialogue:message(249,2)
    screen.max=8
    screen.onAccept=function()
      self.store:rename(box,table.concat(screen.name))
      done()
    end
    return screen
  end)
  self:grid(Grid.menu,10)
  self.rowAt=box%6
  self:veil(0)
end

-- S_BoxMenuInput
function Lists:boxMenu()
  self:effect(sounds.decide)
  self:clear(true)
  self.item=nil
  self:hush("side")
  open(self)
  local store=self.store
  while true do
    local at=self:input()
    if at=="move" then
      self:effect(sounds.select)
      self:settle()
    elseif at==11 or at=="back" then
      self:effect(sounds.select)
      self:pose("hand")
      self:press("back")
      return close(self)
    elseif at==10 then
      self:effect(sounds.decide)
      self:pose("hand")
      self:press("row5")
      rename(self)
    elseif at==9 then
      self:effect(sounds.decide)
      self:pose("hand")
      self:press("row4")
      wallpapers(self)
    elseif at==8 then
      self:pose("hand")
      local same=store.trayBox==store.active
      self:effect(same and sounds.refuse or sounds.select)
      self:press("title")
      if not same then self:jump() end
    elseif at==6 or at==7 then
      self:effect(sounds.select)
      self:page(at==6 and -1 or 1)
      self:target(store.trayBox%6)
      self:button()
    elseif at then
      self:effect(sounds.decide)
      store.trayBox=at+floor(store.trayBox/6)*6
      taken(self,at,8)
    end
  end
end

return Lists
