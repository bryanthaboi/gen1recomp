-- The PC's Hall of Fame (hall_of_fame_showcase.c): one page for each win, the
-- newest first. The upper screen shows one Pokémon and what it knew, the lower
-- one the whole team, the date and three buttons.
local Art = require("src.core.game4.UiArt")
local Fade = require("src.core.game4.hall.Fade")
local Font = require("src.core.game4.Font")
local Portrait = require("src.core.game4.battle.Portrait")
local Shiny = require("src.core.game4.battle.Shiny")
local Sound = require("src.core.game4.field.Sound")
local Sprites = require("src.core.game4.hall.Sprites")
local Walker = require("src.core.game4.hall.Walker")
local Widgets = require("src.core.game4.battle.Widgets")
local Showcase = {}
Showcase.__index = Showcase

local path, bank, months = "a/0/9/7", 181, 239
local logoff = 1549
local places = {{56,72},{128,72},{200,72},{56,136},{128,136},{200,136}}
local exit = {224,176}
-- Where up, down, left and right lead to. 7 is the exit.
local ways = {up={1,2,3,1,2,3},down={4,5,6,7,7,7},left={1,1,2,4,4,5},right={2,3,3,5,6,6}}

function Showcase.new(game,done)
  local self = setmetatable({game=game,onDone=done,teams=game.player.hallOfFame and game.player.hallOfFame.teams or {},
    total=game.player.hallOfFame and game.player.hallOfFame.total or 0,
    page=1,at=1,back=6,clock=0,ticks=0,fade=Fade.new(6),state="fadeIn"},Showcase)
  self:open(1)
  return self
end

