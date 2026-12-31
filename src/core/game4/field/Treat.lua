-- What an item from the Bag does to a Pokémon (party_menu_items.c). The party
-- stays on screen for it: HP fills up one by one, a new level has its numbers
-- and moves, a machine its questions. It runs over a party menu, as its
-- party.errand. Then the evolution scene may play, and the Bag comes back.
local ItemList = require("src.core.game4.ItemList")
local Evolution = require("src.core.game4.Evolution")
local ForgetMove = require("src.core.game4.ForgetMove")
local Inventory = require("src.core.game4.Inventory")
local Roster = require("src.core.game4.battle.Roster")
local Rules = require("src.core.game4.battle.Rules")
local Screen = require("src.core.game4.mail.Screen")
local Sound = require("src.core.game4.field.Sound")
local DSHooks = require("src.mods.DSHooks")
local DSMechanics = require("src.mods.DSMechanics")
local Treat = Screen.class()
local g = love and love.graphics
local bank = 300
-- SEQ_SE_DP_KAIFUKU, SEQ_SE_DP_KON, and SEQ_SE_DP_CUSTOM06 for an Egg.
local heals, poof, refused = 1516, 1510, 1522
local fanfare = 1184
local ash = 44
-- The question about PP has a button for each move and QUIT.
local quit = {200,152,56,40,135}
local rows = {"maxHp","attack","defense","specialAttack","specialDefense","speed"}
local cured = {poison=66, paralyze=67, burn=68, freeze=69, sleep=92}

local function named(self, record)
  record = record or self.record
  return record.nickname or self.text:message(237, record.species)
end
local function move(self, id) return self.text:message(750, id) end

-- Shows a message page by page. jingle comes at the end of the first one, and
-- is heard out. Counting to the Poof! takes its time.
local function say(self, id, values, jingle)
  local text = self.text:message(bank, id, values, true)
  for page, stop in text:gmatch("([^\r\f]+)([\r\f]?)") do
    local last = 0
    for at = 1, jingle == poof and #page - 1 or 0 do
      local part = page:sub(1, at)
      if part:find("^%d, $") or part:find("and$") or part:find("%.%.%. $") then
        self:type(part, nil, last)
        last = at
        Screen.frames(10)
      end
    end
    self:type(page, nil, last)
    if jingle then
      if jingle == poof then self:effect(jingle)
      elseif self.audio and self.audio.fanfare then self.audio:fanfare(jingle) end
      jingle = nil
      while self.audio and self.audio.fanfarePlaying and self.audio:fanfarePlaying() do coroutine.yield() end
    end
    if stop ~= "" then self:wait() end
  end
end

local function ask(self, id, values)
  say(self, id, values)
  local yes = self:ask(200, 80)
  self.message = nil
  return yes
end

-- Both screens go dark, and the summary takes over to pick what to forget.
local function pick(self, id)
  self:fade(true, 6)
  local slot, over
  self.cover = ForgetMove.new(self.game, self.record, id, function(i) slot, over = i, true end)
  repeat coroutine.yield() until over
  self.cover, self.message = nil, nil
  self:fade(false, 6)
  return slot and slot <= 4 and slot or nil
end

-- The questions go round until one move is gone or the new one is given up.
-- Returns whether it was learned. take(old) puts it in place of old.
local function teach(self, id, take, fresh)
  local record = self.record
  local values = {named(self), move(self, id)}
  if #record.moves < 4 then
    take()
    say(self, fresh, values, fanfare)
    return true
  end
  while true do
    if ask(self, 53, values) then
      say(self, 60)
      local slot = pick(self, id)
      local old = slot and record.moves[slot]
      if old and take(old, slot) then
        say(self, 61, {values[1], move(self, old)}, poof)
        say(self, 62, values, fanfare)
        return true
      end
    end
    if ask(self, 56, values) then
      say(self, 59, values)
      return false
    end
  end
end

-- The new state is on screen at once, except for the HP. hp is what it had.
local function show(self, hp, index)
  local party = self.party
  index = index or self.index
  local mon = Roster.mon(self.cart, party.player.party[index])
  local full = mon.hp
  mon.hp = hp or full
  party.mons[index], party.panels = mon, {}
  return mon, full
end

