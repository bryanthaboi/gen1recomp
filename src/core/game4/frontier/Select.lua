-- The party screen where a team for the Frontier is put together
-- (party_menu.c, contexts 17, 22 and 23; party_menu_list_items.c). Each
-- Pokémon can be entered, taken back or looked at, and the lower right button
-- hands the team in.
local Art = require("src.core.game4.UiArt")
local BallCapsules = require("src.core.game4.BallCapsules")
local Binary = require("src.import.gen5.Binary")
local Roster = require("src.core.game4.battle.Roster")
local Sound = require("src.core.game4.field.Sound")
local Summary = require("src.core.game4.Summary")
local Trainers = require("src.core.game4.frontier.Trainers")
local Widgets = require("src.core.game4.battle.Widgets")
local Select = {}
Select.__index = Select
local floor = math.floor
local path = "a/0/2/1"
local refused = 1522
local CONFIRM, CANCEL = 7, 8

-- What each place asks of a team, apart from its size.
local rules = {
  tower={different=true,items=true},
  hall={same=true,least=30},
  other={different=true}, -- the Castle and the Arcade
}
local few = {[2]=103,[3]=108,[4]=109,[5]=110,[6]=111}
local many = {112,99,113,114,115}

-- _0210148C: where the D-pad leads, up, down, left and right.
local pad = {
  {CANCEL,3,CANCEL,2},{CANCEL,4,1,3},{1,5,2,4},{2,6,3,5},{3,CONFIRM,4,6},{4,CONFIRM,5,CONFIRM},
  {nil,CANCEL,6,CANCEL},{CONFIRM,nil,CONFIRM,1},
}
local ways = {up=1,down=2,left=3,right=4}
-- _021012CC: from the buttons back to whoever is there.
local back = {up={[0]={5,3,1,6,4,2},{6,4,2,5,3,1}},down={[0]={1,3,5,2,4,6},{2,4,6,1,3,5}}}

local buttons = {
  enter={128,24,128,32,137},without={128,24,128,32,138},look={128,56,128,32,129},
  first={128,24,128,32,129},quit={200,152,56,40,135},
}

local function place(index)
  local col = (index-1)%2
  return col*128, floor((index-1)/2)*48+col*8
end

-- kind is "tower", "hall" or "other", count the size of the team. done gets
-- the slots in the order they were entered, counted from 0, or nil.
function Select.open(game,kind,count,done)
  local self = setmetatable({game=game,cart=game.cart,audio=game.audio,player=game.player,rule=rules[kind],
    count=count,done=done,order={},cursor=1,last=1,time=0,mons={},panels={}},Select)
  for i,record in ipairs(game.player.party) do self.mons[i] = Roster.mon(game.cart,record) end
  game.pc = self
  return self
end

local function close(self,slots)
  if self.game.pc==self then self.game.pc = nil end
  self.done(slots)
end

-- Where a party member stands in the team, false if it can't be entered.
local function entered(self,index)
  for i,slot in ipairs(self.order) do if slot==index then return i end end
end
local function barred(self,index)
  local record = self.player.party[index]
  return record.egg or Trainers.banned(self.cart,record.species,record.form or 0)
    or record.level<(self.rule.least or 0)
end

-- PartyMenu_SelectedBattleTeamComplianceCheck
local function wrong(self)
  if #self.order<self.count then return few[self.count] or 30 end
  local party,rule = self.player.party,self.rule
  for i=1,#self.order do
    for j=i+1,#self.order do
      local a,b = party[self.order[i]],party[self.order[j]]
      if rule.different and a.species==b.species then return 165 end
      if rule.items and (a.item or 0)~=0 and a.item==b.item then return 166 end
      if rule.same and a.species~=b.species then return 187 end
    end
  end
end

local function confirm(self)
  local reason = wrong(self)
  if reason then
    Sound.effect(self,refused)
    self.notice = reason
    return
  end
  local slots = {}
  for i,slot in ipairs(self.order) do slots[i] = slot-1 end
  close(self,slots)
end

