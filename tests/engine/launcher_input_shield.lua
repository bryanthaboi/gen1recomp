-- What is on top takes the input, and only that.
--   luajit tests/engine/launcher_input_shield.lua
--
-- Real frames of the real launcher view: the built-in file browser answers a
-- mouse, a running job's loader lets nothing through, and a popup keeps Enter
-- and pad Start away from the Play button it covers.

package.path = "./?.lua;./?/init.lua;" .. package.path
love = love or require("tests.love_stub")

local T = require("tests.harness")
local check, eq = T.check, T.eq

love.graphics.setLineJoin = love.graphics.setLineJoin or function() end
love.graphics.newShader = love.graphics.newShader or function() return {} end
love.graphics.polygon = love.graphics.polygon or function() end
local W, H = 1280, 900
love.graphics.getDimensions = function() return W, H end
love.graphics.getPixelDimensions = function() return W, H end
love.graphics.getWidth = function() return W end
love.graphics.getHeight = function() return H end
local mouseX, mouseY = -50, -50
love.mouse.getPosition = function() return mouseX, mouseY end
local clock = 100
love.timer.getTime = function() return clock end

local Kit = require("src.ui.kit.Kit")
local FileBrowser = require("src.ui.kit.FileBrowser")
local Transition = require("src.ui.kit.Transition")
local ModUpdate = require("src.mods.ModUpdate")
local RomImporter = require("src.import.RomImporter")
local View = require("src.import.LauncherView")

local launched
local function frame(imp, wheel)
  clock = clock + 1 / 60
  imp._wheelY = wheel or 0
  View.draw(imp)
end

local function launcher(tab)
  launched = nil
  local imp = RomImporter.new(function(v) launched = v end, { launcher = true })
  Transition.reduceMotion = true
  imp.findSources, imp.findLoaded = {}, true
  imp.baseRomDiscovery, imp.baseRomScan = false, nil
  imp.ready = { red = true, blue = true }
  imp.tab = tab or "red"
  imp.play = function(_, v) launched = v end
  frame(imp); frame(imp)
  return imp
end

local function click(imp, x, y)
  clock = clock + 1
  View.clickAt(imp, x, y)
  frame(imp)
  View.update(imp, 1 / 60)
end

local function slot(id)
  for i = 1, Kit._navPrevN or 0 do
    if Kit._nav[i].id == id then return Kit._nav[i] end
  end
end

local function middle(id)
  local s = slot(id)
  if not s then error("no control " .. id) end
  return s.x + s.w / 2, s.y + s.h / 2
end

-- every clickable control of one frame, by label
local function controls(imp)
  Kit.audit = {}
  frame(imp)
  local out = {}
  for _, c in ipairs(Kit.audit) do out[c.label] = c end
  Kit.audit = nil
  return out
end

-- ------- the built-in file browser

local TREE = { ["/roms"] = {}, ["/roms/sub"] = { "Only.gb" } }
for i = 1, 20 do TREE["/roms"][i] = ("Game %02d.gb"):format(i) end
table.insert(TREE["/roms"], "sub")
FileBrowser.nativeFs = {
  listNative = function(dir) return TREE[dir] or {} end,
  isDirNative = function(path) return TREE[path] ~= nil end,
  statNative = function(path)
    return TREE[path] and { type = "directory" } or { type = "file", size = 1048576 }
  end,
  gameFolders = function() return {} end,
}

local realOS = love.system.getOS
love.system.getOS = function() return "Windows" end

local function browse(imp)
  local got = {}
  Kit.FileBrowser.open({ title = "Pick", mode = "rom", initialPath = "/roms",
    onSelect = function(p) got.path = p end,
    onCancel = function() got.cancelled = true end })
  frame(imp); frame(imp)
  return got
end

-- the rows carry no id, so find them the way a player does: by looking
local function rowAt(name)
  for i, e in ipairs(FileBrowser.entries) do
    if e.name == name then return i end
  end
end

