-- Black's field menu. Slots follow gFieldMenuLayouts in overlay 21,
-- while action numbers are internal to Game5.
local Art = require("src.core.game4.UiArt")
local Clock = require("src.core.game5.Clock")
local Text = require("src.core.game5.Text")
local Cells = require("src.import.gen5.Cells")
local Animation = require("src.import.gen5.Animation")
local DSScreens = require("src.mods.DSScreens")
local Ready = require("src.core.game5.menu.Ready")
local Gear = require("src.core.game5.menu.Gear")
local Menu = {}
Menu.__index = Menu

local path, common = "a/0/7/1", "a/0/8/3"
local layouts = {
  [4]={3,4,5,6, screen=17},
  [5]={1,3,4,5,6, screen=18},
  [6]={1,2,3,4,5,6, screen=16},
}
local action = {1,3,2,7,4,5}
local iconNumbers = {8,11,6,10,9,5}
local floor = math.floor

local function sound(self,id)
  if self.audio then self.audio:effect(id) end
end

function Menu.new(cart,font,small)
  return setmetatable({cart=cart, font=font, small=small, text=Text.new(cart),
    icons={}, backgrounds={}}, Menu)
end

-- ov030 NO_GEAR_LoadGraphics. The normal lower display is a static
-- gender-specific background until the player receives the C-Gear.
local function drawPanel(image)
  local g = love.graphics
  g.setColor(251/255,251/255,251/255)
  g.draw(image)
  g.setColor(1,1,1)
end

function Menu:idle(p,time)
  if p.cgear then
    self.gear=self.gear or Gear.new(self.cart)
    return self.gear:draw(p,time or love.timer.getTime())
  end
  local palette = p.gender=="girl" and 6 or 13
  if self.idlePalette~=palette then
    self.panel = Art.screen(self.cart,"a/0/3/0",palette+1,3,palette,{opaque=true})
    self.idlePalette = palette
  end
  drawPanel(self.panel)
end

-- FIELD_SUBSCREEN_LoadBackdrop on the upper LCD. Dim the field to
-- 10/16 brightness before drawing BG1's arrow strip at the bottom.
-- ov021 FIELD_MENU_ApplyBgScroll moves the layers 0x40 pixels per
-- tick, with a hidden offset of 0xc0. Keep the two LCDs in lockstep.
function Menu:scroll(time)
  if self.closeAt then return math.min(3,floor((time-self.closeAt)*60+1e-6))*64 end
  if self.openAt then return math.max(0,3-floor((time-self.openAt)*60+1e-6))*64 end
  return 0
end

function Menu:upper(time)
  local g = love.graphics
  self.backdrop = self.backdrop or Art.screen(self.cart,path,3,15,0)
  g.setColor(0,0,0,6/16*(1-self:scroll(time)/192))
  g.rectangle("fill",0,0,256,192)
  drawPanel(self.backdrop)
end

function Menu:focus(choice)
  self.unlit=nil
  if choice==8 then
    if self.hidden and self.layout[1] then return false end
    self.slot,self.choice,self.since=#self.layout+1,8,nil
    return true
  end
  for slot,button in ipairs(self.layout) do
    if action[button]==choice then
      self.slot,self.choice,self.since = slot,choice,nil
      return true
    end
  end
  return false
end

-- Opening the menu shows no cursor. The first direction or A brings it
-- up on the first entry without doing anything else.
function Menu:rest()
  if self.layout[1] then self:focus(action[self.layout[1]]) end
  self.unlit=true
end

function Menu:begin(p,silent,game)
  self.unlit=nil
  self.extra,self.captions,self.selects,self.hidden=nil,nil,nil,nil
  self.layout = layouts[p.stage>=4 and 6 or p.stage>0 and 5 or 4]
  if self.lastSlot and not self.layout[self.lastSlot] then self.lastSlot=nil end
  self.card = false
  if not self:focus(self.choice) then self:focus(action[self.layout[1]]) end
  self.game=game or self.game
  if game then self:customize(game) end
  if not silent then sound(self,0x554) end
end

