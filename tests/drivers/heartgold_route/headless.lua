-- Plays the route driver without LÖVE, a window or a guest: the real game
-- logic, scripts, battles and saves, with nothing drawn and no sound. Use it
-- to find mistakes in seconds. It proves nothing about what is on screen, so
-- scripts/heartgold-orb/route.sh stays the test that counts.
--
--   HEARTGOLD_ROM=... HEARTGOLD_PROFILE=<new empty folder> \
--     luajit tests/drivers/heartgold_route/headless.lua gym south azalea ...
--
-- The folder holds the saves afterwards. The other HEARTGOLD_ settings of
-- heartgold_route.lua work here too. Runs each phase as a new process.
-- HEARTGOLD_DRAW=20 runs the drawing code every 20 frames, onto nothing. It
-- finds screens that end the game, not wrong pictures. HEARTGOLD_DUAL=1 plays
-- with two screens.
package.path="./?.lua;./?/init.lua;"..package.path
-- love2d 11.5 src/modules/love/jitsetup.lua:68
if jit and (jit.arch=="arm64" or jit.arch=="arm") then jit.off() end
-- HEARTGOLD_OPEN plays on into regions that are still closed.
if os.getenv("HEARTGOLD_OPEN") then require("tests.gen4.support.regions") end
local profile=assert(os.getenv("HEARTGOLD_PROFILE"),"Set HEARTGOLD_PROFILE to a folder for the saves")
local phase=os.getenv("HEARTGOLD_PHASE")

local function read(path) local f=io.open(path,"rb");if f then local s=f:read("*a");f:close();return s end end
local function quote(path) return "'"..path:gsub("'","'\\''").."'" end
local files={}
function files.getInfo(path)
  local f=io.open(profile.."/"..path,"rb")
  if not f then return nil end
  local size=f:read(0) and f:seek("end")
  f:close()
  if not size and not f then return nil end
  return {type=size and "file" or "directory",size=size or 0,modtime=0}
end
function files.read(kind,path)
  local s=read(profile.."/"..(path or kind))
  if s then return s,#s end
  return nil,"missing"
end
function files.write(path,data)
  local f=io.open(profile.."/"..path,"wb")
  if not f then return false,"cannot write" end
  f:write(data);f:close()
  return true
