-- BLACK_ROM=/path/to/your.nds luajit tests/gen5/test_black_club.lua
package.path = "./?.lua;./?/init.lua;" .. package.path
love = require("tests.love_stub")
local T = require("tests.harness").suite("Black Wi-Fi Club")
local Friends = require("src.online.global.Friends")
local State = require("src.online.global.State")

local p, writes, answer = {}, 0, nil
local terminal = { save = function() return p end, write = function() writes = writes + 1 return true end }
function terminal:call(route, body)
  self.route, self.body = route, body
  return answer, not answer and "offline" or nil
end
local friends = Friends.new(terminal, 5, {})
local pair, code = ("a"):rep(32), "123456789012"
local function kaz(more)
  local one = { code = code, both = true, pair = pair, name = "KAZ", gender = 0, here = true, look = 3 }
  for key, value in pairs(more or {}) do one[key] = value end
  return { code = "000011112222", friends = { one, { code = "999999999999", both = false } } }
end
answer = kaz({ doing = { act = "battle", rule = 5, only = true } })
local list = friends:list(1, { bank = 1 })
T.eq(#list, 2, "both friends are listed")
T.eq(list[1].doing.rule, 5, "with what they wait for")
T.eq(list[2].name, nil, "and nothing of one who has not registered the player")
T.eq(State.of(p).friends.code, "000011112222", "the own code is kept")
T.eq(writes, 1, "and written")
friends:list(1, {})
T.eq(writes, 1, "the same answer is not written again")
friends:played(pair, "wins", { year = 2026, month = 12, day = 29 })
T.eq(friends:find(code).wins, 1, "a win counts")
friends:list(1, {})
T.eq(friends:find(code).wins, 1, "and stays")
T.eq(State.valid(p.globalTerminal, function() return true end), true, "what is kept is sound")
for what, bad in pairs({ name = 5, pair = "x", gender = 7 }) do
  answer = kaz({ [what] = bad })
  T.eq(friends:list(), nil, "a bad " .. what .. " is refused")
end
answer = kaz({ doing = { act = "battle", rule = 99 } })
T.eq(friends:list()[1].doing, nil, "an unknown rule is left out")
p.globalTerminal.friends.list[1].wins = -1
T.eq(State.valid(p.globalTerminal, function() return true end), false, "a broken record is found")

local rom = os.getenv("BLACK_ROM")
if not rom then T.finish() return end
local file = assert(io.open(rom, "rb"))
local cart = require("src.import.gen5.Cart").open(file:read("*a"))
file:close()
local Matchup = require("src.core.game5.global.Matchup")
local Regulation = require("src.core.game5.battle.Regulation")
for rule = 0, 7 do
  local own = Regulation.read(cart, Matchup.friendly(rule))
  T.eq(own.format, Regulation.read(cart, Matchup.friendly(rule % 4)).format, "rule " .. rule .. " has its format")
  T.eq(own.level == 50, rule > 3, "and only the flat rule evens out the levels")
end
local Cast = require("tests.gen5._black_matchup")
local Caps = require("src.online.union.Caps")
local g = Cast.game(cart, "ANN", { 495, 498, 501, 504 }, function() return true end)
g.pick = function() return 1 end
local mods = Caps.gameplayMods
Caps.gameplayMods = function() return { "mod" } end
T.eq(Matchup.gather(g, 0), nil, "a mod that changes battles keeps the player out")
Caps.gameplayMods = mods
local own, team, mine = Matchup.gather(g, 0)
T.eq(own and #team == 4 and #mine == 4, true, "without one the whole team goes in")
T.finish()