function Showcase:open(page)
  self.page = math.max(1,math.min(#self.teams,page))
  self.team = self.teams[#self.teams+1-self.page] or {mons={}}
  self.icons,self.iconsFrom = {},self.ticks
  if love and love.graphics then
    for i,mon in ipairs(self.team.mons) do
      local from = (mon.species == 98 or mon.species == 99) and 6 or 2 -- Krabby and Kingler
      self.icons[i] = Walker.new(self.game.cart,self.game.player,mon,path,{11,12,from},{14,15,from})
    end
  end
  self:show(self.at)
end

function Showcase:show(i) self.shown = self.team.mons[i] and i or nil end

local function turn(self,by)
  if self.page+by < 1 or self.page+by > #self.teams then return end
  Sound.effect(self.game,Sound.select)
  self.icons = {}
  self.state,self.button,self.press,self.next = "press",by < 0 and 0 or 1,0,by
  return true
end

local function leave(self)
  Sound.effect(self.game,Sound.select)
  self.state,self.button,self.press,self.next = "press",2,0,nil
end

local function moveTo(self,i)
  if i == 7 and self.at ~= 7 then self.back = self.at end
  self.at = i
  self:show(i)
end

function Showcase:action(key)
  if self.state ~= "input" then return end
  if key == "x" or key == "z" and self.at == 7 then return leave(self) end
  if key == "z" then return self:show(self.at) end
  local way = ways[key]
  if not way then return end
  local to = self.at == 7 and (key == "up" and self.back or 7) or way[self.at]
  if to ~= self.at then
    moveTo(self,to)
    return Sound.effect(self.game,Sound.select)
  end
  local column = self.at < 7 and (self.at-1)%3
  if key == "right" and column == 2 then turn(self,1)
  elseif key == "left" and column == 0 then turn(self,-1) end
end

function Showcase:pointer(x,y)
  if self.state ~= "input" then return end
  if not self.game.dualScreen then x,y = x*2-128,y*2-192 end
  if y >= 88 and y < 120 and x >= 0 and x < 24 then return turn(self,-1) end
  if y >= 88 and y < 120 and x >= 232 and x < 256 then return turn(self,1) end
  if x >= 192 and x < 256 and y >= 160 and y < 192 then
    moveTo(self,7)
    return leave(self)
  end
  for i=1,6 do
    local dx,dy = x-places[i][1],y-(i > 3 and 128 or 64)
    if dx*dx+dy*dy < 32*32 then
      moveTo(self,i)
      if self.shown then Sound.effect(self.game,Sound.select) end
      return
    end
  end
end

function Showcase:tick()
  self.ticks = self.ticks+1
  if self.state == "fadeIn" then
    self.fade:tick()
    if self.fade.done then self.fade,self.state = nil,"input" end
  elseif self.state == "press" then
    if self.press == 6 then
      if self.next then self.state = "turn"
      else
        self.state,self.fade = "fadeOut",Fade.new(6,true)
        Sound.effect(self.game,logoff)
      end
      self.press = nil
    else self.press = self.press+1 end
  elseif self.state == "turn" then
    self.state = "input"
    self:open(self.page+self.next)
  elseif self.state == "fadeOut" then
    self.fade:tick()
    if self.fade.done then
      self.done = true
      self.onDone()
    end
  end
end

function Showcase:update(dt)
  self.clock = self.clock+dt*30
  while self.clock > 1-1e-6 and not self.done do
    self.clock = self.clock-1
    self:tick()
  end
end

-- ------- drawing

local function load(self)
  local cart = self.game.cart
  local ink = Widgets.colors(cart,"a/0/1/6",7)
  self.art = {font=Font.new(cart),small=Font.new(cart,4),ink={color=ink[15],shadow=ink[2]},
    -- Blue for a male and red for a female, as the text itself says.
    gender={[0]={color=ink[7],shadow=ink[8]},{color=ink[3],shadow=ink[4]}},
    label={align="center",color=ink[15],shadow=ink[1]},
    lower=Art.screen(cart,path,1,0,2),upper=Art.screen(cart,path,4,3,5),
    buttons=Sprites.new(cart,path,6,7,8,9),pressed=Sprites.new(cart,path,6,7,8,9,1)}
end

local function drawTeam(self,g)
  local art,text = self.art,self.game.dialogue
  g.draw(art.lower)
  for i,icon in pairs(self.icons) do icon:draw(0,self.ticks-self.iconsFrom,places[i][1],places[i][2]) end
  local function button(id,x,y)
    local look = self.press and self.button == id and self.press < 5 and self.press > 0 and art.pressed or art.buttons
    look:draw(id,0,x,y)
  end
  if self.page > 1 then button(0,12,104) end
  if self.page < #self.teams then button(1,244,104) end
  button(2,exit[1],exit[2])
  local at = places[self.at] or exit
  art.buttons:draw(self.at == 7 and 4 or 3,self.ticks,at[1],at[2])
  art.small:draw(text:message(bank,6),224,168,art.label)
  local year,month,day = (self.team.date or ""):match("^(%d+)-(%d+)-(%d+)$")
  if year then
    art.font:draw(text:message(bank,0,{tostring(self.total+1-self.page),year,
      text:message(months,tonumber(month)-1),tostring(tonumber(day))}),8,0,art.ink)
  end
end

local function drawMon(self,g)
  local art,cart,text = self.art,self.game.cart,self.game.dialogue
  g.draw(art.upper)
  local mon = self.shown and self.team.mons[self.shown]
  if not mon then return end
  local gender = Walker.gender(cart,mon)
  local female = gender == 1
  local y = 64+Portrait.lift(cart,Portrait.of(mon),false,female)-Portrait.timing(cart,mon.species,false).shadowHeight
  g.draw(Portrait.get(cart,Portrait.of(mon),false,1,female,Shiny.of(self.game.player,mon)),24,y-40)
  local function print(line,x,row,ink) art.font:draw(line,x,row,ink or art.ink) end
  local species = text:message(237,mon.species)
  print(mon.nickname or species,144,16)
  print(species,144,56)
  if gender < 2 and mon.species ~= 29 and mon.species ~= 32 then
    print(text:message(bank,3+gender),152+art.font:width(species),56,art.gender[gender])
  end
  print(text:message(bank,1,tostring(mon.level)),144,72)
  local by = text:message(bank,2)
  print(by,144,112)
  print(mon.ot or "",144+art.font:width(by),112)
  for i,move in ipairs(mon.moves or {}) do
    local name = text:message(750,move) or "-"
    print(name,(i%2 == 1 and 8 or 136)+56-math.floor(art.font:width(name)/2),i > 2 and 168 or 144)
  end
end

-- One screen holds both, one above the other, as the team and the details
-- belong together.
function Showcase:draw()
  local g,game = love.graphics,self.game
  if not self.art then load(self) end
  if not game.dualScreen then
    g.setColor(0,0,0)
    g.rectangle("fill",0,0,256,192)
  end
  for i=1,2 do
    g.push()
    if game.dualScreen then game:screen(i)
    else g.scale(.5);g.translate(128,(i-1)*192) end
    g.setColor(1,1,1);
    (i == 1 and drawMon or drawTeam)(self,g)
    if self.fade then self.fade:draw(g) end
    g.pop()
  end
end

return Showcase
