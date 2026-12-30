-- The original title's two views can also share a single 256x192 viewport.
local Art = require("src.core.game4.TitleArt")
local Actors = require("src.core.game4.Actors")
local Font = require("src.core.game4.Font")
local Intro = require("src.core.game4.field.Intro")
local UnionRoom = require("src.core.game4.field.UnionRoom")
local State = require("src.core.game4.State")
local Delete = require("src.core.game4.title.Delete")
local Flight = require("src.core.game4.title.Flight")
local Opening = require("src.core.game4.title.Opening")
local Input = require("src.core.Input")
local Title = {}
Title.__index = Title

local white = {1,1,1}
local whiteText = {color = white, shadow = {10/31, 11/31, 10/31}, align = "center"}
local goldInk, silverInk = {27/31, 8/31, 0}, {0, 28/31, 1}
local mainRows = {{24,8,184,80}, {24,104,184,32}, {24,152,184,32}}
local replaceRows = {{32,112,192,24}, {32,152,192,24}}
-- With a save in another slot, the menu has a fourth row to change slots.
local slotRows = {{24,8,184,80}, {24,104,184,16}, {24,136,184,16}, {24,168,184,16}}
local refusedRows = {{24,104,184,16}, {24,136,184,16}, {24,168,184,16}}
local refusals = {
  unreadable = "The saved game in this slot can’t\nbe read.",
  place = "You saved in a place this version\ndoesn’t have.",
  content = "This version can’t open the saved\ngame in this slot.",
}

-- MYSTERY GIFT makes five of them: the last two share a row.
local fiveRows = {slotRows[1], slotRows[2], slotRows[3], {24,168,64,16}, {104,168,104,16}}
-- What the lines of the menu do, by their label.
local CONTINUE, NEW, LAUNCHER, SLOT, GIFT = 1, 2, 3, 4, 5

-- The buttons of a menu page, and the labels of those in use.
local function layout(self,game)
  if self.mode=="replace" then return replaceRows,{1,2} end
  local slot=game.nextSlot and SLOT or nil
  if self.mode=="refused" then return refusedRows,{NEW,LAUNCHER,slot} end
  -- The original has it from the first Pokédex on.
  if self.save.dex then return slot and fiveRows or slotRows,{CONTINUE,NEW,GIFT,LAUNCHER,slot} end
  return slot and slotRows or mainRows,{CONTINUE,NEW,LAUNCHER,slot}
end

function Title.new(game, save)
  local label = game.label or "HeartGold"
  local function msg(bank, id)
    local text = assert(game.dialogue:message(bank, id), "Missing " .. label .. " menu text")
    return text
  end
  local logo, logoX, logoY = Art.logo(game.cart)
  return setmetatable({
    mode = "title", index = 1, trainer = 1, since = game.time, save = save,
    font = game.font or Font.new(game.cart),
    logo = logo, logoX = logoX, logoY = logoY, sky = Art.background(game.cart), credits = Art.credits(game.cart),
    start = msg(719, 0),
    labels = {msg(442, 0), msg(442, 1), "LAUNCHER", "CHANGE SAVE SLOT", msg(442, 2)},
    fields = {msg(442, 13), msg(442, 14), msg(442, 16), msg(442, 15)},
    replace = {msg(17, 6), msg(17, 7)},
    question = msg(219, 37):gsub("%? ([^?]+%?)$", "?\n%1"),
    news = game.dialogue:message(17, 3, nil, true),
    check = {msg(219, 38), msg(219, 39)}, answers = {msg(219, 47), msg(219, 48)},
  }, Title)
end

local function enter(self, game, mode, index)
  self.mode, self.since, self.index = mode, game.time, index or 1
  self.exitAt, self.idleExit = nil, nil
  if mode == "title" then self.notice = nil end -- told once until the menu is left
  if mode == "tutorial" then
    self.intro = Intro.new(game,self)
  elseif mode == "title" then
    game.audio:play("title")
  end
end

-- Never leads to the introduction while the slot holds a refused save.
local function start(self, game)
  if self.save then return enter(self, game, "menu") end
  if game.refused then return enter(self, game, "refused", 2) end
  return enter(self, game, "tutorial")
