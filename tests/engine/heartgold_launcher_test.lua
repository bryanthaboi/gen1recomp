-- Exercise the scanner, manifest, import coroutine, cache publication and
-- launcher with a synthetic ROM and cartridge save.
package.path = "./?.lua;./?/init.lua;" .. package.path
love = require("tests.love_stub")
local T = require("tests.harness")
local GameVersion = require("src.core.GameVersion")
local info = GameVersion.info("heartgold")
T.eq(info.romSize, 128 * 1024 * 1024, "untrimmed DS cartridge size")
local fixture = ("x"):rep(12) .. "IPKE" .. ("x"):rep(112)
info.romSize = #fixture -- avoid allocating 128 MiB for a routing test
local metadata = assert(io.open(info.manifest, "rb"))
love.filesystem.write(info.manifest, metadata:read("*a"))
metadata:close()
love.data = {
  hash = function(_, data) return data == fixture and info.sha1 or ("0"):rep(40) end,
  encode = function(_, _, digest) return digest end,
}
love.graphics.getDimensions = function() return 1024, 768 end
love.graphics.getPixelDimensions = love.graphics.getDimensions
love.graphics.setLineJoin = function() end
love.graphics.newShader = function() return {} end

local Importer = require("src.import.RomImporter")
local View = require("src.import.LauncherView")
local Kit = require("src.ui.kit.Kit")
local CacheFs = require("src.import.CacheFs")
local CacheContract = require("src.import.CacheContract")
local launched
local imp = Importer.new(function(id) launched = id end,
  { launcher = true, initialTab = "heartgold", reduceMotion = true })
T.eq(imp.romName.heartgold, "pokemon_heartgold.nds", "default DS filename")
T.eq(View.currentGame(imp).id, "heartgold", "game selector shows HeartGold")
local modTabs = {}
for _, tab in ipairs(View.gameTabs(imp, true)) do modTabs[tab.id] = true end
T.check(modTabs.heartgold, "HeartGold appears in the mod picker")
T.eq(imp.modScope, "heartgold", "HeartGold initially scopes the Mods panel")

local function controls()
  View.draw(imp)
  local found = {}
  for i = 1, Kit._navPrevN or 0 do found[Kit._nav[i].id] = true end
  return found
end

local function drop(bytes)
  imp:filedropped({
    getFilename = function() return "cart.NDS" end,
    open = function() return true end,
    getSize = function() return #bytes end,
    read = function() return bytes end,
    close = function() end,
  })
