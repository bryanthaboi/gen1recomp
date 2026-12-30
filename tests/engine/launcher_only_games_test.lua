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
  and every:find("white", 1, true), "nothing hidden: every game is listed: " .. every)

package.loaded["src.import.SecretGames"] = nil
SecretGames.HIDDEN = require("src.import.SecretGames").HIDDEN
package.loaded["src.import.SecretGames"] = SecretGames
SecretGames.rev = SecretGames.rev + 1
local imp = newLauncher()
check(listed(imp) == "red blue yellow gold silver crystal firered leafgreen ruby sapphire emerald "
  .. "heartgold soulsilver black white", "release: Gen 1 to 3 and four DS games are listed: " .. listed(imp))
check(imp.tab == "red", "release: the launcher opens on the first game: " .. tostring(imp.tab))
local rows = SecretGames.saves({ { version = "red" }, { version = "heartgold" },
  { version = "soulsilver" }, { version = "black" }, { version = "white" } })
check(#rows == 5, "release: the Box lists the saves of every game")
check(not SecretGames.anyLocked(), "release: a hidden game is not a locked one")
check(SecretGames.shown({}, "white"), "release: outside the launcher nothing is hidden")
for _, id in ipairs({ "heartgold", "soulsilver", "black", "white" }) do
  check(GameVersion.VERSIONS[id].beta == true, id .. " carries the beta tag")
end

SecretGames.HIDDEN = { soulsilver = true, white = true }
SecretGames.rev = SecretGames.rev + 1
check(listed(newLauncher()) == "red blue yellow gold silver crystal firered leafgreen ruby sapphire emerald heartgold black",
  "a hidden game is left out")
rows = SecretGames.saves({ { version = "red" }, { version = "soulsilver" }, { version = "black" } })
check(#rows == 2 and rows[1].version == "red" and rows[2].version == "black",
  "the Box lists the saves of listed games only")

SecretGames.HIDDEN = {}
SecretGames.rev = SecretGames.rev + 1
check(listed(newLauncher()) == every, "nothing hidden: the full list is back")

T.finish("launcher_only_games")
