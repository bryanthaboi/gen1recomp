package.path = "./?.lua;./?/init.lua;" .. package.path
love = love or require("tests.love_stub")
local T = require("tests.harness")
local Store = require("src.box.Store")
local Service = require("src.box.Service")
local Catalog = require("src.box.Catalog")
local Records = require("src.box.Records")
local GCI = require("src.box.GCI")
local Serializer = require("src.core.SaveSerializer")
local CacheFs = require("src.import.CacheFs")
local GameVersion = require("src.core.GameVersion")
local Gen3 = require("src.save_convert.Gen3Save")

local VERSIONS = { "ruby", "sapphire", "emerald", "firered", "leafgreen" }
local CODE = { sapphire = 1, ruby = 2, emerald = 3, firered = 4, leafgreen = 5 }

local root = "data/generated/gba/pokemon/"
local names = { [172] = "PICHU" }
local national = { toSpecies = { [172] = 172 }, toNational = { [172] = 172 } }
local meta = { [172] = { eggCycles = 10, growthRate = 0, genderRatio = 127 } }
local moves, battle = { [84] = "THUNDERSHOCK" }, { [84] = { pp = 30 } }
local oldRead, tables = CacheFs.readAt, {}
for _, version in ipairs(VERSIONS) do
  for path, value in pairs({ ["names.lua"] = names, ["national.lua"] = national, ["meta.lua"] = meta,
      ["move_names.lua"] = moves, ["battle_moves.lua"] = { moves = battle } }) do
    tables[GameVersion.cachePrefix(version) .. root .. path] = Serializer.encode(value)
  end
end
CacheFs.readAt = function(path) return tables[path] end
Catalog.reset()

local function memfs(files)
  return { read = function(p) return files[p] end,
    getInfo = function(p) return files[p] and { type = "file" } end,
    createDirectory = function() return true end,
    remove = function(p) files[p] = nil return true end,
    write = function(p, body) files[p] = body return true end }
end

local function newSave(version, mons)
  return { version = version, generation = 3, trainerId = 42, secretId = 97, name = "Owner",
    meta = { playthroughId = "pt-" .. version }, party = {},
    storage = { currentBox = 1, boxes = { { name = "BOX 1", mons = mons or {} } } } }
end

local function caught(extra)
  local mon = { species = 172, speciesId = 172, speciesNumbering = "internal", level = 12,
    personality = 0x1234ABCD, otId = 42, otSecretId = 97, otName = "Owner", nickname = "",
    exp = 1728, friendship = 70, moves = { 84 }, pp = { 30 },
    ivs = { hp = 1, atk = 2, def = 3, spe = 4, spa = 5, spd = 6 },
    evs = { hp = 0, atk = 0, def = 0, spe = 0, spa = 0, spd = 0 },
    metLevel = 9, metLocation = 88, pokeball = 3, otGender = 1, abilityNum = 0 }
  for k, v in pairs(extra or {}) do mon[k] = v end
  return mon
end

local function export(version, mon)
  local codec = Gen3.forVersion(version)
  local c = assert(codec.fromPortMon(mon, { metGame = CODE[version], trainerId = 42, secretId = 97, gender = 0 }, false))
  return assert(codec.decodeBoxMon(assert(codec.encodeBoxMon(c))))
end

local function transfer(from, to, mon)
  local files = { [Store.PATH] = Serializer.encode(Store.new()) }
  local srcA = { version = from, path = "saves/" .. from .. "/slot1.lua", slotId = "slot1" }
  local srcB = { version = to, path = "saves/" .. to .. "/slot1.lua", slotId = "slot1" }
  files[srcA.path], files[srcB.path] = Serializer.encode(newSave(from, { mon })), Serializer.encode(newSave(to))
  local service = assert(Service.open(memfs(files)))
  assert(service:deposit(srcA, { { where = "box", box = 1, index = 1 } }, 1))
  local entry = Store.at(service.state, 1, 1)
  assert(service:withdraw(srcB, { { box = 1, slot = 1 } }, 1))
  return assert(Serializer.decode(files[srcB.path])).storage.boxes[1].mons[1], entry
end

for _, from in ipairs(VERSIONS) do
  for _, to in ipairs(VERSIONS) do
    local tag = from .. " -> " .. to
    local back = export(to, (transfer(from, to, caught({ metGame = CODE[from] }))))
    T.eq(back.checksumOk, true, tag .. " checksum valid")
    T.eq(back.metGame, CODE[from], tag .. " keeps origin game")
    T.eq(back.metLevel, 9, tag .. " keeps met level")
    T.eq(back.metLocation, 88, tag .. " keeps met location")
    T.eq(back.pokeball, 3, tag .. " keeps ball")
    T.eq(back.otGender, 1, tag .. " keeps OT gender")

    local mon, entry = transfer(from, to, caught())
    tag = "no origin " .. tag
    T.eq(entry.mon.metGame, CODE[from], tag .. ": Box entry records the deposit game")
    T.eq(mon.metGame, CODE[from], tag .. ": withdrawn mon keeps the deposit game")
    T.eq(export(to, mon).metGame, CODE[from], tag .. ": cart export keeps the deposit game")
  end