-- One HP every frame. The words come when it is done.
local function fill(self, hp, index)
  local mon, full = show(self, hp, index)
  self:effect(heals)
  while mon.hp < full do
    coroutine.yield()
    if mon.hp == 0 then self.party.panels = {} end
    mon.hp = mon.hp + 1
  end
  return full - hp
end

local function use(self, move)
  local used = Inventory.use(self.player, self.id, self.record, self.cart, move)
  if used then Roster.sync(self.player) end
  return used
end

local function medicine(self)
  local record, kind = self.record, Inventory.medicine(self.id)
  local hp = record.hp
  if not use(self) then return say(self, 102) end
  local name = named(self)
  if kind.hp or kind.revive then
    local gained = fill(self, hp)
    if hp == 0 then return say(self, 71, {name}) end
    if gained == 0 then return say(self, 72, {name}) end
    return say(self, 65, {name, tostring(gained)})
  end
  show(self)
  self:effect(heals)
  if kind.cure then return say(self, cured[kind.cure] or 72, {name}) end
  say(self, 70)
end

-- Taken away EVs make no sound, unlike new ones.
local function train(self)
  local stat, changed, kinder = Inventory.train(self.cart, self.player, self.id, self.record)
  if not stat then return say(self, 102) end
  show(self)
  local words = {named(self), self.text:message(443, stat - 1)}
  if ItemList.base(self.id) <= 52 then
    self:effect(heals)
    return say(self, 76, words)
  end
  -- It is friendlier too, or can't be, or there was nothing to take.
  say(self, not changed and 106 or kinder and 104 or 105, words)
end

