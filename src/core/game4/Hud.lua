-- DialogBox_AddWindowToLayer3, DrawFrame2Tilemap and draw_map_name.c.
-- Work in DS pixels, with the original 27 by 4 tile message area.
local Art = require("src.core.game4.UiArt")
local Graphics = require("src.import.gen5.Graphics")
local Choices = require("src.core.game4.field.Choices")
local Font = require("src.core.game4.Font")
local Maps = require("src.core.game4.Maps")
local FieldLayer = require("src.core.ds.FieldLayer")
local Hud = {}
Hud.__index = Hud
local g = love and love.graphics
local fieldInk = {color={82/255,82/255,90/255},shadow={165/255,165/255,173/255}}

function Hud.new(cart, font)
  return setmetatable({cart=cart, regular=font, font=Font.new(cart,1),
    banners={}, frames={}, buttons={}}, Hud)
end

-- Buildings have no banner, and leaving one shows the outdoor name again.
Hud.bannerId = Maps.banner

-- Every floor of a cave shows the name of the place, without the floor.
function Hud:placeName(map)
  self.places = self.places or require("src.core.game4.Dialogue").new(self.cart)
  return self.places:message(279, Maps[map].section)
end

-- Draw on the primary LCD even when a menu or battle owns the field.
local shortcutInk={align="right",color={1,1,1},shadow={0.10,0.15,0.22}}
function Hud:shortcut(text)
  local width=self.regular:width(text)+14
  g.setColor(0.04,0.09,0.16,0.88)
  g.rectangle("fill",252-width,4,width,20,3,3)
  self.regular:draw(text,245,6,shortcutInk)
end

function Hud:frame(id)
  if not self.frames[id] then
    local image = Art.tiles(self.cart, "a/0/3/8", 2+id, 26+id, 6, 3)
    local tiles = {}
    for i = 0,17 do
      tiles[i] = g.newQuad(i%6*8, math.floor(i/6)*8, 8, 8, 48, 24)
    end
    self.frames[id] = function(rows)
      local last = (rows or 4) + 1
      for row = 0,last do
        local first = row == 0 and 0 or row == last and 12 or 6
        for col = 0,31 do
          local t = col < 2 and col or col >= 29 and col-26 or 2
          if t ~= 2 or first ~= 6 then g.draw(image, tiles[first+t], col*8, 184-(last-row)*8) end
        end
      end
    end
  end
  return self.frames[id]
end

-- src/battle/battle_main.c:527
function Hud:corner(frame)
  local c=Graphics.nclr(self.cart:member("a/0/3/8",26+(frame or self.frameId or 0))).colors[11]
  return c.r/255,c.g/255,c.b/255
end

-- src/render_text.c:149
local function inked(self)
  if not self.inks then
    self.inks={}
    for i,c in ipairs(Graphics.nclr(self.cart:member("a/0/1/6",8)).colors) do
      self.inks[i-1]={c.r/255,c.g/255,c.b/255}
    end
  end
  return {color=fieldInk.color,shadow=fieldInk.shadow,inks=self.inks}
end

