-- The Bug-Catching Contest: overlay_bug_contest.c and what field_misc_events.c
-- and sys_flags.c do for it. p.contest exists from the officer's start until
-- the prizes are over, and is plain data, so a save in the middle goes on:
--   balls, elapsed (minutes), day (0 is Sunday), national
--   slot, held       where the Pokémon in use was in the party, and the others
--   opponents        five of {id,species,score}
--   caught           the record of the one that is kept so far, or nil
--   ranking, placement, prize   after the judging. 5 in ranking is the player.
local Binary = require("src.import.gen5.Binary")
local Roster = require("src.core.game4.battle.Roster")
local BugContest = {}
local floor = math.floor

BugContest.ball = 499 -- the Sport Ball
BugContest.minutes = 20
local running = "2451"  -- FLAG_BUG_CONTEST_ACTIVE: until the prizes are over
local catching = "2454" -- FLAG_UNK_996: only while Pokémon can be caught
local judging = {map=96,x=46,z=50,dir="up"}
local sunStone, shinyStone, everstone, sitrusBerry, shedShell = 80, 107, 229, 158, 295

-- The player can catch something: the clock runs and the menus are different.
function BugContest.active(p)
  return p.contest ~= nil and p.flags[catching] == true
end

-- What the Park and its gates play meanwhile (sys_flags.c), or nil.
function BugContest.song(p)
  if not p.flags[running] then return end
  return p.map == 96 and 1091 or (p.map == 102 or p.map == 104) and 1090 or nil
end

-- The songs above come and go in the middle of a script.
local function retune(game)
  game.audio.override = game.player.song or BugContest.song(game.player)
end

-- ------- who and what takes part

