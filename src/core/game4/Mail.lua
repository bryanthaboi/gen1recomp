-- Letters (mail.c, mail_message.c, easy_chat.c). A letter has a kind, 0 to 11
-- for items 137 to 148, who wrote it, up to three Pokémon of theirs and three
-- lines. A line is one of 100 sentences with up to two words put into it.
-- One that a Pokémon holds is its mail; the PC keeps 20 more in p.mailbox.
local Binary = require("src.import.gen5.Binary")
local Actors = require("src.core.game4.Actors")
local Dialogue = require("src.core.game4.Dialogue")
local Forms = require("src.core.game4.Forms")
local Inventory = require("src.core.game4.Inventory")
local Mail = {}

Mail.slots = 20
Mail.none = 0xffff -- no word, and in number no sentence
Mail.sentences = 20 -- to a bank
local first, pocket = 137, 6
-- sMessageBanks, and the banks that words come from, in the order of their
-- numbers: Pokémon, moves, types, Abilities, then the ones only written here.
local banks = {[0]=294,296,292,293,295}
local groups = {{237,496},{751,468},{735,18},{721,124},{285,38},{286,38},{287,107},{288,104},{289,47},{290,32},{291,23}}
-- Where the words of a bank start: greetings, lifestyle, sayings.
local starts, at = {}, 0
for _, group in ipairs(groups) do starts[group[1]], at = at, at + group[2] end
Mail.greetings, Mail.sayings = starts[287], starts[290]
Mail.trainer, Mail.feelings = starts[285], starts[289]
local lifestyle = starts[288]
Mail.sayingCount = 32

function Mail.is(item) return item ~= nil and item ~= 0 and Inventory.pocket(item) == pocket end
function Mail.item(letter) return first + letter.kind end

local texts = setmetatable({}, {__mode="k"})
local function dialogue(cart)
  texts[cart] = texts[cart] or Dialogue.new(cart)
  return texts[cart]
end

function Mail.word(cart, id)
  if not id or id == Mail.none then return end
  id = id % 4096
  for _, group in ipairs(groups) do
    if id < group[2] then return dialogue(cart):message(group[1], id) end
    id = id - group[2]
  end
end

