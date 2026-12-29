package.path = "./?.lua;./?/init.lua;" .. package.path
love = love or require("tests.love_stub")
local T = require("tests.harness").suite("Union battle table order")
local F = require("tests.engine._g3u_fixture")
local L = require("tests.support.g3u_loopback")
local Match = require("src.battle.g3u.Match")
local Table = require("src.battle.g3u.Table")

local plain, mix = pairs, L.lcg(99)
local mixed = 0

local function shuffled(t)
  local keys = {}
  for k in plain(t) do keys[#keys + 1] = k end
  for i = #keys, 2, -1 do
    local j = mix(i)
    keys[i], keys[j] = keys[j], keys[i]
  end
  if #keys > 1 then mixed = mixed + 1 end
  local i = 0
  return function()
    while i < #keys do
      i = i + 1
      if t[keys[i]] ~= nil then return keys[i], t[keys[i]] end
    end
  end
end

local function reordered(f, ...)
  _G.pairs = shuffled
  local ok, a, b = pcall(f, ...)
  _G.pairs = plain
  if not ok then error(a, 0) end
  return a, b
end

local function battle(t, seed)
  local rnd = F.lcg(seed)
  local parties = { [0] = F.randomParty(t, rnd, rnd(4)), [1] = F.randomParty(t, rnd, rnd(4)) }
  local opts = { table = t, parties = parties, seed = seed * 7919 }
  local a, b = Match.new(opts), reordered(Match.new, opts)
  a:start()
  reordered(b.start, b)
  for _ = 1, 600 do
    if a.phase ~= b.phase then return "phase at turn " .. a.turn end
    if a.phase == "over" then return a.result.outcome ~= b.result.outcome and "result" or nil end
    if a.phase == "choose" then
      local acts = { [0] = F.pick(a, 0, rnd), [1] = F.pick(a, 1, rnd) }
      a:submit(acts)
      reordered(b.submit, b, acts)
    else
      local picks = {}
      for seat = 0, 1 do
        if a:needs(seat) then
          local l = a:legalActions(seat)
          picks[seat] = l[rnd(#l)].index
        end
      end
      a:replace(picks)
      reordered(b.replace, b, picks)
    end
    if a:hash() ~= reordered(b.hash, b) then return "hash at turn " .. a.turn end
  end
  return "no end"
end

local t1, t2 = assert(Table.build(F.gen1())), assert(Table.build(F.gen2()))
for label, t in pairs({ gen1 = t1, gen2 = t2 }) do
  local bad
  for seed = 1, 60 do
    local why = battle(t, seed)
    if why and not bad then bad = ("seed %d: %s"):format(seed, why) end
  end
  T.eq(bad, nil, label .. ": the same battle whatever order tables are walked in")
end
T.check(mixed > 1000, "and tables really were walked in another order (" .. mixed .. ")")

T.finish()
