-- The word picker (easy_chat_app.c and its view and panels). It fills one or
-- two gaps with words, or picks one of the 100 sentences and fills its gaps.
-- The words are sorted by subject, or by their first letter.
local Art = require("src.core.game4.UiArt")
local Binary = require("src.import.gen5.Binary")
local Font = require("src.core.game4.Font")
local Mail = require("src.core.game4.Mail")
local Screen = require("src.core.game4.mail.Screen")
local EasyChat = Screen.class()
EasyChat.pace = 1 -- src/application/easy_chat_app_view.c:902
local g = love and love.graphics
local floor, min, max = math.floor, math.min, math.max
local inside = Screen.inside
local path, none = "a/0/7/6", Mail.none
local prompts, labels, subjects = 283, 284, 282
local directions = {up=true, down=true, left=true, right=true}
local BACK = 254 -- the button below the words, among the cells of a grid

-- Where the lists stand: the subjects are 3 across and 4 down.
-- sEasyChatCategoryGridNeighbors says where each arrow leads from there.
local function grids(cart)
  local out = {[0]={}, [1]={}}
  local r = Binary.reader(cart:tableAt(102, 0x4F1C, 0x34))
  for i = 0, 11 do
    out[0][i] = {up=r.u8(4*i), down=r.u8(4*i+1), left=r.u8(4*i+2), right=r.u8(4*i+3),
      above=i%3 + 9, below=i%3}
  end
  r = Binary.reader(cart:tableAt(102, 0x50E0, 0x10E))
  for i = 0, 26 do
    local at = 10*i
    out[1][i] = {letter=Font.character(r.u16(at)), x=r.u8(at+2), y=r.u8(at+3), up=r.u8(at+4), down=r.u8(at+5),
      left=r.u8(at+6), right=r.u8(at+7), below=r.u8(at+8), above=r.u8(at+9)}
  end
  return out
end

-- ------- what is being written
local function wordAt(self, slot) return self.line.words[slot + 1] or none end

local function changed(self)
  local a, b = self.line, self.first
  return a.bank ~= b.bank or a.number ~= b.number or (a.words[1] or none) ~= (b.words[1] or none)
    or (a.words[2] or none) ~= (b.words[2] or none)
end

local function complete(self)
  if self.sentence then return Mail.complete(self.cart, self.line) end
  for i = 0, self.gaps - 1 do if wordAt(self, i) == none then return false end end
  return true
end