end

T.eq(export("emerald", (transfer("firered", "emerald", caught({ metGame = 0 })))).metGame, 0,
  "origin 0 is kept, not overwritten")

do
  local files, state, mon = {}, Store.new(), caught()
  state.boxes[1].mons[1] = { id = 1, generation = 3, version = "firered", mon = mon,
    display = Catalog.describe("firered", mon), depositorId = 42 + 97 * 65536 }
  state.nextId = 2
  local dst = { version = "ruby", path = "saves/ruby/slot1.lua", slotId = "slot1" }
  files[Store.PATH], files[dst.path] = Serializer.encode(state), Serializer.encode(newSave("ruby"))
  local service = assert(Service.open(memfs(files)))
  assert(service:withdraw(dst, { { box = 1, slot = 1 } }, 1))
  local out = assert(Serializer.decode(files[dst.path])).storage.boxes[1].mons[1]
  T.eq(out.metGame, 4, "old FireRed Box entry withdraws with FireRed origin")
  T.eq(export("ruby", out).metGame, 4, "old FireRed Box entry exports to Ruby with FireRed origin")
  T.eq(service.state.departures[1].entry.mon.metGame, 4, "departure record carries the origin")
end

do
  local files, state, mon = {}, Store.new(), caught()
  state.departures = { [1] = { identity = Records.identity(3, mon), path = "saves/ruby/slot1.lua",
    entry = { id = 1, generation = 3, version = "firered", mon = Store.copy(mon),
      display = Catalog.describe("firered", mon), depositorId = 42 + 97 * 65536 } } }
  state.nextId = 2
  local src = { version = "ruby", path = "saves/ruby/slot1.lua", slotId = "slot1" }
  files[Store.PATH], files[src.path] = Serializer.encode(state), Serializer.encode(newSave("ruby", { mon }))
  local service = assert(Service.open(memfs(files)))
  assert(service:deposit(src, { { where = "box", box = 1, index = 1 } }, 1))
  T.eq(Store.at(service.state, 1, 1).mon.metGame, 4, "returning mon keeps the game the Box first saw it in")
end

do
  local codec = Gen3.forVersion("ruby")
  local function word(n) return string.char(math.floor(n/16777216)%256,math.floor(n/65536)%256,math.floor(n/256)%256,n%256) end
  local function put(s,off,value) return s:sub(1,off)..value..s:sub(off+#value+1) end
  local logical = string.rep("\0",35*0x2000)
  logical = put(logical,8,codec.encodeBoxMon(codec.fromPortMon(caught({ metGame = 2 }),{},false))..string.rep("\0",4))
  local chunks = { string.rep("B",0x2000) }
  for bank = 0,1 do
    for id = 0,22 do
      local block = string.rep("\0",4)..word(id)..word(bank+1)..logical:sub(id*GCI.BODY+1,(id+1)*GCI.BODY).."KEEP"
      chunks[#chunks+1] = put(block,0,word(GCI.checksum(block)))
    end
  end
  for id = 0,11 do
    local block = string.rep("\0",4)..word(id)..word(0)..string.rep(string.char(id+1),GCI.BODY).."TAIL"
    chunks[#chunks+1] = put(block,0,word(GCI.checksum(block)))
  end
  local state = assert(GCI.import(Store.new(),put("GPXE01"..string.rep("\0",58),56,string.char(0,59))..table.concat(chunks)))
  local mon = caught()
  state.boxes[1].mons[1] = { id = 1, generation = 3, version = "firered", mon = mon,
    display = Catalog.describe("firered", mon), depositorId = 0 }
  local out = assert(GCI.decode(assert(GCI.export(state))))
  T.eq(assert(codec.decodeBoxMon(out.logical:sub(9,88))).metGame, 4, "old FireRed Box entry exports to Pokemon Box with FireRed origin")
end

do
  local Catching = require("src.core.game3.battle.catching")
  local Pokemon = require("src.core.game3.pokemon")
  local oldName, oldSec = Pokemon.name, Pokemon.currentMapSec
  Pokemon.name = function() return "PICHU" end
  Pokemon.currentMapSec = function() return 88 end
  for _, version in ipairs({ "sapphire", "emerald", "leafgreen" }) do
    GameVersion.set(version)
    local res = Catching.storeCaught({ party = {}, name = "Owner", trainerId = 42, secretId = 97, gender = 0 },
      { species = 172, mon = caught({ metGame = nil }) }, 4)
    T.eq(res and res.mon and res.mon.metGame, CODE[version], version .. " wild catch carries the running game")
  end
  GameVersion.set("red")
  Pokemon.name, Pokemon.currentMapSec = oldName, oldSec
end

CacheFs.readAt = oldRead
Catalog.reset()
T.finish("Box Gen 3 origin game")
