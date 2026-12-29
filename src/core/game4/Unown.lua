-- The letters of Unown: which ones the solved puzzles of the Ruins of Alph let
-- out, which one appears, and which ones have been caught (encounter_check.c,
-- alph_checks.c and the Unown half of pokedex.c). Letters count from 0: A to
-- Z, then "!" and "?".
local Binary = require("src.import.gen5.Binary")
local Tables = require("src.import.gen4.Tables")
local Unown = {species=201, report=469}
local species = tostring(Unown.species)
-- Not at the top: Profile needs the battle files, and those need this one.
local function kept(p, field) return require("src.core.game4.Profile").get(p, field) end
-- FLAG_SYS_ALPH_PUZZLE_KABUTO, _AERODACTYL, _OMANYTE and _HOOH.
local puzzles = 0x977
-- The great hall under the ruins and its look-alikes. Nothing appears there
-- before a puzzle is solved. The entrance of the hall has "!" and "?".
local halls = {[315]=true, [490]=true, [491]=true, [492]=true}
local entrance = 491
local radio = 1101

function Unown.solved(p, puzzle) return p.flags[tostring(puzzles + puzzle)] == true end
function Unown.solve(p, puzzle) p.flags[tostring(puzzles + puzzle)] = true end

local function any(p)
  for puzzle = 0, 3 do if Unown.solved(p, puzzle) then return true end end
  return false
end

-- Whether a step on this map may meet anything at all.
function Unown.stirs(p) return not halls[p.map] or any(p) end

-- A list of letters for each puzzle, and a fifth for the entrance.
local sets = setmetatable({}, {__mode="k"})
local function letters(cart, set)
  if not sets[cart] then
    local r, all = Binary.reader(cart:table("alph.unown")), {}
    for i = 0, 4 do
      local list, at = {}, Tables.offset(2, r.u32(i*8 + 4))
      local row = cart:tableAt(2, at, r.u32(i*8))
      for n = 1, #row do list[n] = row:byte(n) end
      all[i] = list
    end
    sets[cart] = all
  end
  return sets[cart][set]
end
Unown.letters = letters

-- The letters caught, or only seen, in the order it happened.
function Unown.caught(p) return kept(p, "caughtForms")[species] or {} end
local function note(p, field, form)
  local all = kept(p, field)
  local list = all[species] or {}
  for _, known in ipairs(list) do if known == form then return end end
  list[#list+1] = form
  all[species] = list
  p[field] = all
end
function Unown.see(p, form) note(p, "seenForms", form or 0) end
function Unown.catch(p, form)
  note(p, "seenForms", form or 0)
  note(p, "caughtForms", form or 0)
end

-- EncounterGen_ChooseUnownForm. While the radio plays the strange signal, half
-- of them are a letter that is still missing. random(n) gives 1 to n.
function Unown.choose(cart, p, song, random)
  local function one(list) return list[random(#list)] end
  if p.map == entrance then return one(letters(cart, 4)) end
  local have, free, missing = {}, {}, {}
  for _, form in ipairs(Unown.caught(p)) do have[form] = true end
  for puzzle = 0, 3 do
    if Unown.solved(p, puzzle) then
      for _, form in ipairs(letters(cart, puzzle)) do
        free[#free+1] = form
        if not have[form] then missing[#missing+1] = form end
      end
    end
  end
  if #free == 0 then return 0 end
  if song == radio and #missing > 0 and random(100) <= 50 then return one(missing) end
  return one(free)
end

-- What a wild battle needs to know about the one that just appeared.
function Unown.wild(game)
  local audio = game.audio
  return {form=function() return Unown.choose(game.cart, game.player, audio and audio.id, game.world.random) end}
end

-- In front of the writing in three of the four chambers an item does something
-- else than usual, and isn't used up: map and item. The fourth chamber wants
-- Flash, which is in MenuMoves.
local chambers = {[312]=78, [316]=84}
function Unown.chamber(p, item)
  return chambers[p.map] == item and p.x == 6 and p.z == 3 and p.dir == "up"
end

-- Using something from the Bag. Returns true if it was for the ruins.
function Unown.use(bag, item)
  local game, p = bag.game, bag.player
  if not game then return false end
  if item == Unown.report then
    -- Task_ReturnToMenuFromAppItem: the Bag is still open afterwards.
    local menu, panel = game.menu, game.fieldPanel
    game.menu = require("src.core.game4.UnownReport").new(game, function()
      game.menu, game.fieldPanel = menu, panel
    end)
    game.fieldPanel = true
    return true
  end
  if not Unown.chamber(p, item) then return false end
  -- An Escape Rope asks about company and the costume first, as always.
  local refused = item == 78 and (p.flags["2401"] and 118 or p.flags["2409"] and 119)
  if refused then
    bag:tell(10, refused, p.name)
    return true
  end
  bag.onClose()
  game.menu, game.fieldPanel = nil, nil
  game.events:begin(3, nil, {[0x8000]=item})
  return true
end

return Unown
