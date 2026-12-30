-- B, Select and Up held on the title: all saved data can be deleted
-- (application/delete_savedata.c). It asks twice, and NO comes first.
-- What it deletes is the adventure in the slot that is open.
local Input = require("src.core.Input")
local Logger = require("src.core.Logger")
local SaveData = require("src.core.SaveData")
local Saving = require("src.core.game4.field.Saving")
local Screen = require("src.core.game4.mail.Screen")
local Delete = Screen.class()
Delete.inkFile = 7 -- src/application/delete_savedata.c:233
local bank = 7
-- The list with YES and NO.
local left, top, wide, high = 200, 104, 48, 32
-- Six steps of a fade.
local fade = 12

function Delete.held() return Input.state and Input:isDown("b") and Input:isDown("select") and Input:isDown("up") end

-- The syncing service must not bring the adventure back.
local function erase(version)
  local slot = SaveData.live.activeSlot(version)
  if not slot then
    -- With no slot left the last adventure was saved without one. It gets one
    -- now, as at the next launch.
    SaveData.refreshSlotResolution()
    slot = SaveData.live.activeSlot(version)
    if not slot then return true end
  end
  local eng, key
  pcall(function()
    eng = require("src.sync.SyncEngine").shared()
    key = eng and eng.saves and eng.saves.keyForSlot and eng.saves.keyForSlot(SaveData.live.key(version), slot)
  end)
  local ok, why = SaveData.live.deleteSlot(version, slot)
  if ok and eng and key then pcall(eng.noteSaveDeleted, eng, key) end
  return ok, why
end

local function question(self)
  local list = {no=true}
  self.question = list
  local answer
  repeat
    coroutine.yield()
    local key, touch = self.key, self.touch
    for i = 0, 1 do
      if Screen.inside(touch, left, top + 16*i, wide, 16) then list.no, answer = i == 1, i == 0 end
    end
    if key == "z" then answer = not list.no
    elseif key == "x" then answer = false
    elseif key == "up" and list.no or key == "down" and not list.no then
      list.no = not list.no
      self:effect(Screen.select)
    end
  until answer ~= nil
  self:effect(Screen.select)
  self.question = nil
  return answer
end

-- A page at a time.
local function say(self, id)
  local pages = {}
  for page in (self.text:message(bank, id, nil, true) .. "\r"):gmatch("(.-)\r") do pages[#pages+1] = page end
  for i, page in ipairs(pages) do
    self:type(page)
    if i < #pages then self:wait() end
  end
end

function Delete:run()
  self:fade(false, fade)
  say(self, 0)
  if question(self) then
    say(self, 1)
    if question(self) then
      self:show(self.text:message(bank, 2))
      self.ball = self.tick
      Screen.frames(3)
      local ok, why = erase(self.game.version or self.game.cart.version)
      if not ok then Logger.warn("%s's saved data was not deleted: %s", self.game.label or "HeartGold", tostring(why)) end
      self.ball = nil
    end
  end
  self:show()
  self:fade(true, fade)
end

-- Afterwards the console starts anew.
function Delete.open(game)
  local self = Screen.begin(Delete, game, nil, function() game:restart() end)
  self.player = {settings={1}}
  self.labels = {self.text:message(191, 42), self.text:message(191, 43)}
  return self
end

function Delete:draw(game)
  local g = love.graphics
  local function fill(r, gr, b, a)
    g.setColor(r, gr, b, a)
    g.rectangle("fill", 0, 0, 256, 192)
  end
  for screen = game.dualScreen and 2 or 1, 1, -1 do
    if game.dualScreen then game:screen(screen) end
    fill(1/31, 1/31, 27/31)
    if screen == 1 then
      self:drawMessage(4)
      Saving.drawBall(self)
      local list = self.question
      if list then
        local colors = self:colors("a/0/1/6", 7)
        local ink = {color=colors[1], shadow=colors[2]}
        self.hud:window(left, top, wide, high)
        for i, label in ipairs(self.labels) do self:font(0):draw(label, left+8, top+16*i-16, ink) end
        self:font(0):draw("‣", left, top + (list.no and 16 or 0), ink)
      end
    end
    if self.dark > 0 then fill(0, 0, 0, self.dark) end
  end
  g.setColor(1, 1, 1)
end

return Delete
