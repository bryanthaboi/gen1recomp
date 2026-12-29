local Project = require("src.online.xgen.Project")
local Fingerprint = require("src.link.Fingerprint")
local DSLetter = require("src.online.xgen.DSLetter")

local DSTradeAdapter = {}

local BOX_SLOTS = 30
local BLACK_BOXES = 24
local FEMALE_SPRITE = 97
local METLOC_LINK_TRADE = 2001

local function cartOf(self)
  local game = self.game
  if self.gen == 4 then return game and game.cart end
  return game and game.battle and game.battle.data
end

local function owner(self, p)
  if self.gen == 4 then return p.trainerId, p.name, p.sprite == FEMALE_SPRITE and 1 or 0 end
  return p.trainerId, p.name, p.gender == "girl" and 1 or 0
end

function DSTradeAdapter:data()
  return cartOf(self)
end

function DSTradeAdapter:save()
  return self.game and self.game.player
end

function DSTradeAdapter:ready()
  local p, game = self:save(), self.game
  if type(p) ~= "table" or type(p.party) ~= "table" or #p.party == 0 or not cartOf(self) then return false end
  if self.gen == 4 then return game.battle == nil and game.title == nil end
  return game.mode ~= "battle" and game.mode ~= "title"
end

function DSTradeAdapter:lists()
  local p = self:save()
  if type(p) ~= "table" then return {} end
  local out = { { where = "party", list = p.party or {} } }
  if self.gen == 4 then
    out[2] = { where = "box", list = p.box or {},
      boxOf = function(mon) return mon.pcSlot and math.ceil(mon.pcSlot / BOX_SLOTS) or 1 end }
    return out
  end
  for box = 1, BLACK_BOXES do
    local list = type(p.boxes) == "table" and p.boxes[box]
    if type(list) == "table" then
      out[#out + 1] = { where = "box", box = box, list = list, slots = BOX_SLOTS }
    end
  end
  return out
end

function DSTradeAdapter:listFor(ref)
  local p = self:save()
  if type(p) ~= "table" or type(ref) ~= "table" then return nil end
  if ref.where == "party" then return p.party end
  if ref.where ~= "box" then return nil end
  if self.gen == 4 then return p.box end
  return type(p.boxes) == "table" and p.boxes[tonumber(ref.box) or -1] or nil
end

local function edition(self) return cartOf(self).cart.version == "white" and 20 or 21 end

local LEFT_BEHIND = { pcSlot = true, counted = true, isStarter = true, boarded = true, mood = true, capsule = true,
  maxHp = true, hp = true, status = true, sleep = true, sleepTurns = true }

function DSTradeAdapter:pack(mon)
  local p = self:save()
  if type(mon) ~= "table" or type(p) ~= "table" then return nil end
  local rec = {}
  for key, value in pairs(mon) do
    if not LEFT_BEHIND[key] then rec[key] = Project.copy(value) end
  end
  rec.mail = DSLetter.held(self.gen, cartOf(self), mon)
  if self.gen == 5 and rec.origin == nil then rec.origin = edition(self) end
  if rec.otId == nil then
    local id, name, gender = owner(self, p)
    rec.otId, rec.otGender, rec.otSecret = id, gender, p.secretId
    if self.gen == 4 then rec.ot = name else rec.otName = name end
  end
  if self.gen == 4 and rec.experience == nil then
    local cart = cartOf(self)
    local Rules = require("src.core.game4.battle.Rules")
    rec.experience = Rules.mon(cart, rec.species, rec.level, {}, {}).growth.u32(rec.level * 4)
  end
  return rec
end

function DSTradeAdapter:lockOf(_, mon, pending)
  if type(mon) == "table" and (mon.rental == true or mon.projected == true) then return "rental" end
  local id = pending and next(pending) ~= nil and DSTradeAdapter.identity(self.gen, self:pack(mon)) or nil
  if id and pending[id] then return "pending" end
  return nil
end

function DSTradeAdapter.identity(gen, rec)
  if tonumber(rec.pid) then
    return ("%s:%s:%s"):format(tostring(rec.pid), tostring(rec.otId), tostring(rec.otSecret or 0))
  end
  local ivs = tostring(rec.iv)
  if type(rec.ivs) == "table" then
    local parts = {}
    for i, value in ipairs(rec.ivs) do parts[i] = tostring(value) end
    ivs = table.concat(parts, ",")
  end
  return ("%d:%s:%s:%s:%s:%s"):format(gen, tostring(rec.ot or rec.otName), tostring(rec.otId), ivs,
    tostring(rec.nature), tostring(rec.gender))
end

local CHECK = {}

CHECK[4] = function(self, mon)
  local ok, why = require("src.core.game4.SaveCheck").record(cartOf(self), mon)
  return ok, why
end

CHECK[5] = function(self, mon)
  return cartOf(self):valid(mon) == true and require("src.core.game5.Profile").member(mon, self.game.battle) == true
end

function DSTradeAdapter:native(final)
  if type(final) ~= "table" or not cartOf(self) then return nil, "bad_record" end
  local mon = Project.copy(final)
  if mon.mail ~= nil then
    mon.mail = DSLetter.clean(self.gen, mon.mail, mon.item)
    if not mon.mail then return nil, "not_valid_here", { field = "mail" } end
  end
  local ok, good, why = pcall(CHECK[self.gen], self, mon)
  if not ok or not good then return nil, "not_valid_here", { error = tostring(ok and why or good) } end
  if self.gen == 5 and mon.origin == edition(self) then mon.origin = nil end
  if self.gen == 4 and mon.metLocation == METLOC_LINK_TRADE and mon.metDate == nil then
    mon.metDate = os.date("%Y-%m-%d")
  end
  return mon
end

-- Whether what comes can be put in the place of what goes.
function DSTradeAdapter:validate(final, ref)
  local mon, code, detail = self:native(final)
  if not mon then return false, code, detail end
  if ref and ref.where == "box" and DSLetter.is(self.gen, mon.item) and not DSLetter.fits(self.gen, cartOf(self), self:save()) then
    return false, "mailbox_full"
  end
  return true
end

local PUT = {}

PUT[4] = function(self, p, ref, index, mon, sent)
  local cart = cartOf(self)
  local Roster = require("src.core.game4.battle.Roster")
  local Evolution = require("src.core.game4.Evolution")
  mon.pcSlot = ref.where == "box" and sent.pcSlot or nil
  self:listFor(ref)[index] = mon
  Roster.recount(cart, mon)
  Evolution.register(p, mon.species, mon)
  local evolved = Evolution.traded(cart, p, mon)
  if ref.where == "party" and self.game.follower and index == 1 then self.game.follower = nil end
  Roster.sync(p)
  return evolved
end

PUT[5] = function(self, p, ref, index, mon, sent)
  self:listFor(ref)[index] = mon
  if type(self.peerName) == "string" and #self.peerName > 0 and #self.peerName <= 64 then
    require("src.core.game5.script.Records").traded(p, self.peerName, sent.id, mon.id)
  end
  require("src.core.game5.Party").register(p, mon)
  local done = require("src.core.game5.Progression").evolve(cartOf(self), p, mon, { trade = true, partner = sent.id })
  return done and mon.id or nil
end

function DSTradeAdapter:put(ref, mon)
  local list, index = self:listFor(ref), tonumber(ref.index)
  local sent = list and index and list[index]
  if not sent then return nil, "missing" end
  local evolved = PUT[self.gen](self, self:save(), ref, index, mon, sent)
  if ref.where == "box" and DSLetter.is(self.gen, mon.item) then DSLetter.file(self.gen, cartOf(self), self:save(), mon) end
  return true, evolved
end

function DSTradeAdapter:write()
  if type(self.writer) == "function" then return self.writer(self) == true end
  local game = self.game
  local host = game and game.unionRoom
  local function save()
    if self.gen == 4 then return game:write() end
    return require("src.core.game5.Lifecycle").write(game)
  end
  local ok, wrote
  if host and host.atOrigin then ok, wrote = pcall(host.atOrigin, host, save) else ok, wrote = pcall(save) end
  return ok and wrote == true
end

function DSTradeAdapter.fingerprint(data)
  local parts = {}
  for id = 1, data.moveMax do
    local m = data.moves[id]
    if m then parts[#parts + 1] = table.concat({ id, m.type, m.power, m.accuracy, m.pp, m.effect }, ":") end
  end
  for n = 1, data.dexMax do
    local sp = data.species[n]
    if sp then
      local b = sp.base
      parts[#parts + 1] = table.concat({ n, table.concat(sp.types, "/"), b.hp, b.atk, b.def, b.spe, b.spa, b.spd }, ":")
    end
  end
  return ("%08x"):format(Fingerprint.fnv1a32(table.concat(parts, "|"), 0x811C9DC5) % 4294967296)
end

return DSTradeAdapter
