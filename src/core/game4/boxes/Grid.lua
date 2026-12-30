-- What can be touched in the Boxes and where the keys lead, for each of the
-- eleven arrangements (pc_box_grid_input.c, grid_input_handler.c). A place is
-- a number that means something else in each arrangement, see the flows. The
-- rectangles and the ways between them come from the cartridge.
local Binary = require("src.import.gen5.Binary")
local Stylus = require("src.core.game4.Stylus")
local Flow = require("src.core.game4.Flow")
local Grid = {}
local floor = math.floor
local overlay = 14
-- Rectangles and ways in overlay 14, by layout.
local sources = {
  [0]={0x12F1C,0x34,0x13140,0x60},{0x12EF0,0x2C,0x13040,0x50},{0x13330,0xA0,0x13668,0x138},
  {0x133D0,0xAC,0x137A0,0x150},{0x1347C,0xBC,0x138F0,0x170},{0x12F84,0x3C,0x131A0,0x70},
  {0x13294,0x9C,0x13538,0x130},{0x12EC4,0x2C,0x13090,0x50},{0x12E7C,0x24,0x12FC0,0x40},
  {0x12F50,0x34,0x130E0,0x60},{0x12EA0,0x24,0x13000,0x40},
}
Grid.deposit,Grid.boxes,Grid.withdraw,Grid.move,Grid.tray,Grid.party=0,1,2,3,4,5
Grid.items,Grid.partyItems,Grid.marks,Grid.menu,Grid.papers=6,7,8,9,10
local directions={up=1,down=2,left=3,right=4}
local against={2,1,4,3}