end
function files.createDirectory(path) return os.execute("mkdir -p "..quote(profile.."/"..path))==0 end
function files.remove(path) return os.remove(profile.."/"..path)~=nil end
function files.getDirectoryItems(path)
  local list,p={},io.popen("ls -1 "..quote(profile.."/"..path).." 2>/dev/null")
  for name in p:lines() do list[#list+1]=name end
  p:close()
  return list
end
function files.getIdentity() return "heartgold-test-headless" end
function files.getSaveDirectory() return profile end
function files.getSource() return "." end
function files.getSourceBaseDirectory() return "." end
function files.isFused() return false end
function files.load(path) return loadfile(profile.."/"..path) end

local version=os.getenv("HGSS_GAME") or "heartgold"
assert(version=="heartgold" or version=="soulsilver","HGSS_GAME must be heartgold or soulsilver")
require("src.core.GameVersion").set(version)
local checkpoints=require("tests.drivers.heartgold_route.checkpoints")
if not phase then
  assert(#arg>0,"Name the phases to play")
  for i,name in ipairs(arg) do
    assert(name:match("^%w+$"),"Invalid phase")
    local began,before=os.time(),checkpoints.read(files)
    local code=os.execute(("HEARTGOLD_PHASE=%s %s luajit %s"):format(name,
      i>1 and "HEARTGOLD_OLDER_SAVE=" or "",quote(arg[0])))
    if code~=0 and code~=true then print("FAIL "..name);os.exit(1) end
    checkpoints.verify(before,checkpoints.read(files),name)
    print("PASS "..name.." ("..os.time()-began.." s)")
  end
  return
end

-- Anything on the graphics side answers every call with itself or a size.
local thing
local pixels=require("ffi").new("uint8_t[?]",4*1024*1024)
thing=setmetatable({},{__index=function(_,name)
  if name=="getFFIPointer" or name=="getPointer" then return function() return pixels end end
  if name=="getSize" then return function() return 4*256*192 end end
  if name=="getPixel" then return function() return 1,1,1,1 end end
  if name=="getDimensions" then return function() return 256,192 end end
  if name=="getWidth" or name=="getHeight" then return function() return 256 end end
  if type(name)=="string" and name:match("^is") then return function() return false end end
  return function() return thing end
end})
local function quiet() return setmetatable({},{__index=function() return function() end end}) end
local graphics=setmetatable({getDimensions=function() return 1024,768 end,getWidth=function() return 1024 end,
  getHeight=function() return 768 end,getColor=function() return 1,1,1,1 end,
  newTransform=function() return thing end,transformPoint=function(x,y) return x,y end,
  inverseTransformPoint=function(x,y) return x,y end,getScissor=function() end,
  getSystemLimits=function() return {multicanvas=1} end,getSupported=function() return {} end,
  getCanvasFormats=function() return {} end},
  {__index=function(_,name) return name:match("^new") and function() return thing end or function() end end})
love={graphics=graphics,filesystem=files,image={newImageData=function() return thing end},
  window=setmetatable({getMode=function() return 1024,768,{} end,getDPIScale=function() return 1 end},
    {__index=function() return function() end end}),
  audio=quiet(),sound=quiet(),mouse=quiet(),touch={getTouches=function() return {} end},
  keyboard={isDown=function() return false end},joystick={getJoysticks=function() return {} end},
  system={getOS=function() return "Linux" end},event={quit=function() end},
  timer={getTime=os.clock,getDelta=function() return 1/60 end},math={random=math.random,newTransform=function() return thing end},data=quiet(),
  getVersion=function() return 11,5,0 end}

local name=version:upper().."_ROM"
local rom=assert(read(assert(os.getenv(name),"Set "..name)),"No ROM")
local Cart=require("src.import.gen4.Cart")
Cart.cached=function(id) assert(id==version);return Cart.open(rom,id) end
-- Exercise the gift menus offline with the same event catalog as the menu
-- tests. Live offers depend on the date and may not include a given event.
local feed=require("src.online.GiftFeed")
feed.fetch=function(id) assert(id==version);return {status="ok"} end
feed.poll=function() return "ok",require("src.core.game4.MysteryGift").list end
-- Silence that still knows whether the radio plays.
package.loaded["src.core.game4.Audio"]={new=function()
  local function off(self) self.radio=nil;return false end
  return setmetatable({play=off,stopMusic=off},{__index=function(_,name)
    if name~="radio" and name~="song" and name~="override" then return function() return false end end
  end})
end}
local real=os.getenv
os.getenv=function(name) return name=="POKEPORT_IDENTITY" and "heartgold-test-headless" or name~="HEARTGOLD_CAPTURES" and real(name) or nil end

local Game=require("src.core.Game4").new(version)
Game:load()
local every,frame=tonumber(real("HEARTGOLD_DRAW") or 0),0
if real("HEARTGOLD_DUAL")=="1" then Game.options.dualScreen=true Game:applyOptions() end
local driver=coroutine.create(dofile("tests/drivers/heartgold_route.lua"))
while true do
  local ok,message=coroutine.resume(driver,Game)
  if not ok then print("driver error: "..debug.traceback(driver,message));os.exit(1) end
  if coroutine.status(driver)=="dead" then break end
  Game:update(1/60)
  frame=frame+1
  if every>0 and frame%every==0 and not Game.quitting then
    local ok,why=xpcall(Game.draw,debug.traceback,Game)
    if not ok then print("drawing error: "..tostring(why));os.exit(1) end
  end
end