local names={"party","dex","bag","trainerCard","save","options"}
local function text(self)
  if self.labels then return self.labels end
  self.labels={}
  for id,msg in ipairs({2,1,3,4,5,6}) do self.labels[id]=self.text:get(34,msg) end
  return self.labels
end

function Menu:customize(game)
  if not DSScreens.wantsStartRows(game) then return end
  local items={}
  for _,id in ipairs(self.layout) do
    items[#items+1]={id=names[id],place=id,label=id==4 and game.player.name or text(self)[id],
      onSelect=function() self:choose(game,action[id]) end}
  end
  items[#items+1]={id="recomp",place=8,label="RECOMP",onSelect=function() game:openRecomp() end}
  local kept,extra=DSScreens.startRows(game,items)
  self.extra=extra
  if kept==items then return end
  self.captions,self.selects,self.hidden={},{},not extra[1]
  local list={}
  for _,item in ipairs(kept) do
    if item.place==8 then self.hidden=false
    else list[#list+1]=item.place end
    self.captions[item.place]=item.label
    self.selects[item.place==8 and 8 or action[item.place]]=item.onSelect
  end
  list.screen=layouts[math.max(4,#list)].screen
  self.layout=list
  if self.lastSlot and not list[self.lastSlot] then self.lastSlot=nil end
  if not self:focus(self.choice) and not (list[1] and self:focus(action[list[1]])) then self:focus(8) end
end

function Menu:choose(game,choice)
  if choice==7 then self.card=true
  else game:menuAction(choice) end
end

function Menu:press(key)
  if self.card then
    if key=="y" then
      Ready.toggle(self.game.player,Ready.card)
      sound(self,0x54C)
    elseif key=="b" or key=="a" or key=="start" or key=="x" then
      self.card = false
      sound(self,0x548)
    end
  elseif key=="y" then return self.game.player.ready and 9 or nil
  elseif self.unlit and key~="b" and key~="start" and key~="x" then
    self.unlit,self.since=nil,nil
    sound(self,0x548)
  elseif key=="b" or key=="start" or key=="x" then
    sound(self,0x556)
    return 6
  elseif key=="a" then
    local select=self.selects and self.selects[self.choice]
    if select then
      sound(self,0x54C)
      select()
      return
    end
    if self.choice==8 then return not self.hidden and 8 or nil end
    sound(self,0x54C)
    if self.choice==7 then self.card = true
    else return self.choice end
  else
    local i = self.slot
    if self.choice==8 then
      if not self.layout[1] then return end
      if key=="up" then self:focus(action[self.layout[self.lastSlot or #self.layout]])
      elseif key=="down" then self:focus(action[self.layout[1]])
      else return end
      sound(self,0x548)
      return
    elseif key=="down" and not self.layout[i+2] then
      if self.hidden then return end
      self.lastSlot=i
      self:focus(8)
      sound(self,0x548)
      return
    end
    if key=="up" then i=i-2
    elseif key=="down" then i=i+2
    elseif key=="left" and i%2==0 then i=i-1
    elseif key=="right" and i%2==1 then i=i+1 end
    if i~=self.slot and self.layout[i] then
      self:focus(action[self.layout[i]])
      sound(self,0x548)
    end
  end
end

function Menu:tap(x,y)
  if x>=224 and x<248 and y>=168 and y<192 then return self:press("b") end
  if not self.card and x>=136 and x<184 and y>=168 and y<192 then return self:press("y") end
  if not self.card and x>=0 and x<88 and y>=168 and y<192 then
    if self.hidden then return end
    self:focus(8)
    return self:press("a")
  end
  if self.card and x>=172 and x<204 and y>=168 and y<192 then return self:press("y") end
  if self.card or x<0 or x>=256 or y<24 or y>=160 then return end
  if x%128<8 or x%128>=120 or (y-24)%48>=40 then return end
  local id = self.layout[1+floor(x/128)+floor((y-24)/48)*2]
  if id then
    self:focus(action[id])
    return self:press("a")
  end
end

-- Each icon cell contains one object. Some reserve a double-sized affine
-- region for the animation, so the object origin differs from the ink.
local function icon(cart,index)
  local cells = assert(Cells.parse(Art.member(cart,path,index+15))).cells
  local anim = assert(Animation.nanr(Art.member(cart,path,index+25)))
  local images = {}
  for _,c in ipairs(cells) do
    local o = c.oams[1]
    if not images[o.tile_index] then images[o.tile_index] = {} end
    local tile = images[o.tile_index]
    if not tile[o.palette] then
      tile[o.palette] = Art.tiles(cart,path,index,1,4,4,{first=o.tile_index,palette=o.palette})
    end
    c.image = tile[o.palette]
  end
  return function(x,y,selected,tick)
    local f = Animation.frame(anim,selected and 1 or 0,tick)
    local c = cells[f.index+1]
    local o = c.oams[1]
    love.graphics.draw(c.image,x+o.draw_x,y+o.draw_y)
  end
end

-- FIELD_MENU_ColorTask cycles two entries in OBJ palette bank 10.
local function cursor(cart)
  local cell = assert(Cells.parse(Art.member(cart,path,28))).cells[1]
  local parts = {}
  for _,o in ipairs(cell.oams) do
    local function raster(mask)
      return Art.tiles(cart,path,13,1,o.width/8,o.height/8,
        {first=o.tile_index,palette=o.palette,mask=mask})
    end
    parts[#parts+1] = {raster(),raster(161),raster(175),x=o.x,y=o.y}
  end
  return function(x,y,tick)
    local g = love.graphics
    local w = (1+math.sin(tick*math.pi/30))/2
    for i=1,3 do
      if i==2 then g.setColor(floor(9+w*8)/31,floor(18+w*5)/31,1,1)
      elseif i==3 then g.setColor(floor(31*w)/31,floor(18+w*13)/31,floor(25+w*6)/31,1) end
      for _,part in ipairs(parts) do g.draw(part[i],x+part.x,y+part.y) end
    end
    g.setColor(1,1,1,1)
  end
end

local function load(self)
  local cart = self.cart
  self.cursor = cursor(cart)
  self.bg = Art.screen(cart,path,2,14,0)
  self.footer = Art.screen(cart,common,28,29,27)
  self.close = Art.cell(cart,common,20,21,0,19)
  text(self)
end

local white = {color={1,1,1},shadow={19/31,19/31,19/31}}
function Menu:draw(p,time,passive)
  if not self.bg then load(self) end
  local g = love.graphics
  g.setColor(1,1,1,1)
  g.push()
  local offset=self:scroll(time)
  local bare=passive or self.unlit
  if offset>0 then
    if not passive then self:idle(p) end
    g.translate(0,offset)
  end
  if self.card then
    if not self.trainer then self.trainer = require("src.core.game5.menu.TrainerCard").new(self) end
    self.trainer:draw(p)
  else
    local screen = self.layout.screen
    if not self.backgrounds[screen] then self.backgrounds[screen] = Art.screen(self.cart,path,2,screen,0) end
    g.draw(self.bg)
    g.draw(self.backgrounds[screen])
    Clock.draw(self.cart,p)
    self.since = self.since or time
    local tick = floor((time-self.since)*60)
    for i,id in ipairs(self.layout) do
      local x,y = 64+(i-1)%2*128,44+floor((i-1)/2)*48
      local index = iconNumbers[id]
      if p.gender=="girl" and (id==2 or id==3) then index=index+1 end
      if not self.icons[index] then self.icons[index] = icon(self.cart,index) end
      if not bare and i==self.slot then self.cursor(x,y,floor(time*60)) end
      self.icons[index](x-32,y,not bare and i==self.slot,tick)
      self.font:draw(self.captions and self.captions[id] or id==4 and p.name or self.labels[id],x-14,y-6,white)
    end
  end
  g.draw(self.footer)
  if not passive then
    if not self.card then
      self.buttons=self.buttons or require("src.core.game5.menu.Buttons").new(self.cart,self.font)
      if not self.hidden then
        self.buttons:draw(self.captions and self.captions[8] or "RECOMP",0,168,88,not bare and self.choice==8)
        self.small:draw("Select",95,174,white)
      end
      if p.ready then self.buttons:draw("Y",136,168,48,false) end
    end
    if self.card then Ready.box(self.game,Ready.card,180,172) end
    self.close(224,168)
  end
  g.pop()
end

return Menu
