-- Turned-down ROMs, abandoned re-imports and closed file dialogs all leave the
-- launcher where the player expects it.
--   luajit tests/engine/launcher_rom_import_recovery.lua

package.path = "./?.lua;./?/init.lua;" .. package.path
love = love or require("tests.love_stub")

local T = require("tests.harness")
local check, eq = T.check, T.eq

local realEnv = os.getenv
os.getenv = function(k)
  if k == "POKEPORT_NO_THREAD" then return "1" end
  return realEnv(k)
end

love.graphics.setLineJoin = love.graphics.setLineJoin or function() end
love.graphics.newShader = love.graphics.newShader or function() return {} end
love.graphics.polygon = love.graphics.polygon or function() end
love.graphics.getDimensions = function() return 1280, 900 end
love.graphics.getPixelDimensions = function() return 1280, 900 end
local clock = 100
love.timer.getTime = function() return clock end

local CacheContract = require("src.import.CacheContract")
local GameVersion = require("src.core.GameVersion")
local HostShell = require("src.core.HostShell")
local Kit = require("src.ui.kit.Kit")
local Transition = require("src.ui.kit.Transition")
local RomImporter = require("src.import.RomImporter")
local View = require("src.import.LauncherView")

local romHash = "not a known ROM"
love.data = love.data or {}
love.data.hash = function() return romHash end
love.data.encode = function(_, _, d) return d end

local function publish(version)
  for _, p in ipairs(CacheContract.requiredFilesFor(version)) do
    love.filesystem.write(version .. "/" .. p, "x")
  end
  for _, p in ipairs(CacheContract.VERSION_REQUIRED_FILES[version] or {}) do
    love.filesystem.write(version .. "/" .. p, "x")
  end
  love.filesystem.write(version .. "/" .. CacheContract.MARKER_PATH,
    CacheContract.markerFor(version))
end

