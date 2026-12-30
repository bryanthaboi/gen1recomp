-- Traded Pokémon obedience (battle_controller_player.c:TryDisobedience and
-- battle_util.c:BattleSystem_IsPlayerOT).
local Ailments = require("src.core.game4.battle.Ailments")
local Abilities = require("src.core.game4.battle.Abilities")
local Carry = require("src.core.game4.battle.Carry")
local Choice = require("src.core.game4.battle.Choice")
local Damage = require("src.core.game4.battle.Damage")
local Obedience = {}
local floor, max, min = math.floor, math.max, math.min

-- Whether it is the player's own: number and name, and here the gender too.
function Obedience.owns(player, mon)
  if not player or not mon then return true end
  if not require("src.core.game4.Profile").owns(player, mon) then return false end
  return mon.otGender == nil or mon.otGender == (player.sprite == 97 and 1 or 0)
end

-- Badge thresholds from TryDisobedience: 0->10, >=1->20, >=2->30, Fog(3)->50,
-- Mineral(5)->70, >=8->100 (all obey). Only valid badge IDs 0..15 count.
function Obedience.level(player)
  if not player then return 100 end
  local set = type(player.badgeSet) == "table" and player.badgeSet or nil
  local count = 0
  if set then
    for i = 0, 15 do
      if set[tostring(i)] == true then count = count + 1 end
    end
  elseif type(player.badges) == "number" and player.badges % 1 == 0 and player.badges >= 0 then
    count = min(16, player.badges)
  end
  if count >= 8 then return 100 end
  local cap = count >= 2 and 30 or count >= 1 and 20 or 10
  if set and set["3"] == true then cap = 50 end
  if set and set["5"] == true then cap = 70 end
  return cap
end

-- Runs after status checks (sleep/freeze/paralyze/flinch/confusion) and before
-- PP deduction. Returns nil when the Pokémon obeys, otherwise an outcome table:
--   {kind="asleep", message=825}
--   {kind="other",  message=826, move=<alternate Move>}
--   {kind="nap",    message=827}
--   {kind="hurt",   message=829, detail=797, damage=<int>}
--   {kind="loaf",   message=828..831}
function Obedience.refuse(player, mon, move, random)
  if Obedience.owns(player, mon) then return nil end
  if mon.volatile.rolling then return nil end
  local cap = Obedience.level(player)
  if mon.level <= cap then return nil end
  local r1 = floor((random(256) - 1) * (mon.level + cap) / 256)
  if r1 < cap then return nil end
  if move and move.effect == 81 then mon.volatile.rage = nil end
  mon.volatile.protectChain = nil
  if mon.status == "sleep" then
    return {kind="asleep", message=825}
  end
  local r2 = floor((random(256) - 1) * (mon.level + cap) / 256)
  if r2 < cap then
    local others = {}
    for _, m in ipairs(mon.moves) do
      if m ~= move and (not m.key or (mon.pp[m.key] or 0) > 0) and not Choice.blocked(mon, m) then
        others[#others + 1] = m
      end
    end
    if #others > 0 then
      return {kind="other", message=826, move=others[random(#others)]}
    end
    return {kind="loaf", message=827 + random(4)}
  end
  local diff = mon.level - cap
  local r3 = random(256) - 1
  if r3 < diff and not Ailments.shown(mon) and not Abilities.prevents(mon,"sleep") and not Carry.noise(mon) then
    mon.status = "sleep"
    mon.sleep = random(4)
    return {kind="nap", message=827}
  end
  r3 = r3 - diff
  if r3 < diff then
    local hit = min(mon.hp, max(1, floor(Damage.own(mon) * (84 + random(16)) / 100)))
    mon.hp = max(0, mon.hp - hit)
    return {kind="hurt", message=829, detail=797, damage=hit}
  end
  return {kind="loaf", message=827 + random(4)}
end

return Obedience