local function rects(cart,offset,size)
  local r=Binary.reader(cart:tableAt(overlay,offset,size))
  local list={}
  for i=0,size/4-1 do
    if r.u8(i*4)==255 then break end
    list[#list+1]={r.u8(i*4),r.u8(i*4+1),r.u8(i*4+2),r.u8(i*4+3)}
  end
  return list
end
local function drops(cart,offset,size)
  local r=Binary.reader(cart:tableAt(overlay,offset,size))
  local list={}
  for i=0,size/4-1 do list[i]={r.u8(i*4),r.u8(i*4+1),r.u8(i*4+2),r.u8(i*4+3)} end
  return list
end

function Grid.load(cart)
  local layouts={}
  for id,at in pairs(sources) do
    local ways=Binary.reader(cart:tableAt(overlay,at[3],at[4]))
    local layout={boxes=rects(cart,at[1],at[2]),ways={}}
    for i=0,at[4]/8-1 do
      layout.ways[i]={x=ways.u8(i*8),y=ways.u8(i*8+1),ways.u8(i*8+4),ways.u8(i*8+5),ways.u8(i*8+6),ways.u8(i*8+7)}
    end
    layouts[id]=layout
  end
  return {
    layouts=layouts, slots=rects(cart,0x12D4C,0x7C), party=rects(cart,0x12D14,0x1C),
    trayParty=rects(cart,0x12D30,0x1C), shortcut=rects(cart,0x12DC8,4),
    area=drops(cart,0x122BC,4), trays=drops(cart,0x122D8,0x18),
    partyDrops=drops(cart,0x122F0,0x18), trayPartyDrops=drops(cart,0x12308,0x18),
  }
end

local function inside(rect,x,y) return x>=rect[1] and x<=rect[2] and y>=rect[3] and y<rect[4] end
-- Where something is let go: a slot of the Box, or the first of a list.
function Grid:slotAt(x,y)
  if not inside(self.places.area[0],x,y) then return end
  local col=x<12 and 0 or x>=156 and 5 or floor((x-12)/24)
  return col+floor((y-40)/24)*6
end
function Grid:dropAt(list,first,x,y)
  for i=0,5 do if inside(self.places[list][i],x,y) then return first+i end end
end

function Grid:menuOpen() return self.panels.menu.x~=32 end
local function way(self,at) return self.places.layouts[self.layout].ways[at] end

-- The hand jumps to a place.
function Grid:point(at)
  local to=way(self,at)
  self.hand.x,self.hand.y,self.hand.shown,self.slide=to.x,to.y,true,nil
end
function Grid:target(at,last,back) self.at,self.last,self.back=at,last,back end
-- It slides there in four frames, the rounded rest in one step.
function Grid:slideTo(at,from)
  local to,start=way(self,at),way(self,from or self.at)
  local function part(d) return d<0 and -floor(-d/4) or floor(d/4) end
  self.slide={x=to.x,y=to.y,dx=part(to.x-start.x),dy=part(to.y-start.y),left=4}
end

function Grid:grid(layout,at)
  self.layout,self.buttons=layout,true
  self:target(at)
  self:point(at)
end

local function row(self,at,first,count) self:pose(at>=first and at<first+count and "row" or "hand") end

-- GridInputHandler_SetButtonInputMode: the hand is at the next place.
function Grid:button()
  self.buttons=true
  local at,layout=self.at,self.layout
  if (layout==Grid.boxes or layout==Grid.menu) and (at==6 or at==7) then
    at=self.store.trayBox%6
    self.rowAt=at
  elseif layout==Grid.papers and (at==4 or at==5) then
    at=self.paper%4
    self.rowAt=at
  elseif layout==Grid.tray and (at==43 or at==44) then
    at=self.store.trayBox%6+37
    self.rowAt=at
  end
  self:target(at)
  if layout==Grid.boxes or layout==Grid.menu then row(self,at,0,6)
  elseif layout==Grid.papers then row(self,at,0,4)
  elseif layout==Grid.tray and not self.carry then row(self,at,37,6) end
  self:point(at)
end
function Grid:offButton()
  self.buttons=false
  self.hand.shown=false
end

local function step(self,by)
  self.store.trayBox=(self.store.trayBox+by)%18
  self.arrow={by>0 and "next" or "previous",self.tick}
end

-- What a move of the hand does besides.
local function moved(self,at,from)
  local layout=self.layout
  if layout==Grid.boxes or layout==Grid.menu then
    row(self,at,0,6)
    if from==8 and at==0 then
      at=self.rowAt
      self:target(at,8,8)
    end
    if at<=5 then self.rowAt=at end
    if at==0 and from==5 then step(self,1)
    elseif at==5 and from==0 then step(self,-1)
    elseif at<=5 and from~=8 then self.store.trayBox=at+floor(self.store.trayBox/6)*6 end
  elseif layout==Grid.papers then
    row(self,at,0,4)
    if from==6 and at==0 then
      at=self.rowAt
      self:target(at,6,6)
    end
    if at<=3 then self.rowAt=at end
    if at==0 and from==3 then
      self.paper=(self.paper+1)%24
      self.arrow={"next",self.tick}
    elseif at==3 and from==0 then
      self.paper=(self.paper-1)%24
      self.arrow={"previous",self.tick}
    elseif at<=3 and from~=6 then self.paper=at+floor(self.paper/4)*4 end
  elseif layout==Grid.tray then
    if not self.carry then row(self,at,37,6) end
    if at==37 and (from<=5 or from>=24 and from<=31 or from==36) then
      at=self.rowAt
      self:target(at,from,self.back)
    end
    local rowed=at>=37 and at<=42
    if rowed then self.rowAt=at end
    if at==37 and from==42 then step(self,1)
    elseif at==42 and from==37 then step(self,-1)
    elseif rowed and from>=37 and from<=42 then self.store.trayBox=at-37+floor(self.store.trayBox/6)*6 end
  elseif layout==Grid.party then
    if self:menuOpen() then
      -- Up from EXIT the menu stays, but nobody is chosen any more.
      if at<=6 and from>=7 then self:clear(true) end
    elseif at==12 and from==7 then
      self:target(7)
      at=7
    end
  end
  self:slideTo(at,from)
end

local function touched(self,at)
  self:target(at)
  local layout=self.layout
  if layout==Grid.tray and at>=37 and at<=42 then self.rowAt=at end
  local arrows=(layout==Grid.boxes or layout==Grid.menu) and (at==6 or at==7) or layout==Grid.papers and (at==4 or at==5)
    or layout==Grid.withdraw and (at==31 or at==32) or layout==Grid.tray and (at==43 or at==44)
  if not arrows then self:point(at) end
  return at
end

local function off(self,at)
  if self.layout~=Grid.tray then return false end
  if at==45 then return self.carry=="item" or not self:shown("change") end
  if at==43 or at==44 then return self.carry~=nil end
  return self.carry=="item" and at>=37 and at<=42
end

-- GridInputHandler_HandleInput: a place, "move", "back" for B, or nothing.
local function answer(self,key,x,y)
  if x then
    for i,box in ipairs(self.places.layouts[self.layout].boxes) do
      if y>=box[1] and y<=box[2] and x>=box[3] and x<=box[4] and not off(self,i-1) then return touched(self,i-1) end
    end
    return
  end
  if key=="z" then return self.at elseif key=="x" then return "back" end
  local side=directions[key]
  if not side then return end
  local to=way(self,self.at)[side]
  if to>=128 then to=self.back or to-128 end
  local direct=true
  while off(self,to) do
    direct=false
    local further=way(self,to)[side]%128
    if further==to or further==self.at then to=self.at;break end
    to=further
  end
  if to==self.at then return end
  local from=self.at
  self:target(to,from,direct and way(self,to)[against[side]]>=128 and from or nil)
  moved(self,to,from)
  return "move"
end

-- With the menu closed its rows can't be touched. With it open RETURN and B
-- close it. Layout: the first and last row, the closing place, RETURN, and
-- two more places that are off while it is open.
local menus={[0]={7,11,11,6},[2]={34,38,38,33},[3]={36,40,41,35,33},[5]={8,12,13,7},[6]={36,36,37,35,33},[7]={8,8,9,7}}
local function menued(self,at,before)
  local menu=menus[self.layout]
  if not menu or not at then return at end
  local open=self:menuOpen()
  local number=type(at)=="number"
  if number and (not open and at>=menu[1] and at<=menu[2] or open and menu[5] and (at==menu[5] or at==menu[5]+1)) then
    self:target(before)
    self:point(before)
    return
  end
  if open and (at==menu[4] or at=="back") then return menu[3] end
  return at
end

local finds={box={"slots",0},party={"party",30},tray={"trayParty",30}}
-- Waits a frame for the player. Answers with a place, "move", "back", or
-- "summary" for the shortcut, and true if it is a slot that was touched. find
-- names the slots that can be: "tray" are the Box and the party beside it.
function Grid:input(find)
  local key,x,y=self:poll()
  if self.again and not directions[key] then key=nil end
  self.touched=x~=nil
  if x and find then
    local at=Flow.hit(self.places[finds[find][1]],x,y)
    if at then return at-1+finds[find][2],true end
    at=find=="tray" and Flow.hit(self.places.slots,x,y)
    if at then return at-1,true end
  end
  if self:shown("summary") and (key=="y" or x and Flow.hit(self.places.shortcut,x,y)) then return "summary" end
  local before=self.at
  local at=answer(self,key,x,y)
  if x and not at then self:missed() end
  at=menued(self,at,before)
  -- Left and right on the name turn to the next Box.
  if not at and self.at==30 and not self.again and (key=="left" or key=="right")
    and (self.layout==Grid.withdraw or self.layout==Grid.move or self.layout==Grid.items) then return key end
  return at
end

-- A of a message: any key of the two, or a touch anywhere.
function Grid:confirm()
  while true do
    local key,x=self:poll()
    if x or (key=="z" or key=="x") and not self.again then return self:effect(1501) end
  end
end

-- Where the stylus is, or nothing once it has been lifted.
function Grid:dragged()
  self.stylus=self.stylus or Stylus.new(self.game)
  return self.stylus:held()
end

return Grid
