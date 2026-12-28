-- Small synthetic DS drop. Exercise the real game selector, scanner, manifest
-- dispatch, import publication and cache invalidation without a ROM.
love = require("tests.love_stub")
local T = require("tests.harness").suite("Black launcher")
local Version = require("src.core.GameVersion")
local info = Version.info("black")
T.eq(info.romSize,256*1024*1024,"English Black cartridge size")
local data = ("x"):rep(12).."IRBO"..("x"):rep(112)
info.romSize = #data
local f = assert(io.open(info.manifest,"rb"))
love.filesystem.write(info.manifest,f:read("*a"))
f:close()
love.data = {
  hash=function(_,bytes) return bytes==data and info.sha1 or ("0"):rep(40) end,
  encode=function(_,_,hash) return hash end,
}
local Importer = require("src.import.RomImporter")
local View = require("src.import.LauncherView")
local CacheFs = require("src.import.CacheFs")
local Cart = require("src.import.gen5.Cart")
local launched
local imp = Importer.new(function(id) launched=id end,
  {launcher=true,initialTab="heartgold",reduceMotion=true})
T.eq(imp.romName.black,"pokemon_black.nds","DS file extension")
imp:startData(data:sub(1,16),"bad.nds")
T.eq(imp.tab,"black","IRBO errors are shown on the Black tab")
T.eq(imp.errorVersion,"black","truncated drop")
imp:startData(("0"):rep(#data),"other.nds")
T.check(imp.detail:find("SHA-1",1,true),"header cannot replace hash verification")
T.eq(View.currentGame(imp).id,"black","launcher selects Black")
for _,tab in ipairs(View.gameTabs(imp,true)) do
  T.neq(tab.id,"black","preview excluded from supported mod games")
end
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
        assert(CacheFs.write(path,"fixture"))
        progress(i,#Cart.files,"test",i,#Cart.files)
      end
    end}
  end,
}
imp:choose("black")
while coroutine.status(imp.worker)~="dead" do assert(coroutine.resume(imp.worker)) end
T.check(Importer.isReady("black"),"ready after complete cache publication")
T.eq(launched,nil,"launcher import waits for Play")
imp:gamepadpressed(nil,"start")
T.eq(launched,"black","Start launches Black")
for _,path in ipairs({"a/0/7/3","a/0/7/5","a/1/2/9"}) do
  local cached=Version.cachePrefix("black")..Cart.fileFor(path)
  love.filesystem.remove(cached)
  T.check(not Importer.isReady("black"),"re-import a cache missing animation data "..path)
  love.filesystem.write(cached,"fixture")
end
love.filesystem.remove(Version.cachePrefix("black")..Cart.fileFor(Cart.sound))
T.check(not Importer.isReady("black"),"missing audio invalidates an otherwise ready cache")

-- A desktop launcher shortcut can supply a ROM and still wait for Play.
local LaunchOptions = require("src.core.LaunchOptions")
local request = LaunchOptions.resolveRequest({
  "--launcher", "--game=black", "--rom=Pokemon Black.nds",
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
Importer.startPath = startPath
LaunchOptions.pendingTab = nil
T.finish()