-- Lays the sentence out: the gaps take 100 pixels each.
local function layout(self)
  local line = self.line
  local shown = {words={line.words[1], line.words[2]}, bank=line.bank, slots={}, texts={}}
  if self.sentence then
    local x, y, font = 0, 0, self:font(1)
    for _, part in ipairs((Mail.parts(self.cart, line.bank, line.number))) do
      if part.text then
        shown.texts[#shown.texts+1] = {part.text, x, y}
        x = x + font:width(part.text)
      elseif part.slot then
        shown.slots[#shown.slots+1] = {x + 50, y + 8}
        x = x + 100
      else x, y = 0, y + 16 end
    end
    self.gaps = #shown.slots
    self.thumb = 28 + 2 * (line.bank * Mail.sentences + line.number)
  elseif self.gaps == 1 then shown.slots = {{104,16}}
  else shown.slots = {{48,16},{160,16}} end
  self.shown = shown
end

local function prompt(self) self:show(self.text:message(prompts, 0), self.listing and 19 or 27) end

local function turn(self, by)
  local line = self.line
  local index = (line.bank * Mail.sentences + line.number + by) % (5 * Mail.sentences)
  line.bank, line.number = floor(index / Mail.sentences), index % Mail.sentences
end

local function reword(self)
  self:effect(Screen.select)
  self.slot = 0
  layout(self)
end

-- ------- choosing a word
local function list(self) return (self.mode == 0 and self.words.categories or self.words.initials)[self.category] end

local function together(...)
  local tasks = {...}
  local left
  repeat
    left = false
    for i, task in pairs(tasks) do
      if coroutine.status(task) ~= "dead" then assert(coroutine.resume(task)) end
      if coroutine.status(task) == "dead" then tasks[i] = nil else left = true end
    end
    if left then coroutine.yield() end
  until not left
end

-- The sentence goes up to the other screen while words are looked for.
local function slide(self, up)
  return coroutine.create(function()
    for i = 1, 6 do
      self.raised = up and 8*i or 48 - 8*i
      coroutine.yield()
    end
  end)
end

local function ramp(self, field, from, to, count, after)
  return coroutine.create(function()
    for _ = 1, after or 0 do coroutine.yield() end
    for i = 1, count do
      self[field] = from + (to - from) * i / count
      coroutine.yield()
    end
  end)
end

local function openSubjects(self)
  self.active, self.listing, self.buttons = false, true, false
  prompt(self)
  together(slide(self, true), ramp(self, "dim", 10, 0, 16), ramp(self, "wait", 0, 1, 22))
  self.cursor = "subject"
end

local function closeSubjects(self)
  self.cursor, self.listing, self.buttons = nil, false, true
  prompt(self)
  together(slide(self, false), ramp(self, "dim", 0, 10, 16, 6))
  self.active = true
end

local function openWords(self)
  self.cursor = nil
  self.page = {top=0, column=0, row=0, count=#list(self), view=0}
  self.page.last = self.page.count > 10 and floor((self.page.count - 10) / 2) + self.page.count % 2 or 0
  together(ramp(self, "subjectAlpha", 1, 0, 12))
  together(ramp(self, "wordAlpha", 0, 1, 12))
  self.cursor = "word"
end

local function backToSubjects(self)
  self.cursor = nil
  together(ramp(self, "wordAlpha", 1, 0, 12))
  self.page, self.across = nil, 256 * self.mode
  together(ramp(self, "subjectAlpha", 0, 1, 12))
  self.cursor = "subject"
end

local function closeWords(self)
  self.cursor, self.listing, self.buttons = nil, false, true
  prompt(self)
  together(slide(self, false), ramp(self, "wordAlpha", 1, 0, 12))
  self.page = nil
  together(ramp(self, "subjectAlpha", 0, 1, 12))
  together(ramp(self, "dim", 0, 10, 16))
  layout(self)
  self.active = true
end

-- The two buttons at the top, or the back button, under the stylus.
local function listButton(self)
  if inside(self.touch, 196, 164, 56, 22) then return "back" end
  if inside(self.touch, self.mode == 0 and 152 or 16, 0, 88, 42) then return "mode" end
end

local function subjectAt(self)
  if self.mode == 0 then
    for i = 0, 11 do if inside(self.touch, 12 + 80*(i%3), 56 + 24*floor(i/3), 72, 16) then return i end end
  else
    for i = 0, 26 do
      local cell = self.grid[1][i]
      if inside(self.touch, 20, 64, 195, 64) and inside(self.touch, 20 + cell.x, 64 + cell.y, 16, 16) then return i end
    end
  end
end

-- Chooses a subject, or nothing.
local function chooseSubject(self)
  while true do
    coroutine.yield()
    local go, picked = nil, nil
    if self:byTouch() then
      go = listButton(self)
      if not go then picked = subjectAt(self) end
      if picked and #(self.mode == 0 and self.words.categories or self.words.initials)[picked] > 0 then
        self.category = picked
      end
    elseif self.key == "select" then go = "mode"
    elseif self.key == "x" then go = "back"
    elseif self.key == "z" then
      if self.category == BACK then go = "back" else picked = self.category end
    elseif directions[self.again] then
      local at, to = self.grid[self.mode][self.category], nil
      if at then to = at[self.again]
      elseif self.again == "up" or self.again == "down" then
        at = self.grid[self.mode][self.previous]
        to = self.again == "up" and at.above or at.below
      end
      if to then
        if self.category ~= BACK then self.previous = self.category end
        self.category = to
        self:effect(Screen.select)
      end
    end
    if go == "back" then
      self:effect(Screen.select)
      return
    elseif go == "mode" then
      self:effect(Screen.button)
      self.mode, self.category, self.cursor = 1 - self.mode, 0, nil
      together(ramp(self, "across", self.mode == 1 and 0 or 256, 256 * self.mode, 16))
      self.cursor = "subject"
    elseif picked then
      if #(self.mode == 0 and self.words.categories or self.words.initials)[picked] > 0 then
        self:effect(Screen.select)
        return true
      end
      self:effect(Screen.refuse)
    end
  end
end

local function indexOf(page) return 2 * (page.top + page.row) + page.column end

-- Moves the list by rows, two frames each.
local function scroll(self, by)
  local page = self.page
  local from, count = page.top, 2 * math.abs(by)
  page.top = page.top + by
  if indexOf(page) >= page.count then page.column = 0 end
  self:effect(Screen.select)
  for i = 1, count do
    page.view = from + by * i / count
    coroutine.yield()
  end
end

local function leaf(self, by)
  local page = self.page
  local top = max(0, min(page.last, page.top + by))
  if top ~= page.top then scroll(self, top - page.top) end
end

local function moveWord(self, key)
  local page = self.page
  if key == "l" then return leaf(self, -5) elseif key == "r" then return leaf(self, 5) end
  if key == "down" then
    if page.leaving then return end
    if page.row < 4 then
      page.row = page.row + 1
      local index = indexOf(page)
      if index == page.count and index % 2 == 1 then page.column = 0
      elseif index >= page.count then page.row, page.leaving = page.row - 1, true end
    elseif page.top < page.last then return scroll(self, 1)
    else page.leaving = true end
  elseif key == "up" then
    if page.leaving then page.leaving = nil
    elseif page.row > 0 then page.row = page.row - 1
    elseif page.top > 0 then return scroll(self, -1)
    else return end
  else
    page.column = 1 - page.column
    if indexOf(page) >= page.count then page.column = 1 - page.column; return end
  end
  self:effect(Screen.select)
end

-- Answers with a word, nil for going back to the subjects.
local function pickWord(self)
  local page = self.page
  while true do
    coroutine.yield()
    local go, picked
    if self:byTouch() then
      go = listButton(self)
      if not go then
        if inside(self.touch, 228, 48, 24, 56) then leaf(self, -5)
        elseif inside(self.touch, 228, 104, 24, 56) then leaf(self, 5)
        else
          for i = 0, 9 do
            local index = 2 * page.top + i
            if index < page.count and inside(self.touch, 32 + 104*(i%2), 48 + 24*floor(i/2), 72, 16) then picked = index end
          end
        end
      end
    elseif self.key == "select" then go = "mode"
    elseif self.key == "x" then go = "back"
    elseif self.key == "z" then if page.leaving then go = "back" else picked = indexOf(page) end
    elseif self.again then
      local key = self.again
      if directions[key] or key == "l" or key == "r" then moveWord(self, key) end
    end
    if go then
      self:effect(go == "mode" and Screen.button or Screen.select)
      if go == "mode" then self.mode, self.category = 1 - self.mode, 0 end
      return
    elseif picked then
      self:effect(Screen.select)
      return list(self)[picked + 1]
    end
  end
end

local function edit(self)
  self:effect(Screen.select)
  self.category, self.previous, self.across = 0, 0, 256 * self.mode
  openSubjects(self)
  while true do
    if not chooseSubject(self) then return closeSubjects(self) end
    openWords(self)
    local word = pickWord(self)
    if word then
      self.line.words[self.slot + 1] = word
      if self.slot == 1 and not self.line.words[1] then self.line.words[1] = none end
      return closeWords(self)
    end
    backToSubjects(self)
  end
end

-- ------- the first menu: gaps, then the two buttons

-- Asks before leaving. Finishing with nothing changed counts as leaving.
local function confirm(self, finish)
  self:effect(Screen.select)
  finish = finish and (self.always or changed(self))
  if finish and not complete(self) then
    self:show(self.text:message(prompts, 7), 27)
    repeat coroutine.yield() until self.touch or self.key == "z" or self.key == "x" or directions[self.key]
    prompt(self)
    return
  end
  self:show(self.text:message(prompts, finish and 6 or 8), 27)
  self.buttons, self.active, self.asking = false, false, true
  local yes = self:ask(200, 96, not finish)
  if yes then return finish and "done" or "quit" end
  prompt(self)
  self.buttons, self.active, self.asking = true, true, false
end

local function useKey(self)
  local key = self.key
  if key == "x" then
    self.at = 2
    return confirm(self, false)
  elseif key == "z" then
    if self.at > 0 then return confirm(self, self.at == 1) end
    if self.gaps > 0 then return edit(self) end
    return
  end
  if self.sentence then
    if key == "up" then
      if self.at > 0 then self.at = self.at - 1 elseif self.slot > 0 then self.slot = self.slot - 1 else return end
    elseif key == "down" then
      if self.at == 0 and self.gaps == 2 and self.slot == 0 then self.slot = 1
      elseif self.at < 2 then self.at = self.at + 1 else return end
    elseif self.again == "left" or self.again == "right" then
      turn(self, self.again == "left" and -1 or 1)
      return reword(self)
    else return end
  elseif key == "escape" then self.at = 1
  elseif key == "down" and self.at < 2 then self.at = self.at + 1
  elseif key == "up" and self.at > 0 then self.at = self.at - 1
  elseif (key == "left" or key == "right") and self.gaps == 2 then self.slot = 1 - self.slot
  else return end
  self:effect(Screen.select)
end

-- The slider below the sentence goes through all of them, 2 pixels each.
local function drag(self)
  while true do
    local x, y = self:touching()
    if not x or math.abs(y - 64) > 24 then break end
    x = max(28, min(226, floor(x)))
    if math.abs(x - self.grip) >= 2 then
      self.grip = x
      local index = min(99, floor((x - 28) / 2))
      self.line.bank, self.line.number = floor(index / Mail.sentences), index % Mail.sentences
      reword(self)
    end
    coroutine.yield()
  end
end

local function useTouch(self)
  if self.sentence and self.touch and math.abs(self.touch.x - self.thumb) <= 10 and math.abs(self.touch.y - 64) <= 12 then
    self:effect(Screen.select)
    self.grip, self.at = self.touch.x, 0
    return drag(self)
  end
  for i = 1, 2 do
    if inside(self.touch, 192, 88 + 24*i, 64, 16) then
      self.at = i
      return confirm(self, i == 1)
    end
  end
  if self.sentence then
    for i = 0, 1 do
      if inside(self.touch, 8 + 208*i, 52, 32, 24) then
        self.at = 0
        turn(self, 2*i - 1)
        return reword(self)
      end
    end
  end
  for i, slot in ipairs(self.shown.slots) do
    if inside(self.touch, slot[1] - 24, slot[2], 96, 16) then
      self.at, self.slot = 0, i - 1
      return edit(self)
    end
  end
end

function EasyChat:run()
  self.mode, self.category, self.previous = 0, 0, 0
  self.slot, self.at, self.raised, self.dim, self.across = 0, 0, 0, 10, 0
  self.subjectAlpha, self.wordAlpha = 1, 0
  self.buttons, self.active = true, true
  self.grid, self.words = grids(self.cart), Mail.words(self.cart, self.player)
  layout(self)
  prompt(self)
  self:fade(false, 5)
  local result
  repeat
    coroutine.yield()
    if self:byTouch() then result = useTouch(self) else result = useKey(self) end
  until result == "done" or result == "quit"
  self:fade(true, 5)
  if result == "quit" then return end
  -- A sentence with fewer gaps drops the words it has no use for.
  local line = self.line
  for i = self.gaps + 1, 2 do line.words[i] = nil end
  return line
end

-- ------- drawing
-- The first palette row colours the sentence, by the bank it is from.
local function palette(self, file)
  local row = self.sentence and self.shown.bank + 1 or 0
  local key = "palette" .. file .. "/" .. row
  if not self.art[key] then
    local base, rows = Art.member(self.cart, path, file), Art.member(self.cart, path, 16)
    local function start(data)
      local at = data:find("TTLP", 1, true) - 1
      return at + 8 + Binary.reader(data).u32(at + 20)
    end
    local to, from = start(base), start(rows) + 32*row
    self.art[key] = base:sub(1, to) .. rows:sub(from + 1, from + 32) .. base:sub(to + 33)
  end
  return self.art[key], key
end

local function ink(self, file, row, fore, back, alpha)
  local colors = self:colors(path, file)
  local a, b = colors[16*row + fore], colors[16*row + back]
  return {color={a[1], a[2], a[3], alpha or 1}, shadow={b[1], b[2], b[3], alpha or 1}}
end

local function drawSentence(self, file)
  local pal, key = palette(self, file)
  local colors = self.sentence and 16*(self.shown.bank + 1) or 0
  local all = self:colors(path, 16)
  local function color(i) return all[colors + i] end
  g.setColor(1, 1, 1)
  g.draw(self:picture("panel" .. key, Art.screen, path, 1, 0, pal, {height=48}))
  g.setColor(color(13))
  g.rectangle("fill", 24, 8, 216, 32)
  local font = self:font(1)
  for _, text in ipairs(self.shown.texts) do
    font:draw(text[1], 24 + text[2], 8 + text[3], {color=color(3), shadow=color(4)})
  end
  for i, slot in ipairs(self.shown.slots) do
    local x, y = 24 + slot[1] - 48, 8 + slot[2] - 8
    g.setColor(color(14))
    g.rectangle("fill", x, y, 96, 16)
    local word = Mail.word(self.cart, self.shown.words[i])
    if word then font:draw(word, x, y, {color=color(5), shadow=color(6)}) end
  end
  g.setColor(1, 1, 1)
end

local sprites = {path=path, tiles=9, cells=7, anims=8, colors=10, stride=2}
-- Where the cursor goes in the sentence, and its pose.
local function drawSlotCursor(self, y, pose)
  local slot = self.shown.slots[self.slot + 1]
  local x, top = 128, 24
  if slot then x, top = slot[1] + 24, slot[2] + 8 end
  self:sprite(sprites, pose or (slot and 0 or 14) + (self.active and 0 or 1), x, top + y)
end

function EasyChat:drawUpper()
  g.setColor(1, 1, 1)
  g.draw(self:picture("above", Art.screen, path, 12, 11, 13, {opaque=true}))
  if self.raised == 0 then return end
  g.push()
  g.translate(0, 192 - self.raised)
  drawSentence(self, 13)
  drawSlotCursor(self, 0, 1)
  g.pop()
end

local function clip(x, y, w, h)
  local ax, ay = g.transformPoint(x, y)
  local bx, by = g.transformPoint(x + w, y + h)
  g.intersectScissor(ax, ay, bx - ax, by - ay)
end

local function drawSubjects(self)
  local alpha, light = self.subjectAlpha, 1 - self.dim / 16
  if alpha <= 0 then return end
  local function dimmed(style)
    for _, c in pairs(style) do for i = 1, 3 do c[i] = c[i] * light end end
    return style
  end
  local x = 4 - self.across
  g.setColor(light, light, light, alpha)
  g.draw(self:picture("subjects", Art.screen, path, 3, 2, 6, {width=512, height=256, blocks=true}), x, -16)
  local font, paper = self:font(0), self:colors(path, 6)[16*11 + 15]
  local known, unknown = dimmed(ink(self, 6, 11, 1, 2, alpha)), dimmed(ink(self, 6, 11, 3, 4, alpha))
  g.setColor(paper[1]*light, paper[2]*light, paper[3]*light, alpha)
  if self.across < 256 then
    for i = 0, 11 do g.rectangle("fill", x + 8 + 80*(i%3), 56 + 24*floor(i/3), 72, 16) end
    for i = 0, 11 do
      local any = #self.words.categories[i] > 0
      local text = self.text:message(subjects, any and i or 12)
      font:draw(text, x + 8 + 80*(i%3) + floor((72 - font:width(text)) / 2), 56 + 24*floor(i/3), any and known or unknown)
    end
  end
  if self.across > 0 then
    g.setColor(paper[1]*light, paper[2]*light, paper[3]*light, alpha)
    g.rectangle("fill", x + 272, 64, 200, 64)
    for i = 0, 26 do
      local cell = self.grid[1][i]
      font:draw(cell.letter, x + 275 + cell.x, 64 + cell.y, #self.words.initials[i] > 0 and known or unknown)
    end
  end
  g.setColor(1, 1, 1)
end

local function drawWords(self)
  local page = self.page
  if not page or self.wordAlpha <= 0 then return end
  g.push("all")
  clip(0, 48, 256, 112)
  local font, style = self:font(0), ink(self, 6, 12, 1, 2, self.wordAlpha)
  local words = list(self)
  for row = floor(page.view), floor(page.view) + 5 do
    for column = 0, 1 do
      local word = words[2*row + column + 1]
      if word then
        font:draw(Mail.word(self.cart, word), 32 + 112*column, floor(48 + 24 * (row - page.view)), style)
      end
    end
  end
  g.pop()
end

local function drawButton(self, i)
  self.quads = self.quads or {g.newQuad(0, 0, 72, 56, 256, 192), g.newQuad(0, 56, 64, 32, 256, 192)}
  g.draw(self:picture("buttons", Art.screen, path, 1, 14, 6), self.quads[i], i == 1 and 184 or 192, i == 1 and 104 or 160)
  local font, style = self:font(4), ink(self, 6, 13, 3, 1)
  local paper = self:colors(path, 6)[16*13 + 14]
  for n = i == 1 and 0 or 2, i == 1 and 1 or 2 do
    local text, width = self.text:message(labels, n), n == 2 and 48 or 56
    local x, y = n == 2 and 200 or 192, 112 + (n == 2 and 56 or 24*n)
    g.setColor(paper)
    g.rectangle("fill", x, y, width, 16)
    font:draw(text, x + floor((width - font:width(text)) / 2), y, style)
  end
  g.setColor(1, 1, 1)
end

local function drawModes(self)
  local font, colors = self:font(4), self:colors(path, 10)
  local image = self:picture("modes", Art.screen, path, 5, 15, 6, {opaque=true})
  for i = 0, 1 do
    self.modeQuads = self.modeQuads or {[0]=g.newQuad(0, 0, 88, 48, 88, 96), g.newQuad(0, 48, 88, 48, 88, 96)}
    g.draw(image, self.modeQuads[self.mode == i and 1 or 0], 16 + 136*i, 0)
    local y = 6
    for line in self.text:message(prompts, 11 + i, nil, true):gmatch("[^\n]+") do
      font:draw(line, 24 + 136*i + floor((72 - font:width(line)) / 2), y, {color=colors[14], shadow=colors[15]})
      y = y + 16
    end
  end
end

function EasyChat:drawLower()
  g.draw(self:picture("below", Art.screen, path, 5, 4, 6, {opaque=true}))
  drawModes(self)
  drawWords(self)
  drawSubjects(self)
  g.push("all")
  clip(0, 0, 256, 48)
  g.translate(0, -self.raised)
  if self.raised < 48 then drawSentence(self, 6) end
  g.pop()
  if self.buttons then drawButton(self, 1) elseif self.listing then drawButton(self, 2) end
  local colors = self:colors(path, 6)
  self:drawMessage(2, {color=colors[16*11 + 1], shadow=colors[16*11 + 2]})
  if self.sentence and not self.listing and self.raised == 0 then
    self:sprite(sprites, 23, 128, 64)
    self:sprite(sprites, 18, self.thumb, 64)
    self:sprite(sprites, 19, 8, 64)
    self:sprite(sprites, 21, 248, 64)
  end
  if self.at == 0 then
    if self.raised < 48 and (self.raised > 0 or not self.page) then drawSlotCursor(self, -self.raised) end
  elseif not self.asking then self:sprite(sprites, 2, 220, 96 + 24*self.at) end
  local page = self.page
  if self.cursor == "subject" then
    if self.category == BACK then self:sprite(sprites, 16, 224, 176)
    elseif self.mode == 0 then
      self:sprite(sprites, 4, 48 + 80*(self.category%3), 64 + 24*floor(self.category/3))
    else
      local cell = self.grid[1][self.category]
      self:sprite(sprites, 6, 26 + cell.x, 72 + cell.y)
    end
  elseif self.cursor == "word" then
    if page.leaving then self:sprite(sprites, 16, 224, 176)
    else self:sprite(sprites, 8, 72 + 112*page.column, 56 + 24*page.row) end
    if page.top > 0 then self:sprite(sprites, 24, 240, 80) end
    if page.top < page.last then self:sprite(sprites, 26, 240, 128) end
  end
  self:drawPrompt()
end

-- ------- ways in. done gets the answer, or nil when the player gave up or
-- changed nothing.
local function open(game, fields, line, done)
  fields.line = {bank=line.bank, number=line.number, words={line.words and line.words[1], line.words and line.words[2]}}
  fields.first = Mail.copy(fields.line)
  return Screen.open(EasyChat, game, fields, done)
end

-- words is what the gaps hold so far. done gets a list of the words.
function EasyChat.pick(game, words, count, done)
  return open(game, {gaps=count}, {words=words}, function(line) done(line and line.words) end)
end

-- line is a sentence as letters keep it. With always the player is asked even
-- when nothing changed, as for the messages of the Battle Tower.
function EasyChat.message(game, line, done, always)
  return open(game, {sentence=true, gaps=0, always=always}, line, done)
end

return EasyChat
