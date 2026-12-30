local Json = require("src.link.Json")

local Videos = {}
Videos.__index = Videos

local KINDS = {}

local function whole(value, low, high)
  return type(value) == "number" and value % 1 == 0 and value >= low and value <= high
end

local function plain(value)
  return Json.decode(Json.encode(value))
end

local function strip(party, keys)
  for _, mon in ipairs(party or {}) do
    for _, key in ipairs(keys) do mon[key] = nil end
  end
end

local HG_PERSONAL = { "mail", "capsule", "ribbons", "ot", "otName", "metDate", "eggDate", "metLocation", "eggLocation", "pcSlot" }
local BW_PERSONAL = { "mail", "otName", "metOn", "metLocation", "eggOn", "eggLocation" }

-- What a change to a fighter may touch, and how.
local FIGHTER = { ability = 123, attack = 9999, defense = 9999, speed = 9999, specialAttack = 9999,
  specialDefense = 9999, friendship = 255, gender = 2, hp = 9999, maxHp = 9999, item = 536, iv = 4294967295,
  pid = 4294967295, level = 100, sleep = 7, form = 31, nature = 24, female = true, shiny = true }
local STATUS = { sleep = true, poison = true, toxic = true, burn = true, freeze = true, paralyze = true }

local function change(value)
  if value == nil then return true end
  if type(value) ~= "table" or type(value.set) ~= "table" then return false end
  for key, one in pairs(value.set) do
    local most = FIGHTER[key]
    if key == "status" then
      if not STATUS[one] then return false end
    elseif most == true then
      if type(one) ~= "boolean" then return false end
    elseif not most or not whole(one, 0, most) then return false end
  end
  for _, key in ipairs(type(value.gone) == "table" and value.gone or {}) do
    if key ~= "status" and not FIGHTER[key] then return false end
  end
  return true
end

