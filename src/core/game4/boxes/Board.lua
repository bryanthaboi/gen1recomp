-- What lies on the two screens of the Boxes and how it moves: the panels,
-- the hand, the small pictures and the item in the air (pc_box_ui.c,
-- pc_box_sprites.c). Everything takes one step in each frame. The flows start
-- something and then settle.
local Binary = require("src.import.gen5.Binary")
local Storage = require("src.core.game4.boxes.Storage")
local Board = {}
local floor = math.floor
local party, row = Storage.party, Storage.row

-- In tiles: where a panel is when it is shown, and when it is not.
local places = {
  party={0,21,0,24}, tab={12,21,12,24}, back={24,21,24,24}, exit={24,21,24,24}, change={0,21,0,24}, summary={0,21,0,24},
  menu={21,0,32,0}, options={21,0,32,0}, title={21,14,32,14}, tray={0,0,0,-6}, papers={0,0,0,-7}, marks={21,6,21,24},
  moves={20,12,32,12}, item={0,15,0,24},
}
function Board:clean()
  self.panels={side={x=2,y=24,tx=2,ty=24}}
  for name,at in pairs(places) do self.panels[name]={x=at[3],y=at[4],tx=at[3],ty=at[4]} end
  self.hand={x=0,y=0,anim="hand",since=0,shown=false}
  self.dim,self.own={},{}
  self.words={}
  self.arrows=true
  local data=Binary.reader(self.cart:tableAt(14,0x1278C,12))
  self.offsets={}
  for i=0,5 do self.offsets[i]={data.u8(i*2),data.u8(i*2+1)} end
end

local function go(self,name,x,y,now)
  local panel=self.panels[name]
  panel.tx,panel.ty=x,y
  if now then panel.x,panel.y=x,y end
end
function Board:show(name,now)
  if name=="menu" then self:show("exit",now)
  elseif name=="moves" and not (self.info and not self.info.egg) then return end
  go(self,name,places[name][1],places[name][2],now)
end
function Board:hide(name,now)
  if name=="menu" then self:hide("exit",now) end
  go(self,name,places[name][3],places[name][4],now)
end
function Board:shown(name)
  local panel=self.panels[name]
  return panel.tx==places[name][1] and panel.ty==places[name][2]
end
-- What lies along the bottom: the two ways on are only there while a Box is
-- rearranged and the party's panel is away.
local function bottom(self)
  if self.mode>=2 and not self.partyOpen then return {"party","tab","back"} end
  return {"back"}
end
function Board:buttonsIn(now)
  self.backLabel=self.partyOpen and 76 or 62
  for _,name in ipairs(bottom(self)) do self:show(name,now) end
end
function Board:buttonsOut(now) for _,name in ipairs({"party","tab","back"}) do self:hide(name,now) end end

-- The party's panel. On the left it brings its EXIT button along.
function Board:side(x,now)
  local panel=self.panels.side
  if panel.x~=x or panel.y==24 then panel.x,panel.y=x,24 end
  go(self,"side",x,6,now)
  if x==2 then
    local back=self.panels.back
    back.x,back.y=24,panel.y+15
    go(self,"back",24,21,now)
  end
end
function Board:sideOut()
  local panel=self.panels.side
  go(self,"side",panel.x,24)
  if panel.x==2 then
    local back=self.panels.back
    back.x,back.y=24,panel.y+15
    go(self,"back",24,39)
  end
end
function Board:sink() go(self,"side",self.panels.side.x,24) end
function Board:raise() go(self,"side",self.panels.side.x,6) end
-- From the left to the right, and back. The button goes along where it can.
function Board:shift(x,button)
  go(self,"side",x,6)
  if button then
    if x==2 then self.panels.back.x,self.panels.back.y=43,21 end
    go(self,"back",x==2 and 24 or 43,21)
  end
end

function Board:moving(name)
  local panel=self.panels[name]
  return panel.x~=panel.tx or panel.y~=panel.ty