end

-- The main menu looks for Mystery Gifts nearby, and there always are some here.
-- A save without a Pokédex is told that it needs one. With one the menu has the
-- line, and then the original never says anything (MainMenu_UpdateNoticeBoxes).
local searching, held = 1, 0.5
local function look(self,game)
  if self.notice==nil and self.mode=="menu" and not self.save.dex and game.time-self.since>=searching then
    self.notice=game.time
  end
end
-- Whether the notice took the key. It stays for a moment, and A, B or a tap
-- close it.
local function noticed(self,game,key)
  if not self.notice then return false end
  if (key=="z" or key=="x" or key=="escape") and game.time-self.notice>=held then
    self.notice=false
    game:effect("confirm")
  end
  return true
end

-- src/title_screen.c:162
local function titleTick(self,game)
  return math.floor((game.time-self.since)*Flight.rate+1e-6)-1
end

local function openingField(self,game)
  return math.floor((game.time-self.since)*Opening.rate+1e-6)
end

function Title:startOpening(game)
  self.opening=Opening.new(game.cart)
  self.exitAt,self.idleExit,self.skippedAt,self.since=nil,nil,nil,game.time
  game.audio:play(1004,true)
end

local function startTitle(self,game)
  self.opening,self.since,self.skippedAt=nil,game.time,nil
  game.audio:play("title",true)
end

-- src/intro_movie.c:81
function Title:skipOpening(game)
  if not self.opening or self.skippedAt then return end
  local field=openingField(self,game)
  if field>=Opening.skippable then self.skippedAt=field end
end

-- X, Y and Down held together open the microphone's screen. Select stands for X
-- here, and nothing for Y. (B, Select and Up: see Delete.)
local function service(self,game,tick)
  if not Input.state or not Input:isDown("select") then return end
  local open
  if Input:isDown("down") then
    open=function()
      game.audio:stopMusic()
      require("src.core.game4.title.MicTest").open(game,function() enter(self,game,"title") end)
    end
  end
  if open then self.service={at=tick,open=open} end
end

function Title:update(game,dt)
  if self.mode=="title" then
    local tick=titleTick(self,game)
    if self.opening then
      local field=openingField(self,game)
      if field>=(self.skippedAt and self.skippedAt+Opening.white or Opening.duration) then startTitle(self,game) end
      return
    end
    if self.service then
      if tick-self.service.at>=Flight.black+2 then
        local open=self.service.open
        self.mode,self.service="service",nil
        open()
      end
      return
    end
    if not self.exitAt and tick>=Flight.delay then service(self,game,tick) end
    if self.wipeAt then
      if tick-self.wipeAt<Flight.black+2 then return end
      self.wipeAt,self.exitAt,self.idleExit=nil,nil,nil
      self.mode,self.delete="delete",Delete.open(game)
      game.audio:stopMusic()
      return
    elseif not self.exitAt and tick>=Flight.delay and Delete.held() then
      self.wipeAt=tick
      return
    end
    if not self.exitAt and tick>Flight.delay+Flight.duration then
      self.exitAt,self.idleExit=tick,true
    end
    if self.exitAt then
      local elapsed=tick-self.exitAt
      game.audio:titleFade(math.min(1,elapsed/Flight.fade))
      if elapsed>=(self.idleExit and Flight.idle or Flight.press) then
        if self.idleExit then return self:startOpening(game) end
        return start(self,game)
      end
    end
    return
  end
  if self.delete then return self.delete:update(dt) end
  if self.intro then self.intro:update() end
  look(self,game)
end

local function inIntro(mode)
  return mode == "tutorial" or mode == "guide" or mode == "understood" or mode == "oak" or mode == "shrink"
end

