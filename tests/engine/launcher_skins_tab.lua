-- Launcher SKINS tab (#1386): the tab next to Find that lists skins, imports
-- a dropped .zip and opens the desktop Skin Studio.  The rendered panel is
-- exercised by tests/drivers/launcher_skins_tab_shot.lua; this pins the
-- archive installer and the launcher wiring around it.
--   luajit tests/engine/launcher_skins_tab.lua

package.path = "./?.lua;./?/init.lua;" .. package.path
if not _G.love then _G.love = require("tests.love_stub") end

local T = require("tests.harness")
local check, eq = T.check, T.eq

local TouchSkin = require("src.core.TouchSkin")

local function read(path)
  local f = assert(io.open(path, "r"))
  local src = f:read("*a")
  f:close()
  return src
end

-- ------------------------------------------------------ archive installer

eq(select(1, TouchSkin.installArchive("skin.zip", nil)), nil,
   "an empty archive is refused")
eq(select(1, TouchSkin.installArchive("skin.zip", "")), nil,
   "a zero-byte archive is refused")
eq(select(1, TouchSkin.installArchive("notes.txt", "data")), nil,
   "a non-zip is refused")
eq(select(1, TouchSkin.installArchive("", "data")), nil,
   "a nameless drop is refused")

-- A zip carrying no skin file must not leave a stray archive behind: the
-- list would keep trying to mount it on every visit to the tab.
local junk = "PK\3\4 not really a skin"
local id, err = TouchSkin.installArchive("bogus.zip", junk)
eq(id, nil, "a zip with no skin.lua or .cfg is refused")
check(tostring(err):find("bogus.zip", 1, true) ~= nil,
      "and the error names the file")
eq(love.filesystem.read(TouchSkin.USER_ROOT .. "/bogus.zip"), nil,
   "the rejected archive is cleaned up, not left to fail on every listing")

-- the id a good archive would land under is the file name without .zip
check(TouchSkin.find("bogus") == nil, "a refused archive lists nothing")

-- ------------------------------------------------------- launcher wiring

local view = read("src/import/LauncherView.lua")
local imp = read("src/import/RomImporter.lua")

check(view:find('id = "skins"', 1, true) ~= nil,
      "LauncherView registers a skins tab")
check(view:find('id = "bug"', 1, true) == nil,
      "the bug tab has left the header")
check(view:find('skins = "paintbrush"', 1, true) ~= nil,
      "the skins tab uses the shared Lucide paintbrush icon")
check(read("assets/launcher/lucide/icons.png"):sub(1, 4) == "\137PNG",
      "the shared icon atlas is packaged with the launcher")
local order = view:match("local HEADER_TABS = %{(.-)%}\n")
check(order ~= nil, "HEADER_TABS found")
if order then
  local modsAt = order:find('id = "mods"', 1, true)
  local skinsAt = order:find('id = "skins"', 1, true)
  local onlineAt = order:find('id = "online"', 1, true)
  check(modsAt and skinsAt and skinsAt > modsAt,
        "the skins tab follows Mods")
  check(order:find('id = "find"', 1, true) == nil,
        "Find lives inside Mods instead of the launcher header")
  check(onlineAt ~= nil, "the online tab is in the header")
end
check(view:find('imp.tab == "skins"', 1, true) ~= nil,
      "the panel dispatch routes the skins tab")
check(view:find("buildSkinsPanel", 1, true) ~= nil, "and a panel builds it")
check(view:find('imp.tab == "bug"', 1, true) == nil,
      "no tab dispatch routes the bug panel any more")
check(view:find("buildBugModal", 1, true) ~= nil,
      "the gear opens it as a modal instead")
check(view:find("buildBugPanel", 1, true) ~= nil, "over the same panel code")
check(view:find('"settings-bug"', 1, true) ~= nil,
      "reached from a button inside the settings modal")
check(view:find('Kit.toggle', 1, true) ~= nil,
      "the bug panel uses a switch for safe mode")
check(view:find('bug-report', 1, true) ~= nil,
      "the bug panel has a report action")
-- the panel must not offer the studio when the host did not supply it
check(view:find("if imp.onOpenSkinStudio then", 1, true) ~= nil,
      "the Studio button is hidden without a host hook (mobile)")
-- the studio boots a game on Play, so it needs a cartridge, not the tab id
check(view:find("imp.modScope or \"red\"", 1, true) ~= nil,
      "the studio is handed a real game version, never the skins tab id")

check(imp:find('if self.tab == "skins" then', 1, true) ~= nil,
      "a dropped zip on the skins tab installs a skin")
check(imp:find("_installSkinZip", 1, true) ~= nil, "skin zip installer exists")
check(imp:find("_installMod", 1, true) ~= nil,
      "and a zip elsewhere still installs a mod")
local RomImporter = require("src.import.RomImporter")
local GameVersion = require("src.core.GameVersion")
local cycled, probe = {}, nil
probe = setmetatable({ tab = GameVersion.ORDER[1] }, { __index = RomImporter })
probe._switchTab = function(self, id) self.tab = id; cycled[#cycled + 1] = id end
for _ = 1, #GameVersion.ORDER + #require("src.import.LauncherView").HEADER_TABS do
  RomImporter._cycleTab(probe, 1)
end
local reached = " " .. table.concat(cycled, " ") .. " "
check(reached:find(" skins ", 1, true) ~= nil,
      "shoulder-button tab cycling reaches the skins tab")
check(reached:find(" bug ", 1, true) == nil,
      "shoulder-button tab cycling no longer stops on the bug panel")
check(reached:find(" importers ", 1, true) == nil,
      "shoulder-button tab cycling leaves Extras in settings")
for _, id in ipairs(GameVersion.ORDER) do
  if id ~= GameVersion.ORDER[1] then
    check(reached:find(" " .. id .. " ", 1, true) ~= nil,
          "shoulder-button tab cycling reaches " .. id)
  end
end
local switch = imp:match("function RomImporter:_switchTab%(id%)(.-)\nend")
check(switch and switch:find("_ensureSkins(true)", 1, true) ~= nil,
      "switching to the tab re-reads the skin list")
check(imp:find('function RomImporter:_safeModeEnabled', 1, true) ~= nil
    and imp:find('function RomImporter:_toggleSafeMode', 1, true) ~= nil,
      "the importer owns the safe mode state")
check(imp:find('function RomImporter:_reportIssue', 1, true) ~= nil,
      "the importer owns issue report opening")

T.finish("launcher_skins_tab")
