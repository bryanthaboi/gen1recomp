-- Small synthetic DS drop. Exercise the real game selector, scanner, manifest
-- dispatch, import publication and cache invalidation without a ROM.
love = require("tests.love_stub")
local T = require("tests.harness").suite("Black launcher")
local Version = require("src.core.GameVersion")
local info = Version.info("black")
T.eq(info.romSize,256*1024*1024,"English Black cartridge size")
T.check(info.inGameSaves and not Version.isStandard("black"),"Black manages its own saves")
local data = ("x"):rep(12).."IRBO"..("x"):rep(112)
info.romSize = #data
local f = assert(io.open(info.manifest,"rb"))
love.filesystem.write(info.manifest,f:read("*a"))
f:close()
love.data = {
  hash=function(_,bytes) return bytes==data and info.sha1 or ("0"):rep(40) end,
  encode=function(_,_,hash) return hash end,
}
love.graphics.getDimensions = function() return 1024,768 end
love.graphics.getPixelDimensions = love.graphics.getDimensions
love.graphics.setLineJoin = function() end
love.graphics.newShader = function() return {} end
local Importer = require("src.import.RomImporter")
local View = require("src.import.LauncherView")
local Kit = require("src.ui.kit.Kit")
local CacheFs = require("src.import.CacheFs")
local Cart = require("src.import.gen5.Cart")
local Fixture = require("tests.gen5._black_cache_fixture")
local Client = require("src.core.game5.native.Client")
local runtime
local reason = "Black needs a matching runtime. Run python3 scripts/build_black.py and restart the launcher."
Client.locate = function()
  if runtime then return runtime end
  return nil,reason
