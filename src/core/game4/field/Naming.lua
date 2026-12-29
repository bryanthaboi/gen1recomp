-- US naming_screen.c. Keep the touch layout in native pixels and place the
-- other screen's question in the empty line above the name.
local Actors = require("src.core.game4.Actors")
local Art = require("src.core.game4.UiArt")
local Animation = require("src.import.gen5.Animation")
local Font = require("src.core.game4.Font")
local Widgets = require("src.core.game4.battle.Widgets")
local DSMenus = require("src.mods.DSMenus")
local Naming = {}
Naming.__index = Naming
local path = "a/0/3/1"
local floor = math.floor
local prompts = {player=0, pokemon=1, rival=3}
local movement = {up={0,-1}, down={0,1}, left={-1,0}, right={1,0}}
local home = {1,1,2,2,3,3,false,false,4,4,4,5,5}
local buttons = {
  {x=25, col=1, anim=3}, {x=57, col=3, anim=8}, {x=89, col=5, anim=13},
  {x=157, col=9, anim=23}, {x=197, col=12, anim=25},
}

-- Each entry is one DS glyph, including the selectable spaces. Some of
-- the symbols have different Unicode equivalents in the host font table.
local function row(text)
  local chars = {}
  for ch in text:gmatch("[%z\1-\127\194-\244][\128-\191]*") do chars[#chars+1] = ch end
  for i = #chars+1, 13 do chars[i] = " " end
  return chars
end
local symbols = {}
for _, id in ipairs({467,468,469,470,471,472,473,474,477,475,476}) do
  symbols[#symbols+1] = Font.character(id)
end
local pages = {
  {row("ABCDEFGHIJ ,."), row("KLMNOPQRST ’-"), row("UVWXYZ     ♂♀"), row(""), row("0123456789")},
  {row("abcdefghij ,."), row("klmnopqrst ’-"), row("uvwxyz     ♂♀"), row(""), row("0123456789")},
  {row(",.:;!?   ♂♀"), row("“”‘’()"), row("…·~@#%+-*/="), row("◉●■▲◆♠♥♦♣★♪"), row(table.concat(symbols))},
}

local function board(self, page)
  self.grids = self.grids or {}
  if not self.grids[page] then
    self.grids[page] = DSMenus.names(pages[page], {lower=page==2, title=self.prompt, maxLen=self.max,
      page=page}, Font.knows)
  end
  return self.grids[page]
end

function Naming.new(game, kind, mon, onAccept)
  local actor = (kind == "player" and mon) or game.player
  local female = actor and actor.sprite == Actors.female
  local pokemon = kind == "pokemon"
  local species = pokemon and game.dialogue:message(237, mon.species)
  return setmetatable({
    game=game, kind=kind, mon=mon, onAccept=onAccept, female=female,
    prompt=assert(game.dialogue:message(249, prompts[kind], species)),
    name={}, max=pokemon and 10 or 7, page=1, col=1, row=1, since=game.time,
  }, Naming)
end

local function ticks(self)
  return floor((self.game.time-self.since)*60)
end

local function accept(self)
  if self.done then return end
  self.done = true
  self.game:effect(1506)
  local name = table.concat(self.name)
  if not name:find("%S") then
    -- src/naming_screen.c:645
    local silver = self.game.version == "soulsilver"
    if self.kind == "pokemon" then name = nil
    elseif self.kind == "rival" then name = self.game.dialogue:message(254,silver and 85 or 84)
    else name = self.game.dialogue:message(254,(silver and 42 or 0)+(self.female and 18 or 0)+math.random(18)-1) end
  end
  self.onAccept(name)
end

local function press(self, button)
  if button == 5 then return accept(self) end
  if button == 4 then
    if #self.name == 0 then return end
    table.remove(self.name)
    self.back = ticks(self)
    self.game:effect(1500)
  elseif button then
    if self.page == button then return end
    self.fromPage, self.page, self.change = self.page, button, ticks(self)
    self.pageSoundAt=self.game.time+12/60
    self.game:effect(1693)
  elseif self.row > 0 and #self.name < self.max then
    self.name[#self.name+1] = board(self,self.page)[self.row][self.col]
    self.flash = ticks(self)
    self.game:effect(1515)
    if #self.name == self.max then self.col, self.row = 13, 0 end
  end
end

function Naming:action(key)
  if self.done then return end
  self.touch, self.flash = false, nil
  if movement[key] then
    local dx, dy = unpack(movement[key])
    local previous = self.row == 0 and home[self.col]
    repeat
      self.col = (self.col-1+dx)%13+1
      self.row = (self.row+dy)%6
    until self.row ~= 0 or (home[self.col] and home[self.col] ~= previous)
    self.game:effect(1500)
  elseif key == "start" or key == "escape" then
    self.col, self.row = 13, 0
    self.game:effect(1500)
  elseif key == "select" then press(self,self.page%3+1)
  elseif key == "z" then press(self,self.row == 0 and home[self.col])
  elseif key == "x" or key == "backspace" then press(self,4)
  elseif key == "return" then press(self,5)
  elseif key == "r" and #self.name > 0 then
    local last = self.name[#self.name]
    self.name[#self.name] = last:lower() == last and last:upper() or last:lower()
    self.game:effect(1515)
  end
end

function Naming:pointer(x,y)
  if self.done then return end
  self.touch, self.flash = true, nil
  if y >= 60 and y <= 82 then
    for i,b in ipairs(buttons) do
      if x >= b.x and x <= b.x + (i <= 3 and 31 or 32) then
        self.col, self.row = b.col, 0
        return press(self,i)
      end
    end
  elseif x >= 28 and x < 236 and y >= 88 and y < 183 then
    self.col, self.row = floor((x-28)/16)+1, floor((y-88)/19)+1
    press(self)
  end
end

local function load(self)
  local cart = self.game.cart
  self.background = Art.screen(cart,path,2,4,0,{opaque=true})
  self.boards, self.cells = {}, {}
  self.bank = assert(Animation.nanr(Art.member(cart,path,14)))
  self.colors = Widgets.colors(cart,path,0)
  self.keys = {color=self.colors[30], shadow=self.colors[31], align="center"}
  self.text = {color=self.colors[14], shadow=self.colors[15], align="center"}
  if self.kind == "pokemon" then self.ui = Widgets.new(cart) end
end

local function drawBoard(self, page, x, y)
  local g, colors = love.graphics, self.colors
  if not self.boards[page] then
    self.boards[page] = Art.screen(self.game.cart,path,2,page+5,0)
  end
  g.setColor(1,1,1)
  g.draw(self.boards[page],x,y)
  local base = ({20,23,29})[page]
  g.setColor(colors[base])
  g.rectangle("fill",x+16,y+8,208,96)
  g.setColor(colors[base-1])
  for i, line in ipairs(board(self,page)) do
    for j,ch in ipairs(line) do
      local left, top = x+16*j, y+8+(i-1)*19
      if (i+j)%2 == 1 then g.rectangle("fill",left,top,16,19) end
      if ch ~= " " then self.game.font:draw(ch,left+8,top+4,self.keys) end
    end
  end
  g.setColor(1,1,1)
end

function Naming:draw()
  if not self.background then load(self) end
  local g, font, tick = love.graphics, self.game.font, ticks(self)
  local function sprite(id,x,y,age)
    local frame = Animation.frame(self.bank,id,age or tick)
    local index = frame.cell_id
    if not self.cells[index] then
      self.cells[index] = Art.cell(self.game.cart,path,10,12,index,1)
    end
    self.cells[index](x+frame.translate_x,y+frame.translate_y)
  end
  g.setColor(1,1,1)
  if self.game.dualScreen then
    self.game.hud:message(self.prompt)
    self.game.hud:focusIndicator(floor(ticks(self)/2)) -- src/naming_screen.c:523
    self.game:screen(2)
    g.setColor(1,1,1)
  end
  g.draw(self.background,0,0)
  if not self.game.dualScreen then font:draw(self.prompt,146,6,self.text) end
  if self.ui then
    local m = self.mon
    self.ui:icon(m,24,tick%23 >= 20 and 2 or 8,0)
    if m.gender ~= 2 and m.gender ~= "none" then
      sprite((m.gender == 1 or m.gender == "female" or m.female) and 46 or 45,210,27)
    end
  else sprite(self.kind=="group" and 54 or self.kind=="box" and 47 or self.kind=="rival" and 51 or self.female and 49 or 48,24,8) end
  for i=1,self.max do
    local x = 80+(i-1)*12
    sprite(i==#self.name+1 and 44 or 43,x,39)
    if self.name[i] then font:draw(self.name[i],x+6,24,self.text) end
  end

  local age = self.change and tick-self.change
  if age and age < 12 then
    drawBoard(self,self.fromPage,11,80+age*10)
    drawBoard(self,self.page,math.min(11,age*24-238),80)
  else
    drawBoard(self,self.page,11,80)
  end
  local dx = age and age >= 11 and ({4,4,-3,-3,2,2})[age-10] or 0
  sprite(37,22+dx,56)
  for i,b in ipairs(buttons) do
    local anim = self.page == i and b.anim-3 or b.anim
    if i == 4 and self.back and tick-self.back < 8 then anim = 24 end
    sprite(anim,b.x+1+dx,68)
  end
  local flash = self.flash and tick-self.flash
  if self.row > 0 and flash and flash < 18 then
    g.setColor(1,1,1,0.5)
    sprite(60,26+(self.col-1)*16,91+(self.row-1)*19,flash)
    g.setColor(1,1,1)
  elseif not self.touch then
    if self.row == 0 then
      local id = home[self.col]
      sprite(id<=3 and 40 or 41,buttons[id].x+(id>3 and 1 or 0),68)
    else sprite(39,26+(self.col-1)*16,91+(self.row-1)*19) end
  end
end

return Naming
