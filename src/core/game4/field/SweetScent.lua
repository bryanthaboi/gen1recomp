-- Sweet Scent (field_move_sweet_scent.c and honey_sweet_scent.c). The screen
-- turns pink, and in the grass, in a cave or on the water a wild Pokémon comes
-- for certain. In the rain, in snow or in a sandstorm the scent is gone at once.
local CutIn = require("src.core.game4.field.CutIn")
local Effect = require("src.core.game4.field.Effect")
local Maps = require("src.core.game4.Maps")
local Show = require("src.core.game4.field.Show")
local Swarm = require("src.core.game4.field.Swarm")
local Wild = require("src.core.game4.battle.Wild")
local SweetScent = {}
local grass = 12
local nothing, faded = 2018, 2019
local bad = {[1]=true,[5]=true,[9]=true}
local pink = {31/31, 10/31, 23/31}

-- What the scent brings: the same Pokémon as a step, without its chances to
-- stay away. A roaming Pokémon that is here always comes first.
function SweetScent.encounter(game)
  local p, world = game.player, game.world
  game.wild = {steps=99, turns=0, dir=p.dir}
  local context = Wild.step(game)
  Wild.reset(game)
  if not context then return end
  local bank = Maps[world:cell(p.map, p.x, p.z).map].land
  local table = bank and Wild.table(game.cart, bank)
  if not table or table.u8(context.surf and 1 or 0) == 0 then return end
  table = Swarm.table(game.cart, p, p.map, table)
  local roamers = context.roamers
  if roamers and roamers[1] and not p.flags["2401"] then
    local picked = roamers[world.random(#roamers)]
    return picked.record.species, picked.record.level, picked.record, picked.id
  end
  context.roamers, context.repel = nil, nil
  -- Keen Eye and Intimidate scare nothing off either.
  if context.lead then context.lead.level = 0 end
  -- The first two rolls are whether anything comes.
  local rolls = 0
  return Wild.roll(game.cart, table, function(...)
    rolls = rolls + 1
    return rolls <= 2 and 1 or world.random(...)
  end, os.date("*t").hour, context)
end

local function tint(show, from, to, ticks)
  for i = 0, ticks do
    local more = math.floor(math.abs(to - from) * i / ticks)
    show.tint = {pink[1], pink[2], pink[3], (to > from and from + more or from - more) / 16}
    show:wait(1)
  end
end

-- Honey smells too, and nobody in the party has to do anything: no slot.
function SweetScent.start(game, slot)
  return Show.start(game, function(show)
    local p = game.player
    local mon, partner = p.party[slot or 0], slot and Show.partner(game, slot)
    if not slot then show:wait(1)
    elseif partner then
      show:hop(partner, mon, grass)
      Effect.play(show, partner, "a/1/3/4", 23, {21,20}, 30)
    else CutIn.banner(show, mon) end
    local function say(id)
      show.after = function() game.events:begin(id) end
    end
    if bad[game.world:weather(p.map)] then
      show:wait(21)
      return say(faded)
    end
    game:effect(1607)
    tint(show, 0, 10, 19)
    if Maps[p.map].land then
      show:wait(23)
      local species, level, roamer, id = SweetScent.encounter(game)
      if species then
        show.after = function() game:startBattle(species, level, nil, roamer, id) end
        return
      end
    else show:wait(1) end
    tint(show, 10, 0, 15)
    show.tint = nil
    say(nothing)
  end)
end

return SweetScent
