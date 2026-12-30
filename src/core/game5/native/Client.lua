-- Transport for the Aletheia game loop. The Lua host sends a DS input
-- sample for every tick and owns both displays, audio playback and timing.
-- The native worker only ever sees its private socket, never a TCP port.
local Client = {}
local bit=require("bit")
Client.__index = Client
local ffi, C
local pending="gen5/black/first-launch.bin"
local home="saves/black/full"

-- Only the worker validates and switches saves. The launcher can identify
-- the selected file without opening it or reading legacy saves.
function Client.selectedSave()
  local fs=love.filesystem
  local dir=home.."/saves/"
  local id=tonumber(fs.read(dir.."slot.txt",16) or "") or 1
  if id<1 or id%1~=0 then return end
  local file=fs.getInfo(dir..(id==1 and "pokeblack.sav" or "slots/save"..id..".sav"),"file")
  if file and file.size==524288 then return id,dir end
end

local function readable(path)
  if type(path)~="string" or path:sub(1,1)~="/" then return false end
  local file=io.open(path,"rb")
  if not file then return false end
  file:close()
  return true
end

local function platform()
  if not jit or (jit.os~="OSX" and jit.os~="Linux") then return end
  return jit.os:lower().."-"..jit.arch,jit.os=="OSX" and ".dylib" or ".so"
end

local function installed(root,ext)
  return readable(root.."/black-core") and readable(root.."/libblack"..ext)
end

local function header(path)
  local file=io.open(path,"rb")
  if not file then return end
  local bytes=file:read("*a")
  file:close()
  return bytes
end

-- Check the transport header once per checkout, outside the draw loop.
-- An incomplete or older standalone build must not hide a matching bundle.
local checkedSource,buildRoot
local function sourceBuild(source,target,ext)
  if checkedSource==source then return buildRoot end
  checkedSource,buildRoot=source,nil
  if not readable(source.."/scripts/build_black.py") then return end
  local expected=header(source.."/src/core/game5/native/wire.h")
  if not expected then return end
  for _,bundle in ipairs({"Black-Unova","Johto-Unova"}) do
    local root=source.."/dist/"..bundle.."/black-runtime/"..target
    if installed(root,ext) and header(root.."/wire.h")==expected then
      buildRoot=root
      return root
    end
  end
end

-- Only use explicit paths in the installation or source tree. Never
-- search a mounted cart, save overlay, mod directory or loader path.
function Client.locate()
  if love and love.system and love.system.getOS and love.system.getOS()=="Android" then
    local dir=os.getenv("POKEPORT_ANDROID_LIB_DIR")
    if dir and dir:sub(1,1)=="/" then
      local core,lib=dir.."/libblackcore.so",dir.."/libblack.so"
      if readable(core) and readable(lib) then return {core=core,lib=lib,android=true} end
    end
    return nil,"Black requires the Android build with the Black runtime. Install the HeartGold + Black APK."
  end
  local target,ext=platform()
  if not target then return nil,"The Black runtime is unavailable on this platform." end
  local root=os.getenv("POKEPORT_BLACK_RUNTIME")
  if root and root~="" then
    if not installed(root,ext) then
      return nil,"Set POKEPORT_BLACK_RUNTIME to the absolute path of a complete Black runtime, then restart."
    end
  else
    local fs=love and love.filesystem
    if not (fs and fs.getSource and fs.getSourceBaseDirectory) then
      return nil,"Set POKEPORT_BLACK_RUNTIME to the absolute path of the Black runtime."
    end
    local source=fs.getSource()
    local packaged=source:match("%.love$") or (fs.isFused and fs.isFused())
    local base=packaged and fs.getSourceBaseDirectory() or source
    root=base.."/black-runtime/"..target
    if not installed(root,ext) then
      if packaged then
        return nil,"Black runtime missing. Open the complete Unova package with black-runtime beside the .love file."
      end
      root=sourceBuild(source,target,ext)
      if not root or not installed(root,ext) then
        return nil,"Black needs a matching runtime. Run python3 scripts/build_black.py and restart the launcher."
      end
    end
  end
  return {core=root.."/black-core",lib=root.."/libblack"..ext}
end

local function bind()
  ffi=require("ffi")
  if not pcall(ffi.typeof,"BlackFrame") then
    local path="src/core/game5/native/wire.h"
    local header
    if love and love.filesystem then header=assert(love.filesystem.read(path))
    else
      local f=assert(io.open(path,"rb"))
      header=f:read("*a")
      f:close()
    end
    ffi.cdef(header)
  end
  C=ffi.C
  return C
end
Client.bind=bind

function Client.new(paths,screens)
  bind()
  local lib=ffi.load(paths.lib)
  assert(lib.black_protocol()==C.BLACK_PROTOCOL,"Black runtime version mismatch")
  local self=setmetatable({
    lib=lib, input=ffi.new("BlackInput"), frame=ffi.new("BlackFrame"),
    sound=ffi.new("int16_t[?]",C.BLACK_SAMPLES*2),
    extra=ffi.new("uint8_t[?]",C.BLACK_EXTRA),
    top=screens and screens[1]:getPointer() or ffi.new("uint8_t[?]",C.BLACK_SCREEN),
    bottom=screens and screens[2]:getPointer() or ffi.new("uint8_t[?]",C.BLACK_SCREEN),
    screens=screens, paths=paths, busy=false,
  },Client)
  assert(self:open(paths.resume))
  self.input.protocol=C.BLACK_PROTOCOL
  self.input.music,self.input.effects=7,7
  self.input.flags=C.BLACK_VIDEO
  return self