function Title:action(game, key)
  local mode, i = self.mode, self.index
  if self.intro and self.intro.turning then return end
  if inIntro(mode) then return self.intro:action(key) end
  if mode == "service" then return end
  if noticed(self, game, key) then return end
  if self.delete then return self.delete:action(key) end
  if mode == "title" then
    -- The host maps DS Start to the same action as Escape.
    if key ~= "z" and key ~= "escape" then return end
    if self.opening then return self:skipOpening(game) end
    local tick=titleTick(self,game)
    if self.exitAt or self.service or self.wipeAt or tick<Flight.delay then return end
    self.exitAt=tick
    local mascot = game.version == "soulsilver" and 249 or 250
    game.audio:cry(mascot,nil,48)
    return
  end
  if key == "x" or key == "escape" then
    game:effect("confirm")
    if mode == "confirm" or mode == "confirmName" then
      if self.intro:isPrinting() then return end
      return self.intro:askAgain()
    end
    if mode == "trainer" then State.close(game) end
    if mode == "menu" or not self.save then return enter(self, game, "title") end
    return enter(self, game, "menu", 2)
  end
  if key ~= "z" then
    local ids = (mode == "menu" or mode == "refused") and select(2, layout(self, game)) or {}
    -- Two in one row go sideways too.
    local beside = #ids == 5 and i > 3 and (key == "left" or key == "right")
    local horizontal = mode == "trainer" or beside
    local prev, nextKey = horizontal and "left" or "up", horizontal and "right" or "down"
    if key == prev then self.index = math.max(beside and 4 or 1, i - 1)
    elseif key == nextKey then
      self.index = math.min(math.max(2, #ids), i + 1)
    end
    if self.index ~= i then game:effect("confirm") end
    return
  end
  game:effect("confirm")
  if mode == "menu" or mode == "refused" then
    local id = select(2, layout(self, game))[i]
    if id == LAUNCHER then return game.returnToLauncher() end
    if id == SLOT then
      self.save = game:changeSlot()
      return start(self, game)
    end
    if id == NEW then
      if mode == "refused" then return enter(self, game, "tutorial") end
      return enter(self, game, "replace", 2)
    end
    if id == GIFT then
      -- The DS starts over with a gift, and goes back to the title without.
      return require("src.core.game4.mystery.App").open(game, self.save, function(came)
        if came then return game:restart() end
        enter(self, game, "title")
      end)
    end
    game.title, game.player = nil, self.save
    UnionRoom.resume(self.save)
    game:place()
  elseif mode == "replace" then
    if i == 2 then return enter(self, game, "menu", 2) end
    enter(self, game, "tutorial")
  elseif mode == "trainer" then
    self.trainer = i
    enter(self, game, "confirm")
    self.intro:ask(i == 1 and 38 or 39)
  elseif mode == "confirm" or mode == "confirmName" then
    if self.intro:isPrinting() then self.intro.shown = math.huge return end
    if i == 2 then return self.intro:askAgain() end
    if mode == "confirmName" then return self.intro:confirmName() end
    self.intro:askName(self.trainer == 1 and Actors.male or Actors.female)
  end
end

function Title:pointer(game, x, y)
  x, y = x / 2, y / 2
  if self.mode == "service" or self.intro and self.intro.turning then return end
  if inIntro(self.mode) then return self.intro:pointer(x,y) end
  if noticed(self, game, "z") then return end
  if self.delete then return self.delete:pointer(x,y) end
  local index
  if self.mode == "title" then
    return self:action(game, "z")
  elseif self.mode == "trainer" then
    if y < 25 or y >= 173 then return end
    if x >= 18 and x < 111 then index = 1
    elseif x >= 144 and x < 239 then index = 2 end
  elseif self.mode == "confirm" or self.mode == "confirmName" then
    local left = self.trainer == 1 and 138 or 10
    if x < left or x >= left + 115 then return end
    if y >= 26 and y < 83 then index = 1
    elseif y >= 108 and y < 164 then index = 2 end
  else
    local rows,ids = layout(self,game)
    for i = 1,#ids do
      local row = rows[i]
      if x >= row[1] - 4 and x < row[1] + row[3] + 4
          and y >= row[2] - 4 and y < row[2] + row[4] + 4 then index = i end
    end
  end
  if index then
    self.index = index
    self:action(game, "z")
  end
end

local function drawTitle(self,game)
  local g = love.graphics
  local tick=titleTick(self,game)
  local elapsed=self.exitAt and tick-self.exitAt
  local dual=game.dualScreen
  local opacity,offset,prompt=Flight.overlay(tick,self.exitAt,dual,game.version)
  self.flight=self.flight or require("src.core.game4.title.Renderer").new(game.cart)
  g.draw(self.sky, 0, 0)
  g.setColor(12/31,12/31,12/31,Flight.glow(tick)/160) -- src/title_screen.c:683
  g.rectangle("fill",0,0,256,192)
  g.setColor(white)
  -- The camera stops moving on confirmation, but the flight continues.
  if not dual then self.flight:draw(math.max(0,tick),self.exitAt or tick) end
  if dual then Opening:blend(self.logo,opacity,self.logoX,self.logoY-15+offset) -- src/title_screen.c:853
  else
    g.setColor(1,1,1,opacity/31)
    g.draw(self.logo,128,3+offset,0,0.5,0.5,self.logo:getWidth()/2,0)
  end
  if not dual then
    g.setColor(0.14,0.08,0.20,0.68)
    g.draw(self.credits,0,1)
  end
  g.setColor(white)
  g.draw(self.credits, 0, 0)
  if dual then
    game:screen(2)
    if tick<0 then g.clear(0,0,0,1)
    else self.flight:draw(tick,self.exitAt or tick,true) end
  end
  if prompt and not elapsed then
    local startInk = game.version == "soulsilver" and silverInk or goldInk
    -- A light edge makes the prompt readable over the single-screen backdrop.
    local x = math.floor((256 - self.font:width(self.start) - #self.start + 1) / 2)
    for ch in self.start:gmatch(".") do
      if not dual then self.font:draw(ch, x, 160, {color = white, shadow = white}) end
      self.font:draw(ch, x, dual and 144 or 159, {color = startInk, shadow = startInk})
      x = x + self.font:width(ch) + 1
    end
  end
  if self.wipeAt then
    for screen=dual and 2 or 1,1,-1 do
      if dual then game:screen(screen) end
      g.setColor(0,0,0,Opening.level(tick-self.wipeAt-1,Flight.black,0,16))
      g.rectangle("fill",0,0,256,192)
    end
  end
  if elapsed then
    local bright,dark=Flight.closing(elapsed,self.idleExit,Opening.level)
    for screen=dual and 2 or 1,1,-1 do
      if dual then game:screen(screen) end
      if bright>0 then Opening:fade(1,bright) end
      if dark>0 then Opening:fade(0,dark) end
    end
  end
  if self.service then
    g.setColor(0,0,0,Opening.level(tick-self.service.at-1,Flight.black,0,16))
    g.rectangle("fill",0,0,256,192)
    if dual then game:screen(1);g.rectangle("fill",0,0,256,192) end
  end
end

local function drawMenu(self, game, frame)
  local g, font, save = love.graphics, self.font, self.save
  self.menu = self.menu or Art.menu(game.cart)
  local replacing, refused = self.mode == "replace", self.mode == "refused"
  local rows,ids = layout(self,game)
  g.setColor(12/31, 12/31, 1)
  g.rectangle("fill", 0, 0, 256, 192)
  if self.notice then
    self.menu.window(32, 32, 192, 128, false, frame)
    return font:draw(self.news, 32, 32)
  end
  if not replacing then
    g.setColor(white)
    self.menu.arrows[1](236,20)
    self.menu.arrows[2](236,172)
  end
  local labels = replacing and self.replace or self.labels
  for i,id in ipairs(ids) do
    local row = rows[i]
    self.menu.window(row[1], row[2], row[3], row[4], i == self.index, frame)
    font:draw(labels[id], row[1], row[2] + (replacing and 4 or 0))
  end
  if refused then
    g.setColor(white)
    g.rectangle("fill", 0, 4, 256, 88)
    font:draw("SAVED GAME NOT OPENED", 16, 8, self.menu.female)
    font:draw(refusals[game.refused].."\nIt has not been changed. A new game\nwill be saved in a new slot.", 16, 26)
    return
  end
  if replacing then
    -- The preview can replace a save. The cartridge's warning about saving
    -- being disabled would be misleading here.
    g.setColor(white)
    g.rectangle("fill", 0, 8, 256, 88)
    font:draw("WARNING!", 16, 12, self.menu.female)
    font:draw("There’s already a saved game file.\nSaving a new adventure will replace\nyour current adventure.", 16, 30)
    return
  end
  local ink = save.sprite == Actors.female and self.menu.female or self.menu.male
  local minutes = math.floor((save.playtime or 0) / 60)
  local owned=0
  for _,caught in pairs(save.caught or {}) do if caught then owned=owned+1 end end
  local values = {save.name, ("%d:%02d"):format(math.floor(minutes / 60), minutes % 60),
    tostring(save.badges or 0),save.dex and tostring(owned)}
  for i, value in ipairs(values) do -- src/application/main_menu/main_menu.c:894
    local y = 8 + i * 16
    font:draw(self.fields[i], 56, y, ink)
    font:draw(value, 176 - font:width(value), y, ink)
  end
  if game.recovered then font:draw("Recovered backup save", 56, 120) end
end

local function drawTrainers(self, game, frame)
  local g = love.graphics
  self.art = self.art or Art.trainers(game.cart)
  local asked = self.mode == "oak"
  local art, confirming = self.art, asked or self.mode == "confirm" or self.mode == "confirmName"
  local choice = confirming and self.trainer or self.index
  local question=confirming and (self.mode=="confirmName" and self.nameQuestion or self.check[choice]) or self.question
  if game.dualScreen then
    if not asked then self.intro:drawQuestion() end
    game:screen(2)
    g.setColor(white)
  end
  g.draw(art.background, 0, 0)
  -- OakSpeech_BlinkHighlightedGenderFrame changes two palette entries per
  -- trainer. Tint their original pixel masks and keep the portraits separate.
  local delta = confirming and 0 or math.floor(math.sin(math.rad(frame * 10)) * 8) / 31
  local base = art.base
  if self.mode ~= "confirmName" then -- src/oaks_speech.c:1173
    g.setColor(math.min(1,base[1]+delta), base[2]+delta, base[3]+delta)
    g.draw(art[choice].light, 0, 0)
    g.setColor(1,7/31,7/31)
    g.draw(art[choice].border, 0, 0)
  end
  g.setColor(white)
  for i = 1, 2 do
    if not confirming or i == choice then g.draw(art[i].portrait, 32 + 128*(i-1), 40) end
  end
  if confirming then
    -- The game's X scroll is 136 for Ethan, wrapping to +120 on a 256px BG.
    local offset = choice == 1 and 120 or 0
    g.setColor(art.fill)
    g.rectangle("fill", choice == 1 and 128 or 0, 0, 128, 184)
    g.setColor(white)
    if asked or not self.intro:isPrinting() then
      g.draw(art.buttons, offset, 0)
      if not asked then g.draw(art.cursor, offset, self.index == 1 and 0 or 81) end
      self.intro:drawLabel(self.answers[1], offset + 16, 104, 52)
      self.intro:drawLabel(self.answers[2], offset + 16, 104, 132)
    end
    if not game.dualScreen then self.font:draw(question,128,8,whiteText) end
  elseif not game.dualScreen then
    self.font:draw(question, 128, 0, whiteText)
  end
end

function Title:draw(game)
  local g = love.graphics
  local frame = math.floor((game.time - self.since) * 60)
  g.push("all")
  g.scale(2)
  g.setColor(white)
  if self.skippedAt then
    for screen=game.dualScreen and 2 or 1,1,-1 do
      if game.dualScreen then game:screen(screen) end
      Opening:fade(1,1)
    end
  elseif self.opening then self.opening:draw(game,openingField(self,game))
  elseif inIntro(self.mode) then
    self.intro:draw()
    if self.mode == "oak" and self.intro.id == 40 and game.dualScreen then drawTrainers(self,game,frame) end
  elseif self.delete then self.delete:draw(game)
  elseif self.mode == "title" then drawTitle(self,game)
  elseif self.mode == "service" then -- it draws itself
  elseif self.mode == "menu" or self.mode == "replace" or self.mode == "refused" then
    if game.dualScreen then
      g.setColor(0,0,0)
      g.rectangle("fill",0,0,256,192)
      game:screen(2)
    end
    drawMenu(self, game, frame)
  else drawTrainers(self, game, frame) end
  if self.intro then self.intro:drawTurning() end
  g.pop()
end

return Title
