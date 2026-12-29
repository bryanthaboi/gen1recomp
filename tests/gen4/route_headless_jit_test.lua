-- luajit tests/gen4/route_headless_jit_test.lua
local T=require("tests.harness").suite("HeartGold headless route compiler")
local path="tests/drivers/heartgold_route/headless.lua"
for arch,want in pairs({arm64=1,arm=1,x64=0}) do
  local calls=0
  local env=setmetatable({jit={arch=arch,off=function() calls=calls+1 end},
    package={path=package.path},os=setmetatable({getenv=function() end},{__index=os})},{__index=_G})
  local ok,why=pcall(setfenv(assert(loadfile(path)),env))
  T.check(not ok and tostring(why):find("HEARTGOLD_PROFILE",1,true),arch.." stops before it plays")
  T.eq(calls,want,arch.." turns the compiler off "..want.." times")
end
T.finish()
