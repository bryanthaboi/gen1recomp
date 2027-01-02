package.path = "./?.lua;./?/init.lua;" .. package.path
if not _G.love then _G.love = require("tests.love_stub") end

local S = require("tests.harness").suite("Linux pickers off the main thread (#3223)")
local check, eq = S.check, S.eq

local env = { FLATPAK_ID = "com.theboisclub.gen1recomp" }
local getenv = os.getenv
os.getenv = function(key) if env[key] ~= nil then return env[key] end return getenv(key) end

local HostShell = require("src.core.HostShell")
eq(HostShell.curlEnvPrefix("host"):find("-u LD_LIBRARY_PATH", 1, true) ~= nil, true,
  "a Flatpak host tool does not load the game's own libraries")
eq(HostShell.curlEnvPrefix("bundled"):find("LD_LIBRARY_PATH", 1, true), nil,
  "the bundled curl keeps them")

local Platform = require("src.core.Platform")
local HostPicker = require("src.core.HostPicker")
local RomImporter = require("src.import.RomImporter")
local Kit = require("src.ui.kit.Kit")

love.system = love.system or {}
love.system.getOS = function() return "Linux" end
love.system.pickFile, love.system.pickFileKinds, love.system.getPickedFile = nil, nil, nil
love.mouse = nil
Platform._resetForTests()

local queue, started = {}, {}
love.thread = {
  getChannel = function()
    return {
      push = function(_, v) queue[#queue + 1] = v end,
      pop = function() return table.remove(queue, 1) end,
      performAtomic = function(self, fn, ...) return fn(self, ...) end,
    }
  end,
  newThread = function()
    return {
      start = function(self, id, commands)
        started[#started + 1] = { id = id, commands = commands }
      end,
      getError = function() end,
    }
  end,
}
local popens = 0
local realPopen = io.popen
io.popen = function()
  popens = popens + 1
  return { read = function() return "" end, close = function() return true end }
end

local opened
Kit.FileBrowser.open = function(opts) opened = opts end

local function importer()
  HostPicker._reset()
  queue, started, popens, opened = {}, {}, 0, nil
  local imp = RomImporter.new(function() end, { launcher = true })
  imp.baseRomDiscovery = false
  imp.got = {}
  for _, name in ipairs({ "startPath", "_importSave", "_installMod", "_installSkinZip",
      "_installCartFile", "_runImporter", "_importBoxFile" }) do
    imp[name] = function(self, a, b) self.got = { name, a, b } end
  end
  return imp
end

local CASES = {
  { "ROM", function(i) i:choose("leafgreen") end, "startPath", "rom" },
  { "save", function(i) i:chooseSaveImport("red") end, "_importSave", "save" },
  { "mod", function(i) i:chooseMod() end, "_installMod", "mod" },
  { "skin", function(i) i:chooseSkin() end, "_installSkinZip", "mod" },
  { "cart", function(i) i:importCartFile("red") end, "_installCartFile", "cart" },
  { "dump", function(i) i:_beginImporterImport("gen5_bw") end, "_runImporter", "all" },
  { "Box save", function(i) i:chooseBoxImport() end, "_importBoxFile", "box" },
}

for _, case in ipairs(CASES) do
  local label, open, handler, mode = case[1], case[2], case[3], case[4]
  local imp = importer()
  open(imp)
  eq(popens, 0, label .. ": nothing runs on the main thread")
  eq(#started, 1, label .. ": one worker starts")
  local commands = started[1] and started[1].commands or {}
  check((commands[1] or ""):find("zenity", 1, true) == 1
    and (commands[2] or ""):find("kdialog", 1, true) == 1, label .. ": zenity, then kdialog")
  check(imp._hostPick ~= nil, label .. ": the pick is pending")
  queue[1] = { id = started[1] and started[1].id, output = "/home/p/pick.bin\n" }
  imp:_pumpHostPick()
  eq(imp.got[1], handler, label .. ": the answer reaches the importer")
  check(imp.got[2] == "/home/p/pick.bin" or imp.got[3] == "/home/p/pick.bin",
    label .. ": with the trimmed path")
  eq(imp._hostPick, nil, label .. ": and nothing stays pending")

  imp = importer()
  open(imp)
  imp:keypressed("escape")
  eq(imp._hostPick, nil, label .. ": Esc gives up on a dialog that never showed")
  eq(opened and opened.mode, mode, label .. ": and opens the in-launcher browser")
  queue[1] = { id = started[1] and started[1].id, output = "/home/p/late.bin" }
  imp:_pumpHostPick()
  eq(imp.got[1], nil, label .. ": a late answer is ignored")
end

for _, case in ipairs(CASES) do
  local label, open = case[1], case[2]
  local imp = importer()
  open(imp)
  queue[1] = { id = started[1] and started[1].id, output = HostPicker.CLOSED .. "\n" }
  imp:_pumpHostPick()
  eq(imp._hostPick, nil, label .. ": closing the dialog ends the pick")
  eq(imp.got[1], nil, label .. ": and imports nothing")
  eq(opened, nil, label .. ": and opens no second browser")
end

-- what the shell makes of each way a dialog can end
for _, case in ipairs({ { "echo /r/x", "/r/x", "a pick" }, { "false", HostPicker.CLOSED, "a closed dialog" },
    { "no-such-dialog-tool 2>/dev/null", "", "a missing tool" } }) do
  local pipe = realPopen(case[1] .. HostPicker.LINUX_CLOSED)
  eq((pipe:read("*a"):gsub("%s+$", "")), case[2], case[3] .. " is told apart")
  pipe:close()
end

local imp = importer()
imp:choose("leafgreen")
local text = imp.notice and imp.notice.status or ""
check(text:find("Esc", 1, true) ~= nil, "the ROM tab says how to get out")
eq(imp.notice and imp.notice.version, "leafgreen", "on the game being imported")
imp:gamepadpressed(nil, "b")
eq(imp._hostPick, nil, "B gives up too")
eq(imp.notice, nil, "and the notice goes away")

imp = importer()
imp.tab = "leafgreen"
imp:filedropped({
  getFilename = function() return "/home/p/bad.gba" end,
  open = function() return true end,
  read = function() return ("x"):rep(64) end,
  getSize = function() return 64 end,
  close = function() end,
})
eq(imp.workState, "error", "a bad drop is refused")
eq(imp.errorVersion, "leafgreen", "and the error shows on the open tab")

S.finish()
