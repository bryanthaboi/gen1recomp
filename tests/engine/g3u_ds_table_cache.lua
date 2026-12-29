package.path = "./?.lua;./?/init.lua;" .. package.path
love = love or require("tests.love_stub")
local T = require("tests.harness")
local F = require("tests.engine._g3u_fixture")
local X = require("tests.engine._xgen_fixture")
local Table = require("src.battle.g3u.Table")
local Match = require("src.battle.g3u.Match")
local Scope = require("src.battle.g3u.Scope")
local Wire = require("src.battle.g3u.Wire")

local BATTLES = 30
local ran = false

local function fight(t, seed)
  local rnd = F.lcg(seed)
  local opts = { table = t, seed = seed * 7919,
    parties = { [0] = F.randomParty(t, rnd, 4), [1] = F.randomParty(t, rnd, 4) } }
  local a, b = Match.new(opts), Match.new(opts)
  a:start()
  b:start()
  for _ = 1, 500 do
    if a.phase == "over" then return true end
    local acts = {}
    if a.phase == "choose" then
      for seat = 0, 1 do acts[seat] = F.pick(a, seat, rnd) end
      a:submit(acts)
      b:submit(acts)
    else
      for seat = 0, 1 do
        if a:needs(seat) then
          local l = a:legalActions(seat)
          acts[seat] = l[rnd(#l)].index
        end
      end
      a:replace(acts)
      b:replace(acts)
    end
    if a:hash() ~= b:hash() then return false, "hash differs at turn " .. a.turn end
  end
  return false, "battle did not end"
end

for _, version in ipairs({ "firered", "heartgold", "black" }) do
  local data = X.real(version)
  if data then
    ran = true
    local t, why = Table.build(data)
    T.check(t ~= nil, version .. ": builds a Gen 3 table (" .. tostring(why) .. ")")
    if t then
      T.check(Table.validate(t, 3), version .. ": the table is valid")
      T.eq(#t.illegal, 0, version .. ": every Gen 3 move can be used")
      T.check(Wire.size(Wire.table(t)) <= Wire.MAX_TABLE3_BYTES, version .. ": the table fits in one message")
      local before = #Scope.trips
      for seed = 1, BATTLES do
        local called, ok, err = pcall(fight, t, seed)
        T.check(called and ok, ("%s: battle %d stays in step (%s)"):format(version, seed, tostring(called and err or ok)))
      end
      T.eq(#Scope.trips, before, version .. ": nothing outside the rules is reached")
    end
  end
end

if not ran then
  print("[skip] g3u_ds_table: no Gen 3 to 5 import")
  os.exit(0)
end
T.finish("g3u_ds_table")
