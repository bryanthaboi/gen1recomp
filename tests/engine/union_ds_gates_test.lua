package.path = "./?.lua;./?/init.lua;" .. package.path
love = love or require("tests.love_stub")
local T = require("tests.harness")
local Badge = require("src.online.union.Badge")
local Caps = require("src.online.union.Caps")
local Participant = require("src.online.union.Participant")
local Personality = require("src.online.xgen.Personality")
local Protocol2 = require("src.online.Protocol2")
local Txn = require("src.online.union.TradeTxn")
local WireLink = require("src.link.Wire")

T.check(Badge.DIGITS[4] and Badge.STYLES[5], "Gen 4 and 5 have a badge")
T.eq(Participant.badgeDigit({ gen = 5, game = "black" }), 5, "a Black player gets a 5")
T.eq(Participant.badgeDigit({ gen = 4, game = "heartgold" }), 4, "a HeartGold player gets a 4")

local row = { { version = "black", fp = "abcd" } }
local wire = WireLink.caps({ proto = 1, policy = 1, gens = { ["5"] = row } })
T.check(Caps.has(wire, 5, "black", "abcd") and not Caps.empty(wire), "a Gen 5 import crosses the wire")

local level = Protocol2.XGEN
local ctx = { version = "black", vanillaFingerprint = "abcd", gameplayMods = false }
Protocol2.XGEN = 1
T.check(Caps.empty(Caps.compute(ctx)), "a server of level 1 is never told about Gen 5")
Protocol2.XGEN = 2
T.check(Caps.has(Caps.compute(ctx), 5, "black", "abcd"), "a server of level 2 is")
Protocol2.XGEN = level

local function gender(pid) return pid % 256 < 127 and 1 or 0 end
for seed = 1, 40 do
  local want = { nature = seed % 25, gender = seed % 2, shiny = seed % 3 == 0 }
  local pid = Personality.find(seed * 7919, 1234, 4321, want, gender)
  local low, high = pid and pid % 65536, pid and math.floor(pid / 65536)
  local xor = pid and require("bit").bxor(low, high, 1234, 4321)
  T.check(pid and pid % 25 == want.nature and gender(pid) == want.gender and (xor < 8) == want.shiny,
    "personality " .. seed .. " keeps nature, gender and colors")
end

local mon = { id = 25, level = 5, ivs = { 1, 2, 3, 4, 5, 6 }, nature = 3, gender = 1, moves = {}, hp = 3, maxHp = 20 }
local boxed = { id = 19, level = 5, ivs = { 6, 5, 4, 3, 2, 1 }, nature = 4, gender = 0, moves = {} }
local game = { player = { version = "black", trainerId = 77, name = "HILDA", gender = "girl",
  party = { mon }, boxes = { [3] = { [9] = boxed } } },
  battle = { data = { cart = { version = "black" } } } }
local adapter = Txn.newAdapter(game, "black")
local owned = adapter:owned()
T.eq(#owned, 2, "the party and a sparse Box are both offered")
T.check(owned[2] and owned[2].ref.box == 3 and owned[2].ref.index == 9, "a Box Pokemon keeps its place")
local rec = adapter:pack(mon)
T.check(rec.otId == 77 and rec.otName == "HILDA" and rec.otGender == 1, "an own Pokemon leaves with its Trainer")
T.eq(rec.origin, 21, "an own Pokemon leaves with its game")
T.check(rec.hp == nil and mon.otId == nil, "the original is not changed")
T.check(Txn.identityOf(5, rec) ~= Txn.identityOf(5, adapter:pack(boxed)), "two Pokemon are told apart")
T.finish("union_ds_gates")
