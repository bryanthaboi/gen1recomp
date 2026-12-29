-- luajit tests/gen4/random_seed_test.lua
-- New games differ between launches, but not for the test drivers.
local T=require("tests.harness").suite("HeartGold random seed")
love=love or {graphics={},image={},filesystem={},timer={},audio={},sound={}}
local Game4=require("src.core.Game4")
local Profile=require("src.core.game4.Profile")
local math_,getenv=love.math,os.getenv

-- The Trainer ID of a new game in a fresh process.
local function launch(seed,driver)
  love.math={random=function() return seed end,getRandomSeed=function() return seed end}
  os.getenv=function(name) if name=="POKEPORT_DRIVER" then return driver end return getenv(name) end
  math.randomseed(0)
  Game4.seed()
  return Profile.new(0,"Tester").trainerId
end
local ids,different={},0
for seed=1,20 do
  local id=launch(seed)
  if not ids[id] then ids[id],different=true,different+1 end
end
T.check(different>=19,"20 launches give "..different.." different Trainer IDs")
T.eq(launch(1,"route.lua"),launch(2,"route.lua"),"drivers always get the same one")
love.math,os.getenv=math_,getenv
T.finish()