local function file(name, data)
  return { getFilename = function() return name end,
    open = function() return true end, read = function() return data end,
    getSize = function() return #data end, close = function() end }
end
local MIB = ("\0"):rep(1024 * 1024)

local launched
local function frame(imp)
  clock = clock + 1 / 60
  View.draw(imp)
end
local function launcher(tab)
  launched = nil
  local imp = RomImporter.new(function(v) launched = v end, { launcher = true })
  Transition.reduceMotion = true
  imp.findSources, imp.findLoaded = {}, true
  imp.baseRomDiscovery, imp.baseRomScan = false, nil
  imp.play = function(_, v) launched = v end
  imp.tab = tab
  return imp
end
local function press(imp, id)
  clock = clock + 1
  frame(imp); frame(imp)
  Kit.setFocus(id)
  Kit.activateFocused()
  frame(imp)
  View.update(imp, 1 / 60)
end
local function drawn(imp)
  local texts, real = {}, Kit.text
  Kit.text = function(font, text, ...)
    texts[#texts + 1] = tostring(text)
    return real(font, text, ...)
  end
  frame(imp)
  Kit.text = real
  return "\n" .. table.concat(texts, "\n") .. "\n"
end

publish("red")
check(RomImporter.isReady("red"), "the fixture is a complete import")

-- ------- where a turned-down ROM is reported

do
  local imp = launcher("blue")
  imp.chooseVersion = "yellow"
  imp:filedropped(file("/x/hack.gb", MIB))
  eq(imp.errorVersion, "blue", "a bad ROM dropped on Blue is reported on Blue")
  check(drawn(imp):find("Import failed", 1, true), "where the player can see it")
end
do
  local imp = launcher("mods")
  imp:filedropped(file("/x/hack.gb", MIB))
  eq(imp.tab, imp.errorVersion, "a tab with no ROM card hands over to one that has it")
end
do
  local imp = launcher("red")
  check(imp.ready.red, "Red is playable")
  imp:filedropped(file("/x/hack.gb", MIB))
  check(imp.ready.red, "and still is after a bad ROM")
  local chose
  imp.choose = function(_, v) chose = v end
  press(imp, "rom-red")
  eq(chose, "red", "the error's Import ROM button opens the picker")
end

-- ------- a re-import that fails after the old cache is gone

do
  local imp = launcher("red")
  romHash = GameVersion.info("red").sha1
  imp:filedropped(file("/x/Red.gb", MIB))
  check(not RomImporter.isReady("red"), "the import clears the old cache")
  eq(imp.ready.red, false, "so Play goes with it")
  for _ = 1, 50 do
    if imp.workState ~= "working" then break end
    pcall(imp.update, imp, 1 / 60)
  end
  eq(imp.workState, "error", "the import fails (the stub has no ROM metadata)")
  imp.choose = function() end
  imp:keypressed("return")
  eq(launched, nil, "a game with no cache cannot be started")
  romHash = "not a known ROM"
  publish("red")
end

-- ------- changing your mind about a re-import

do
  local imp = launcher("red")
  imp:reimport("red")
  eq(imp.ready.red, false, "Re-import asks for a ROM")
  check(imp:canKeepImport("red"), "and the old import can still be kept")
  local text = drawn(imp)
  check(not text:find("No ROM imported", 1, true), "the card does not say it is gone")
  press(imp, "keep-red")
  eq(imp.ready.red, true, "Keep current game brings Play back")
  check(not imp:canKeepImport("red"), "and the offer goes away")

  imp:reimport("red")
  imp:filedropped(file("/x/hack.gb", MIB))
  check(imp:canKeepImport("red"), "a turned-down ROM leaves the choice open")
  press(imp, "keep-red")
  eq(imp.ready.red, true, "and it still works")
  check(not drawn(imp):find("Import failed", 1, true), "taking the error with it")

  imp:reimport("red")
  romHash = GameVersion.info("red").sha1
  imp:filedropped(file("/x/Red.gb", MIB))
  check(not imp:canKeepImport("red"), "nothing is left to keep once the import starts")
  romHash = "not a known ROM"
  publish("red")
end
do
  local imp = launcher("blue")
  imp.ready.blue = false
  check(not imp:canKeepImport("blue"), "a game never imported has nothing to keep")
  check(drawn(imp):find("No ROM imported", 1, true), "and says so")
end

-- ------- saves

for _, name in ipairs({ "Blue.sav", "Blue.srm", "Blue.SRM" }) do
  local imp = launcher("blue")
  local to
  imp._importSave = function(_, v) to = v end
  imp:filedropped(file("/x/" .. name, ("\0"):rep(32768)))
  eq(to, "blue", name .. " is taken as a save")
  eq(imp.workState, nil, name .. " is not taken as a ROM")
end

-- ------- closing the system's file dialog

local realPopen, realClose, realPump, realOS =
  HostShell.popen, HostShell.pclose, HostShell.pumpHostEvents, love.system.getOS
HostShell.pclose, HostShell.pumpHostEvents = function() end, function() end

local function ask(os, answers, open)
  love.system.getOS = function() return os end
  local ran = {}
  HostShell.popen = function(cmd)
    local tool = cmd:match("^(%w+)")
    ran[#ran + 1] = tool
    return { read = function() return answers[tool] or "" end }
  end
  local imp = launcher("blue")
  imp.ready.blue = false
  local got
  imp.startPath = function(_, p) got = p end
  imp._importSave = function(_, _, p) got = p end
  imp._installMod = function(_, p) got = p end
  open(imp)
  local browser = Kit.FileBrowser.active
  if browser then Kit.FileBrowser.close(nil) end
  return browser, got, table.concat(ran, ",")
end

local OPEN = {
  ROM = function(imp) imp:choose("blue") end,
  save = function(imp) imp:chooseSaveImport("blue") end,
  mod = function(imp) imp:chooseMod() end,
}
for what, open in pairs(OPEN) do
  local browser, got, ran = ask("Linux", { zenity = "rc=1\n" }, open)
  check(not browser and not got, what .. ": closing zenity opens nothing else")
  eq(ran, "zenity", what .. ": not even a second dialog")
  browser, got, ran = ask("Linux", { zenity = "", kdialog = "/r/x\n" }, open)
  eq(ran, "zenity,kdialog", what .. ": without zenity kdialog is asked")
  eq(got, "/r/x", what .. ": and its answer is used")
  browser = ask("Linux", { zenity = "", kdialog = "" }, open)
  check(browser, what .. ": with neither, the built-in browser opens")
  browser, got = ask("OS X", { osascript = "rc=1\n" }, open)
  check(not browser and not got, what .. ": closing the macOS dialog opens nothing else")
  browser, got = ask("OS X", { osascript = "/r/Pokemon rc=1\n" }, open)
  eq(got, "/r/Pokemon rc=1", what .. ": a macOS path is left as it is")
  browser = ask("OS X", { osascript = "" }, open)
  check(browser, what .. ": a macOS dialog that could not run falls back")
end
do
  local browser = ask("Windows", { powershell = "rc=1" }, OPEN.ROM)
  check(not browser, "closing the Windows dialog opens nothing else")
end
HostShell.popen, HostShell.pclose, HostShell.pumpHostEvents, love.system.getOS =
  realPopen, realClose, realPump, realOS

T.finish("launcher ROM import recovery")