local function rowPoint(imp, name)
  local texts, real = {}, Kit.text
  Kit.text = function(font, text, x, y, ...)
    texts[#texts + 1] = { text = tostring(text), x = x, y = y }
    return real(font, text, x, y, ...)
  end
  frame(imp)
  Kit.text = real
  for _, t in ipairs(texts) do
    if t.text:find(name, 1, true) then return t.x + 4, t.y + 4 end
  end
end

do
  local imp = launcher()
  local got = browse(imp)
  check(FileBrowser.active, "the browser is up")
  local x, y = rowPoint(imp, "Game 02.gb")
  check(x ~= nil, "a file row is on screen")
  click(imp, x, y)
  eq(got.path, "/roms/Game 02.gb", "clicking a file picks it")
  check(not FileBrowser.active, "and closes the browser")
end

do
  local imp = launcher()
  browse(imp)
  FileBrowser.selectedIdx = rowAt("sub")
  FileBrowser.page = math.floor((rowAt("sub") - 1) / FileBrowser.perPage) + 1
  local x, y = rowPoint(imp, "sub")
  click(imp, x, y)
  eq(FileBrowser.currentDir, "/roms/sub", "clicking a folder opens it")
  frame(imp)
  check(FileBrowser.active, "and a folder with fewer rows draws")

  local c = controls(imp)
  check(c["Up"] and c["Cancel"] and c["Next"] and c["Prev"],
    "the browser has buttons for a mouse")
  click(imp, c["Up"].x + 4, c["Up"].y + 4)
  eq(FileBrowser.currentDir, "/roms", "Up goes to the parent folder")
  c = controls(imp)
  click(imp, c["Next"].x + 4, c["Next"].y + 4)
  eq(FileBrowser.page, 2, "Next turns the page")
  mouseX, mouseY = W / 2, H / 2
  frame(imp, 1)
  mouseX, mouseY = -50, -50
  eq(FileBrowser.page, 1, "and so does the wheel")
  FileBrowser.close(nil)
end

do
  local imp = launcher()
  local got = browse(imp)
  local c = controls(imp)
  click(imp, c["Cancel"].x + 4, c["Cancel"].y + 4)
  check(got.cancelled and not FileBrowser.active, "Cancel leaves without a pick")
end

do
  local imp = launcher()
  local got = browse(imp)
  imp:keypressed("space")
  eq(launched, nil, "Space does not start the game under the browser")
  check(got.path ~= nil or FileBrowser.currentDir ~= "/roms",
    "Space opens the selected row, as Enter does")
  if FileBrowser.active then FileBrowser.close(nil) end
  browse(imp)
  imp:keypressed("q")
  eq(imp.tab, "red", "other keys stop at the browser")
  FileBrowser.close(nil)
end

for _, size in ipairs({ { 640, 480 }, { 480, 320 }, { 375, 667 }, { 1280, 720 } }) do
  W, H = size[1], size[2]
  local imp = launcher()
  browse(imp)
  local c = controls(imp)
  local fits = true
  for _, name in ipairs({ "Up", "Prev", "Next", "Places", "Cancel" }) do
    local b = c[name]
    if not b or b.x < 0 or b.y < 0 or b.x + b.w > W or b.y + b.h > H then fits = false end
  end
  check(fits, ("the buttons fit a %dx%d window"):format(W, H))
  local _, lastY = rowPoint(imp, FileBrowser.entries[FileBrowser.perPage].name)
  check(lastY and c["Up"] and lastY + Kit.textHeight("small") <= c["Up"].y,
    ("and the rows stay above them at %dx%d"):format(W, H))
  FileBrowser.close(nil)
end
W, H = 1280, 900
love.system.getOS = realOS

-- ------- the loader

local realBegin, realPump, realCancel =
  ModUpdate.beginDownloadZip, ModUpdate.pumpDownloadZip, ModUpdate.cancelDownloadZip
local cancelled = 0
ModUpdate.beginDownloadZip = function() return {} end
ModUpdate.pumpDownloadZip = function() return false, nil, nil, 0.3 end
ModUpdate.cancelDownloadZip = function() cancelled = cancelled + 1 end

local function busy(imp)
  imp:_beginModInstall({ modId = "x", name = "Mod X", notice = "mod",
    release = { version = "1.1", zip = { url = "https://e/x.zip", size = 10 } } })
  frame(imp); frame(imp)
end

do
  local imp = launcher()
  local modsX, modsY = middle("tab-mods")
  local newX, newY = middle("slot-new-red")
  local quitX, quitY = middle("quit")
  local quit
  love.event = love.event or {}
  local realQuit = love.event.quit
  love.event.quit = function() quit = true end
  local slots = #(imp.slots.red or {})
  busy(imp)
  check(imp._busy ~= nil, "the loader is up")
  click(imp, modsX, modsY)
  eq(imp.tab, "red", "a click cannot change tab under the loader")
  click(imp, newX, newY)
  eq(#(imp.slots.red or {}), slots, "nor make a save slot")
  click(imp, quitX, quitY)
  eq(quit, nil, "nor quit with a download half done")
  love.event.quit = realQuit
  for _, key in ipairs({ "return", "kpenter", "space", "e", "q" }) do
    imp:keypressed(key)
    frame(imp); View.update(imp, 1 / 60)
  end
  imp:gamepadpressed(nil, "start")
  imp:gamepadpressed(nil, "rightshoulder")
  eq(launched, nil, "no key starts a game under the loader")
  check(imp._busy ~= nil, "or gives the download up by accident")
  eq(imp.tab, "red", "or leaves the tab")
  check(slot("loader:cancel") ~= nil and Kit._navPrevN == 1,
    "Cancel is the only control left")
  click(imp, middle("loader:cancel"))
  eq(cancelled, 1, "Cancel gives the download up")
  check(imp._busy == nil and imp._modInstall == nil, "and takes the loader down")
  check(imp.modNotice and imp.modNotice.ok == false, "and says so")
  frame(imp); frame(imp)
  click(imp, modsX, modsY)
  eq(imp.tab, "mods", "the launcher is usable again")
end

do
  local imp = launcher()
  Kit.setFocus("manage-red")
  frame(imp)
  busy(imp)
  imp:keypressed("escape")
  eq(imp._busy, nil, "Escape cancels too")
  frame(imp); frame(imp)
  eq(Kit.focusId, "manage-red", "and the ring goes back to where it was")
  busy(imp)
  imp:gamepadpressed(nil, "b")
  eq(imp._busy, nil, "so does B")
end

do
  -- the loader also covers a popup, which lowers the shield for itself
  local imp = launcher()
  imp._gameManage = "red"
  frame(imp); frame(imp)
  local c = controls(imp)
  local close = c["Close"]
  busy(imp)
  if close then click(imp, close.x + 4, close.y + 4) end
  check(close ~= nil and imp._gameManage == "red", "nor can a click reach a popup under it")
end

do
  local imp = launcher()
  local modsX, modsY = middle("tab-mods")
  imp.workState, imp.importing, imp.progress = "working", "blue", 0.4
  frame(imp); frame(imp)
  click(imp, modsX, modsY)
  imp:keypressed("escape")
  imp:gamepadpressed(nil, "start")
  eq(imp.tab, "red", "a ROM import blocks the same way")
  eq(imp.workState, "working", "and cannot be cancelled halfway")
  eq(launched, nil, "or played over")
end

ModUpdate.beginDownloadZip, ModUpdate.pumpDownloadZip, ModUpdate.cancelDownloadZip =
  realBegin, realPump, realCancel

-- ------- popups over the Play button

for _, key in ipairs({ "_gameManage", "_gamePopup", "_sortPopup", "_filterPopup",
    "_modScopePopup", "_profilesPopup", "_singleProfileActions",
    "_modHeaderActionsPopup", "_modDepResolver", "_modImports", "_indexManage",
    "_findEntry", "_skinActions", "_cartPopup" }) do
  local imp = launcher()
  imp[key] = {}
  imp:keypressed("return")
  imp:gamepadpressed(nil, "start")
  eq(launched, nil, key .. ": Enter and Start stay with the popup")
  imp:keypressed("escape")
  eq(imp[key], nil, key .. ": Escape closes it")
  imp[key] = {}
  imp:gamepadpressed(nil, "b")
  eq(imp[key], nil, key .. ": B closes it")
  imp:keypressed("return")
  eq(launched, "red", key .. ": and Enter plays again")
end

do
  local imp = launcher()
  local saved = 0
  imp._settings = { confirm = {}, save = function() saved = saved + 1 end }
  imp:keypressed("escape")
  check(imp._settings and not imp._settings.confirm, "Escape first drops a question in Settings")
  imp:gamepadpressed(nil, "start")
  eq(launched, nil, "Start does not play through Settings")
  imp:gamepadpressed(nil, "b")
  check(imp._settings == nil and saved == 1, "B then saves and closes it")
end

-- ------- a popup opens on its first page

do
  local function releases(major)
    local out = {}
    for i = 59, 0, -1 do
      out[#out + 1] = { version = ("%d.%d.0"):format(major, i), tag = "v",
        body = "", zip = { url = "u" } }
    end
    return out
  end
  local imp = launcher("mods")
  imp._modVersions = { id = "a", name = "A", releases = releases(1) }
  frame(imp); frame(imp)
  imp._pages.versions = 4
  frame(imp)
  eq(imp._pages.versions, 4, "a versions list stays where the player left it")
  imp._modVersions = { id = "b", name = "B", releases = releases(7) }
  frame(imp)
  eq(imp._pages.versions, 1, "another mod's list starts at the newest")
  local c = controls(imp)
  local nextBtn = c["Next"]
  mouseX, mouseY = nextBtn.x, nextBtn.y - 120
  frame(imp, -1)
  mouseX, mouseY = -50, -50
  eq(imp._pages.versions, 2, "the wheel turns its pages")
end

-- ------- the two-press delete

do
  local imp = launcher()
  local gone = 0
  imp:pressDelete("slot", "slot1", "red", function() gone = gone + 1 end)
  check(imp._confirmDelete ~= nil, "the first press arms")
  clock = clock + 5
  imp:_expireDeleteArm()
  eq(imp._confirmDelete, nil, "the button stops asking when the time is up")
  imp:pressDelete("slot", "slot1", "red", function() gone = gone + 1 end)
  imp:pressDelete("slot", "slot1", "red", function() gone = gone + 1 end)
  eq(gone, 1, "two presses in time still delete")
  imp:pressDelete("seal", "slot1", "red", function() gone = gone + 1 end)
  clock = clock + 15
  imp:_expireDeleteArm()
  imp:pressDelete("seal", "slot1", "red", function() gone = gone + 1 end)
  eq(gone, 2, "breaking a seal leaves time to read what it says")
end

-- ------- a handheld's on-screen keyboard fills in whatever asked for it

do
  local realEnv = os.getenv
  os.getenv = function(k) if k == "HANDHELD" then return "1" end return realEnv(k) end
  local OSK = Kit.VirtualKeyboard
  local prompts = {
    { "profile name", "profsave-field", function(imp) imp._profileSavePrompt = { text = "A", error = "taken" } end,
      function(imp) return imp._profileSavePrompt end },
    { "new profile name", "profren-field", function(imp) imp._profileRenamePrompt = { oldName = "A", text = "A", error = "taken" } end,
      function(imp) return imp._profileRenamePrompt end },
    { "cart title", "cartsave-field", function(imp)
        imp._cartSave = { text = "A", error = "taken", version = "red", base = "red" } end,
      function(imp) return imp._cartSave end },
    { "skin link", "skins-url", function(imp) imp.tab = "skins" imp.skinUrl = "A" end,
      function(imp) return { text = imp.skinUrl } end },
  }
  for _, p in ipairs(prompts) do
    for _, how in ipairs({ "the field", "Select" }) do
      local imp = launcher("mods")
      p[3](imp)
      if how == "Select" then
        imp:gamepadpressed(nil, "back")
      else
        frame(imp); frame(imp)
        clock = clock + 1
        Kit.setFocus(p[2])
        Kit.activateFocused()
        frame(imp)
      end
      check(OSK.active, p[1] .. ": " .. how .. " opens the keyboard")
      eq(OSK.text, "A", p[1] .. ": with what is there already")
      OSK.text = "New"
      OSK.close(true)
      eq(p[4](imp) and p[4](imp).text, "New", p[1] .. ": what was typed lands there")
      eq(p[4](imp) and p[4](imp).error, nil, p[1] .. ": and the old complaint goes")
    end
  end
  os.getenv = realEnv
end

T.finish("launcher input shield")