end

function Client:open(resume)
  local lib,paths=self.lib,self.paths
  local connection=lib.black_open(paths.core,paths.profile,paths.data,
    not resume and paths.rom or nil,paths.log,resume and 1 or 0)
  if connection==nil then return nil,"Could not start the Black game core" end
  self.handle=ffi.gc(connection,function(h) lib.black_close(h) end)
  return true
end

function Client:send()
  assert(self.handle and not self.busy,"Black frame already pending")
  if self.lib.black_send(self.handle,self.input)~=0 then return nil,"Core input closed" end
  self.busy=true
  return true
end

function Client:receive(wait)
  assert(self.busy and self.handle,"No Black frame pending")
  local status=self.lib.black_receive(self.handle,self.frame,self.top,self.bottom,
    self.sound,self.extra,wait or 0)
  if status==0 then return false end
  self.busy=false
  if status<0 then return nil,status==-2 and "Black protocol mismatch" or "Core stopped" end
  if self.paths.pending then
    -- The first valid frame confirms the worker finished extracting the ROM.
    -- Never remove a kept ROM, the file chosen by the user or a failed import.
    love.filesystem.remove(pending)
    self.paths.pending=nil
  end
  -- A complete reload must restart the game's thread, its vblank scheduler
  -- and all overlays together. Only the core can authorise a validated save.
  local action=self.frame.save_status
  if action==-5 then return nil,"Could not finish saving before reset." end
  if action==3 or action==4 then
    -- A game-initiated reset (e.g. Subway Rest) boots the title screen.
    -- F2 alone continues immediately. The cartridge is already extracted.
    self:close()
    self.paths.rom=nil
    self.input.radio_size=0
    return self:open(action==3)
  end
  return true
end

function Client:inspect()
  return ffi.string(self.extra,self.frame.extra-self.frame.radio_size)
end

-- Call after both workers have finished the previous frame. Only the
-- private DS radio messages cross between them, never another profile's
-- input, memory or files.
function Client:link(peer)
  local f=peer.frame
  local length=f.radio_size
  assert(length<=C.BLACK_RADIO and length<=f.extra,"Invalid DS radio packet")
  self.input.radio_size=length
  if length>0 then ffi.copy(self.input.radio,peer.extra+f.extra-length,length) end
  self.input.flags=bit.bor(self.input.flags,C.BLACK_LOCAL)
end

function Client:card(data)
  assert(type(data)=="string" and #data==204,"Expected one Gen 5 Wonder Card")
  ffi.copy(self.input.card,data,204)
end

function Client:importPath(path)
  if type(path)~="string" or not path:lower():match("^/.*%.sav$") or path:find("%z")
      or #path>=ffi.sizeof(self.input.save_path) then return false end
  ffi.copy(self.input.save_path,path,#path+1)
  return true
end

function Client:close()
  if self.handle then
    self.lib.black_close(ffi.gc(self.handle,nil))
    self.handle=nil
    self.busy=false
  end
end

local function extracted(dir)
  return readable(dir.."/eidos_manifest.json") and readable(dir.."/header.bin")
    and readable(dir.."/data/wb_sound_data.sdat")
end

-- Android's document picker writes one scratch file shared by every game.
-- Move the verified pick out of its way before the next game is imported.
-- The optional "Keep copy" decision is independent of the worker's first boot.
function Client.stageAndroidRom(name,data)
  local fs=love.filesystem
  local base=fs.getSaveDirectory().."/"
  if extracted(base.."gen5/black/extract") then return end
  assert(fs.createDirectory("gen5/black"),"Cannot create Black import folder")
  local file=name=="picked_rom.gb" and fs.getInfo(name,"file")
  if file and file.size==#data and os.rename(base..name,base..pending) then return pending end
  -- A ZIP pick contains the original archive. Only stage the verified .nds.
  local tmp=pending..".tmp"
  if not fs.write(tmp,data) or not os.rename(base..tmp,base..pending) then
    fs.remove(tmp)
    error("Could not prepare Black for first launch. Check free space and import again.")
  end
  return pending
end

-- The ROM remains private to this computer. Eidos verifies it and extracts
-- the files once. None of the user's carts or saves belong in the .love.
function Client.prepare(paths,rom)
  local fs=love.filesystem
  local extract="gen5/black/extract"
  local base=fs.getSaveDirectory().."/"
  assert(fs.createDirectory(home) and fs.createDirectory("gen5/black"),
    "Could not create Black game folders")
  paths.profile=base..home
  paths.data=base..extract
  paths.log=paths.profile.."/session.log"
  if paths.android and readable(base..pending) then paths.pending=true end
  if not extracted(paths.data) then
    local sources=require("src.import.RomSources")
    local known=sources.get("black")
    local saved=known and known.path
    if known and known.kept and saved==sources.keptPath("black") then saved=base..saved end
    rom=sources.absolute(rom or os.getenv("POKEPORT_IMPORT_ROM"))
    if not readable(rom) then rom=saved end
    if not readable(rom) and paths.pending then rom=base..pending end
    if not readable(rom) then return nil,"Re-import the original Black .nds file in the launcher." end
    paths.rom=rom
  end
  return paths
end
return Client
