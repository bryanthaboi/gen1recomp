package.path = "./?.lua;./?/init.lua;" .. package.path
local T = require("tests.harness").suite("ds_online_tally")
local Tally = require("src.online.global.Tally")

local black = {}
Tally.battle(5, black, "far", "win")
Tally.battle(5, black, "far", "gone")
Tally.battle(5, black, "far", "draw")
Tally.battle(5, black, "far", "void")
Tally.battle(5, black, "near", "lose")
Tally.battle(5, black, "near", "draw")
Tally.trade(5, black, "near")
Tally.trade(5, black, "far")
Tally.trade(5, black, "talk")
local got = black.services.postgame.records
local want = { [12] = 1, [13] = 2, [15] = 1, [16] = 1, [17] = 3, [18] = 2, [20] = 1, [90] = 1 }
for id = 0, 255 do
  if want[id] or got[id] then T.eq(got[id], want[id], "Black's record " .. id) end
end

local gold = { records = {} }
Tally.battle(4, gold, "far", "won")
Tally.battle(4, gold, "near", "lost")
Tally.battle(4, gold, "near", "broken")
Tally.trade(4, gold, "near")
Tally.trade(4, gold, "far")
want = { ["20"] = 1, ["21"] = 1, ["23"] = 1, ["25"] = 1, ["26"] = 1, ["27"] = 1 }
for id = 0, 148 do
  id = tostring(id)
  if want[id] or gold.records[id] then T.eq(gold.records[id], want[id], "HeartGold's record " .. id) end
end

T.finish()
