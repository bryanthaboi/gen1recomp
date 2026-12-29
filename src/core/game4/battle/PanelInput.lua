-- Navigation and hitboxes share one set of native DS rectangles.
local DSMenus = require("src.mods.DSMenus")
local DSMechanics = require("src.mods.DSMechanics")
local Inventory = require("src.core.game4.Inventory")
local Medicine = require("src.core.game4.battle.Medicine")
local Widgets = require("src.core.game4.battle.Widgets")
local Roster = require("src.core.game4.battle.Roster")
local Panels = {}
Panels.__index = Panels

local floor = math.floor
-- MoveIsHM (all 8 Gen IV HMs: Cut, Fly, Surf, Strength, Waterfall, Rock Smash, Whirlpool, Rock Climb).
local hmMoves = {[15]=true,[19]=true,[57]=true,[70]=true,[127]=true,[249]=true,[250]=true,[431]=true}
local back = {216,152,40,40}
local previous,following = {0,152,40,40},{40,152,40,40}
local moves={{0,48,128,48},{128,48,128,48},{0,96,128,48},{128,96,128,48}}
local buttons={
  bag={{0,8,128,72},{128,8,128,72},{0,80,128,72},{128,80,128,72},{0,152,208,40},back},
  party={},pocket={},item={{0,152,208,40},back},
  shift={{8,8,240,136},{0,152,104,40},{104,152,104,40},back},
  summary={previous,following,{96,152,104,40},back},
  moves={moves[1],moves[2],moves[3],moves[4],previous,following,{96,152,104,40},back},
  detail={{88,152,40,16},{128,152,40,16},{88,168,40,16},{128,168,40,16},back},
  restore={moves[1],moves[2],moves[3],moves[4],back},
  learn={moves[1],moves[2],moves[3],moves[4],{64,144,128,48},back},
  forget={{0,152,208,40},back},
}
for i=0,5 do
  local x,y=i%2*128,floor(i/2)*48
  buttons.party[i+1]={x,y+i%2*8,128,48}
  buttons.pocket[i+1]={x,y+8,128,48}
end
buttons.party[7]=back
buttons.pocket[7],buttons.pocket[8],buttons.pocket[9]=previous,following,back
Panels.buttons=buttons

-- Where up, down, left and right lead from each button (the DpadMenuBox
-- tables). A negative number goes back to the button the cursor came from, or
-- to that one if it came some other way.
local links={
  bag={{1,3,1,2},{2,4,1,2},{1,5,3,4},{2,6,3,4},{3,5,5,6},{-4,6,5,6}},
  pocket={{1,3,1,2},{2,4,1,2},{1,5,3,4},{2,6,3,4},{3,9,5,6},{4,9,5,6},[9]={-6,9,9,9}},
  item={{1,1,1,2},{2,2,1,2}},
  party={{7,3,7,2},{5,4,1,3},{1,5,2,4},{2,6,3,5},{3,2,4,6},{4,7,5,7},{6,1,6,1}},
  shift={{1,-2,1,1},{1,2,2,3},{1,3,2,4},{1,4,3,4}},
  summary={{1,1,1,2},{2,2,1,3},{3,3,2,4},{4,4,3,4}},
  moves={{1,3,1,2},{2,4,1,2},{1,-5,3,4},{2,-8,3,4},{3,5,5,6},{3,6,5,7},{4,7,6,8},{4,8,7,8}},
  detail={{1,3,1,2},{2,4,1,5},{1,3,3,4},{2,4,3,5},{5,5,-4,5}},
  restore={{1,3,1,2},{2,4,1,2},{1,5,3,4},{2,5,3,4},{-4,5,5,5}},
  learn={{1,3,1,2},{2,4,1,2},{1,5,3,4},{2,6,3,4},{3,5,5,6},{4,6,5,6}},
  forget={{1,1,1,2},{2,2,1,2}},
}
-- What gives back the PP of one move, and of all of them.
local restores={[38]="one",[39]="one",[154]="one",[40]="all",[41]="all"}