end
-- Waits until these panels, the hand and whatever flies have arrived.
function Board:settle(...)
  local names={...}
  repeat
    self:wait()
    local busy=self.slide or self.flight and self.flight.t<9
    for _,name in ipairs(names) do busy=busy or self:moving(name) or name=="menu" and self:moving("exit") end
  until not busy
end

local anims={hand=8,press=9,hold=10,row=14}
function Board:pose(name)
  if self.hand.anim==name then return end
  self.hand.anim,self.hand.since=name,self.tick
end
function Board:handAnim() return anims[self.hand.anim],self.tick-self.hand.since end

-- Which small pictures are faint: all of a group or those without an item.
-- One of them can be told apart.
function Board:dimmed(group,how)
  self.dim[group]=how
  for record in pairs(self.own) do
    if (record.pcSlot~=nil)==(group=="box") then self.own[record]=nil end
  end
end
function Board:single(place,faint)
  local record=self.store:at(place)
  if record then self.own[record]=faint end
end
function Board:faint(record,group)
  local own=self.own[record]
  if own~=nil then return own end
  local how=self.dim[group]
  if how=="item" then return (record.item or 0)==0 end
  return how
end

-- Middle of the picture in a slot. final asks for the place of the party once
-- its panel is up.
function Board:home(place,final)
  if place<party then return place%6*24+24,floor(place/6)*24+48 end
  local panel,offset=self.panels.side,self.offsets[place-party]
  return (final and panel.tx or panel.x)*8+offset[1],(final and 6 or panel.y)*8+offset[2]
end
function Board:thumbX(column) return 43+34*column end
function Board:spot(place)
  local pos=self.lifted
  if pos and self.store:at(place)==pos.record then return pos.x,pos.y end
  return self:home(place)
end

-- Somebody follows the stylus or the hand.
function Board:lift(place,x,y)
  local record=self.store:at(place)
  if not x then x,y=self:home(place) end
  self.lifted={record=record,x=x,y=y}
end

-- Everybody of a plan flies to the new place in eight frames. Without one the
-- picture goes back to where it came from. With solo only the first moves.
-- low is for pictures that go beneath the panels.
function Board:launch(place,plan,solo,low)
  local flight={t=0,plan=plan,low=low,list={}}
  for i,entry in ipairs(plan or {{place,place}}) do
    if not solo or i==1 then
      local x,y=self:spot(entry[1])
      local tx,ty
      if entry[2]>=row then tx,ty=self:thumbX(entry[2]-row),27
      else tx,ty=self:home(entry[2],true) end
      flight.list[i]={record=self.store:at(entry[1]),x=x,y=y,x0=x,y0=y,x1=tx,y1=ty,box=entry[2]>=row,to=entry[2]}
    end
  end
  self.flight,self.lifted=flight,nil
end
-- What the plan says happens now. Gives the place of the one that was moved.
function Board:land()
  local flight=self.flight
  self.flight=nil
  if not flight.plan then return end
  local from,to=flight.plan[1][1],flight.plan[1][2]
  self.store:move(from,to)
  self:stale()
  return to
end

-- ShowSlotMonInfo: what the upper screen tells. Answers whether anybody is
-- there.
function Board:look(place)
  self.info=place and self.store:at(place)
  self:hide(self.mode==3 and "item" or "moves",true)
  self.shownAt=self.tick
  if self.info and (self.info.item or 0)>0 then self.described=self.info.item end
  return self.info~=nil
end
function Board:clear(selection)
  self:look()
  if selection then self.outlined,self.selected=false,nil end
end

-- The held item in the air: it grows and shrinks in five frames.
function Board:itemAt(place,held)
  local x,y=self:home(place,true)
  if held then return x,y+4 end
  return x+8,y+8
end
function Board:itemOut(id,place,held)
  local x,y=self:itemAt(place,held)
  self.item={id=id,x=x,y=y,grow=1,t=0}
  self.described=id
end
function Board:itemIn()
  if self.item then self.item.grow,self.item.t,self.item.outlined=-1,0,false end
