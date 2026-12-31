local DSTradeAdapter = require("src.online.union.DSTradeAdapter")
local Project = require("src.online.xgen.Project")
local TextClip = require("src.core.TextClip")
local DSLetter = require("src.online.xgen.DSLetter")

local Cargo = {}
Cargo.__index = Cargo

function Cargo.new(gen, game)
  local adapter = setmetatable({ gen = gen, game = game }, { __index = DSTradeAdapter })
  return setmetatable({ gen = gen, game = game, adapter = adapter }, Cargo)
end

local function restore(mon, before)
  for key in pairs(mon) do mon[key] = nil end
  for key, value in pairs(before) do mon[key] = value end
end

local REFUSE, TAKE, SPACE, GIVE, OPEN = {}, {}, {}, {}, {}

-- src/gts/gts_select_mon.c:1372
REFUSE[4] = function(self, ref, mon)
  local p = self.game.player
  local Ribbons = require("src.core.game4.summary.Ribbons")
  if mon.egg then return "egg" end
  if require("src.core.game4.Species").added(mon.species) then return "species" end
  if ref.where == "party" then
    local ready = false
    for i, other in ipairs(p.party) do ready = ready or i ~= ref.index and not other.egg and (other.hp or 0) > 0 end
    if not ready then return "last" end
  end
  for _, number in ipairs(Ribbons.of(mon)) do
    if Ribbons.event(number) then return "ribbon" end
  end
  -- src/gts/gts_select_mon.c:1390
  if (mon.form or 0) > 0 then
    if mon.species == 479 or mon.species == 487 or mon.species == 492 then return "form" end
    if mon.species == 172 then return "pichu" end
  end
  if mon.item == require("src.core.game4.Forms").GRISEOUS_ORB then return "item" end
end

REFUSE[5] = function(self, ref, mon)
  if mon.egg then return "egg" end
  if require("src.core.game5.Species").added(mon.id) then return "species" end
  if ref.where == "party" and require("src.core.game5.Storage").kept(self.game.player, ref.index) then return "last" end
end

TAKE[4] = function(self, ref, mon)
  local game = self.game
  local cart, p = game.cart, game.player
  local Roster = require("src.core.game4.battle.Roster")
  if ref.where == "party" then
    table.remove(p.party, ref.index)
    require("src.core.game4.boxes.Storage").rest({ cart = cart }, mon)
    if ref.index == 1 then game.follower = nil end
  else
    table.remove(p.box, ref.index)
  end
  mon.pcSlot, mon.capsule = nil, nil
  Roster.sync(p)
end

TAKE[5] = function(self, ref)
  local p = self.game.player
  if ref.where == "party" then table.remove(p.party, ref.index) else p.boxes[ref.box][ref.index] = nil end
end

function Cargo:refusal(ref)
  local list = self.adapter:listFor(ref)
  local mon = list and list[ref.index]
  if not mon then return "missing" end
  return REFUSE[self.gen](self, ref, mon)
end

-- Answers the Pokemon and how to put it back where it was, or nil and why it
-- has to stay.
function Cargo:take(ref)
  local why = self:refusal(ref)
  if why then return nil, why end
  local list = self.adapter:listFor(ref)
  local mon = list[ref.index]
  local before = {}
  for key, value in pairs(mon) do before[key] = Project.copy(value) end
  TAKE[self.gen](self, ref, mon)
  return mon, function()
    restore(mon, before)
    if self.gen == 5 and ref.where == "box" then list[ref.index] = mon else table.insert(list, ref.index, mon) end
    if self.gen == 4 then
      if ref.where == "party" and ref.index == 1 then self.game.follower = nil end
      require("src.core.game4.battle.Roster").sync(self.game.player)
    end
  end
end

SPACE[4] = function(self) return require("src.core.game4.battle.Roster").hasSpace(self.game.player) end

SPACE[5] = function(self)
  local p = self.game.player
  if #p.party < 6 then return true end
  local Storage = require("src.core.game5.Storage")
  for box = 1, Storage.boxes do
    if Storage.firstFree(p, box) then return true end
  end
  return false
end