-- In battle the party is in its battle order: those that are out come first. In
-- the Battle Frontier the partner's stand between them.
local function lineup(battle,player)
  local records,order,theirs={},{},{}
  local lists=battle:lineup(1)
  for i,record in ipairs(lists[1]) do
    local at=battle.partner and battle.frontier and 2*i-1 or i
    records[at]=record
    for index,other in ipairs(player.party) do if other==record then order[at]=index end end
  end
  for i,mon in ipairs(battle.partner and battle.frontier and lists[2] or {}) do records[2*i],theirs[2*i]=mon,true end
  return records,order,theirs
end

function Panels.new(cart,player,kind,onClose,battle)
  local records=player.party or (player.species or player.starter) and {player} or {}
  local order,theirs={},{}
  if battle and battle.lineup and player.party==battle.player.party then records,order,theirs=lineup(battle,player)
  else for i in ipairs(records) do order[i]=i end end
  local mons={}
  for i,r in pairs(records) do
    mons[i]=theirs[i] and r or Roster.mon(cart,r)
    if not theirs[i] then
      -- What is shown stays until an item is seen to work.
      local pp={}
      for key,n in pairs(mons[i].pp) do pp[key]=n end
      mons[i].pp=pp
    end
  end
  local forced=kind=="forced"
  local self=setmetatable({
    cart=cart,player=player,page=forced and "party" or kind,onClose=onClose,battle=battle,
    mons=mons,records=records,order=order,theirs=theirs,selected=1,forced=forced,
    cursor=1,moveSlot=1,time=0,screens={},
  },Panels)
  if kind=="bag" then self:_openBag()
  elseif kind=="party" and next(mons)==nil then self.cursor=7
  elseif battle and battle.double and not battle.partner and (kind=="party" or forced) then
    -- The cursor is on the one it is about.
    self.selected=forced and (battle.replaceSlot or battle.pivotSlot) or battle.commandSlot or 1
    self.cursor=self.selected
  end
  self.mon=mons[self.selected]
  return self
end

-- Where the party member with that number is in the list.
function Panels:place(index)
  for at,i in pairs(self.order) do if i==index then return at end end
end

function Panels:_go(page,cursor)
  self.page,self.cursor,self.last=page,cursor or 1,nil
end

-- HP and PP that an item gave back are counted up, one every frame, and then
-- comes the message.
function Panels:update(dt)
  self.time=self.time+dt
  local rise=self.rise
  if not rise then return end
  rise.time=rise.time+dt*30
  while self.rise and rise.time+1e-6>=1 do
    rise.time=rise.time-1
    local mon,more=rise.mon,false
    if mon.hp<rise.hp then mon.hp,more=mon.hp+1,true end
    for key,pp in pairs(rise.pp) do
      if (mon.pp[key] or pp)<pp then mon.pp[key],more=mon.pp[key]+1,true end
    end
    if not more then
      self.rise,self.notice,self.named,self.follow=nil,rise.notice,rise.named,rise.follow
    end
  end
end

function Panels:_raise(record,notice,named,follow)
  local mon,new=self.mon,Roster.mon(self.cart,record)
  if restores[self.medicine]=="all" then self:_go("restore") end
  mon.status=new.status
  self.rise={mon=mon,hp=new.hp,pp=new.pp,notice=notice,named=named,follow=follow,time=0}
end

function Panels:_close()
  local page=self.page
  if page=="forget" then self:_go("learn",self.forget)
  elseif page=="pocket" then self:_go("bag",self.pocket)
  elseif page=="item" then self:_go("pocket",self.places[self.pocket].slot)
  elseif page=="party" and self.medicine then self:_openBag()
  elseif page=="summary" or page=="moves" then
    -- To the button it was opened with.
    if self.battle then self:_go("shift",page=="summary" and 2 or 3) else self:_go("party",self.selected) end
  elseif page=="detail" then self:_go("moves",self.moveSlot)
  elseif page=="shift" or page=="restore" then self:_go("party",self.selected)
  elseif not self.forced and self.onClose then self.onClose() end
end

-- The Bag starts at the pocket that was used last in this battle, and each
-- pocket at its last place.
function Panels:_openBag()
  local kept=self.battle and self.battle.bagPlaces or {}
  self.medicine,self.mon,self.selected=nil,self.mons[1],1
  self.places={}
  for i=1,4 do
    local place=kept[i] or {slot=1,sheet=1}
    self.places[i]={slot=place.slot,sheet=place.sheet}
  end
  if self.battle and self.battle.lastItem then self.used,self.usedPocket=self.battle:lastItem() end
  self:_go("bag",kept.pocket)
