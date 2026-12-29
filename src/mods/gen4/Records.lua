-- One HeartGold Pokémon as mods see it, in the shape UnifiedRecords uses for
-- the other games. The cartridge works out stats and PP limits, so they come
-- from there. The result is a copy: changing it changes nothing.
local Roster = require("src.core.game4.battle.Roster")
local Shiny = require("src.core.game4.battle.Shiny")
local Merge = require("src.mods.Merge")
local Ids = require("src.mods.gen4.Ids")
local Records = {}

local SHORT_STATUS = { sleep = "SLP", poison = "PSN", burn = "BRN",
  freeze = "FRZ", paralyze = "PAR" }

-- mon is one that the game has built, such as those in a battle. record is
-- where it comes from, if it is the player's.
function Records.view(cart, mon, record, player)
  local ids = Ids.of(cart)
  local ups, item = record and record.ppUps, mon.item or record and record.item
  local moves = {}
  for slot, move in ipairs(mon.moves) do
    moves[slot] = { id = ids:name("move", move.id), pp = mon.pp[move.key],
      maxPp = move.maxPP, ppUps = ups and ups[move.key] or 0 }
  end
  return {
    species = ids:name("species", mon.species),
    item = item and ids:name("item", item) or nil,
    name = mon.name, nickname = mon.nickname,
    level = mon.level, hp = mon.hp, maxHp = mon.maxHp,
    status = SHORT_STATUS[mon.status], isEgg = mon.egg == true,
    stats = { hp = mon.maxHp, attack = mon.attack, defense = mon.defense,
      speed = mon.speed, special = mon.specialAttack,
      specialAttack = mon.specialAttack, specialDefense = mon.specialDefense },
    moves = moves,
    shiny = Shiny.of(player, record or mon),
  }
end

function Records.mon(cart, record, player)
  -- Building one fills in its PP, in the table it is given.
  local out = Records.view(cart, Roster.mon(cart, Merge.deepCopy(record)), record, player)
  out.native = Merge.deepCopy(record)
  return out
end

return Records
