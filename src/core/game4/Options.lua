-- OptionsApp's upper window remains visible on two screens. One screen
-- temporarily places the sample opposite the control being edited.
local Art = require("src.core.game4.UiArt")
local Sound = require("src.core.game4.field.Sound")
local Options = {}
Options.__index = Options
local path = "a/0/7/2"
local counts = {3,2,2,2,2,20,2}
local fade = 12 -- src/options_app.c:424
local start = {9,12,14,16,18,20,7}
local positions = {{132,180,228},{132,180},{140,220},{140,220},{140,220},{180}}
local white = {color={1,1,1}}
local centered = {align="center",color={1,1,1}}
local selected = {align="center"}

function Options.new(game)
  local cart = game.cart
  local function cell(id, index)
    return Art.cell(cart,path, id == 12 and 6 or id == 9 and 4 or 5,id,index,id == 12 and 1 or 0)
  end
  local self = setmetatable({values={}, row=1, strings={},
    bg=Art.screen(cart,path,7,17,2,{opaque=true}), cursor=Art.screen(cart,path,7,18,2),
    marker={cell(9,0),cell(9,1)}, left={cell(10,0),cell(10,1)}, right={cell(11,0),cell(11,1)},
    buttons={cell(12,0),cell(12,2),cell(12,1),cell(12,3)},tick=0},Options)
  for i=0,59 do self.strings[i] = game.dialogue:message(45,i) end
  self.strings[19] = "L=A"
  for i=1,6 do self.values[i] = game.player.settings[i] end
  self.values[7] = 1 -- QUIT
  return self
end

-- The chosen button lights up for 8 of 12 frames, then it gets dark. Only then
-- is the menu back.
local function leave(self,game,confirmed)
  if confirmed then for i=1,6 do game.player.settings[i] = self.values[i] end end
  game.audio.mono = game.player.settings[4] == 1
  -- B from anywhere else lights QUIT up without its frame.
  self.plain = not confirmed and (self.row < 7 or self.values[7] == 0)
  if not self.plain then self.row = 7 end
  self.leaving,self.button,self.game = 0,confirmed and 0 or 1,game
  game:effect(confirmed and 1562 or Sound.cancel)
end

local function darkness(self)
  local left,step=self.leaving,nil
  if left then step=left<10 and 0 or math.floor((left-10)/2)+1 else step=6-math.floor(self.tick/2) end
  return math.floor(math.max(0,math.min(6,step))*16/6)/16
end

function Options:update(dt)
  self.tick = (self.tick or 0)+dt*60
  if not self.leaving then return end
  self.leaving = self.leaving+dt*60
  if self.leaving >= 10+fade then
    self.leaving = nil
    if self.game.menu then self.game.menu.options = nil end
  end
end

local function changed(self,game)
  if self.row==6 then self.preview=(game.time or 0)+1.2
  elseif self.row==1 then self.testStart=game.time or 0
  elseif self.row==4 then game.audio.mono = self.values[4] == 1 end
end

function Options:action(game,key)
  if self.leaving then return end
  local row = self.row
  if key == "select" then
    game.menu.recomp = require("src.core.game4.Recomp").new(game)
    return game:effect(Sound.select)
  elseif key == "x" or key == "escape" then return leave(self,game,false)
  elseif key == "up" or key == "down" then
    self.row = (row-1+(key == "down" and 1 or -1))%7+1
    self.preview = self.row==6 and ((game.time or 0)+1.2) or nil
  elseif key == "z" and row == 7 then return leave(self,game,self.values[7] == 0)
  elseif row == 7 and (key == "right" or key == "left") then
    local to = key == "left" and 0 or 1
    if self.values[7] == to then return end
    self.values[7] = to
  elseif key == "right" or key == "left" then
    self.values[row] = (self.values[row] + (key == "left" and -1 or 1)) % counts[row]
    if row == 6 then self.pushed = {key=key,at=self.tick or 0} end
    changed(self,game)
  else return end
  game:effect("confirm")
end

function Options:pointer(game,x,y)
  if y < 24 or self.leaving then return end
  if y>=168 and x<116 then return self:action(game,"select") end
  self.row = math.floor(y/24)
  self.preview=nil
  if self.row == 7 then
    if x < 116 then return end
    self.values[7] = x < 182 and 0 or 1
    leave(self,game,x < 182)
  elseif self.row == 6 then self:action(game,x < 180 and "left" or "right")
  else
    for i,pos in ipairs(positions[self.row]) do
      if math.abs(x-pos) < 24 then
        self.values[self.row] = i-1
        changed(self,game)
        game:effect(Sound.select)
      end
    end
  end
end

function Options:draw(game)
  local g, font, s = love.graphics, game.font, self.strings
  local now=game.time or 0
  local sample=s[40+self.values[6]]
  if self.testStart then
    local rate=require("src.core.game4.TextSpeed")(self.values)
    sample=sample:sub(1,math.floor((now-self.testStart)*rate))
  end
  if game.dualScreen then
    self.upper=self.upper or Art.screen(game.cart,path,8,19,3,{opaque=true})
    game:screen(1)
    g.draw(self.upper)
    game.hud:message(sample,self.values[6],4) -- src/options_app.c:719
    game:screen(2)
  end
  g.draw(self.bg)
  font:draw(s[0],10,5,white)
  for i=1,6 do
    local y = i*24
    font:draw(s[i],12,y+5,white)
    if i == 6 then
      -- An arrow is pushed in for 8 frames.
      local pushed = self.pushed and self.tick-self.pushed.at < 8 and self.pushed.key
      self.left[pushed == "left" and 2 or 1](115,y)
      self.right[pushed == "right" and 2 or 1](213,y)
      font:draw(s[20+self.values[i]],180,y+5,selected)
    else
      for j,x in ipairs(positions[i]) do
        local active = j-1 == self.values[i]
        if active then self.marker[i < 3 and 1 or 2](x - (i < 3 and 20 or 28),y) end
        font:draw(s[start[i]+j-1],x,y+5,active and selected or centered)
      end
    end
  end
  for i=0,1 do
    local on = i==self.values[7]
    local shape = self.row==7 and on and 2 or 1
    if self.leaving and i==self.button and self.leaving < 8 then shape = self.plain and 4 or 3 end
    self.buttons[shape](116+i*72,170)
    font:draw(s[7+i],148+i*72,174,centered) -- src/options_app.c:670
  end
  self.buttons[1](6,170)
  font:draw("RECOMP",38,174,centered)
  if self.row < 7 then g.draw(self.cursor,0,self.row*24-16) end
  if not game.dualScreen and ((self.preview and now<self.preview)
      or (self.testStart and self.row==1 and now<self.testStart+1.4)) then
    -- Place the window opposite the control being edited. In particular
    -- keep the Frame arrows and the RECOMP shortcut visible during edits.
    g.push()
    g.translate(0,self.row==6 and -144 or -50)
    game.hud:message(sample,self.values[6],4)
    g.pop()
  end
  -- It comes out of the dark and goes back into it.
  local dark = darkness(self)
  if dark > 0 then
    g.setColor(0,0,0,math.min(1,dark))
    g.rectangle("fill",0,0,256,192)
    if game.dualScreen then
      game:screen(1)
      g.rectangle("fill",0,0,256,192)
      game:screen(2)
    end
    g.setColor(1,1,1)
  end
end
return Options