end
imp:_switchTab("red")
drop(fixture:sub(1, 16))
T.eq(imp.errorVersion, "heartgold", "a truncated DS drop routes errors to HeartGold")
T.eq(imp.tab, "heartgold", "the failed drop is visible")
drop(("x"):rep(#fixture))
T.eq(imp.workState, "error", "size alone is insufficient")
T.check(imp.detail:find("SHA-1", 1, true), "hash mismatch is explained")

love.filesystem.write("baseroms/cart.NDS", fixture)
imp:_queueBaseRomScan()
imp:_stepBaseRomScan()
T.check(imp.baseRoms.heartgold, "baseroms detects uppercase .NDS")
T.check(controls()["rom-heartgold"], "the launcher has an import button")

local tables = require("tests.gen4.support.heartgold_tables")()
imp._startExtractThread = function() return false end
package.loaded["src.import.RomExtractorGen4"] = {
  new = function(data, manifest, progress, hash)
    T.eq(data, fixture, "the selected bytes reach the Gen 4 extractor")
    T.eq(manifest.gameCode, "IPKE", "imports use the HeartGold manifest")
    T.eq(hash, info.sha1, "verified digest forwarded")
    return { run = function()
      for _, path in ipairs(CacheContract.requiredFilesFor("heartgold")) do
        assert(CacheFs.write(path, tables[path] or "synthetic cache entry"))
      end
      progress(1, 1, "Importing HeartGold", 1, 1)
    end }
  end,
}
imp:choose("heartgold")
T.eq(imp.importing, "heartgold", "imports the discovered file")
while coroutine.status(imp.worker) ~= "dead" do assert(coroutine.resume(imp.worker)) end
T.check(Importer.isReady("heartgold"), "cache published after extraction")
T.eq(launched, nil, "detecting and importing do not auto-play")
local actions = controls()
T.check(actions["play-heartgold"] and actions["manage-heartgold"], "playable cart with ROM management")
T.check(imp._cartridgeLabels.heartgold, "the DS cartridge has label art")
T.check(actions["carts-heartgold"] and actions["idsync-heartgold"], "HeartGold offers custom carts and ID Sync")
T.check(not actions["mods-heartgold"] and not actions["settings-heartgold"], "Mods and Settings stay in the top bar")
T.check(actions["sav-import-heartgold"], "HeartGold offers cartridge save import")
T.check(actions["slot-new-heartgold"], "HeartGold offers launcher save slots")
do
  for _, vp in ipairs({ {1024, 768, "desktop 1024x768"}, {390, 844, "phone 390x844"}, {360, 640, "phone 360x640"} }) do
    local vw, vh, label = vp[1], vp[2], vp[3]
    love.graphics.getDimensions = function() return vw, vh end
    love.graphics.getPixelDimensions = love.graphics.getDimensions
    local cards, origCard = {}, Kit.card
    Kit.card = function(cx, cy, cw, ch, ...)
      cards[#cards + 1] = { x = cx, y = cy, w = cw, h = ch }
      return origCard(cx, cy, cw, ch, ...)
    end
    local ok, err = pcall(View.draw, imp)
    Kit.card = origCard
    T.check(ok, "HeartGold panel draws cleanly at " .. label .. (ok and "" or (": " .. tostring(err))))
    local saveCard = cards[1]
    T.check(saveCard and saveCard.x >= 0 and saveCard.x + saveCard.w <= vw,
      "HeartGold save card fits horizontally at " .. label)
    T.check(saveCard and saveCard.h > 0 and saveCard.y + saveCard.h <= vh,
      "HeartGold save card fits vertically within viewport at " .. label)
  end
  love.graphics.getDimensions = function() return 1024, 768 end
  love.graphics.getPixelDimensions = love.graphics.getDimensions
end
do
  Kit.setFocus("slot-new-heartgold")
  Kit.activateFocused()
  View.draw(imp)
  View.update(imp, 0)
  local id = imp.activeSlot.heartgold
  local saves = require("src.core.SaveData")
  T.check(id and id == saves.activeSlot("heartgold"), "new slot is selected for the next launch")
  assert(saves.writeSlot("heartgold", id,
    { engine="game4", version="heartgold", name="ETHAN", party={}, playtime=120, caught={["1"]=true} }))
  imp:savesChanged("heartgold")
  imp.onEditSave = function() end
  local buttons, key = controls(), "slot-heartgold-" .. id
  T.check(buttons["sav-browse-heartgold"] and buttons[key .. "-export"]
    and buttons[key .. "-dup"] and buttons[key .. "-rename"] and buttons[key .. "-del"],
    "the loaded save offers supported slot actions")
  T.check(buttons[key .. "-edit"], "and the save editor")
  local opened
  imp.onEditSave = function(version, slot) opened = version .. " " .. slot end
  Kit.setFocus(key .. "-edit")
  Kit.activateFocused()
  View.draw(imp)
  View.update(imp, 0)
  T.eq(opened, "heartgold " .. id, "which opens on that slot")
  T.eq(imp.slots.heartgold[1].meta.dexCount, 1, "the save card reads HeartGold progress")
  require("tests.engine._johto_launcher_saves")(T, imp, "heartgold")
end
local Online = require("src.import.OnlinePanel")
local standalone = { modScope = "heartgold", ready = { heartgold = true } }
T.eq(#Online.readyVersions(standalone), 0, "a ready preview is absent from online play")
T.eq(Online.selectedVersion(standalone), nil, "a stale scope cannot select it online")
T.eq(require("src.online.TeamPick").readSlot("heartgold", "slot1"), nil,
  "online team selection cannot use a preview save")
T.eq(require("src.online.ArenaBoot").profile({version="heartgold", engine=1}), nil,
  "a legacy arena cannot load a preview")
imp:_importSave("heartgold", "unrelated.sav")
T.check(imp.saveNotice.heartgold and not imp.saveNotice.heartgold.ok,
  "external saves cannot be routed to a different engine")
imp:gamepadpressed(nil, "start")
T.eq(launched, "heartgold", "gamepad Start passes the selected game to the host")
drop(fixture)
T.eq(imp.ready.heartgold, false, "cleared cache cannot play until extraction succeeds")
imp:setError("test extraction failure", "heartgold")
T.check(not controls()["play-heartgold"], "interrupted re-import hides Play")

local settings = require("src.import.LauncherSettings")
local function volumeRow(model, label)
  for _, section in ipairs(model.sections) do
    for _, row in ipairs(section.rows) do
      if row.label==label then return row end
    end
  end
  error("missing volume control " .. label)
end
local function checkVolume(label, key, dsKey)
  local options = settings.open(nil,"heartgold")
  local before = options.opts[key]
  local delta = before==0 and 1 or -1
  local row = volumeRow(options, label)
  local initial = before==0 and "OFF" or tostring(before)
  T.eq(row.value(),initial,label .. " initially inherits the shared setting")
  T.check(row.step(delta) and options.save(),"store the HeartGold "..label)
  T.eq(options.opts[key],before,"preserve the shared "..label)
  T.eq(settings.open(nil,"heartgold").opts[dsKey],before+delta,"reload the DS "..label)
  T.eq(volumeRow(settings.open(nil,"red"),label).value(),initial,"Gen 1 "..label.." unaffected")
end
checkVolume("MUSIC VOL","musicVol","heartgoldMusicVol")
checkVolume("SFX VOL","sfxVol","heartgoldSfxVol")
T.finish("HeartGold launcher")
