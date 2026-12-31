local GameVersion = require("src.core.GameVersion")
local ImagePack = require("src.save_convert.gen3_port.imagepack")
local DSSave = {}

local CODECS = {
  heartgold = {
    image = "src.save_convert.ds.HeartGoldImage",
    save = "src.save_convert.ds.HeartGoldSave",
    prepare = function(cart, p) require("src.core.game4.SaveCheck").prepare(cart, p) end,
    check = function(cart, p) return require("src.core.game4.SaveCheck").check(cart, p) end,
    left = function(p)
      local out = {}
      if p.mysteryGift and next(p.mysteryGift.gifts or {}) then out[#out + 1] = DSSave.WAITING end
      if p.frontier and next(p.frontier.species or {}) then out[#out + 1] = DSSave.HALL end
      if p.recorder and p.recorder.video then out[#out + 1] = DSSave.VIDEO end
      return out
    end,
    settle = function(cart, p)
      local world = require("src.core.game4.World").new(cart)
      if require("src.core.game4.Profile").refusal(world, p) ~= "place" then return end
      local Spawns = require("src.core.game4.field.Spawns")
      local land = (Spawns[p.spawn] or Spawns[1]).land
      p.map, p.x, p.z, p.dir, p.travel, p.y = land.map, land.x, land.z, "down", nil, nil
      return true
    end,
  },
}
CODECS.soulsilver = CODECS.heartgold

local function recover(cart, p)
  local ReturnPoints = require("src.core.game5.field.ReturnPoints")
  local games = require("src.save_convert.ds.BlackSave").games(cart)
  local land = p.stage > 0 and ReturnPoints.blackout(games.field, p) or { map = "bedroom", x = 5, y = 6, dir = "down" }
  local safe, services = {}, {}
  for key, value in pairs(p) do safe[key] = value end
  for key, value in pairs(p.services) do services[key] = value end
  services.surf, services.dive, services.escape = nil, nil, nil
  safe.map, safe.x, safe.y, safe.dir, safe.services = land.map, land.x, land.y, land.dir, services
  safe.rail, safe.upper, safe.liftHeight, safe.cycling = nil, nil, nil, nil
  return safe, games
end

CODECS.black = {
  image = "src.save_convert.ds.BlackImage",
  save = "src.save_convert.ds.BlackSave",
  prepare = function(cart, p)
    local games = require("src.save_convert.ds.BlackSave").games(cart)
    require("src.core.game5.Identity").restore(games.data, p)
  end,
  upgrade = function(cart, p)
    local games = require("src.save_convert.ds.BlackSave").games(cart)
    local ready, why = require("src.core.game5.Profile").restore(p, games.field, games.battle)
    assert(ready, why)
    return ready
  end,
  check = function(cart, p)
    local safe, games = recover(cart, p)
    local ok, why = require("src.core.game5.Profile").valid(safe, games.field, games.battle)
    return ok, why or "the adventure does not add up"
  end,
  left = function(p)
    local out, services = {}, p.services or {}
    local activities = services.activities or {}
    if activities.run or activities.wifi and activities.wifi.run then out[#out + 1] = DSSave.RUN end
    if p.orphaned and next(p.orphaned.mons or {}) then out[#out + 1] = DSSave.MODDED end
    return out
  end,
  settle = function(cart, p)
    local safe, games = recover(cart, p)
    if require("src.core.game5.Profile").valid(p, games.field, games.battle) then return end
    for key in pairs(p) do if safe[key] == nil then p[key] = nil end end
    for key, value in pairs(safe) do p[key] = value end
    return true
  end,
}

CODECS.white = CODECS.black

local MESSAGES = {
  unknown = "That is not a %s cartridge save.",
  size = "That is not a %s cartridge save. The original's save file is 512 KB.",
  damaged = "Both copies in that %s cartridge save are damaged.",
  place = "%s can't be continued from this spot in the original game. Walk outside, or leave the puzzle or the "
    .. "Safari Zone, save again and then export.",
  unova = "%s can't be continued from this spot in the original game. Walk outside or into a Pokémon Center, save again "
    .. "and then export.",
  missing = "Import the %s ROM before converting its cartridge saves.",
}
DSSave.OLDER = "The newest copy in that file was damaged, so the one saved before it was used."
DSSave.MOVED = "That place isn't open yet, so the adventure continues outside the last Pokémon Center."
DSSave.WAITING = "Presents still waiting with the deliveryman are not in the exported file. Pick them up first."
DSSave.HALL = "The Battle Hall's records for each species are not in the exported file."
DSSave.RUN = "The Battle Subway run in progress is not in the exported file."
DSSave.MODDED = "The Pokémon of a mod that is off are not in the exported file."
DSSave.VIDEO = "The saved Battle Video is not in the exported file."

function DSSave.supported(version) return CODECS[version] ~= nil end

function DSSave.recognized(bytes, version)
  local codec = CODECS[version]
  if not codec then return false end
  local Image = require(codec.image)
  if not Image.recognized(bytes) then return false end
  local image = Image.open(bytes)
  return image ~= nil and image:version() == version
end

local function message(key, version) return MESSAGES[key]:format(GameVersion.info(version).label) end

local function explain(why, version)
  if why.section == "file" then return message(why.field, version) end
  if why.section == "FIELD" and why.field == "place" then return message(GameVersion.generation(version) == 5 and "unova" or "place", version) end
  return ("This save can't be converted: %s %s%s."):format(tostring(why.section), tostring(why.field),
    why.detail ~= nil and " (" .. tostring(why.detail) .. ")" or "")
end

local override
function DSSave.setCart(cart)
  local was = override
  override = cart
  return was
end

local function open(version)
  if override and override.version == version then return override end
  local CacheFs, prefix = require("src.import.CacheFs"), GameVersion.cachePrefix(version)
  local ok, cart = pcall(function()
    local found = require("src.online.xgen.DSData").cart(GameVersion.generation(version),
      function(file) return CacheFs.readAt(prefix .. file) end, version)
    found:member("a/0/0/2", 1)
    return found
  end)
  return ok and cart or nil
end

DSSave.open = open

function DSSave.ready(cart, p, version)
  local codec = CODECS[version]
  local ok, result = pcall(codec.upgrade or codec.prepare, cart, p)
  if not ok then return nil, tostring(result) end
  return codec.upgrade and result or p
end

function DSSave.check(cart, p, version) return CODECS[version].check(cart, p) end

function DSSave.import(bytes, version)
  local codec = CODECS[version]
  local image, damage = require(codec.image).open(bytes)
  if not image then return nil, message(damage, version) end
  if image:version() ~= version then return nil, message("unknown", version) end
  local cart = open(version)
  if not cart then return nil, message("missing", version) end
  local p, why = require(codec.save).read(cart, bytes)
  if not p then return nil, explain(why, version) end
  local ok, bad = pcall(codec.prepare, cart, p)
  if ok then ok, bad = codec.check(cart, p) end
  if not ok then return nil, ("This save can't be converted: %s."):format(tostring(bad)) end
  local notes = {}
  if image.damaged then notes[#notes + 1] = DSSave.OLDER end
  if codec.settle(cart, p) then notes[#notes + 1] = DSSave.MOVED end
  p.rawImport = ImagePack.pack(bytes:sub(1, require(codec.image).size))
  return p, nil, notes[1] and table.concat(notes, " ") or nil
end

local function original(codec, p)
  local bytes = type(p.rawImport) == "string" and ImagePack.unpack(p.rawImport) or nil
  local image = bytes and require(codec.image).open(bytes)
  return image and require(codec.save).belongs(image, p) and bytes or nil
end

function DSSave.intact(p, version)
  local bytes = ImagePack.unpack(p.rawImport)
  return DSSave.recognized(bytes, version)
end

function DSSave.export(p, version)
  if p.version and p.version ~= version then return nil, message("unknown", version) end
  local codec, cart = CODECS[version], open(version)
  if not cart then return nil, message("missing", version) end
  local ready, bad = DSSave.ready(cart, p, version)
  if not ready then return nil, "encode failed: " .. tostring(bad) end
  p = ready
  local template = original(codec, p)
  local save = require(codec.save)
  local bytes, why = save.write(cart, p, template)
  if not bytes then return nil, explain(why, version) end
  local back
  back, why = save.read(cart, bytes)
  if not back then return nil, explain(why, version) end
  local notes = codec.left(p)
  return bytes, notes[1] and table.concat(notes, " ") or nil
end

return DSSave
