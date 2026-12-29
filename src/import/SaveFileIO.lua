-- SaveFileIO -- the launcher's glue between a raw Gen1 .sav battery image and
-- this project's save slots.  Keeps RomImporter lean: the SAVE FILES card just
-- calls importToSlot / exportActiveSlot and renders the {ok, result} outcome.
--
-- Import reads bytes (an absolute picker path, a dropped LOVE file, or raw
-- bytes), runs them through SaveConvert.importSav (32768-byte + checksum
-- validated), then registers a fresh slot, writes it, and makes it active.
-- Export loads the active slot, encodes it back to a 32768-byte SRAM image, and
-- drops it in exports/<version>/ under the same root SaveData's persistFs
-- writes slots to -- the portable game folder when portable.txt marks the
-- install, otherwise the LOVE save directory (#752) -- returning the absolute
-- path so the launcher can offer an "open folder" affordance.
--
-- Every failure returns false + a friendly one-line message (never raises), so
-- the card can surface it as a red notice line rather than crashing.

local SaveConvert = require("src.save_convert.SaveConvert")
local SaveData = require("src.core.SaveData")
local GameVersion = require("src.core.GameVersion")
local SaveSerializer = require("src.core.SaveSerializer")
local SrmDecompress = require("src.import.SrmDecompress")

local SaveFileIO = {}

local function valid_slot_id(id)
  id = tostring(id)
  return id:match("^slot%d+$") ~= nil or id == "save"
end

local function cartPath(version, slotId)
  if not valid_slot_id(slotId) then return nil end
  return ("saves/%s/%s.cart"):format(version, tostring(slotId))
end

local function cartFs()
  local portable = SaveData.portableFs and SaveData.portableFs()
  return portable or (love and love.filesystem)
end

local function readCart(version, slotId)
  local fs = cartFs()
  if not (fs and fs.read) then return nil end
  local rel = cartPath(version, slotId)
  if not rel then return nil end
  local ok, bytes = pcall(fs.read, rel)
  if ok and type(bytes) == "string" then return bytes end
  return nil
end

local function removeCart(version, slotId)
  local fs = cartFs()
  local rel = cartPath(version, slotId)
  if not (fs and fs.remove and rel) then return false end
  if fs.getInfo and not fs.getInfo(rel) then return false end
  return pcall(fs.remove, rel) == true
end

function SaveFileIO.dropStaleCart(version, slotId, save)
  if not (GameVersion.VERSIONS[version] and GameVersion.generation(version) == 3) or type(save) ~= "table" then
    return false
  end
  local bytes = readCart(version, slotId)
  if not bytes then return false end
  local Gen3Save = require("src.save_convert.Gen3Save").forVersion(version)
  if Gen3Save.templateBelongs(Gen3Save.ownerOf(bytes), save) then return false end
  return removeCart(version, slotId)
end

function SaveFileIO.migrateLegacyCart(version, slotId, save)
  if type(save) ~= "table" then return nil end
  local bytes = readCart(version, slotId)
  if not bytes then return nil end
  local generation = GameVersion.VERSIONS[version] and GameVersion.generation(version)
  local gen3 = generation == 3
  if not (gen3 or generation == 2) then return nil end
  local folded = false
  if gen3 then
    local Gen3Save = require("src.save_convert.Gen3Save").forVersion(version)
    if not Gen3Save.slotTemplate(save) then
      local cart = Gen3Save.decode(bytes)
      if cart and Gen3Save.templateBelongs(cart, save) then
        Gen3Save.stampImport(save, bytes, cart, version)
        folded = true
      end
    end
  elseif type(save.rawImport) ~= "string" then
    save.rawImport = bytes
    folded = true
  end
  if folded then
    local ok = SaveData.writeSlot(version, slotId, save)
    if not ok then return nil end
  end
  removeCart(version, slotId)
  return folded and "folded" or "dropped"
end

local SAVE_SIZE = SaveConvert.SAVE_SIZE

-- Resolve raw save bytes from whatever the launcher hands us:
--   * a LOVE DroppedFile (a table/userdata with :open/:read/:getSize), read the
--     way RomImporter reads a dropped ROM;
--   * a raw 32768-byte string (the tests and the in-memory path) used as-is;
--   * any other string treated as an absolute picker path opened natively.
-- A picker path is never 32768 bytes long, so the length test disambiguates it
-- from a raw image cleanly.  RetroArch RZIP-compressed images are unwrapped
-- here; size policy stays in importToSlot.  Returns bytes, or nil + an error.
local function readSource(source)
  local function handleBytes(data)
    if type(data) ~= "string" then return nil, "the save file was empty" end
    if SrmDecompress.isCompressed(data) then
      local d, derr = SrmDecompress.decompress(data)
      if not d then return nil, "could not decompress the save file: " .. tostring(derr) end
      return d
    end
    return data
  end
  local t = type(source)
  if t == "table" or t == "userdata" then
    if type(source.read) ~= "function" then
      return nil, "that file could not be read"
    end
    local ok, openErr = source:open("r")
    if not ok then return nil, "could not open the dropped file: " .. tostring(openErr) end
    local data, readErr = source:read(source:getSize())
    source:close()
    if not data then return nil, "could not read the dropped file: " .. tostring(readErr) end
    return handleBytes(data)
  end
  if t ~= "string" then
    return nil, "no save file was provided"
  end
  if #source == SAVE_SIZE and not SrmDecompress.isCompressed(source) then
    return source
  end
  local f, openErr = SaveData.openNative(source, "rb")
  if f then
    local data = f:read("*a")
    f:close()
    return handleBytes(data)
  end
  -- Android SAF drops (picked_save.sav) and USB copies land in the LOVE save
  -- directory; io.open cannot see them, so fall back to love.filesystem.
  if love and love.filesystem and love.filesystem.read then
    local data = love.filesystem.read(source)
    if type(data) == "string" then return handleBytes(data) end
  end
  return nil, "could not read the save file: " .. tostring(openErr)
end

local LUA_SLOT_LIMITS = {
  maxBytes = 16 * 1024 * 1024,
  maxNodes = 262144,
  maxTableEntries = 8192,
  rootName = "save",
}

local function isLuaSlotExport(bytes)
  return bytes:find("^%s*return[%s{]") ~= nil
end

local function gameName(version)
  local info = GameVersion.VERSIONS[version]
  return info and (info.displayName or info.label) or tostring(version)
end

SaveFileIO.DAMAGED_CART_NOTE = "The cartridge image stored in this save no longer "
  .. "verifies, so it was left out. The playthrough imported; anything the port does "
  .. "not track starts over as in a new game when you export a cartridge (.sav) save."

local function cartImageDamaged(save, version)
  local generation = GameVersion.generation(version)
  if generation == 3 then
    local md = save.modData
    if type(md) ~= "table" or md.cartImage == nil or md.cartImage == false then return false end
    local codec = require("src.save_convert.Gen3Save").forVersion(version)
    return not codec.templateIntact(md.cartImage)
  end
  if type(save.rawImport) ~= "string" then return false end
  local DSSave = require("src.save_convert.ds.DSSave")
  if DSSave.supported(version) then return not DSSave.intact(save, version) end
  if generation == 2 then
    return not require("src.save_convert.Gen2Save").templateIntact(save.rawImport, version)
  end
  return not require("src.save_convert.GenSave").templateIntact(save.rawImport)
end

function SaveFileIO.dropDamagedCartImage(save, version)
  if type(save) ~= "table" then return false end
  local ok, damaged = pcall(cartImageDamaged, save, version)
  if ok and not damaged then return false end
  if GameVersion.generation(version) == 3 then
    if type(save.modData) == "table" then save.modData.cartImage = nil end
  else
    save.rawImport = nil
  end
  return true
end

local function importLuaSlot(bytes, version)
  local save, parseErr = SaveSerializer.decode(bytes, LUA_SLOT_LIMITS)
  if type(save) ~= "table" then
    return false, "That .lua file is not a readable save (" .. tostring(parseErr) .. ")."
  end
  local saveVersion = save.version == nil and "red" or save.version
  if type(saveVersion) ~= "string" or not GameVersion.VERSIONS[saveVersion] then
    return false, "That save is for a game this launcher does not know."
  end
  local generation = save.generation or save.engine == "game4" and 4 or save.engine == "game5" and 5 or 1
  local engineOk = save.engine == nil or save.engine == GameVersion.engine(version)
  if saveVersion ~= version or generation ~= GameVersion.generation(version)
      or not engineOk then
    return false, ("That save is for %s, not %s."):format(gameName(saveVersion), gameName(version))
  end
  if type(save.party) ~= "table" then
    return false, "That .lua file is not a save exported from this launcher."
  end
  local dropped = SaveFileIO.dropDamagedCartImage(save, version)
  local slotId = SaveData.createSlot(version)
  if not slotId then return false, "this game has no save slots to import into" end
  SaveData.claimImportPlaythroughId(version, slotId, save)
  local ok, writeErr = SaveData.writeSlot(version, slotId, save)
  if not ok then
    SaveData.deleteSlot(version, slotId)
    return false, "could not write the imported save: " .. tostring(writeErr)
  end
  if not SaveData.readSlotSource(version, slotId) then
    SaveData.deleteSlot(version, slotId)
    return false, "the imported save did not read back; nothing was imported"
  end
  SaveData.setActiveSlot(version, slotId)
  return true, slotId, dropped and { note = SaveFileIO.DAMAGED_CART_NOTE } or nil
end

local function importCart(bytes, version)
  local save, convertErr, note = SaveConvert.importSav(bytes, version, version)
  if not save then return false, convertErr end
  save.version = version
  save.meta = SaveData.buildMeta(nil, save.meta)
  local slotId = SaveData.createSlot(version)
  if not slotId then return false, "this game has no save slots to import into" end
  SaveData.claimImportPlaythroughId(version, slotId, save)
  local ok, writeErr = SaveData.writeSlot(version, slotId, save)
  if not ok then
    SaveData.deleteSlot(version, slotId)
    return false, "could not write the imported save: " .. tostring(writeErr)
  end
  SaveData.setActiveSlot(version, slotId)
  return true, slotId, note and { note = note } or nil
end

-- importToSlot(source, version, force) -> ok, slotIdOrErr | (false, nil, info)
-- source: an absolute path, a LOVE DroppedFile, or raw bytes.  On success
-- registers a new slot for the version, writes the imported save into it, makes
-- it the active slot, and returns true + the new slot id.  On any failure
-- returns false + a friendly message.  force only matters for a file LARGER
-- than 32768 bytes whose first 32768 bytes carry a valid main-data checksum
-- (i.e. a cartridge save padded with an emulator RTC footer): without force
-- this returns false, nil, { needsConfirm = true, size = #bytes } so the
-- launcher can ask the player before truncating; with force the extra bytes
-- are dropped and the 32768-byte save imports.
SaveFileIO._readSource = readSource

function SaveFileIO.importToSlot(source, version, force)
  version = version or GameVersion.get()
  local bytes, readErr = readSource(source)
  if not bytes then return false, readErr end
  -- The GAME decides before the BYTES do.  Everything below this line used to
  -- judge a save by Gen 1's rules whatever game it was for, and a Gen 2 cart
  -- is MBC3+TIMER: a real Gold/Silver/Crystal .sav carries an RTC footer, so
  -- it is 32786 bytes, misses the size test, and was then measured against
  -- pokered's checksum -- which is why a perfectly good Crystal save reported
  -- as corrupt (#1832).  mainChecksumValid now takes the game and asks that
  -- generation's rule.
  if isLuaSlotExport(bytes) then return importLuaSlot(bytes, version) end
  local supported, unsupportedWhy = SaveConvert.importSupported(version)
  if not supported then return false, unsupportedWhy end
  if GameVersion.VERSIONS[version] and GameVersion.generation(version) >= 3 then
    return importCart(bytes, version)
  end
  if #bytes ~= SAVE_SIZE then
    local check, checkWhy = SaveConvert.mainChecksumValid(bytes, version)
    if check == nil then
      return false, checkWhy or ("A save file must be %d bytes (32 KB); this one is %d.")
        :format(SAVE_SIZE, #bytes)
    end
    if check == false then
      return false, "save data checksum invalid (main data checksum mismatch)"
    end
    -- The confirm exists because a Gen 1 save bigger than 32768 is a surprise
    -- worth asking about.  On a Gen 2 cart it is the normal shape -- every
    -- real one has the footer -- so asking would be a prompt with one sensible
    -- answer, on every import, forever.
    if #bytes > SAVE_SIZE and not force
       and not SaveConvert.isGen2Cart(version) then
      return false, nil, { needsConfirm = true, size = #bytes }
    end
    if not SaveConvert.isGen2Cart(version) then
      bytes = #bytes > SAVE_SIZE and bytes:sub(1, SAVE_SIZE)
        or (bytes .. string.rep("\0", SAVE_SIZE - #bytes))
    end
  end
  -- 3rd arg: the crosswalk has to come from THIS game's ROM cache.  The
  -- launcher imports before the cache is mounted on the un-prefixed paths, so
  -- SaveConvert cannot find the generated tables by itself here (#420).
  local save, convertErr, note = SaveConvert.importSav(bytes, version, version)
  if not save then return false, convertErr end
  -- Tag the game version and normalize the meta stamp: SaveConvert leaves
  -- meta.format = "gen1_import", but SaveData.load's migration pass compares
  -- the format numerically, so re-stamp it to the current format (the imported
  -- table is already current-shaped, so no migration is skipped by doing so).
  save.version = version
  save.meta = SaveData.buildMeta(nil, save.meta)
  local slotId = SaveData.createSlot(version)
  if not slotId then return false, "this game has no save slots to import into" end
  SaveData.claimImportPlaythroughId(version, slotId, save)
  local ok, writeErr = SaveData.writeSlot(version, slotId, save)
  if not ok then
    SaveData.deleteSlot(version, slotId)
    return false, "could not write the imported save: " .. tostring(writeErr)
  end
  SaveData.setActiveSlot(version, slotId)
  return true, slotId, note and { note = note } or nil
end

-- exportActiveSlot(version) -> ok, pathOrErr
-- Loads the version's active slot save (SaveData.load semantics), encodes it
-- back to a 32768-byte SRAM image, and writes it to
-- exports/<version>/gen1recomp-<version>-<slotId>.sav under the portable game
-- folder when portable mode is on, otherwise the save directory (created if
-- absent).  Returns true + the absolute path on success, false + a friendly
-- message otherwise.
function SaveFileIO.exportActiveSlot(version)
  version = version or GameVersion.get()
  local save = SaveData.load(version)
  if not save then return false, "this game has no save to export yet" end
  local activeSlot = SaveData.activeSlot(version)
  local slotId = activeSlot or "save"
  if not valid_slot_id(slotId) then return false, "invalid save slot id" end
  if activeSlot and type(save.meta) == "table" then
    local minted, id = pcall(SaveData.slotPlaythroughId, version, activeSlot, save)
    if minted and type(id) == "string" then save.meta.playthroughId = id end
  end
  if activeSlot then SaveFileIO.migrateLegacyCart(version, slotId, save) end
  SaveFileIO.dropStaleCart(version, slotId, save)
  local bytes, exportErr = SaveConvert.exportSav(save, version)
  if not bytes then return false, exportErr end
  local exportNote = type(exportErr) == "string" and exportErr ~= "" and exportErr or nil
  -- Portable mode is the same seam SaveData's own persistFs uses: when
  -- portable.txt marks the install every persistent write leaves the OS save
  -- directory for the game folder, and an export is no exception.  Writing
  -- through love.filesystem here dropped the .sav in AppData while the slots
  -- it came from lived on the stick, and the desktop "Open folder" affordance
  -- (RomImporter:exportSave) followed the returned path straight there (#752).
  local portableFs = SaveData.portableFs()
  local fs = portableFs or (love and love.filesystem)
  if not (fs and fs.write) then return false, "no filesystem available to export to" end
  if fs.createDirectory then
    fs.createDirectory("exports")
    fs.createDirectory("exports/" .. version)
  end
  -- Per-game folder so MTP browsing matches inbox layout (red/blue/yellow/gold).
  local rel = ("exports/%s/gen1recomp-%s-%s.sav"):format(version, version, slotId)
  local ok, writeErr = fs.write(rel, bytes)
  if not ok then return false, "could not write the export: " .. tostring(writeErr) end
  -- Absolute path for the notice line, resolved against whichever root took
  -- the write.  Portable paths use the OS separator (slotDiskPath does the
  -- same); LOVE save-directory paths stay "/"-joined as before.
  local portableBase = SaveData.portableBaseDir()
  if portableBase then
    local sep = package.config:sub(1, 1)
    return true, portableBase .. sep .. rel:gsub("/", sep), exportNote
  end
  local base = fs.getSaveDirectory and fs.getSaveDirectory() or ""
  if base ~= "" then return true, base .. "/" .. rel, exportNote end
  return true, rel, exportNote
end

-- Copy the original serialized source rather than decoding and re-encoding it.
-- readSlotSource also recovers a valid backup when the primary file is damaged.
function SaveFileIO.exportLuaSlot(version, slotId, cartId)
  if not GameVersion.info(version) then return false, "unknown game" end
  slotId = slotId or SaveData.activeSlot(version)
  local bytes
  if cartId then bytes = SaveData.readCartSlotSource(cartId, slotId)
  else bytes = SaveData.readSlotSource(version, slotId) end
  if not bytes then return false, "this slot has no save to export yet" end
  local fs = SaveData.portableFs() or (love and love.filesystem)
  if not (fs and fs.write) then return false, "no filesystem available to export to" end
  if fs.createDirectory then
    fs.createDirectory("exports")
    fs.createDirectory("exports/" .. version)
  end
  local name = (cartId and (cartId .. "-") or "") .. tostring(slotId)
  name = name:gsub("[^%w_-]", "_")
  local rel = ("exports/%s/gen1recomp-%s-%s.lua"):format(version, version, name)
  local ok, err = fs.write(rel, bytes)
  if not ok then return false, "could not write the export: " .. tostring(err) end
  local base = SaveData.portableBaseDir()
  if base then
    local sep = package.config:sub(1, 1)
    return true, base .. sep .. rel:gsub("/", sep)
  end
  base = fs.getSaveDirectory and fs.getSaveDirectory() or ""
  return true, base ~= "" and base .. "/" .. rel or rel
end

return SaveFileIO
