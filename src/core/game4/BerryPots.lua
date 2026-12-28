-- What grows in the four Berry Pots (berry_growth.c). Time passes for them
-- only when they are looked at, by the clock since the last look.
local Inventory = require("src.core.game4.Inventory")
local Profile = require("src.core.game4.Profile")
local Records = require("src.core.game4.Records")
local BerryPots = {count=4}
local floor, ceil = math.floor, math.ceil
-- Berries are numbered from 1 and their items start here, as with mulch.
local berries, mulches = 148, 94
local GROWTH, DAMP, STABLE, GOOEY = 1, 2, 3, 4
BerryPots.planted, BerryPots.sprouted, BerryPots.growing, BerryPots.bloom, BerryPots.ripe = 1, 2, 3, 4, 5

BerryPots.clock = os.time

-- A save need not say more about a pot than its Berry.
local function pots(p)
  local all = Profile.get(p, "berryPots").pots
  for _, pot in pairs(all) do
    for _, name in ipairs({"stage","minutes","drain","yield","regrown","water","health","mulch"}) do
      pot[name] = pot[name] or 0
    end
  end
  return all
end

-- Stage 0 is a pot with mulch and nothing in it. The save wants a Berry in
-- every pot, so that one's number means nothing. An empty pot is nil.
function BerryPots.pot(p, index) return pots(p)[tostring(index)] end
function BerryPots.stage(pot) return pot and pot.stage or 0 end
function BerryPots.item(pot) return berries + pot.berry end
function BerryPots.mulched(pot) return pot and pot.mulch > 0 and mulches + pot.mulch or nil end

-- 0 is dry and 2 is wet.
function BerryPots.soil(pot)
  local water = pot and pot.water or 0
  return water == 0 and 0 or water <= 50 and 1 or 2
end

-- Hours per stage, water lost in an hour and Berries per point of health.
local function nature(cart, pot)
  local data = cart:member("a/0/6/6", pot.berry - 1)
  local minutes, drain = data:byte(5) * 60, data:byte(6)
  if pot.mulch == GROWTH then minutes, drain = floor(minutes * 3 / 4), drain + floor(drain / 2)
  elseif pot.mulch == DAMP then minutes, drain = minutes + floor(minutes / 2), floor(drain / 2) end
  return minutes, drain, data:byte(4)
end
local function ripeFor(pot) return pot.mulch == STABLE and 6 or 4 end
local function lives(pot) return pot.mulch == GOOEY and 15 or 10 end

function BerryPots.spread(p, index, item)
  local all, key = pots(p), tostring(index)
  all[key] = all[key] or {berry=1, stage=0, water=0}
  all[key].mulch = item - mulches
end

function BerryPots.plant(cart, p, index, item)
  local all, key = pots(p), tostring(index)
  local pot = {berry=item-berries, stage=1, drain=0, regrown=0, yield=0, water=100, health=5,
    mulch=all[key] and all[key].mulch or 0}
  pot.minutes = nature(cart, pot)
  all[key] = pot
  Records.add(p, 5, 1)
end

function BerryPots.water(p, index)
  local pot = BerryPots.pot(p, index)
  if pot and pot.stage > 0 then pot.water = 100 end
end

-- The mulch goes with the Berries.
function BerryPots.harvest(p, index)
  local pot = BerryPots.pot(p, index)
  pots(p)[tostring(index)] = nil
  Inventory.add(p, BerryPots.item(pot), pot.yield)
  Records.score(p, 0)
end

-- A dry pot costs a point of health each hour. Ripe Berries need no water.
local function dry(pot, drain, minutes)
  if pot.stage == BerryPots.ripe then return end
  local hours = floor((minutes + pot.drain) / 60)
  pot.drain = (minutes + pot.drain) % 60
  if hours == 0 then return end
  if pot.water >= drain * hours then pot.water = pot.water - drain * hours; return end
  if pot.water > 0 then
    hours = hours - ceil(pot.water / drain)
    pot.water = 0
  end
  pot.health = math.max(0, pot.health - hours)
end

-- Berries nobody picks fall, and grow again from a sprout. In the end nothing
-- is left. The answer says whether there is still a plant.
local function advance(pot, factor)
  if pot.stage < BerryPots.bloom then pot.stage = pot.stage + 1
  elseif pot.stage == BerryPots.bloom then
    pot.stage, pot.yield = BerryPots.ripe, math.max(2, pot.health * factor)
  else
    pot.stage, pot.yield, pot.health, pot.regrown = BerryPots.sprouted, 0, 5, pot.regrown + 1
    return pot.regrown ~= lives(pot)
  end
  return true
end

function BerryPots.grow(cart, p, minutes)
  local all = pots(p)
  for index = 1, BerryPots.count do
    local pot = all[tostring(index)]
    if pot and pot.stage > 0 then
      local interval, drain, factor = nature(cart, pot)
      local alive, left = minutes < interval * ((ripeFor(pot) + 3) * lives(pot) + 1), minutes
      while alive and left > 0 do
        local step = pot.minutes
        if step > left then
          dry(pot, drain, left)
          pot.minutes, left = step - left, 0
        else
          dry(pot, drain, step)
          alive, left = advance(pot, factor), left - step
          pot.minutes = interval * (pot.stage == BerryPots.ripe and ripeFor(pot) or 1)
        end
      end
      if not alive then all[tostring(index)] = nil end
    end
  end
end

-- Lets the time since the last look pass. A clock that was set back only
-- starts the count anew. The answer says whether a minute went by.
function BerryPots.pass(cart, p)
  local state, now = Profile.get(p, "berryPots"), BerryPots.clock()
  local minutes = floor((now - (state.time or now)) / 60)
  if minutes > 0 then BerryPots.grow(cart, p, minutes) end
  if minutes ~= 0 or not state.time or now < state.time then state.time = now end
  return minutes > 0
end

return BerryPots