-- The parts of a sentence: {text=...}, {slot=...} and {line=true}.
local slots = {"\1","\2","\3"}
function Mail.parts(cart, bank, number)
  local text = banks[bank] and dialogue(cart):message(banks[bank], number, slots, true) or ""
  local parts, count = {}, 0
  for run, mark in (text.."\4"):gmatch("([^\1\2\3\4\n]*)([\1\2\3\4\n])") do
    if run ~= "" then parts[#parts+1] = {text=run} end
    if mark == "\n" then parts[#parts+1] = {line=true}
    elseif mark ~= "\4" then parts[#parts+1] = {slot=count}; count = count + 1 end
  end
  return parts, count
end

function Mail.empty(line) return not line or not line.bank or line.number == Mail.none or not banks[line.bank] end

-- The sentence with its words, or nil. Words after a missing one stay out too.
function Mail.line(cart, line)
  if Mail.empty(line) then return end
  local words = line.words or {}
  local one = Mail.word(cart, words[1]) or ""
  local two = one ~= "" and Mail.word(cart, words[2]) or ""
  return dialogue(cart):message(banks[line.bank], line.number, {one, two, ""}, true)
end

-- Every one of its gaps has a word.
function Mail.complete(cart, line)
  local _, count = Mail.parts(cart, line.bank, line.number)
  for i = 1, count do if (line.words[i] or Mail.none) == Mail.none then return false end end
  return true
end

local function blank() return {bank=0, number=Mail.none} end

function Mail.copy(value)
  if type(value) ~= "table" then return value end
  local out = {}
  for k, v in pairs(value) do out[k] = Mail.copy(v) end
  return out
end

-- A letter written now to go with the Pokémon at this place in the party. It
-- shows that one and the two after it.
function Mail.new(p, kind, index)
  local letter = {kind=kind, author=p.name, gender=p.sprite == Actors.female and 1 or 0, otId=(p.trainerId or 0) % 65536,
    icons={}, messages={blank(), blank(), blank()}}
  for i = index or #p.party + 1, #p.party do
    local mon = p.party[i]
    if #letter.icons < 3 then
      letter.icons[#letter.icons+1] = {species=mon.species, form=mon.form or 0, egg=mon.egg and true or nil}
    end
  end
  return letter
end

local function same(a, b)
  if a.kind ~= b.kind or a.author ~= b.author or a.gender ~= b.gender or a.otId ~= b.otId then return false end
  for i = 1, 3 do
    local x, y = a.icons and a.icons[i] or {species=0}, b.icons and b.icons[i] or {species=0}
    if x.species ~= y.species or (x.form or 0) ~= (y.form or 0) or (x.egg == true) ~= (y.egg == true) then return false end
    x, y = a.messages and a.messages[i], b.messages and b.messages[i]
    if Mail.empty(x) ~= Mail.empty(y) then return false end
    if not Mail.empty(x) then
      if x.bank ~= y.bank or x.number ~= y.number then return false end
      for w = 1, 2 do
        if (x.words and x.words[w] or Mail.none) ~= (y.words and y.words[w] or Mail.none) then return false end
      end
    end
  end
  return true
end
Mail.same = same

-- What Kenya carries to Route 31 (CreateKenyaMail). Its writer is the Trainer
-- in the seventh in-game trade, of whose number only the low byte is kept.
local KENYA = 7
function Mail.kenya(cart)
  local t = Binary.reader(cart:member("a/1/1/2", KENYA))
  return {kind=t.u32(60) - first, author=dialogue(cart):message(200, 13 + KENYA), gender=t.u32(64) % 256,
    otId=t.u32(32) % 256, icons={{species=t.u32(0), form=0}},
    messages={{bank=1, number=7, words={lifestyle + 60}}, {bank=1, number=15, words={lifestyle + 82}},
      {bank=2, number=1, words={41}}}}
end

local function usable(letter)
  return type(letter) == "table" and type(letter.kind) == "number" and type(letter.author) == "string"
    and type(letter.icons) == "table" and type(letter.messages) == "table"
end

-- The letter that a Pokémon holds. Before letters could be read, all that a
-- save had was the item, and the only one worth reading was Kenya's.
function Mail.held(cart, mon)
  if not mon or not Mail.is(mon.item) then return end
  if not usable(mon.mail) or mon.mail.kind ~= mon.item - first then
    local kenya = Mail.kenya(cart)
    mon.mail = mon.item == Mail.item(kenya) and kenya
      or {kind=mon.item - first, author="", gender=0, otId=0, icons={}, messages={blank(), blank(), blank()}}
  end
  return mon.mail
end

function Mail.give(mon, letter)
  mon.item, mon.mail = Mail.item(letter), letter
end

-- Gone from the Pokémon. The caller says what became of it.
function Mail.strip(mon)
  local letter = mon.mail
  mon.item, mon.mail = nil, nil
  return letter
end

local function isKenya(cart, letter) return letter ~= nil and same(letter, Mail.kenya(cart)) end

-- The PC's letters. Until now a letter taken from Kenya went into the Bag, so
-- while the errand is on, the first look puts that one where it belongs.
function Mail.box(cart, p)
  if p.mailbox then return p.mailbox end
  p.mailbox = {}
  if p.vars and p.vars[tostring(0x4114)] == 1 then
    local kenya = Mail.kenya(cart)
    local item = Mail.item(kenya)
    for _, mon in ipairs(p.party) do if mon.item == item then return p.mailbox end end
    if Inventory.remove(p, item, 1) then Mail.file(cart, p, kenya) end
  end
  return p.mailbox
end

-- A letter keeps its place in the 20 when others go.
local function places(box)
  local taken = {}
  for i, letter in ipairs(box) do
    local slot = letter.slot
    if type(slot) ~= "number" or slot < 0 or slot >= Mail.slots or slot % 1 ~= 0 or taken[slot] then
      slot = 0
      while taken[slot] do slot = slot + 1 end
      letter.slot = slot
    end
    taken[slot] = i
  end
  return taken
end

-- The letter in a place from 0, and where it is in the list.
function Mail.at(cart, p, slot)
  local box = Mail.box(cart, p)
  local index = places(box)[slot]
  return index and box[index], index
end

function Mail.file(cart, p, letter)
  local box = Mail.box(cart, p)
  local taken = places(box)
  for slot = 0, Mail.slots - 1 do
    if not taken[slot] then
      letter.slot = slot
      box[#box+1] = letter
      return slot
    end
  end
end

function Mail.discard(cart, p, slot)
  local letter, index = Mail.at(cart, p, slot)
  if index then table.remove(p.mailbox, index); letter.slot = nil end
  return letter
end

-- From a Pokémon to the PC (Mailbox_MoveMessageFromMon), or false when that
-- is full.
function Mail.send(cart, p, mon)
  local letter = Mail.held(cart, mon)
  if not letter or not Mail.file(cart, p, letter) then return false end
  Mail.strip(mon)
  return true
end

-- Field command 426 asks about the Pokémon at a place from 0, and 781 about
-- everywhere a letter can be.
function Mail.carried(cart, p, index, any)
  local letter = Mail.held(cart, p.party[index + 1])
  return letter ~= nil and (any or isKenya(cart, letter))
end

function Mail.kenyaKept(cart, p)
  for _, mon in ipairs(p.party) do if isKenya(cart, Mail.held(cart, mon)) then return true end end
  for _, letter in ipairs(Mail.box(cart, p)) do if isKenya(cart, letter) then return true end end
  return false
end

-- ------- the words the player knows (easy_chat_menu.c)
local function has(list, value)
  for _, v in ipairs(list or {}) do if v == value then return true end end
  return false
end

-- Sayings that are "in" are learned one at a time. 32 stands for no more.
function Mail.learnSaying(p, random)
  local left = {}
  for i = 0, Mail.sayingCount - 1 do if not has(p.sayings, i) then left[#left+1] = i end end
  if #left == 0 then return Mail.sayingCount end
  local saying = left[random(#left)]
  p.sayings = p.sayings or {}
  p.sayings[#p.sayings+1] = saying
  return saying
end

function Mail.knowsSayings(p) return #(p.sayings or {}) >= Mail.sayingCount end

local cleared = tostring(0x964)
local lists = setmetatable({}, {__mode="k"})
-- sECMenuSpecs has 12 lists of words by category, sECMenuInitialLists 27 by
-- first letter. In those 0xfffe starts a set of words that read the same.
local function vocabulary(cart)
  if lists[cart] then return lists[cart] end
  local base = 0x106900
  local r = Binary.reader(cart:tableAt("arm9", base, 0x1a00))
  local categories, initials = {}, {}
  for i = 0, 11 do
    local from, list = r.u32(0x728 + 12*i + 4) - 0x2000000 - base, {}
    for n = 1, r.u32(0x728 + 12*i + 8) do list[n] = r.u16(from + 2*(n-1)) end
    categories[i] = list
  end
  for i = 0, 26 do
    local from, list = r.u32(0x39c + 4*i) - 0x2000000 - base, {}
    while r.u16(from) ~= 0xffff do
      local count, word = 1, r.u16(from)
      if word == 0xfffe then count, from = r.u16(from + 2), from + 4 end
      local set = {}
      for n = 1, count do set[n] = r.u16(from + 2*(n-1)) end
      list[#list+1], from = set, from + 2*count
    end
    initials[i] = list
  end
  lists[cart] = {categories=categories, initials=initials}
  return lists[cart]
end

local function seen(p, species)
  local key = require("src.core.game4.Species").key(species)
  return p.seen and p.seen[key] or p.caught and p.caught[key] or false
end

-- The words to choose from: Pokémon that were seen, moves once the player is
-- in the Hall of Fame, the greeting of this language and the sayings learned.
function Mail.words(cart, p)
  local all = vocabulary(cart)
  local known, out = {}, {categories={}, initials={}}
  for i = 0, 11 do
    local list = {}
    for _, word in ipairs(all.categories[i]) do
      local ok = true
      if i < 2 then ok = seen(p, word)
      elseif i < 4 then ok = p.flags ~= nil and p.flags[cleared] == true
      elseif word >= Mail.greetings and word < Mail.greetings + 6 then ok = word == Mail.greetings + 1
      elseif word >= Mail.sayings and word < Mail.sayings + Mail.sayingCount then ok = has(p.sayings, word - Mail.sayings) end
      if ok then list[#list+1] = word; known[word] = true end
    end
    out.categories[i] = list
  end
  for i = 0, 26 do
    local list = {}
    for _, set in ipairs(all.initials[i]) do
      for _, word in ipairs(set) do
        if known[word] then list[#list+1] = word; break end
      end
    end
    out.initials[i] = list
  end
  return out
end

-- The menu picture of a Pokémon in a letter: which file of a/0/2/0 and which
-- palette (pokemon_icon_idx.c).
local Species = require("src.core.game4.Species")
function Mail.icon(cart, icon)
  local species = icon.species or 0
  if species < 1 or not Species.known(species) then return end
  local member, palette = Forms.icon(species, icon.form, nil, icon.egg)
  return member, palette or cart:tableAt("arm9", 0xFFC10 + Species.base(species), 1):byte()
end

return Mail