end
function Board:itemBusy() return self.item~=nil and self.item.grow~=0 end
function Board:itemWait() while self:itemBusy() do self:wait() end end
function Board:itemFly(place,held)
  local item=self.item
  local x,y=self:itemAt(place,held)
  item.t,item.grow,item.x0,item.y0,item.x1,item.y1=0,0,item.x,item.y,x,y
end
function Board:itemFlies() return self.item and self.item.x1~=nil end

local function part(from,to,t)
  local d=to-from
  return from+(d<0 and -floor(-d*t/8) or floor(d*t/8))
end
local function toward(from,to) return from+(to>from and 1 or to<from and -1 or 0) end

function Board:frame()
  for _,panel in pairs(self.panels) do panel.x,panel.y=toward(panel.x,panel.tx),toward(panel.y,panel.ty) end
  local hand,slide=self.hand,self.slide
  if slide then
    if slide.left==0 then hand.x,hand.y,self.slide=slide.x,slide.y,nil
    else hand.x,hand.y,slide.left=hand.x+slide.dx,hand.y+slide.dy,slide.left-1 end
    if self.carry=="item" then self.item.x,self.item.y=hand.x,hand.y+8
    elseif self.carry then self.lifted.x,self.lifted.y=hand.x,hand.y+4 end
  end
  local flight=self.flight
  if flight and flight.t<9 then
    flight.t=flight.t+1
    for _,one in pairs(flight.list) do
      one.x,one.y=part(one.x0,one.x1,math.min(8,flight.t)),part(one.y0,one.y1,math.min(8,flight.t))
      if flight.t==9 and one.box then one.gone=true end
    end
  end
  local item=self.item
  if item then
    if item.x1 then
      item.t=item.t+1
      if item.t==9 then item.x,item.y,item.x1=item.x1,item.y1,nil
      else item.x,item.y=part(item.x0,item.x1,item.t),part(item.y0,item.y1,item.t) end
    elseif item.grow~=0 then
      item.t=item.t+1
      if item.t==5 then
        if item.grow<0 then self.item=nil end
        item.grow=0
      end
    end
  end
  if self.scroll and self.scroll.k<23 then self.scroll.k=self.scroll.k+1 end
end

-- To another Box, 23 steps of 8 pixels. way is 1 for the next one, which
-- comes from the right.
function Board:roll(box,way)
  local store=self.store
  self.scroll={from=store.active,to=box,way=way,k=0}
  store.active,self.player.activeBox=box,box+1
  local leaving=self:moving("exit")
  for _=1,23 do
    self:wait()
    -- RETURN takes the place of the menu's EXIT once that is gone.
    if leaving and not self:moving("exit") then
      leaving=false
      self:show("back")
    end
  end
  self.scroll=nil
  self:wait()
  if self.buttons then self:button() end
end

-- A button is lit for four frames before anything happens.
function Board:press(name)
  self.lit=name
  self:wait(4)
  self.lit=nil
  self:wait(2)
end

-- A message of bank 25 in one of the four windows: "low", "top", "side",
-- which leaves room for the panel on the right, and "hint" while something is
-- dragged. That one only shows once the party's panel is down.
function Board:tell(window,id,vars) self.words[window]=self.game.dialogue:message(25,id,vars) end
function Board:hush(window) self.words[window]=nil end

-- YES and NO above the message. no puts the hand on NO first.
function Board:ask(no)
  local prompt={no=no==true,lit=true}
  self.prompt=prompt
  local answer
  repeat
    local key,x,y=self:poll()
    if x then
      if x>=200 and x<248 and y>=96 and y<160 then answer=y<128 end
    elseif key=="z" and not self.again then answer=not prompt.no
    elseif key=="x" and not self.again then answer=false
    elseif key=="up" or key=="down" then
      prompt.no=not prompt.no
      self:effect(1500)
    end
  until answer~=nil
  self:effect(1508)
  prompt.no=not answer
  for i=0,8 do
    prompt.lit=floor(i/2)%2==0
    self:wait()
  end
  self.prompt=nil
  return answer
end

return Board