local function choose(self)
  local button = self.buttons[self.choice]
  self.buttons = nil
  Sound.effect(self,button==buttons.quit and Sound.cancel or Sound.select)
  if button==buttons.enter then
    if #self.order>=self.count then self.notice = many[self.count] return end
    self.order[#self.order+1] = self.cursor
    if #self.order==self.count then self.cursor = CONFIRM end
  elseif button==buttons.without then table.remove(self.order,entered(self,self.cursor))
  elseif button~=buttons.quit then
    self.details = Summary.new(self.cart,self.player,self.player.party,self.cursor,function(slot)
      self.details,self.cursor,self.last = nil,slot,slot
    end)
    self.details.audio,self.details.game = self.audio,self.game
  end
end

local function press(self)
  if self.cursor==CONFIRM then
    Sound.effect(self,Sound.select)
    return confirm(self)
  end
  Sound.effect(self,Sound.select)
  local at = entered(self,self.cursor)
  self.buttons = not at and barred(self,self.cursor) and {buttons.first,buttons.quit}
    or {at and buttons.without or buttons.enter,buttons.look,buttons.quit}
  self.choice = 1
end

local function move(self,key)
  local way,to = ways[key],self.cursor
  if not way then return end
  local list = to==CONFIRM and key=="up" and back.up or to==CANCEL and key=="down" and back.down
  if list then
    -- src/party_menu.c:973
    for _,slot in ipairs(list[(self.last-1)%2]) do
      if self.mons[slot] then to = slot break end
    end
  else
    repeat to = pad[to][way] until not to or to>6 or self.mons[to]
  end
  if to and to~=self.cursor then
    self.cursor = to
    Sound.effect(self,Sound.select)
  end
end

local function leave(self)
  Sound.effect(self,Sound.cancel)
  close(self)
end

function Select:keypressed(key)
  if self.details then
    self.details:keypressed(key)
    return
  end
  local no = key=="escape" or key=="x"
  if self.notice then
    if no or key=="z" then self.notice = nil end
  elseif self.buttons then
    if no then
      self.buttons = nil
      Sound.effect(self,Sound.cancel)
    elseif key=="z" then choose(self)
    elseif key=="up" or key=="down" then
      self.choice = (self.choice-1+(key=="up" and -1 or 1))%#self.buttons+1
      Sound.effect(self,Sound.select)
    end
  elseif no or key=="z" and self.cursor==CANCEL then leave(self)
  elseif key=="z" then press(self)
  else move(self,key) end
end
Select.action = Select.keypressed

function Select:pointer(x,y)
  if self.details then
    self.details:mousepressed(x*2,y*2,1)
    return
  end
  if self.notice then return self:keypressed("z") end
  if self.buttons then
    local hit = Widgets.hit(self.buttons,x,y)
    if hit then self.choice = hit; choose(self) end
    return
  end
  if x>=200 and y>=160 then
    if y>=176 then return leave(self) end
    self.cursor = CONFIRM
    return press(self)
  end
  for i=1,#self.mons do
    local u,v = place(i)
    if x>=u and x<u+128 and y>=v and y<v+48 then
      self.cursor = i
      return press(self)
    end
  end
end

function Select:update(dt)
  self.time = self.time+dt
  if self.details then self.details:update(dt) end
end

-- ------- drawing

-- The panels have no bar for the HP here.
local function panels(self,cursor)
  local map = Widgets.map(self.cart,path,17)
  -- Tile 0x4B is an empty piece of the panel.
  local empty = 0x4B-Binary.reader(Art.member(self.cart,path,22)).u16(36)%4096
  for i=1,6 do
    local mon = self.mons[i]
    local bank = not mon and 1 or i==cursor and 7 or 3
    if mon and mon.hp==0 then bank = bank+2 end
    local x,y = place(i)
    map:copy(22,0,mon and 0 or 12,16,6,x/8,y/8,bank)
    if mon then
      for col=6,14 do map:copy(22,0,0,1,1,x/8+col,y/8+3,bank,empty) end
    end
  end
  return map:render(15,16)
end

local function load(self)
  local cart,ui = self.cart,Widgets.new(self.cart)
  self.ui,self.colors = ui,Widgets.colors(cart,path,16)
  self.base = Art.screen(cart,path,15,17,16,{opaque=true})
  self.outline, self.highlight = {}, {}
  for i=0,1 do
    self.outline[i], self.highlight[i] = Art.cell(cart,path,7,6,i,8,0), Art.cell(cart,path,7,6,i,8,1)
  end
  self.tiles = Art.tiles(cart,path,26,16,3,6,{palette=2})
  self.quads,self.corner,self.ball = {},{},{}
  for i=0,17 do self.quads[i] = love.graphics.newQuad(i%3*8,floor(i/3)*8,8,8,24,48) end
  for i=1,2 do
    self.corner[i] = Art.cell(cart,path,11,10,i+1,8,0)
    self.ball[i] = Art.cell(cart,path,2,1,2-i,8,0)
  end
  -- MessagePrinter_New(15,14,0) uses white numbers with a dark shadow.
  local pal = cart:member(path,16)
  pal = pal:sub(1,42)..pal:sub(71,72)..pal:sub(69,70)..pal:sub(47)
  ui.numbers = Art.tiles(cart,"a/0/1/6",5,pal,23,1)
end

local function drawMon(self,mon,index)
  local g,ui,c = love.graphics,self.ui,self.colors
  local x,y = place(index)
  local active = self.cursor==index
  if active then (self.buttons and self.highlight or self.outline)[index==1 and 1 or 0](x+64,y+25) end
  self.ball[active and 1 or 2](x+16,y+14)
  local bounce = active and mon.hp>0 and (floor(self.time*4)%2==0 and -1 or 3) or 0
  ui:icon(mon,x+(active and 16 or 14),y+bounce,self.time)
  ui.normal:draw(ui:species(mon),x+48,y+8,{color=c[15],shadow=c[14]})
  local at = entered(self,index)
  local state = ui.text:message(300,at and 151+at or barred(self,index) and 151 or 150)
  ui.normal:draw(state,x+48,y+32,{color=c[15],shadow=c[14]})
  if mon.egg then return end
  local female = mon.gender=="female" or mon.gender==1
  if mon.gender~="none" and mon.gender~=2 then
    ui.normal:draw(female and "♀" or "♂",x+112,y+8,{color=c[female and 5 or 3],shadow=c[female and 6 or 4]})
  end
  local record = self.player.party[index]
  BallCapsules.held(self.cart,record,x+38,y+24)
  BallCapsules.mark(self.cart,record,x+46,y+24)
  if mon.status or mon.hp==0 then return ui:status(mon,x+20,y+36) end
  for i=0,1 do g.draw(ui.numbers,ui.digits[11+i],x+5+i*8,y+34) end
  ui:number(mon.level,x+21,y+34)
end

local function message(self,id,width,height)
  local mon = self.mons[self.cursor] or self.mons[1]
  self.ui:partyMessage(self.ui.text:message(300,id,{self.ui:species(mon)},true),
    self.player.settings and self.player.settings[6] or 0,width,height)
end

local function drawButtons(self)
  local g,ui,c = love.graphics,self.ui,self.colors
  g.setColor(1,1,1,0.5)
  g.rectangle("fill",0,0,256,192)
  g.setColor(1,1,1)
  message(self,38,13,4)
  for i,rect in ipairs(self.buttons) do
    local x,y,w,h,id = unpack(rect)
    local first = self.choice==i and 9 or 0
    for row=0,h-8,8 do
      for col=0,w-8,8 do
        local tile = first+(row==0 and 0 or row==h-8 and 6 or 3)+(col==0 and 0 or col==w-8 and 2 or 1)
        g.draw(self.tiles,self.quads[tile],x+col,y+row)
      end
    end
    local label = ui.text:message(300,id)
    ui.bold:draw(label,id==135 and x+(w-ui.bold:width(label))/2 or x+8,y+(h-16)/2,{color=c[46],shadow=c[47]})
  end
end

function Select:draw()
  if self.details then return self.details:draw() end
  local g,game = love.graphics,self.game
  if game.dualScreen then
    self.upper = self.upper or Art.screen(self.cart,path,12,14,13,{opaque=true})
    self.upperFrame = self.upperFrame or Art.screen(self.cart,path,24,25,13)
    g.push("all")
    game:screen(1)
    g.origin()
    g.scale(2)
    g.setColor(1,1,1)
    g.draw(self.upper)
    g.draw(self.upperFrame)
    g.pop()
  end
  if not self.ui then load(self) end
  local ui,c = self.ui,self.colors
  g.setColor(1,1,1)
  g.draw(self.base,0,0)
  self.panels[self.cursor] = self.panels[self.cursor] or panels(self,self.cursor)
  g.draw(self.panels[self.cursor],0,0)
  for i,mon in ipairs(self.mons) do drawMon(self,mon,i) end
  if self.buttons then return drawButtons(self) end
  if self.notice then return message(self,self.notice,27,4) end
  message(self,35,20,2)
  for i,id in ipairs({CONFIRM,CANCEL}) do
    self.corner[self.cursor==id and 2 or 1](232,152+i*16)
    ui.normal:draw(ui.text:message(300,i-1),228,144+i*16,{align="center",color=c[15],shadow=c[14]})
  end
end

return Select
