local Battle = require("src.core.game4.battle.Encounter")
local DSHooks = require("src.mods.DSHooks")
local View = require("src.core.game4.battle.View")
local Panels = require("src.core.game4.battle.Panels")
local Printer = require("src.core.game4.battle.Printer")
local Report = require("src.core.game4.battle.Report")
local Rules = require("src.core.game4.battle.Rules")
local Targets = require("src.core.game4.battle.Targets")

-- The moves that can only be aimed at the one that was chosen. The others
-- find their own.
local aimed = {[0]=true, [512]=true, [1024]=true}

-- From the targets back to the moves.
local function unaim(self)
  self.menu, self.cursor, self.pendingMove = "moves", math.min(self.lastMove or 1, #self.moves), nil
end

-- The move an Encore holds the user to, if it can still be used.
local function encored(self)
  local key = self.ally.volatile.encore
  if not key or (self.ally.pp[key] or 0) <= 0 or self.ally.volatile.disabled == key then return nil end
  for _, m in ipairs(self.moves) do if m.key == key then return m end end
end

-- The two LCDs share the same viewport. Display the command screen only
-- when choosing an action, then return to the field to resolve the turn.
function Battle:_select()
  if self.menu == "options" then
    local answer = self.options.answer
    self.options, self.menu = nil, "field"
    return answer(self.cursor == 1)
  elseif self.menu == "target" then
    local target = Targets.chosen(self)
    if not target then return end
    if target == true then return unaim(self) end
    local move = self.pendingMove
    self.pendingMove, self.menu = nil, "field"
    return self:_act(move, aimed[move.target or 0] and target or self:_resolveTarget(self.ally, move))
  elseif self.menu == "field" or self.menu == "command" and self.ally.volatile.rolling then
    -- Rollout and the like keep going without asking for a command.
    if self.ally.volatile.rolling then return self:_act(self.ally.volatile.rolling.move) end
    self.menu, self.cursor = "command", 1
  elseif self.menu == "command" then
    if self.cursor == 1 then
      -- With nothing to choose from it is Struggle, without the list.
      local only = self.moves[1]
      if not only.key then
        return self:_display(self:_text(608, self.ally.name, self.ally.name.." has no moves left!"),
          function() self:_act(only) end)
      end
      local held = encored(self)
      if held then return self:_act(held, self.double and self:_resolveTarget(self.ally, held) or nil) end
      self.menu, self.cursor = "moves", math.min(self.lastMove or 1, #self.moves)
    elseif self.cursor == 3 then
      if self.double and self.commandSlot == 2 and self.allies[1] and self.allies[1].hp > 0 then
        return self:_choose(1)
      end
      return self:_act()
    else
      self.panel = Panels.new(self.cart, self.player, self.cursor == 2 and "bag" or "party",
        function() self.panel = nil end, self)
    end
  elseif self.cursor == 5 then
    self.menu, self.cursor = "command", 1
  else
    local move = self.moves[self.cursor]
    if move.key and self.ally.pp[move.key] == 0 then
      self.emptyPP = 1.4
      return
    end
    local blocked = Rules.moveBlocked(self.ally, move)
    if blocked then
      self.blockedNotice = {text=Report.refusal(self, self.ally, "", blocked, move.name), timer=1.4}
      return
    end
    self.lastMove = self.cursor
    if Targets.open(self, move) then return end
    local target = self.double and self:_resolveTarget(self.ally, move) or nil
    return self:_act(move, target)
  end
end

-- Both of the player's boxes in a double battle show either a bar or numbers
-- (BattleHpBar_ToggleHpNumbers). They can be changed while the commands are
-- up. Returns whether that is now.
function Battle:_numbers()
  if not self.double or self.panel or self.menu ~= "command" and self.menu ~= "field" then return false end
  self.showNumbers = not self.showNumbers
  return true
end

-- A tap on those boxes does the same. x and y are pixels of the field.
function Battle:tapField(x, y)
  if self.phase ~= "choose" or self.anim or self.transition then return false end
  return x >= 128 and y >= 71 and y < 143 and self:_numbers()
end

local direction = {w="up", a="left", s="down", d="right",
  up="up", down="down", left="left", right="right"}

local function keypress(self,key)
  if self.phase == "done" then return end
  if self.tutorialMode and self.phase == "choose" then return self:_guide() end
  local confirm = key == "z" or key == "return" or key == "space"
  local cancel = key == "x" or key == "escape" or key == "backspace"
  if self.phase ~= "choose" then
    if confirm or cancel then self:_advance() end
    return
  end
  if self.panel then return self.panel:keypressed(key) end
  if self.menu == "options" then
    if direction[key] == "up" then self.cursor = 1
    elseif direction[key] == "down" or cancel then self.cursor = 2 end
    if confirm or cancel then return self:_select() end
    return
  end
  if self.emptyPP then self.emptyPP = nil; return end
  if self.blockedNotice then self.blockedNotice = nil; return end
  if confirm then return self:_select() end
  if key == "escape" and (self.menu == "command" or self.menu == "field") and not self.asking
      and not (self.double and self.commandSlot == 2) and DSHooks.auxiliary(self) then return end
  -- That is Start. It has the numbers of the HP in a double battle.
  if key == "escape" and self:_numbers() then return end
  if cancel then
    if self.menu == "target" then unaim(self)
    elseif self.menu == "moves" then self.menu, self.cursor = "command", 1
    elseif self.double and self.commandSlot == 2 and self.allies[1] and self.allies[1].hp > 0 then
      self:_choose(1)
    elseif self.menu == "command" and self.cursor == 3 then self.menu, self.cursor = "field", 1
    else self.menu, self.cursor = "command", 3 end
    return
  end
  local dir = direction[key]
  if not dir then return end
  if self.menu == "field" then self:_select() end
  if self.phase ~= "choose" then return end
  local i = self.cursor
  if self.menu == "target" then Targets.press(self, dir)
  elseif self.menu == "command" then
    if dir == "up" then self.cursor = 1
    elseif dir == "down" then self.cursor = i == 1 and 3 or i
    elseif dir == "left" then self.cursor = math.max(2, i - 1)
    else self.cursor = i == 1 and 4 or math.min(4, i + 1) end
  elseif not DSHooks.moveGrid(self) then
    if dir == "down" then self.cursor = i < #self.moves and i + 1 or 5
    elseif dir == "up" then self.cursor = i == 5 and #self.moves or math.max(1, i - 1) end
  elseif dir == "down" then
    self.cursor = i + 2 <= #self.moves and i + 2 or 5
  elseif dir == "up" then
    if i == 5 then self.cursor = #self.moves
    elseif i > 2 then self.cursor = i - 2 end
  elseif dir == "left" and i % 2 == 0 then self.cursor = i - 1
  elseif dir == "right" and i % 2 == 1 and i < #self.moves then self.cursor = i + 1
  end
end

local function click(self,x,y,button)
  if button ~= 1 or self.phase == "done" then return end
  if self.phase ~= "choose" then return self:_advance() end
  if self.tutorialMode then return self:_guide() end
  if self.panel then return self.panel:mousepressed(x, y, button) end
  if self.emptyPP then self.emptyPP = nil; return end
  if self.blockedNotice then self.blockedNotice = nil; return end
  if self.menu == "field" then
    if not (self.game and self.game.dualScreen) then
      return self:tapField(x / 2, y / 2) or self:_select()
    end
    if not View.hit("command", x / 2, y / 2) then return end
    self:_select()
    if self.phase ~= "choose" then return end
  end
  local i
  if self.menu == "target" then i = Targets.hit(self, x / 2, y / 2)
  else i = View.hit(self.menu, x / 2, y / 2) end
  if i and (self.menu ~= "moves" or i == 5 or self.moves[i]) then
    self.cursor = i
    return self:_select()
  end
end

local function input(self,fn,...)
  if self.transition then return end
  local key=...
  if self.printer and ((fn==click and select(3,...)==1) or key=="x" or key=="z"
      or key=="return" or key=="space" or key=="escape" or key=="backspace") then
    if Printer.press(self) then return end
  end
  if self.anim then return end
  if not self.animated or not self.audio or self.phase~="choose" or self.tutorialMode then
    return fn(self,...)
  end
  local panel=self.panel
  local function look() return panel and {panel.page,panel.selected,panel.sheet,panel.moveSlot,panel.notice} or {} end
  local seen,slot=look(),panel and panel.cursor
  local menu,cursor=self.menu,self.cursor
  local refused=self.emptyPP or self.blockedNotice
  local result=fn(self,...)
  local changed=self.panel~=panel or self.menu~=menu and menu~="field" or self.phase~="choose"
    or not refused and (self.emptyPP or self.blockedNotice)
  for i,value in pairs(look()) do changed=changed or i~=5 and seen[i]~=value or i==5 and not seen[5] end
  -- Moving the cursor sounds other than pressing a button.
  if changed then self.audio:effect(1501)
  elseif self.menu~=menu or cursor~=self.cursor or panel and panel.cursor~=slot then self.audio:effect(1500) end
  return result
end

function Battle:keypressed(key)
  self.touch=false
  return input(self,keypress,key)
end

function Battle:mousepressed(x,y,button)
  self.touch=true
  return input(self,click,x,y,button)
end

function Battle:draw()
  if self.transition then return self.transition:draw() end
  View.draw(self)
end

return Battle
