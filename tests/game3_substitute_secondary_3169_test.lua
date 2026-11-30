local version = os.getenv("POKEPORT_VERSION") or "firered"
require("tests.game3_cache").use(version).mountOrSkip("game3_substitute_secondary_3169_test")

local Adapter = require("src.core.game3.battle.adapter")
local Engine = require("src.core.game3.battle.engine")
local State = require("src.core.game3.battle.state")

local failures = 0
local function check(ok, label)
  print((ok and "PASS " or "FAIL ") .. label)
  if not ok then failures = failures + 1 end
end

local function setup(move, double)
  local function mon()
    return { species = 19, level = 50, hp = 300, maxHp = 300, ability = 0, moves = { move }, pp = { 20 } }
  end
  local st = State.new({ double = double, playerParty = { mon(), mon() }, foeParty = { mon(), mon() },
    rng = function(lo, hi) return hi <= 100 and lo or hi end })
  st.session = { version = version }
  return st, Adapter.new(st)
end

local st, ad = setup(317)
local hp = ad:hp(st.enemy)
st.enemy.substituteHP = 1
Engine.resolveMove(st.player, st.enemy, 317, 1, ad, st)
check(st.enemy.substituteHP == 0 and ad:hp(st.enemy) == hp, "rock_tomb_breaks_doll_without_body_damage")
check(st.enemy.stages.speed == 0, "rock_tomb_break_does_not_lower_speed")

st, ad = setup(317)
st.enemy.substituteHP = 300
Engine.resolveMove(st.player, st.enemy, 317, 1, ad, st)
check(st.enemy.substituteHP > 0 and st.enemy.substituteHP < 300 and st.enemy.stages.speed == 0,
  "rock_tomb_surviving_doll_blocks_speed_drop")

st.enemy.substituteHP, st.enemy.stages.speed = 0, 0
Engine.resolveMove(st.player, st.enemy, 317, 1, ad, st)
check(ad:hp(st.enemy) < hp and st.enemy.stages.speed == -1, "rock_tomb_bare_target_loses_speed")

st, ad = setup(232)
st.enemy.substituteHP = 1
Engine.resolveMove(st.player, st.enemy, 232, 1, ad, st)
check(st.enemy.substituteHP == 0 and st.player.stages.attack == 1, "metal_claw_user_boost_survives_doll_break")

st, ad = setup(196, true)
local second = st.battlers[3]
hp = ad:hp(second)
st.enemy.substituteHP = 1
Engine.resolveMove(st.player, st.enemy, 196, 1, ad, st)
check(st.enemy.substituteHP == 0 and st.enemy.stages.speed == 0, "icy_wind_first_target_doll_blocks_speed_drop")
check(ad:hp(second) < hp and second.stages.speed == -1, "icy_wind_second_target_gets_speed_drop")

st, ad = setup(41)
hp = ad:hp(st.enemy)
local out = Engine.resolveMove(st.player, st.enemy, 41, 1, ad, st)
local total = hp - ad:hp(st.enemy)
check(#out._anim.hits == 2 and total > 0, "twineedle_control_hits_twice")

for _, dollHp in ipairs({ 1, total, total + 1 }) do
  st, ad = setup(41)
  st.enemy.substituteHP = dollHp
  Engine.resolveMove(st.player, st.enemy, 41, 1, ad, st)
  if dollHp == 1 then
    check(st.enemy.substituteHP == 0 and ad:hp(st.enemy) < hp and ad:status(st.enemy) == "PSN",
      "twineedle_poison_can_land_after_first_hit_break")
  elseif dollHp == total then
    check(st.enemy.substituteHP == 0 and ad:hp(st.enemy) == hp and ad:status(st.enemy) == "PSN",
      "twineedle_final_break_clears_doll_before_poison_roll")
  else
    check(st.enemy.substituteHP == 1 and ad:hp(st.enemy) == hp and not ad:status(st.enemy),
      "twineedle_surviving_doll_blocks_poison")
  end
end

os.exit(failures == 0 and 0 or 1)