-- src/gts/gts_transaction.c:1122
function Cargo:space(item)
  if DSLetter.is(self.gen, item) and #self.game.player.party >= 6 then return false, "mail" end
  return SPACE[self.gen](self)
end

GIVE[4] = function(self, mon)
  local p = self.game.player
  local Roster = require("src.core.game4.battle.Roster")
  if #p.party < 6 then
    p.party[#p.party + 1] = mon
    Roster.prepare(self.game.cart, p)
    return { where = "party", index = #p.party }
  end
  p.box[#p.box + 1] = mon
  Roster.boxSlots(p)
  return { where = "box", index = #p.box }
end

GIVE[5] = function(self, mon)
  local _, box, index = require("src.core.game5.Storage").receive(self.game.player, mon)
  return { where = box == 0 and "party" or "box", box = box, index = index }
end

function Cargo:give(mon)
  local before = {}
  for key, value in pairs(mon) do before[key] = Project.copy(value) end
  local ref = GIVE[self.gen](self, mon)
  return function()
    local list = self.adapter:listFor(ref)
    if ref.where == "box" and self.gen == 5 then list[ref.index] = nil else table.remove(list, ref.index) end
    restore(mon, before)
  end, ref
end

-- src/gts/gts_transaction.c:305
function Cargo:listed()
  if self.gen == 4 then require("src.core.game4.Records").add(self.game.player, 45) end
end

function Cargo:trade(sent, mon, partner, kind)
  -- src/gts/gts_transaction.c:740
  if self.gen == 4 then
    require("src.core.game4.Records").score(self.game.player, 24)
  end
  require("src.online.global.Tally").trade(self.gen, self.game.player, kind == "talk" and not self.club and "talk" or "far")
  self.adapter.peerName = partner
  local _, ref = self:give(sent)
  local came = Project.copy(mon)
  local _, evolved = self.adapter:put(ref, mon)
  return self.adapter:listFor(ref)[ref.index], evolved, came
end

function Cargo:pack(mon)
  local record = self.adapter:pack(mon)
  -- The GTS sends the native record directly, without Union Room conversion.
  -- An implicit local origin would become the other player's edition.
  if record and self.gen == 4 and record.metGame == nil then
    record.metGame = require("src.import.gen4.Cart").gameVersionId(self.game.cart)
  end
  return record
end

OPEN[4] = function(self, record)
  local Rules = require("src.core.game4.battle.Roster")
  local ok, built = pcall(Rules.mon, self.game.cart, Project.copy(record))
  if not ok then return false end
  record.pp = type(record.pp) == "table" and record.pp or {}
  record.hp, record.maxHp = built.maxHp, built.maxHp
  return true
end

OPEN[5] = function(self, record)
  local ok, hp = pcall(function() return self.game.battle.data:stat(record, 1) end)
  if not ok or type(hp) ~= "number" then return false end
  record.hp, record.maxHp = hp, hp
  return true
end

local function clean(text)
  return text == nil or type(text) == "string" and not text:find("%c") and TextClip.scrub(text) == text
end

-- A record from the server as this game keeps it, or nil when it can't.
function Cargo:open(raw)
  if type(raw) ~= "table" then return nil, "bad_record" end
  local record = Project.copy(raw)
  if not (clean(record.nickname) and clean(record.ot) and clean(record.otName)) then return nil, "bad_name" end
  if record.egg then return nil, "bad_record" end
  if not OPEN[self.gen](self, record) then return nil, "bad_record" end
  local mon = self.adapter:native(record)
  if self.gen == 4 and mon then
    local cart = self.game.cart
    if not pcall(require("src.core.game4.Identity").prepare, cart, mon)
      or not require("src.core.game4.SaveCheck").record(cart, mon) then return nil, "bad_record" end
  end
  return mon
end

local function whole(value, low, high)
  return type(value) == "number" and value % 1 == 0 and value >= low and value <= high
end

function Cargo:shown(mon)
  return whole(mon.species, 1, self.gen == 4 and 493 or 649) and whole(mon.level, 1, 100) and whole(mon.gender, 1, 3)
    and whole(mon.form, 0, 63) and whole(mon.item, 0, 700) and clean(mon.nickname) and clean(mon.ot)
end

return Cargo