KINDS[4] = {
  prepare = function(video)
    strip(video.party, HG_PERSONAL)
    if video.patch then strip(video.patch.party, HG_PERSONAL) end
    video.friendName, video.rivalName = nil, nil
  end,
  sound = function(game, video)
    local Forms = require("src.core.game4.Forms")
    local Recording = require("src.core.game4.battle.Recording")
    if not Recording.valid(video) or not whole(video.backdrop, 0, 22)
        or video.sprite ~= 0 and video.sprite ~= 97 or not (video.frame == nil or whole(video.frame, 0, 19)) then
      return false
    end
    local function mon(one)
      return whole(one.species, 1, 493) and whole(one.level, 1, 100)
        and (one.form == nil or Forms.valid(one.species, one.form) == one.form) and change(one.change)
        and (one.status == nil or STATUS[one.status] == true)
    end
    local lists = { video.party, video.trainer.mons }
    for _, side in ipairs({ video.trainer, video.second or false, video.partner or false }) do
      if side then
        for _, key in ipairs({ "name", "title", "class", "wins", "loses" }) do
          if side[key] ~= nil then return false end
        end
        lists[#lists + 1] = side.mons
      end
    end
    if video.patch then
      if type(video.patch.party) ~= "table" or type(video.patch.mons) ~= "table" then return false end
      lists[#lists + 1] = video.patch.party
      for _, one in pairs(video.patch.mons) do
        if type(one) ~= "table" or not change(one.change) then return false end
      end
    end
    for _, list in ipairs(lists) do
      for _, one in ipairs(list) do
        if type(one) ~= "table" or not mon(one) then return false end
      end
    end
    return true
  end,
  check = function(game, video, pause)
    return (require("src.core.game4.battle.Recording").check(game.cart, video, pause))
  end,
  head = function(game, head)
    if not (whole(head.type, 0, 32) and whole(head.streak, 0, 9999)) then return nil end
    if head.sprite ~= 0 and head.sprite ~= 97 then return nil end
    return { type = head.type, streak = head.streak, sprite = head.sprite }
  end,
  form = function(_, species, form) return require("src.core.game4.Forms").valid(species, form) == form end,
  greeting = function(game, line)
    local ok, words = pcall(require("src.core.game4.field.Chat").text, game, line)
    return ok and type(words) == "string"
  end,
  species = 493,
}

KINDS[5] = {
  prepare = function(video)
    strip(video.party, BW_PERSONAL)
    for _, key in ipairs({ "foe", "second", "partner" }) do strip(video[key] and video[key].party, BW_PERSONAL) end
  end,
  sound = function(game, video)
    return require("src.core.game5.battle.Recording").valid(video, game.battle)
  end,
  check = function(game, video)
    return require("src.core.game5.battle.Recording").check(game.battle.data, video)
  end,
  head = function(_, head)
    if not (whole(head.type, 67, 73) and whole(head.streak, 1, 65535)) then return nil end
    if head.gender ~= "boy" and head.gender ~= "girl" then return nil end
    return { type = head.type, streak = head.streak, gender = head.gender }
  end,
  form = function(game, species, form)
    return form < (game.battle.data:personal(species).forms or 1)
  end,
  species = 649,
}

function Videos.new(terminal, gen, game)
  return setmetatable({ terminal = terminal, gen = gen, game = game, kind = KINDS[gen] }, Videos)
end

local function number(value)
  return type(value) == "string" and #value == 12 and not value:find("%D")
end

function Videos.digits(value)
  return value:sub(1, 2), value:sub(3, 7), value:sub(8, 12)
end

local function name(value)
  return type(value) == "string" and #value > 0 and #value <= 48 and not value:find("[%c{}]")
end

Videos.named = name

local named
function named(value)
  for key, one in pairs(value) do
    if type(one) == "table" and not named(one) then return false end
    if (key == "name" or key == "nickname") and not name(one) then return false end
  end
  return true
end

function Videos.look(self, mon)
  if type(mon) ~= "table" or not whole(mon.species, 1, self.kind.species) or not whole(mon.form, 0, 63) then return nil end
  local ok, fits = pcall(self.kind.form, self.game, mon.species, mon.form)
  return ok and fits and { species = mon.species, form = mon.form } or nil
end

function Videos.profile(self, raw)
  if type(raw) ~= "table" then return nil end
  local out = { favourite = Videos.look(self, raw.favourite) }
  local line = raw.greeting
  if self.kind.greeting and type(line) == "table" and type(line.words) == "table" and whole(line.bank, 0, 4)
      and whole(line.number, 0, 255) then
    local kept = { bank = line.bank, number = line.number, words = { line.words[1], line.words[2] } }
    if self.kind.greeting(self.game, kept) then out.greeting = kept end
  end
  return out
end

-- A row of a list, or nil when it isn't one.
function Videos:row(raw)
  local head = type(raw) == "table" and raw.head
  if type(head) ~= "table" or not number(raw.number) or not name(head.name) or type(head.cast) ~= "table" then return nil end
  local out = self.kind.head(self.game, head)
  if not out then return nil end
  out.number, out.name, out.four, out.cast = raw.number, head.name, head.four == true, {}
  out.views = whole(raw.views, 0, 4294967295) and raw.views or 0
  if #head.cast ~= (out.four and 4 or 2) then return nil end
  for i, side in ipairs(head.cast) do
    if type(side) ~= "table" or #side < 1 or #side > (out.four and 3 or 6) then return nil end
    out.cast[i] = {}
    for at, mon in ipairs(side) do
      out.cast[i][at] = self:look(mon)
      if not out.cast[i][at] then return nil end
    end
  end
  out.profile = self:profile(head.profile)
  return out
end

local function rows(self, data)
  local out = {}
  for _, raw in ipairs(type(data) == "table" and type(data.results) == "table" and data.results or {}) do
    if #out < 30 then out[#out + 1] = self:row(raw) end
  end
  return out
end

-- A server that no longer knows the player gets a new one.
function Videos.ask(self, route, body)
  local data, why, more = self.terminal:call(route, body)
  if data or why ~= "no_player" then return data, why, more end
  self.terminal:forget()
  return self.terminal:call(route, body)
end

-- Answers the number, or nil, a reason and with "same" the number it has.
function Videos:send(video, card, pause)
  local out = plain(video)
  self.kind.prepare(out)
  if not self.kind.sound(self.game, out) or not self.kind.check(self.game, out, pause) then return nil, "corrupted" end
  local data, why, more = self:ask("videos/send", { data = { video = out, profile = card } })
  if data then
    if number(data.number) then return data.number end
    return nil, "offline"
  end
  return nil, why, why == "same" and type(more) == "table" and number(more.number) and more.number or nil
end

function Videos:list(query)
  local data, why = self:ask("videos/list", query)
  if not data then return nil, why end
  return rows(self, data)
end

function Videos:mine()
  local data, why = self:ask("videos/mine")
  if not data then return nil, why end
  return rows(self, data)
end

-- Answers the row with its video. Whether the battle goes the same way again
-- is for the one who plays it.
function Videos:get(wanted)
  if not number(wanted) then return nil, "gone" end
  local data, why = self:ask("videos/get", { number = wanted })
  if not data then return nil, why end
  local row = self:row(data)
  local video = row and type(data.data) == "table" and data.data.video
  local ok, sound = pcall(self.kind.sound, self.game, video)
  if not ok or not sound or not named(video) then return nil, "corrupted" end
  row.video = video
  return row
end

return Videos