end
local function panel(imp)
  local lines,buttons = {},{}
  local wrap = Kit.textWrapped
  Kit.textWrapped=function(font,text,...)
    lines[#lines+1]=text
    return wrap(font,text,...)
  end
  View.draw(imp)
  Kit.textWrapped=wrap
  for i=1,Kit._navPrevN do buttons[Kit._nav[i].id]=true end
  return buttons,table.concat(lines,"\n")
end
local launched
local imp = Importer.new(function(id) launched=id end,
  {launcher=true,initialTab="heartgold",reduceMotion=true,blackCompat=true})
T.eq(imp.romName.black,"pokemon_black.nds","DS file extension")
imp:startData(data:sub(1,16),"bad.nds")
T.eq(imp.tab,"black","IRBO errors are shown on the Black tab")
T.eq(imp.errorVersion,"black","truncated drop")
imp:startData(("0"):rep(#data),"other.nds")
T.check(imp.detail:find("SHA-1",1,true),"header cannot replace hash verification")
T.eq(View.currentGame(imp).id,"black","launcher selects Black")
local modTabs = {}
for _,tab in ipairs(View.gameTabs(imp,true)) do modTabs[tab.id] = true end
T.check(modTabs.black,"Black appears in the mod picker")
T.check(panel(imp)["rom-black"],"a missing runtime does not prevent ROM import")
love.filesystem.write("baseroms/test.NDS",data)
imp:_queueBaseRomScan()
imp:_stepBaseRomScan()
T.check(imp.baseRoms.black,"finds Black in baseroms")
imp._startExtractThread=function() return false end
package.loaded["src.import.RomExtractorGen5"]={
  new=function(bytes,manifest,progress,hash)
    T.eq(bytes,data,"input bytes")
    T.eq(manifest.gameCode,"IRBO","correct manifest")
    T.eq(hash,info.sha1,"verified digest")
    return {run=function()
      for i,path in ipairs(Cart.files) do
        assert(CacheFs.write(path,Fixture.bytes(path)))
        progress(i,#Cart.files,"test",i,#Cart.files)
      end
    end}
  end,
}
imp:choose("black")
while coroutine.status(imp.worker)~="dead" do assert(coroutine.resume(imp.worker)) end
T.check(Importer.isReady("black"),"ready after complete cache publication")
T.eq(launched,nil,"launcher import waits for Play")
local folder = "saves/black/full/saves/"
love.filesystem.write(folder.."slot.txt", "2\n")
love.filesystem.write(folder.."slots/save2.sav", ("x"):rep(524288))
local blocked,help=panel(imp)
T.check(not blocked["play-black"] and not blocked["sav-title-black"] and blocked["manage-black"],
  "missing runtime blocks both launch controls but keeps ROM management")
T.check(not imp._blackLauncher.slot and not blocked["sav-folder-black"],
  "native save controls stay hidden without the runtime")
T.check(help:find(reason,1,true),"the game panel explains how to restore the missing runtime")
do
  local ios,install = imp.ios,love.system.installWebClip
  imp.ios,imp._gameManage,love.system.installWebClip = true,"black",function() end
  local manage=panel(imp)
  T.check(manage["manage-rom"] and not manage["manage-webclip"],
    "ROM re-import stays available without offering a broken home screen shortcut")
  imp.ios,imp._gameManage,love.system.installWebClip = ios,nil,install
end
imp:gamepadpressed(nil,"start")
imp:keypressed("return")
imp:play("black",true)
T.check(not launched and not imp._handedOff and not imp._launchFade,"shortcuts cannot bypass disabled Play")
T.check(not imp:playArena("black",nil,{}),"arena handoff rejects Black")
imp:_importSave("black","slot.sav")
T.eq(imp.saveNotice.black.text,reason,"save import explains the missing runtime")
imp.saveNotice.black=nil
runtime={core="black-core",lib="libblack.dylib"}
imp:_switchTab("black")
local buttons,body=panel(imp)
T.check(imp._cartridgeLabels.black and buttons["play-black"] and buttons["manage-black"],
  "Black gets a labelled play cart and ROM management")
T.check(buttons["mods-black"] and buttons["settings-black"],"Black offers DS shortcuts")
T.eq(imp._blackLauncher.slot,2,"the native panel identifies the selected file")
T.check(buttons["sav-folder-black"] and buttons["sav-title-black"] and not buttons["slot-new-black"]
  and not buttons["sav-import-black"] and not buttons["idsync-black"],
  "native saves stay out of launcher slot management")
T.check(body:find("512 KiB .sav",1,true) and not body:find("preview",1,true),
  "the panel explains native cartridge saves")
imp:_importSave("black","slot.sav")
T.check(imp.saveNotice.black.text:find("New Game or Continue",1,true),"drop a save at the Black title screen")
imp:gamepadpressed(nil,"start")
T.eq(launched,"black","Start launches Black")
for _,path in ipairs({"a/0/0/2","a/0/2/3","a/0/2/7","a/0/3/5"}) do
  local cached=Version.cachePrefix("black")..Cart.fileFor(path)
  love.filesystem.remove(cached)
  T.check(not Importer.isReady("black"),"re-import a cache missing interface data "..path)
  love.filesystem.write(cached,Fixture.bytes(cached))
end
love.filesystem.remove(Version.cachePrefix("black")..Cart.fileFor(Cart.sound))
T.check(not Importer.isReady("black"),"missing audio invalidates an otherwise ready cache")

-- A desktop launcher shortcut can supply a ROM and still wait for Play.
local LaunchOptions = require("src.core.LaunchOptions")
local request = LaunchOptions.resolveRequest({
  "--launcher", "--game=black", "--black-compat", "--rom=Pokemon Black.nds",
})
T.check(request.launcher,"launcher flag is retained")
LaunchOptions.pendingTab = request.game
local reads = 0
local startPath = Importer.startPath
Importer.startPath = function(self,path)
  reads = reads + 1
  T.eq(path,"Pokemon Black.nds","launcher reads the supplied path")
  T.eq(self._launchRom.version,"black","explicit ROM must match the requested game")
  self._startExtractThread=function() return false end
  self:startData(data,path)
end
local function openLauncher()
  return Importer.new(function(id) launched=id end,
    {launcher=true,launchRequest=request,reduceMotion=true})
end
launched = nil
local first = openLauncher()
while coroutine.status(first.worker)~="dead" do assert(coroutine.resume(first.worker)) end
T.eq(first.tab,"black","opens the Black panel")
T.check(first.ready.black and not first._handedOff,"import leaves Play enabled")
T.eq(first._launchRom,nil,"completed import clears the path constraint")
T.eq(launched,nil,"launcher shortcut waits for Play")
first:gamepadpressed(nil,"start")
T.eq(launched,"black","Play starts the verified game")
local again = openLauncher()
T.check(again.ready.black,"reopening uses the completed cache")
T.eq(reads,1,"a ready game skips the ROM read")
T.check(panel(again)["play-black"],"the installed runtime makes the cartridge playable")
runtime,launched=nil,nil
again:play("black",true)
local lost,errorText=panel(again)
T.check(not again._launchFade and not lost["play-black"] and errorText:find(reason,1,true),
  "losing the runtime after opening the panel replaces Play with recovery instructions")
-- An explicit --game + --rom also uses the importer, with an automatic
-- handoff after verification. Losing the runtime must keep the launcher up.
again:startLaunchRom(request.rom,"black",function(id) launched=id end)
while coroutine.status(again.worker)~="dead" do assert(coroutine.resume(again.worker)) end
T.check(again.ready.black and not again._handedOff and not launched,
  "an automatic launch without a runtime stops after successful import")
Importer.startPath = startPath
LaunchOptions.pendingTab = nil

local getOS,updateShortcuts = love.system.getOS,love.system.updateShortcuts
local shortcuts
love.system.getOS=function() return "Android" end
love.system.updateShortcuts=function(ids) shortcuts=ids end
Importer.syncAndroidShortcuts("black",again.ready)
T.eq(shortcuts[1],"black","Android shortcuts target Lua even when the compatibility runtime is missing")
runtime={android=true}
Importer.syncAndroidShortcuts("black",again.ready)
T.eq(shortcuts[1],"black","Android can launch Black with the runtime")
local _,androidHelp=panel(again)
T.check(androidHelp:find("Import .sav",1,true),"the Android panel explains in-game save import")
love.system.getOS,love.system.updateShortcuts=getOS,updateShortcuts

-- Exercise real discovery and writes against the test filesystem.
love.filesystem.write("mods/ds/manifest.json", [[
  {"id":"ds","name":"DS","api":3,"version":"1.0.0","entry":"main.lua","games":["gen4","black"]}
]])
love.filesystem.write("mods/other/manifest.json", [[
  {"id":"other","name":"Older games","api":3,"version":"1.0.0","entry":"main.lua","games":["all"]}
]])
again:_setModScope("black")
T.eq(again.modScope,"black","Black stays selected in Mods")
T.eq(#again.mods,1,"Black filters out wildcard mods")
T.eq(again.mods[1].id,"ds","explicit DS manifest appears")
T.eq(again:_cartCaptureCount("black"),0,"Black mods cannot become custom carts")
again:_toggleMod("ds",nil,"black")
T.eq(again.mods[1].enabled,false,"Black switch persisted")
again:_setModScope("heartgold")
T.eq(again.mods[1].enabled,true,"HeartGold stayed enabled")
again:_setAllMods(false)
again:_setModScope("black")
again:_setAllMods(true)
T.eq(again.mods[1].enabledByVersion.black,true,"bulk enable scopes to Black")
T.eq(again.mods[1].enabledByVersion.heartgold,false,"bulk enable preserved HeartGold")
again:_setModScope(nil)
again:_setAllMods(false)
again:_setModScope("black")
T.eq(again.mods[1].enabled,false,"all-games bulk disable includes DS targets")
T.finish()
