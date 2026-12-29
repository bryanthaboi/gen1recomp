-- Exercise real discovery without using the developer's builds or environment.
local T = require("tests.harness").suite("Black runtime discovery")
local files, env = {}, {}
local source, base, platform = "/checkout", "/", "OS X"
local sandbox = setmetatable({
  love = {
    system = { getOS = function() return platform end },
    filesystem = {
      getSource = function() return source end,
      getSourceBaseDirectory = function() return base end,
    },
  },
  jit = { os = "OSX", arch = "arm64" },
  os = { getenv = function(key) return env[key] end },
  io = { open = function(path)
    if files[path] then return { read = function() return files[path] end, close = function() end } end
  end },
}, { __index = _G })
local function client()
  local chunk = assert(loadfile("src/core/game5/native/Client.lua"))
  setfenv(chunk, sandbox)
  return chunk()
end
local function install(path, protocol)
  files[path.."/wire.h"] = protocol
  files[path.."/black-core"] = "core"
  files[path.."/libblack.dylib"] = "client"
end
local suffix = "/black-runtime/osx-arm64"
local standalone = source.."/dist/Black-Unova"..suffix
local combined = source.."/dist/Johto-Unova"..suffix
files[source.."/scripts/build_black.py"] = "build"
files[source.."/src/core/game5/native/wire.h"] = "current"
local missing, why = client().locate()
T.check(not missing and why:find("build_black.py",1,true), "missing worker explains the source build")
install(standalone, "old")
T.check(not client().locate(), "a stale build cannot run")
install(combined, "current")
local paths = assert(client().locate())
T.eq(paths.core, combined.."/black-core", "combined build works alongside a stale standalone build")
T.eq(paths.lib, combined.."/libblack.dylib", "client and worker come from the same directory")
install(standalone, "current")
T.eq(client().locate().core, standalone.."/black-core", "prefer the local standalone build")
files[standalone.."/libblack.dylib"] = nil
T.eq(client().locate().core, combined.."/black-core", "skip incomplete builds")
install(source..suffix, "current")
T.eq(client().locate().core, source..suffix.."/black-core", "support a checkout with an adjacent runtime")

source, base = "/bundle/Johto-Unova.love", "/bundle"
missing, why = client().locate()
T.check(not missing and why:find("black-runtime",1,true), "package needs its own runtime")
install(base..suffix, "current")
T.eq(client().locate().core, base..suffix.."/black-core", "package runs its adjacent worker")
env.POKEPORT_BLACK_RUNTIME = "relative"
T.check(not client().locate(), "reject relative runtime overrides")
env.POKEPORT_BLACK_RUNTIME = "/custom"
install("/custom")
T.eq(client().locate().core, "/custom/black-core", "respect explicit development runtime")

platform = "Android"
env.POKEPORT_ANDROID_LIB_DIR = "/app/lib"
T.check(not client().locate(), "Android never starts a desktop worker")
files["/app/lib/libblackcore.so"], files["/app/lib/libblack.so"] = "core", "client"
paths = assert(client().locate())
T.check(paths.android and paths.core == "/app/lib/libblackcore.so", "Android uses its packaged libraries")
T.finish()
