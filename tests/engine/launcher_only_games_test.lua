package.path = "./?.lua;./?/init.lua;" .. package.path

local T = require("tests.harness")
local check = T.check
love = love or require("tests.love_stub")
love.graphics.setLineJoin = love.graphics.setLineJoin or function() end
love.graphics.newShader = love.graphics.newShader or function() return {} end

local GameVersion = require("src.core.GameVersion")
local SecretGames = require("src.import.SecretGames")
local RomImporter = require("src.import.RomImporter")
local LauncherView = require("src.import.LauncherView")

local function listed(imp)
  local out = {}
  for _, g in ipairs(LauncherView.gameTabs(imp)) do
    out[#out + 1] = type(g) == "table" and g.id or g
  end
  return table.concat(out, " ")
end

local function newLauncher()
  local imp = RomImporter.new(function() end, { launcher = true })
  for _, v in ipairs(GameVersion.ORDER) do imp.ready[v] = true end
  return imp
end

SecretGames.unlock()
local every = listed(newLauncher())
check(every:find("red", 1, true) and every:find("heartgold", 1, true)
  and every:find("white", 1, true), "no switch: every game is listed: " .. every)

SecretGames.ONLY = { heartgold = true }
SecretGames.rev = SecretGames.rev + 1
local imp = newLauncher()
check(listed(imp) == "heartgold", "switch: one game is listed: " .. listed(imp))
check(imp.tab == "heartgold", "switch: the launcher opens on it: " .. tostring(imp.tab))
local rows = SecretGames.saves({ { version = "red" }, { version = "heartgold" } })
check(#rows == 1 and rows[1].version == "heartgold", "switch: the Box lists that game's saves only")
check(SecretGames.first(imp) == "heartgold", "switch: it is the first game")
check(not SecretGames.anyLocked(), "switch: a hidden game is not a locked one")
check(SecretGames.shown({}, "red"), "switch: outside the launcher nothing is hidden")
check(GameVersion.VERSIONS.heartgold.beta == true, "the listed game carries the beta tag")

SecretGames.ONLY = nil
SecretGames.rev = SecretGames.rev + 1
check(listed(newLauncher()) == every, "switch off: the full list is back")

T.finish("launcher_only_games")