-- Which move gets PP. nil after QUIT, when another Pokémon can be chosen.
local function choose(self)
  local party, buttons = self.party, {text=(ItemList.base(self.id) == 51 or ItemList.base(self.id) == 53) and 42 or 41}
  for i, id in ipairs(self.record.moves) do buttons[i] = {128, 32*i - 16, 128, 32, 144 + i, field={move=id}} end
  buttons[#buttons+1] = quit
  party.buttons, party.choice = buttons, 1
  local picked
  repeat
    coroutine.yield()
    local key, count = self.key, #buttons
    if key == "up" or key == "down" then
      party.choice = (party.choice - 1 + (key == "up" and -1 or 1)) % count + 1
      self:effect(Sound.select)
    elseif key == "z" then picked = party.choice
    elseif key == "x" then picked = count
    elseif self.touch then
      for i, rect in ipairs(buttons) do if Screen.inside(self.touch, unpack(rect, 1, 4)) then picked = i end end
    end
  until picked
  party.buttons = nil
  self:effect(picked == #buttons and Sound.cancel or Sound.select)
  return self.record.moves[picked]
end

local function points(self)
  local id = choose(self)
  if not id then return "again" end
  if not use(self, id) then return say(self, 102) end
  self:effect(heals)
  if ItemList.base(self.id) == 51 or ItemList.base(self.id) == 53 then return say(self, 73, {move(self, id)}) end
  say(self, 70)
end

local function machine(self)
  local id = Inventory.move(self.id)
  local able, reason = Inventory.canTeach(self.cart, self.id, self.record)
  if not able then return say(self, reason, {named(self), move(self, id)}) end
  teach(self, id, function(old) return use(self, old) end, 62)
end

local function candy(self)
  local cart, record = self.cart, self.record
  local old, new = Inventory.candy(cart, self.player, self.id, record)
  if not old then return say(self, 102) end
  show(self)
  say(self, 177, {named(self), tostring(record.level)}, fanfare)
  for page = 1, 2 do
    self.stats = {old=page == 1 and old or nil, new=new}
    self:wait()
    self:effect(Sound.select)
  end
  self.stats = nil
  for _, id in ipairs(Roster.newMoves(cart, record)) do
    teach(self, id, function(_, slot)
      if slot then return Roster.replace(cart, record, slot, id) end
      Rules.learn(record.moves, id)
      DSHooks.learned(DSHooks.owner(self.player), record, id)
      Roster.store(record, Roster.mon(cart, record))
    end, 178)
  end
  local species, method = Evolution.target(cart, self.player, record)
  if species then return {record, species, method, {cancel=true}} end
end

local function stone(self)
  local species, method = Evolution.target(self.cart, self.player, self.record, self.id)
  if not species or not Inventory.remove(self.player, self.id) then return say(self, 102) end
  return {self.record, species, method, {}}
end

-- Sacred Ash asks nobody. It goes to each one that has fainted.
local function wake(self)
  local party, p, some = self.party, self.player, false
  for index, record in ipairs(p.party) do
    if Inventory.awaken(self.cart, p, record) then
      some, party.cursor = true, index
      Roster.sync(p)
      fill(self, 0, index)
      say(self, 71, {named(self, record)})
      self.message = nil
    end
  end
  if some then Inventory.remove(p, self.id)
  else
    party.cursor = 1
    say(self, 102)
  end
end

local function own(self)
  local result, texts = DSMechanics.useItem(self.id, {target=self.record, slot=self.index})
  if result == "consumed" then Inventory.remove(self.player, self.id, 1) end
  if result then
    Roster.store(self.record, Roster.mon(self.cart, self.record))
    Roster.sync(self.player)
    show(self)
    self:effect(heals)
  end
  if #texts == 0 and not result then return say(self, 102) end
  for _, text in ipairs(texts) do
    self:type(text)
    self:wait()
  end
end

function Treat:run()
  if DSMechanics.itemEffect(self.id) then return own(self) end
  if ItemList.base(self.id) == ash then return wake(self) end
  local base = ItemList.base(self.id)
  if base == 38 or base == 39 or base == 154 or base == 51 or base == 53 then return points(self) end
  if Inventory.move(self.id) then return machine(self) end
  local kind = Inventory.growth(self.cart, self.id)
  return (kind == "candy" and candy or kind == "stone" and stone or kind == "train" and train or medicine)(self)
end

-- The scene covers the menus. Afterwards the place has its music back.
local function evolve(game, scene, done)
  local record, species, method, opts = unpack(scene)
  Evolution.play(game, game.cart, game.player, record, species, method, opts, function()
    game.audio:play(game.player.map)
    Sound.ambient(game)
    done()
  end)
end

-- Whether an item goes to work without a question who gets it.
function Treat.alone(id) return ItemList.base(id) == ash and not DSMechanics.itemEffect(id) end

-- Starts on the Pokémon under the cursor. close puts the party away, and done
-- follows when all is over. Returns false for an Egg, which gets nothing.
function Treat.start(party, id, close, done)
  local record = party.player.party[party.cursor]
  if ItemList.base(id) ~= ash and record.egg then
    Sound.effect(party, refused)
    return false
  end
  local game = party.game or {cart=party.cart, player=party.player, audio=party.audio}
  local self
  self = Screen.begin(Treat, game, {party=party, id=id, record=record, index=party.cursor}, function(result)
    party.errand = nil
    party:refresh()
    if result == "again" then return end
    close()
    if result then return evolve(game, result, done) end
    done()
  end)
  self.dark = 0
  party.errand = self
  return true
end

-- While the summary is up it has the keys.
function Treat:update(dt)
  if self.cover then self.cover:update(dt) end
  Screen.update(self, dt)
end
function Treat:action(key)
  if self.cover then return self.cover:keypressed(key) end
  Screen.action(self, key)
end
function Treat:pointer(x, y)
  if self.cover then return self.cover:mousepressed(2*x, 2*y) end
  Screen.pointer(self, x, y)
end

function Treat:draw()
  if self.message then self:drawMessage(4) end
  self:drawPrompt()
  if self.stats then
    local font, old, new = self:font(0), self.stats.old, self.stats.new
    self.hud:window(8, 8, 112, 96)
    g.setColor(1, 1, 1)
    g.rectangle("fill", 8, 8, 112, 96)
    for i, key in ipairs(rows) do
      local y = 16*i - 8
      font:draw(self.text:message(bank, 168 + i), 8, y)
      if old then
        font:draw(self.text:message(bank, 175), 88, y)
        font:draw(tostring(new[key] - old[key]), 102, y)
      else font:draw(tostring(new[key]), 112, y, {align="right"}) end
    end
  end
  if self.dark > 0 then
    self:shade()
    if self.game.dualScreen then
      self.game:screen(1)
      self:shade()
      self.game:screen(2)
    end
  end
end

return Treat