function Hud:message(text, frame, left)
  g.setColor(1,1,1)
  g.rectangle("fill", 16,152,216,32)
  self:frame(frame or self.frameId or 0)()
  local lines = self.font:wrap(text,216)
  local ink = text:find("\4",1,true) and inked(self) or fieldInk
  for i = 1, math.min(2,#lines) do
    self.font:draw(lines[i],16+(left or 0),136+i*16,ink)
  end
end

-- src/gts/gts_main_menu.c:641
function Hud:line(text, frame)
  g.setColor(1,1,1)
  g.rectangle("fill", 16,168,216,16)
  self:frame(frame or self.frameId or 0)(2)
  self.font:draw(text,16,168,fieldInk)
end

-- render_window_icons.c composites the three 2x2 arrow cells over the
-- right edge of the current text frame. Each pose lasts nine frames.
function Hud:arrow(time,frame)
  local id=frame or self.frameId or 0
  self.arrows=self.arrows or {}
  self.arrows[id]=self.arrows[id] or {}
  local frames=self.arrows[id]
  local index=math.floor(time*60/9+0.001)%4
  if index==3 then index=1 end
  if not frames[index] then
    frames[index]=Art.tiles(self.cart,"a/0/3/8",22,26+id,2,2,{first=index*4})
  end
  g.setColor(1,1,1)
  g.draw(frames[index],237,168)
end

-- src/palette_blink.c:118
function Hud:focusIndicator(tick)
  if tick and tick%32>=24 then return end
  self.focus=self.focus or Art.tiles(self.cart,"a/0/1/6",6,8,3,4)
  g.setColor(1,1,1)
  g.draw(self.focus,208,152)
end

function Hud:yesNo(no)
  g.setColor(1,1,1)
  for i = 0,1 do
    local id = 2 + i*2 + ((i==1) == no and 1 or 0)
    if not self.buttons[id] then
      self.buttons[id] = Art.screen(self.cart, "a/1/5/2", 1, id, 0, {bank=-i})
    end
    g.draw(self.buttons[id],208,80+i*32)
  end
end

-- DrawFrame1Tilemap uses a separate 3x3 set for lists and statistics.
function Hud:window(x,y,w,h)
  if not self.border then
    self.border=Art.tiles(self.cart,"a/0/3/8",0,25,3,3)
    self.edges={}
    for i=0,8 do self.edges[i]=g.newQuad(i%3*8,math.floor(i/3)*8,8,8,24,24) end
  end
  g.setColor(1,1,1)
  for row=-8,h,8 do
    local offset=row<0 and 0 or row==h and 6 or 3
    for col=-8,w,8 do
      local tile=offset+(col<0 and 0 or col==w and 2 or 1)
      g.draw(self.border,self.edges[tile],x+col,y+row)
    end
  end
end

-- The money window of a shop or service that takes payment.
function Hud:money(game)
  require("src.core.game4.field.ops.Lift").draw(self,game)
  require("src.core.game4.field.Boxes").draw(self,game)
  if not game.showMoney then return end
  self.prices=self.prices or require("src.core.game4.Dialogue").new(self.cart)
  self:window(160,16,80,32)
  self.regular:draw(self.prices:message(435,30),160,16)
  self.regular:draw(self.prices:message(435,31,{("%6d"):format(game.player.money)}),240,32,{align="right"})
end

function Hud:draw(game)
  local p = game.player
  self.frameId = p.settings and p.settings[6] or 0
  g.setColor(1,1,1)
  require("src.core.game4.field.ops.Hideout").draw(self,game)
  if game.choice then return game.starterView:draw(game) end
  if game.menu then return game.menu:draw(game) end
  if game.list then
    local l=game.list
    self:fade(game)
    g.setColor(1,1,1)
    -- On two screens they can be buttons, and the window isn't needed.
    local buttons=Choices.list(game)
    local rows=math.min(#l.items,8)
    local first=math.max(0,math.min(l.cursor-math.ceil(rows/2),#l.items-rows))
    if not buttons then self:window(l.left,l.top,248-l.left,16*rows) end
    for row=1,buttons and 0 or rows do
      local i=first+row
      local entry=l.items[i]
      local y=l.top+(row-1)*16
      if i==l.cursor then self.regular:draw("‣",l.left,y) end
      local column=entry.column
      self.regular:draw(column and column.head or entry.text or "",l.left+12,y)
      if column then self.regular:draw(column.text,l.left+column.x,y) end
    end
    if game.showSavings then
      self:window(8,8,88,16)
      self.regular:draw("$"..tostring(p.savings or 0),92,8,{align="right"})
    end
    self:money(game)
    local hint=l.items[l.cursor].hint or l.question
    if hint then self:message(hint) end
    if game.marks and game.dualScreen and hint==l.question then self:focusIndicator() end
    return
  end
  require("src.core.game4.field.Threshold").drawArrow(self,game)
  self:money(game)
  local banner = Hud.bannerId(p.map)
  if game.areaTimer > 0 and banner then
    if not self.banners[banner] then
      self.banners[banner] = Art.tiles(self.cart, "a/1/6/3", banner, banner+1, 17, 4, {first=1})
    end
    local top = -math.floor(32 * (1-math.min(1,game.areaTimer*6,(2.4-game.areaTimer)*6)))
    g.draw(self.banners[banner],0,top)
    self.regular:draw(self:placeName(p.map),70,top+8,{align="center"})
  end
  -- A call that a script makes is read on a black screen.
  local under=game.shade and game.shade.under
  if under then self:fade(game);g.setColor(1,1,1) end
  if game.unlock then
    if not game.dualScreen then require("src.core.game4.FieldMenu").drawUnlock(game) end
    self:message(game.unlock.message)
  elseif game.dialog then
    self:message(Font.cut(game.dialog,math.floor(game.textTime)))
    if not game:isPrinting() then
      if game.prompt and not game.pages[1] then
        if not game.dualScreen then self:yesNo(game.no) end
      elseif game.pages[1] or game.more then
        if self.waits~=game.dialog then self.waits,self.since=game.dialog,game.time end
        self:arrow(game.time-self.since)
      end
      if game.marks and game.dualScreen and not game.pages[1] then self:focusIndicator() end
    end
  elseif game.toastTimer > 0 then self:message(game.toast) end
  if not game.dualScreen then require("src.core.game4.FieldMenu").drawCaller(game,nil,1) end
  if not under then self:fade(game) end
end

-- Only the upper display uses the horizontal shutter. The lower menu
-- fades to black and back on the same six ticks.
function Hud:fade(game,lower)
  local shade=game.shade
  if shade and shade.cover then return shade.cover:draw(g) end
  if shade then
    local f=math.floor(shade.time*30)/math.max(1,math.floor(shade.length*30))
    g.setColor(shade.white and 1 or 0,shade.white and 1 or 0,shade.white and 1 or 0,
      shade.out and math.min(1,f) or 1-math.min(1,f))
    g.rectangle("fill",0,0,256,192)
    return
  end
  local opacity=game.fade and game.fade/0.22 or game.motion and game.motion.opacity
  local shutter=not lower and game.motion and game.motion.shutter
  local wipe=not lower and game.motion and game.motion.wipe
  local function close(x,y,w,h)
    g.setColor(0,0,0,1)
    local function cover(...) g.rectangle("fill",...) end
    if wipe then return require("src.core.game4.field.Passage").wipe(wipe,game.motion.wiped,cover,x,y,w,h) end
    local k=shutter*h/192
    cover(x,y,w,k)
    cover(x,y+h-k,w,k)
  end
  if shutter and shutter<=0 then shutter=nil end
  if shutter then wipe=nil end
  if shutter or wipe then
    if not FieldLayer.paint(game,2,close) then close(0,0,256,192) end
  elseif opacity and opacity>0 then
    local white=game.motion and game.motion.pale and 1 or 0
    g.setColor(white,white,white,opacity)
    g.rectangle("fill",0,0,256,192)
  end
end

return Hud
