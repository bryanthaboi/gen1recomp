-- What the four ways of using the Boxes share: choosing somebody and letting
-- go again, turning to the next Box, following the stylus and leaving
-- (pc_box_states.c).
local Grid = require("src.core.game4.boxes.Grid")
local Storage = require("src.core.game4.boxes.Storage")
local Steps = {}
local party = Storage.party
local select, decide, login, logoff = 1500, 1501, 1548, 1549
local pick, put, refuse = 1515, 1514, 1523

function Steps:named(record)
  if record.egg then return self.game.dialogue:message(237,494) end
  return record.nickname or self.game.dialogue:message(237,record.species)
end
-- A message about whoever is chosen.
function Steps:say(window,id)
  local record=self.selected and self.store:at(self.selected)
  self:tell(window,id,record and self:named(record) or nil)
end
-- One that has to be read, with the sound of a refusal.
function Steps:refuse(id)
  self:effect(refuse)
  self:say("low",id)
  self:confirm()
end

-- The six steps of a fade.
function Steps:veil(to)
  local from=self.dark
  for i=1,6 do
    self.dark=from+(to-from)*i/6
    self:wait()
  end
end

-- Those who can't be picked now are faint. While items are moved these are
-- the ones that hold none.
function Steps:plain(group)
  self:dimmed(group,self.mode==3 and "item" or false)
end
function Steps:hideHand() self.hand.shown=false end

-- Where the hand is for a place, in the layouts with the party's panel.
local function spot(place) return place>=party and place-party or place end
Steps.spotOf=spot

-- Somebody is chosen with A: the buttons leave, then the menu comes and the
-- hand goes to its first row.
function Steps:choose(place,at)
  self:effect(decide)
  self:look(place)
  self.selected,self.outlined=place,self.mode~=3
  if self.mode<2 then self:say("side",0) end
  self:buttonsOut()
  if self.mode==3 then self:reveal(place) else self:show("moves") end
  self:settle("party","tab","back")
  self:show("menu")
  self:slideTo(at)
  self:target(at)
  self:settle("menu")
  if self.item then self.item.outlined=true end
end
-- And let go: the other way round. The hand returns to whoever it was.
function Steps:unchoose(flash)
  local at=spot(self.selected)
  if flash then
    self:effect(select)
    self:press("exit")
  end
  self:slideTo(at)
  self:target(at)
  self:hide("menu")
  if self.mode==3 then self:conceal() else self:hide("moves") end
  self.outlined=false
  self:settle("menu")
  self:itemWait()
  self:buttonsIn()
  self:settle("party","tab","back")
  if self.mode<2 then self:say("side",18) end
end

-- A touched slot that is empty.
function Steps:empty(at)
  if self:menuOpen() then return self:unchoose() end
  self:target(at)
  self:button()
  self:clear()
end

-- The hand went on. first is the first row of the menu.
function Steps:passed(first,group)
  local at=self.at
  if group=="party" and at<=5 then self:look(at+party)
  elseif group=="box" and at<party then self:look(at)
  elseif at<first then self:clear() end
  self:effect(select)
  self:settle()
end

-- To the next Box or the one before, from its name.
function Steps:turnBox(way,touched)
  self:effect(select)
  self:clear(true)
  if self.mode==3 then self.item=nil end
  if touched then self:hideHand() end
  self:target(30)
  if self.mode<2 then self:say("side",18) end
  if self:menuOpen() then
    self:hide("menu")
    if self.mode>=2 then
      self:show("party")
      self:show("tab")
    end
  end
  self.turn={way>0 and "next" or "previous",self.tick}
  self:roll((self.store.active+way)%Storage.boxes,way)
  self.turn=nil
end

-- Somebody or something goes where the stylus is. each may look at the place
-- too. Gives where it was let go.
function Steps:follow(each)
  local x,y=self.stylus.x,self.stylus.y
  while true do
    self:wait()
    local u,v=self:dragged()
    if not u then return x,y end
    x,y=u,v
    if self.mode==3 then self.item.x,self.item.y=x,y
    else self.lifted.x,self.lifted.y=x,y-8 end
    if each then each(x,y) end
  end
end

-- S_AskExit after RETURN, S_AskContinue after B. True once it is over.
function Steps:leaves(back)
  self:effect(decide)
  if not back then self:clear() end
  self:press("back")
  self:hideHand()
  self:tell("low",back and 12 or 11)
  if self.mode==0 then self:dimmed("party","all")
  else
    self.arrows=false
    self:dimmed("box","all")
  end
  if self:ask()~=(back==true) then
    self:effect(logoff)
    self:veil(16)
    return true
  end
  self:hush("low")
  self:button()
  if self.mode==0 then self:plain("party")
  else
    self.arrows=true
    self:plain("box")
  end
  if self.mode<2 then self:say("side",18) end
end

-- S_Start: what each way of using it begins with.
local layouts={[0]=Grid.deposit,Grid.withdraw,Grid.move,Grid.items}
function Steps:main()
  self:effect(login)
  local mode=self.mode
  self:grid(layouts[mode],0)
  if mode==0 then
    self:side(2,true)
    self.arrows=false
    self:dimmed("box","all")
  end
  self:buttonsIn(true)
  if mode==3 then self:plain("box") end
  if mode<2 then self:say("side",18) end
  self:look(mode==0 and party or 0)
  self:veil(0)
  if mode==0 then self:deposit() elseif mode==1 then self:withdraw()
  elseif mode==2 then self:rearrange() else self:handOut() end
  self.closed=true
  self.onClose()
end

Steps.sounds={select=select,decide=decide,pick=pick,put=put,refuse=refuse}
return Steps
