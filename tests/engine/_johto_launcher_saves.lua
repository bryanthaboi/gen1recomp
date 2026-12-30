-- Launcher routing without cartridge data. The real codecs and cartridge
-- checks are exercised separately in tests/gen4/cartridge_save_test.lua.
local Save = require("src.core.SaveData")
local Serializer = require("src.core.SaveSerializer")
local DS = require("src.save_convert.ds.DSSave")
local View = require("src.import.LauncherView")
local Kit = require("src.ui.kit.Kit")

local function drop(imp, name, bytes)
  imp:filedropped({
    getFilename = function() return name end,
    open = function() return true end,
    getSize = function() return #bytes end,
    read = function() return bytes end,
    close = function() end,
  })
end

local function activate(imp, key)
  Kit.setFocus(key)
  Kit.activateFocused()
  View.draw(imp)
  View.update(imp, 0)
end

return function(T, imp, version)
  local other = version == "heartgold" and "soulsilver" or "heartgold"
  local id, otherId = assert(Save.activeSlot(version)), Save.activeSlot(other)
  local slot = "slot-" .. version .. "-" .. id
  local prefix = ("exports/%s/gen1recomp-%s-"):format(version, version)
  local original = assert(Save.readSlotSource(version, id))
  local count = #Save.listSlots(version)
  activate(imp, slot .. "-export")
  View.draw(imp)
  local actions = {}
  for i = 1, Kit._navPrevN do actions[Kit._nav[i].id] = true end
  T.check(actions["export-save-lua"] and actions["export-save-sav"], "original and cartridge export choices")
  activate(imp, "export-save-lua")
  local backup = love.filesystem.read(prefix .. id .. ".lua")
  T.eq(backup, original, "launcher export preserves the original slot")

  drop(imp, "other.lua", Serializer.encode({version = other, engine = "game4", party = {}}))
  T.check(not imp.saveNotice[version].ok, "a launcher save from the other edition is refused")
  DS.setCart({version = version})
  drop(imp, "short.SAV", "short")
  DS.setCart(nil)
  local notice = imp.saveNotice[version]
  T.check(not notice.ok and notice.text:find("512 KB", 1, true), "a truncated drop reaches DS save validation")
  T.eq(#Save.listSlots(version), count, "refused saves create no slots")
  T.eq(Save.activeSlot(version), id, "refused saves leave the active slot alone")

  drop(imp, "backup.lua", assert(backup))
  local restored = Save.activeSlot(version)
  T.check(imp.saveNotice[version].ok and restored ~= id and imp.activeSlot[version] == restored,
    "dropping a launcher export restores it into its own slot")

  -- Keep the actual format picker, SaveConvert dispatch and slot I/O.
  local encode, decode = DS.export, DS.import
  local image = ("x"):rep(524288)
  DS.export = function(p, target)
    T.check(target == version and p.version == version, "export uses this edition's save")
    return image
  end
  DS.import = function(bytes, target)
    T.check(target == version and bytes == image, "drop forwards the entire image to this edition")
    return {engine = "game4", name = "LYRA", party = {}}
  end
  View.draw(imp)
  activate(imp, "slot-" .. version .. "-" .. restored .. "-export")
  View.draw(imp)
  activate(imp, "export-save-sav")
  local exported = love.filesystem.read(prefix .. restored .. ".sav")
  T.check(exported == image, "cartridge export uses the selected game and slot")
  drop(imp, "adventure.sav", assert(exported))
  DS.export, DS.import = encode, decode
  local imported = Save.activeSlot(version)
  T.check(imp.saveNotice[version].ok and imported ~= restored and imp.activeSlot[version] == imported,
    "the launcher selects a new slot after importing a cartridge save")
  T.eq(#Save.listSlots(version), count + 2, "each successful import adds one save slot")
  T.eq(Save.load(version).version, version, "imported slot belongs to the selected game")
  T.eq(Save.activeSlot(other), otherId, "the other edition's selection stays put")
  T.eq(Save.readSlotSource(version, id), original, "import does not overwrite the source slot")
end
