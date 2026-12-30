-- The record boards at the League's entrance (view_rankings.c). Other names
-- come from mixing records over wireless, so a list only has the player's own.
local Art = require("src.core.game4.UiArt")
local Frontier = require("src.core.game4.frontier.Save")
local Fade = require("src.core.game4.hall.Fade")
local Font = require("src.core.game4.Font")
local Records = require("src.core.game4.Records")
local Sound = require("src.core.game4.field.Sound")
local Sprites = require("src.core.game4.hall.Sprites")
local Widgets = require("src.core.game4.battle.Widgets")
local Rankings = {}
Rankings.__index = Rankings

local path, bank = "a/2/6/0", 421
local decide, change, refuse = 1501, 1504, 1522
-- How many of the Battle Tower's battles were won in one challenge.
local function average(p)
  local count = Records.get(p,16)
  return count > 0 and math.floor(Records.get(p,30)/count) or 0
end
local function streak(stat) return function(p) return Frontier.stat(p,stat) end end
-- What each board counts: the message for a number, its limit and the
-- GAME_STAT behind it or a function. The Battle Tower's are the best streaks.
local boards = {
  {first=53,{44,9999,streak(0)},{44,9999,streak(2)},{44,9999,streak(4)},{44,9999,streak(6)},{44,9999,streak(8)},
    {45,9999,average}},
  {first=65,{46,999999,42},{46,999999,10},{46,999999,12},{46,999999,11}},
}

-- page picks the board and, times three, whose records to compare.
function Rankings.new(game,page,index,done)
  local board = assert(boards[page%3+1],"Unknown record board")
  return setmetatable({game=game,onDone=done,board=board,index=index%#board,state="fadeIn",
    fade=Fade.new(6),clock=0,row=6},Rankings)
end

local function leave(self)
  Sound.effect(self.game,decide)
  self.fade,self.state = Fade.new(6,true),"fadeOut"
end

local function deleting(self,on)
  Sound.effect(self.game,decide)
  self.state,self.row = on and "delete" or "browse",on and 0 or 6
end

function Rankings:value()
  local row,p = self.board[self.index+1],self.game.player
  return math.min(row[2],type(row[3]) == "function" and row[3](p) or Records.get(p,row[3]))
end

function Rankings:action(key)
  if self.state == "browse" then
    if key == "left" or key == "right" then
      self.index = (self.index+(key == "left" and -1 or 1))%#self.board
      self.arrow,self.arrowAt = key,0
      Sound.effect(self.game,change)
    elseif key == "z" or key == "x" then leave(self)
    elseif key == "select" then deleting(self,true) end
  elseif self.state == "delete" then
    if key == "up" or key == "down" then
      self.row = self.row == 6 and 0 or 6
      Sound.effect(self.game,Sound.select)
    elseif key == "x" or (key == "z" or key == "select") and self.row == 6 then deleting(self,false)
    elseif key == "z" or key == "select" then
      Sound.effect(self.game,decide)
      Sound.effect(self.game,refuse)
      self.state = "refused"
    end
  elseif self.state == "refused" then self.state = "delete" end
end

function Rankings:pointer(x,y)
  if self.state == "refused" then return self:action("z") end
  if self.state == "delete" and y >= 56 and y < 72 and x >= 40 and x < 216 then
    if self.row == 0 then return self:action("z") end
    self.row = 0
    return Sound.effect(self.game,Sound.select)
  end
  if y >= 168 and y < 184 then
    if x >= 192 then self:action("x") elseif x >= 8 and x < 136 then self:action("select") end
  elseif (y-96)^2 < 256 then
    if (x-16)^2+(y-96)^2 < 256 then self:action("left")
    elseif (x-240)^2+(y-96)^2 < 256 then self:action("right") end
  end
end

function Rankings:update(dt)
  self.clock = self.clock+dt*30
  while self.clock > 1-1e-6 and not self.done do
    self.clock = self.clock-1
    if self.arrowAt then self.arrowAt = self.arrowAt < 6 and self.arrowAt+1 or nil end
    if self.fade then
      self.fade:tick()
      if self.fade.done then
        if self.state == "fadeOut" then self.done = true;return self.onDone() end
        self.fade,self.state = nil,"browse"
      end
    end
  end
end

-- Caches from before this screen don't have its pictures, and get a plain one.
local function load(self)
  local cart = self.game.cart
  local ink = Widgets.colors(cart,"a/0/1/6",7)
  local art = {font=Font.new(cart),small=Font.new(cart,4),ink={color=ink[1],shadow=ink[2]},
    title={color=ink[1],shadow=ink[2],align="center"},label={color=ink[3],shadow=ink[1],align="center"}}
  pcall(function()
    local lower,upper = Art.screen(cart,path,3,5,1),Art.screen(cart,path,2,4,0)
    art.sprites = Sprites.new(cart,path,9,8,7,6)
    -- The buttons are written in the second palette of the picture itself.
    local own = Widgets.colors(cart,path,1)
    art.label = {color=own[16+3],shadow=own[16+1],align="center"}
    art.lower,art.upper = lower,upper
  end)
  self.art = art
end

function Rankings:draw()
  local g,game,text = love.graphics,self.game,self.game.dialogue
  if not self.art then load(self) end
  local art,font = self.art,self.art.font
  local plain = not art.lower
  if game.dualScreen then
    game:screen(1)
    if plain then g.setColor(.75,.85,.95);g.rectangle("fill",0,0,256,192)
    else g.setColor(1,1,1);g.draw(art.upper) end
    if self.fade then self.fade:draw(g) end
    game:screen(2)
  end
  g.setColor(1,1,1)
  if plain then g.rectangle("fill",0,0,256,192) else g.draw(art.lower) end
  local first,row = self.board.first+2*self.index,self.board[self.index+1]
  if self.state == "delete" or self.state == "refused" then
    game.hud:window(16,8,224,32)
    font:draw(text:message(bank,self.state == "delete" and 48 or 52,nil,true),16,8,art.ink)
  else
    font:draw(text:message(bank,first),128,8,art.title)
    font:draw(text:message(bank,first+1),128,24,art.title)
  end
  local own = {"1",game.player.name}
  font:draw(text:message(bank,42,own),40,56,art.ink)
  font:draw(text:message(bank,43,own),56,56,art.ink)
  local value = text:message(bank,row[1],tostring(self:value()))
  font:draw(value,216-font:width(value),56,art.ink)
  if art.sprites then
    local s = art.sprites
    s:draw(self.arrowAt and self.arrow == "left" and 4 or 3,0,16,96)
    s:draw(self.arrowAt and self.arrow == "right" and 6 or 5,0,240,96)
    s:draw(self.state == "fadeOut" and 1 or 0,0,224,176)
    s:draw((self.state == "delete" or self.state == "refused") and 9 or 8,0,64,176)
    if self.row == 0 then s:draw(7,0,128,64) else s:draw(2,0,224,176) end
  else
    g.setColor(.3,.5,.8)
    for _,b in ipairs({{8,168,128,16},{192,168,64,16},{8,88,16,16},{232,88,16,16}}) do g.rectangle("fill",unpack(b)) end
    g.setColor(1,1,1)
    font:draw("<",16,88,art.label)
    font:draw(">",240,88,art.label)
    if self.row == 0 then g.setColor(.8,.2,.2);g.rectangle("line",36,56,184,16);g.setColor(1,1,1) end
  end
  art.small:draw(text:message(bank,41),224,168,art.label)
  art.small:draw(text:message(bank,40),80,168,art.label)
  if self.fade then self.fade:draw(g) end
end

return Rankings