-- random(n) is 1 to n, as math.random and World.random.
local function draw(cart, contest, random)
  local data = Binary.reader(cart:loose("data/mushi/mushi_trainer.bin"))
  local taken, list = {}, {}
  for i = 1, 5 do
    local id
    repeat id = random(10) - 1 until not taken[id]
    taken[id] = true
    -- Each has eight results. Some are only for one day, or need species
    -- that the National Pokédex brings.
    local fit = {}
    for j = 0, 7 do
      local at = (id * 8 + j) * 8
      local national, day = data.u8(at), data.u8(at + 1)
      if (national == 0 or contest.national) and (day >= 7 or day == contest.day) then fit[#fit+1] = at end
    end
    local at = fit[random(#fit)]
    local spread = data.u16(at + 6)
    list[i] = {id=id, species=data.u16(at + 2), score=data.u16(at + 4) + random(2 * spread) - 1 - spread}
  end
  return list
end

-- The ten kinds that live in the Park today, the rarest last.
function BugContest.encounters(cart, contest)
  local data = Binary.reader(assert(cart:loose("data/mushi/mushi_encount.bin")))
  local set, list = contest.national and floor(contest.day / 2) or 0, {}
  for i = 0, 9 do
    local at = (set * 10 + i) * 8
    list[i+1] = {species=data.u16(at), low=data.u8(at + 2), high=data.u8(at + 3),
      rate=data.u8(at + 4), score=data.u8(at + 5)}
  end
  return list
end

-- Nobody's ability changes what comes here. Repel does (context.repel).
function BugContest.wild(cart, p, random, context)
  local roll = random(100) - 1
  for _, bug in ipairs(BugContest.encounters(cart, p.contest)) do
    if roll >= bug.rate then
      local level = bug.low + random(bug.high - bug.low + 1) - 1
      if context.repel and context.repel > level then return end
      return bug.species, level
    end
  end
end

-- Up to four are made for one with a perfect IV. The first Pokémon's ability
-- counts for them (Shiny.identity).
function BugContest.identity(cart, species, random, player)
  return require("src.core.game4.battle.Shiny").identity(cart, player or {}, species, random, true, 4)
end

-- ------- the beginning and the end

function BugContest.start(game, day, random)
  local p = game.player
  random = random or math.random
  local contest = {balls=20, elapsed=0, day=day, national=p.nationalDex == true, held={}, slot=Roster.first(p) or 1}
  for i, mon in ipairs(p.party) do
    if i ~= contest.slot then contest.held[#contest.held+1] = mon end
  end
  local entrant = p.party[contest.slot]
  for i = #p.party, 1, -1 do p.party[i] = nil end
  p.party[1] = entrant
  contest.opponents = draw(game.cart, contest, random)
  p.contest = contest
  retune(game)
end

-- The party comes back in its order, with the Pokémon that took part as it is
-- now. What was caught joins it, or goes to the first free place in the PC,
-- where it recovers. The officer let nobody in without room for it.
function BugContest.finish(game)
  local p, contest = game.player, game.player.contest
  if not contest then return end
  local party, entrant = p.party, p.party[1]
  party[1] = nil
  for i, mon in ipairs(contest.held) do party[i] = mon end
  table.insert(party, math.min(contest.slot, #contest.held + 1), entrant)
  local caught = contest.caught
  if caught and #party < 6 then party[#party+1] = caught
  elseif caught and Roster.hasSpace(p) then
    p.box[#p.box+1] = caught
    Roster.boxSlots(p)
    caught.hp, caught.status, caught.sleep, caught.pp = caught.maxHp, nil, nil, {}
    Roster.store(caught, Roster.mon(game.cart, caught))
  end
  p.contest = nil
  Roster.sync(p)
  retune(game)
end

-- ------- judging

function BugContest.points(cart, contest)
  local mon = contest.caught
  if not mon then return 0 end
  for _, bug in ipairs(BugContest.encounters(cart, contest)) do
    if bug.species == mon.species then
      local total = 0
      for i = 1, 6 do total = total + (mon.ivs and mon.ivs[i] or 0) end
      return bug.score + floor(mon.level * 100 / bug.high) + floor(total * 100 / 186)
        + floor(mon.hp * 100 / mon.maxHp)
    end
  end
  return 0
end

function BugContest.judge(cart, p, random)
  random = random or math.random
  local contest = p.contest
  local function score(id)
    return id == 5 and contest.score or contest.opponents[id+1].score
  end
  contest.score = BugContest.points(cart, contest)
  -- A selection sort that lets the later one win a draw, so the player wins
  -- every one of them.
  local ranking = {0, 1, 2, 3, 4, 5}
  for i = 1, 5 do
    local best = i
    for j = i + 1, 6 do if score(ranking[j]) >= score(ranking[best]) then best = j end end
    ranking[i], ranking[best] = ranking[best], ranking[i]
  end
  contest.ranking, contest.placement = ranking, 3
  for place = 0, 2 do if ranking[place+1] == 5 then contest.placement = place end end
  if contest.placement == 0 then
    local stone = contest.national and random(10) - 1 or 0
    contest.prize = stone < 6 and sunStone + stone or shinyStone + stone - 6
  else contest.prize = ({everstone, sitrusBerry, shedShell})[contest.placement] end
end

-- The name, species, trainer class and score of a place from 0. The player has
-- no class.
function BugContest.winner(cart, dialogue, p, place)
  local contest = p.contest
  local id = contest.ranking[place+1]
  if id == 5 then
    return p.name, dialogue:message(237, contest.caught and contest.caught.species or 0), nil, contest.score
  end
  local other = contest.opponents[id+1]
  return dialogue:message(246, 78 + id), dialogue:message(237, other.species),
    dialogue:message(731, Binary.reader(cart:table("contest.classes")).u16(id * 2)), other.score
end

function BugContest.registered(p, id)
  for _, other in ipairs(p.contest and p.contest.opponents or {}) do
    if other.id == id then return true end
  end
  return false
end

-- ------- the clock

-- Minutes of the shared clock (see Phone.update) that went by.
function BugContest.pass(p, minutes)
  if BugContest.active(p) then
    p.contest.elapsed = math.min(BugContest.minutes, p.contest.elapsed + minutes)
  end
end

function BugContest.left(p)
  return math.max(1, BugContest.minutes - (p.contest and p.contest.elapsed or BugContest.minutes))
end

function BugContest.expired(p)
  return BugContest.active(p) and p.contest.elapsed >= BugContest.minutes
end

-- For a moment when the player could take a step. True if time is up.
function BugContest.update(game)
  if not BugContest.expired(game.player) then return false end
  game.buffer, game.route = nil, nil
  return game.events:begin(10400)
end

BugContest.judging = judging
return BugContest