end

-- That is only kept when something was used.
function Panels:_keepPlaces()
  if not self.battle then return end
  self.places.pocket=self.pocket
  self.battle.bagPlaces=self.places
end

function Panels:_openPocket(i)
  self.items={}
  for _,id in ipairs(Inventory.list(self.player)) do
    if Medicine.listed(self.cart,id,i) then self.items[#self.items+1]=id end
  end
  self.pocket,self.sheets=i,math.max(1,math.ceil(#self.items/6))
  local place=self.places[i]
  place.sheet=math.min(place.sheet,self.sheets)
  self.sheet=place.sheet
  self:_go("pocket",place.slot)
end

function Panels:_turnSheet(by)
  if self.sheets==1 then return end
  self.sheet=(self.sheet-1+by)%self.sheets+1
  self.places[self.pocket]={slot=1,sheet=self.sheet}
  self.cursor,self.last=1,nil
end

-- Why one can't come in (BattlePartyMenu_CanSwitchToSelectedMon). When its own
-- can't leave, that is the one the message names.
function Panels:_refuse(i)
  local battle,mon,index=self.battle,self.mons[i],self.order[i]
  self.named=mon
  if self.theirs[i] then self.notice,self.named=80,battle.partner
  elseif mon.hp==0 and not mon.egg then self.notice=77
  elseif battle:isActiveSlot(index) and battle.pendingSwitchSlot~=index then self.notice=76
  elseif mon.egg then self.notice=79
  elseif battle.pendingSwitchSlot==index then self.notice=93
  else self.notice,self.named=78,battle.ally end
end

-- The next one that has a summary, in either direction. None, if there is no
-- other.
function Panels:_beside(by)
  local list={}
  local function add(from,step) for i=from,6,step do if self.mons[i] then list[#list+1]=i end end end
  if next(self.theirs) then add(1,2) add(2,2) else add(1,1) end
  local at
  for i,place in ipairs(list) do if place==self.selected then at=i end end
  for n=1,#list-1 do
    local place=list[(at-1+n*by)%#list+1]
    if not self.mons[place].egg then return place end
  end
end

function Panels:_step(by)
  local place=self:_beside(by)
  if place then self.selected,self.mon=place,self.mons[place] end
end

-- An item for one of the party, and for one of its moves if it asks for one.
-- When it is of no use the Bag opens anew.
function Panels:_treat(move)
  local battle,index=self.battle,self.order[self.selected]
  if not battle or not battle:useItem(self.medicine,index,move) then self.notice=81 end
  if self.notice and not self.follow then self.follow=function() self:_openBag() end end
end

local press={}

function press.learn(self,i)
  self.forget=i
  self:_go("forget")
end

function press.forget(self)
  local move=self.forget<=4 and self.mon and self.mon.moves[self.forget] or self.newMove
  if move and (Inventory.locked(move.id) or hmMoves[move.id]) then
    self.notice=60
    return
  end
  self.onClose(self.forget<=4 and self.forget or nil)
end

function press.bag(self,i)
  if i<5 then return self:_openPocket(i) end
  if not self.used then return end
  self:_openPocket(self.usedPocket)
  for at,id in ipairs(self.items) do
    if id==self.used then
      self.sheet=math.ceil(at/6)
      self.places[self.pocket]={slot=(at-1)%6+1,sheet=self.sheet}
    end
  end
  self.item=self.used
  self:_go("item")
end

function press.pocket(self,i)
  if i>=7 then return self:_turnSheet(i==7 and -1 or 1) end
  local item=self.items[(self.sheet-1)*6+i]
  if not item then return end
  self.item,self.places[self.pocket].slot=item,i
  self:_go("item")
end

function press.item(self)
  local own=DSMechanics.itemEffect(self.item)
  if (self.pocket==1 or self.pocket==3) and not (own and not own.needsTarget) then
    self:_keepPlaces()
    self.medicine,self.selected=self.item,1
    self:_go("party")
  elseif not self.battle or not self.battle:useItem(self.item) then self.notice=34
  elseif not self.notice then self:_keepPlaces() end
end

function press.party(self,i)
  local mon=self.mons[i]
  if not mon then return end
  self.mon,self.selected,self.moveSlot=mon,i,1
  if not self.medicine then return self:_go(self.battle and "shift" or "summary") end
  if restores[self.medicine]=="one" and not mon.egg
      and not (self.battle and self.battle:barred(self.medicine,self.order[i])) then
    return self:_go("restore")
  end
  self:_treat()
end

function press.shift(self,i)
  if i==1 then
    local index=self.order[self.selected]
    if not index or not self.battle:switch(index,self.forced) then self:_refuse(self.selected) end
  elseif not self.mon.egg then
    self.moveSlot=1
    self:_go(i==2 and "summary" or "moves")
  end
end

function press.summary(self,i)
  if i<3 then return self:_step(i==1 and -1 or 1) end
  self:_go("moves",self.moveSlot)
end

function press.moves(self,i)
  if i==7 then return self:_go("summary") end
  if i>4 then return self:_step(i==5 and -1 or 1) end
  if not self.mon.moves[i] then return end
  self.moveSlot=i
  self:_go("detail",i)
end

function press.detail(self,i)
  if self.mon.moves[i] then
    self.moveSlot=i
    self:_go("detail",i)
  end
end

function press.restore(self,i)
  local move=self.mon.moves[i]
  if not move then return end
  self.moveSlot=i
  self:_treat(move.id)
end

function Panels:_select()
  if self.cursor==#buttons[self.page] then return self:_close() end
  return press[self.page](self,self.cursor)
end

-- Whether a button does anything.
function Panels:_available(i)
  local page=self.page
  if page=="bag" then return i~=5 or self.used~=nil
  elseif page=="pocket" then
    if i<=6 then return self.items[(self.sheet-1)*6+i]~=nil end
    if i<=8 then return self.sheets>1 end
  elseif page=="party" then
    if i==7 then return not self.forced or self.medicine~=nil end
    return self.mons[i]~=nil
  elseif page=="shift" then return i==1 or i==4 or not self.mon.egg
  elseif page=="moves" or page=="detail" or page=="restore" then
    if i<=4 then return self.mon.moves[i]~=nil end
  end
  if page=="summary" and i<=2 or page=="moves" and (i==5 or i==6) then return self:_beside(1)~=nil end
  return true
end

function Panels:_move(dx,dy)
  local way=dy<0 and 1 or dy>0 and 2 or dx<0 and 3 or 4
  local at,list=self.cursor,links[self.page]
  if self.page=="party" and self.battle and not DSMenus.partyGrid(self,self.battle.game) then
    if way>2 then return end
    repeat at=(at-1+(way==1 and -1 or 1))%7+1 until at==7 or self.mons[at]
    self.cursor,self.last=at,nil
    return
  end
  local to=list[at] and list[at][way] or at
  if to<0 then to=self.last or -to end
  if to~=at then
    local opposite=way%2==1 and way+1 or way-1
    self.cursor,self.last=to,list[to][opposite]<0 and at or nil
  elseif self.page=="pocket" and at<=6 and way>2 then
    -- Against the edge of the list it turns the page.
    self:_turnSheet(way==3 and -1 or 1)
  end
end

-- A message goes away, and then may come what it was about.
function Panels:_dismiss()
  local follow=self.follow
  self.notice,self.bank,self.named,self.follow=nil,nil,nil,nil
  if follow then return follow() end
end

function Panels:keypressed(key)
  if self.rise then return end
  if self.notice then return self:_dismiss() end
  if key=="x" or key=="escape" or key=="backspace" then return self:_close() end
  if key=="z" or key=="return" or key=="space" then return self:_select() end
  if key=="left" or key=="a" then self:_move(-1,0)
  elseif key=="right" or key=="d" then self:_move(1,0)
  elseif key=="up" or key=="w" then self:_move(0,-1)
  elseif key=="down" or key=="s" then self:_move(0,1) end
end

function Panels:mousepressed(x,y,button)
  if button~=1 or self.rise then return end
  if self.notice then return self:_dismiss() end
  local i=Widgets.hit(buttons[self.page],x/2,y/2)
  if i and self:_available(i) then
    self.cursor=i
    self:_select()
  end
end

return Panels
