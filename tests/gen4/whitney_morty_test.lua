-- Focused regression suite for Whitney (Goldenrod Gym), Morty (Ecruteak Gym),
-- their gym trainers, and the battle mechanics they exercise (tri-state gender,
-- Attract/Cute Charm/Oblivious, Encore, Milk Drink, Dream Eater, Nightmare,
-- Lum/Persim Berry confusion cure, Stomp flinch, Shadow Ball Sp.Def drop,
-- Spite/Mean Look failure paths, Sing/Soundproof, Pay Day, Mimic and Metronome).
package.path = "./?.lua;./?/init.lua;" .. package.path

local T = require("tests.harness")
local Rules = require("src.core.game4.battle.Rules")
local Battle = require("src.core.game4.battle.Battle")
local Trainer = require("src.core.game4.battle.Trainer")
local Roster = require("src.core.game4.battle.Roster")
local Cart = require("src.import.gen4.Cart")

local function stubMon(over)
  local m = {
    name = "Mon", species = 156, level = 20,
    maxHp = 80, hp = 80, attack = 50, defense = 50, speed = 50,
    specialAttack = 50, specialDefense = 50,
    primary = 10, secondary = 10, ability = 0, secondAbility = 0,
    gender = 0, female = false, weight = 190,
    stages = {}, volatile = {}, pp = {}, moves = {},
  }
  for k, v in pairs(over or {}) do m[k] = v end
  return m
end

-- The effect numbers of these moves' cartridge records.
local effects = {[6]=34, [23]=150, [45]=18, [47]=1, [52]=4, [102]=82, [118]=83, [122]=6, [138]=8, [171]=107,
  [180]=100, [208]=32, [212]=106, [213]=120, [227]=90, [247]=72}
local function stubMove(id, name, cat, power, typ, acc, chance, contact, target)
  return {
    id = id, key = tostring(id), name = name,
    effect = effects[id] or 0, category = cat, power = power or 0, type = typ or 0,
    accuracy = acc or 100, maxPP = 20, chance = chance or 0,
    target = target or 0, contact = contact == true, protectable = true, priority = 0,
  }
end

local function seqRng(seq, fallback)
  local i = 0
  return function(n)
    i = i + 1
    local v = seq[i] or fallback or 1
    if v > n then return n end
    if v < 1 then return 1 end
    return v
  end
end

-- =========================================================================
-- 1. Synthetic unit tests (always run, no ROM required)
-- =========================================================================

-- Milk Drink (208): heals floor(maxHp/2), fails at full HP, AI heal score.
do
  local miltank = stubMon({name="Miltank", maxHp=67, hp=10, gender=1, female=true, pp={["208"]=10}})
  local foe = stubMon({name="Quilava"})
  local milk = stubMove(208, "Milk Drink", 2, 0, 0, 0, 0, false, 16)
  miltank.moves = {milk}
  local _, eff = Rules.attack(miltank, miltank, milk, function() return 1 end)
  T.eq(miltank.hp, 43, "Milk Drink heals floor(67/2)=33 HP (10->43)")
  T.eq(eff, 184, "Milk Drink returns recovery message 184")
  miltank.hp = 67
  local _, fullEff = Rules.attack(miltank, miltank, milk, function() return 1 end)
  T.eq(fullEff, 187, "Milk Drink fails at full HP with message 187")
end

-- Dream Eater (138): blocked on awake target (msg 60, 0 dmg), drains 50% on sleep (msg 139),
-- blocked by Dark immunity (msg 27), skipped by AI on awake targets.
do
  local haunter = stubMon({name="Haunter", primary=7, secondary=3, hp=10, maxHp=52, specialAttack=65, pp={["138"]=15, ["122"]=30}})
  local awake = stubMon({name="Quilava", hp=60, maxHp=60, defense=40, specialDefense=40})
  local dream = stubMove(138, "Dream Eater", 1, 100, 14, 100, 0, false)
  local lick = stubMove(122, "Lick", 0, 20, 7, 100, 30, true)
  haunter.moves = {dream, lick}
  local _, awakeEff = Rules.attack(haunter, awake, dream, function() return 1 end)
  T.eq(awakeEff, 60, "Dream Eater returns msg 60 against awake target")
  T.eq(awake.hp, 60, "Dream Eater deals 0 damage to awake target")
  T.eq(haunter.hp, 10, "Dream Eater heals 0 HP against awake target")

  awake.status, awake.sleep = "sleep", 2
  local _, sleepEff, subj = Rules.attack(haunter, awake, dream, function(n) return math.ceil(n/2) end)
  local dealt = 60 - awake.hp
  T.check(dealt > 0, "Dream Eater damages sleeping target")
  T.eq(haunter.hp, math.min(52, 10 + math.max(1, math.floor(dealt / 2))), "Dream Eater heals 50% of damage dealt")
  T.eq(sleepEff, 139, "Dream Eater returns dream-eaten msg 139")
  T.eq(subj, awake, "Dream Eater names the sleeping defender")

  local dark = stubMon({name="Umbreon", primary=17, secondary=17, status="sleep", sleep=2, hp=60, maxHp=60})
  haunter.hp = 10
  local _, immEff = Rules.attack(haunter, dark, dream, function() return 1 end)
  T.eq(immEff, 27, "Dream Eater respects Dark immunity even when target sleeps")
  T.eq(dark.hp, 60, "Sleeping Dark target takes 0 damage from Dream Eater")
  T.eq(haunter.hp, 10, "User heals 0 HP on Dark immunity")
end

-- Nightmare (171): requires sleep, fails on awake or repeat, deals 1/4 residual, clears on wake.
do
  local haunter = stubMon({name="Haunter", pp={["171"]=15}})
  local target = stubMon({name="Quilava", hp=80, maxHp=80})
  local nm = stubMove(171, "Nightmare", 2, 0, 7, 100)
  local _, failAwake = Rules.attack(haunter, target, nm, function() return 1 end)
  T.eq(failAwake, 796, "Nightmare fails on awake target")
  T.check(not target.volatile.nightmare, "awake target is not given nightmare")

  target.status, target.sleep = "sleep", 2
  local _, okEff = Rules.attack(haunter, target, nm, function() return 1 end)
  T.eq(okEff, 411, "Nightmare succeeds on sleeping target (msg 411)")
  T.check(target.volatile.nightmare == true, "sleeping target gains nightmare flag")
  local _, dupEff = Rules.attack(haunter, target, nm, function() return 1 end)
  T.eq(dupEff, 796, "Nightmare fails if already active")

  local _, resId = Rules.residual(target, function() return 1 end, haunter)
  T.eq(resId, 414, "Nightmare residual returns msg 414")
  T.eq(target.hp, 60, "Nightmare residual deals floor(80/4)=20 HP")

  -- Waking up in blocked() clears nightmare so residual does not damage awake target.
  target.sleep = 0
  local tackle = stubMove(33, "Tackle", 0, 35, 0, 100, 0, true)
  target.pp["33"] = 35
  local stopped = Rules.statusCheck(target, function() return 1 end, tackle)
  T.eq(stopped, nil, "target wakes up when sleep counter expires")
  T.eq(target.status, nil, "status cleared on wake")
  T.eq(target.volatile.nightmare, nil, "nightmare cleared on wake")
  local _, afterWake = Rules.residual(target, function() return 1 end, haunter)
  T.eq(afterWake, nil, "no nightmare residual damage after waking")
  T.eq(target.hp, 60, "HP unchanged after waking from nightmare")
end

-- Attract (213), Cute Charm (56), Oblivious (12), tri-state gender & infatuation turn check.
do
  local fem = stubMon({name="Miltank", gender=1, female=true, ability=56, pp={["213"]=15}})
  local male = stubMon({name="Quilava", gender=0, female=false, pp={["33"]=35, ["52"]=25}})
  local fem2 = stubMon({name="Chikorita", gender=1, female=true})
  local none = stubMon({name="Magnemite", gender=2, female=false})
  local obliv = stubMon({name="Slowpoke", gender=0, female=false, ability=12})
  local attract = stubMove(213, "Attract", 2, 0, 0, 100)
  local tackle = stubMove(33, "Tackle", 0, 35, 0, 100, 0, true)
  local ember = stubMove(52, "Ember", 1, 40, 10, 100, 10, false)

  local _, sameG = Rules.attack(fem, fem2, attract, function() return 1 end)
  T.eq(sameG, 796, "Attract fails on same gender")
  local _, noG = Rules.attack(fem, none, attract, function() return 1 end)
  T.eq(noG, 796, "Attract fails on genderless target (gender=2)")
  local _, obv = Rules.attack(fem, obliv, attract, function() return 1 end)
  T.eq(obv, 647, "Oblivious blocks Attract with msg 647")
  T.check(not obliv.volatile.infatuated, "Oblivious target is not infatuated")

  local _, okA = Rules.attack(fem, male, attract, function() return 1 end)
  T.eq(okA, 162, "Attract succeeds on opposite gender (msg 162)")
  T.eq(male.volatile.infatuated, fem, "infatuation tracks source battler")
  local _, dupA = Rules.attack(fem, male, attract, function() return 1 end)
  T.eq(dupA, 796, "Attract fails when already infatuated")

  -- 50% immobilize check & clearing when source faints.
  male.volatile.rolling = {turn=2, move=tackle}
  local _, okImm, reason = Rules.attack(male, fem, tackle, seqRng({1}))
  T.eq(okImm, false, "infatuated battler immobilized on roll 1")
  T.eq(reason, 172, "immobilized by love returns msg 172")
  T.eq(male.volatile.rolling, nil, "immobilized by love breaks Rollout")
  local _, okHit = Rules.attack(male, fem, ember, seqRng({2, 10, 50, 50, 99}))
  T.check(okHit ~= false, "infatuated battler attacks on roll 2")

  -- Source faint clears infatuation automatically on next check.
  fem.hp = 0
  local stopAfterKO = Rules.statusCheck(male, seqRng({1}), tackle)
  T.eq(stopAfterKO, nil, "infatuation ends when source has 0 HP")
  T.eq(male.volatile.infatuated, nil, "infatuated link cleared after source KO")

  -- Cute Charm (ab 56) triggers on contact opposite gender, skips non-contact/genderless/Oblivious.
  fem.hp = 80
  local _, nonContact = Rules.attack(male, fem, ember, seqRng({1, 16, 1, 1}))
  T.check(nonContact ~= 707 and not male.volatile.infatuated, "Cute Charm ignores non-contact moves")
  local _, ccEff = Rules.attack(male, fem, tackle, seqRng({1, 16, 1, 1}))
  T.eq(ccEff, 707, "Cute Charm triggers on contact opposite gender (msg 707)")
  T.eq(male.volatile.infatuated, fem, "Cute Charm links attacker infatuation to defender")
  obliv.pp["33"] = 35
  local _, obvCC = Rules.attack(obliv, fem, tackle, seqRng({1, 16, 1, 1}))
  T.check(obvCC ~= 707 and not obliv.volatile.infatuated, "Oblivious blocks Cute Charm")
  none.pp["33"] = 35
  local _, noneCC = Rules.attack(none, fem, tackle, seqRng({1, 16, 1, 1}))
  T.check(noneCC ~= 707 and not none.volatile.infatuated, "Cute Charm ignores genderless attacker")
end

-- Encore (227): failure paths, lock, Disable+Encore->Struggle, countdown and 0-PP end.
do
  local clef = stubMon({name="Clefairy", pp={["227"]=5}})
  local tackle = stubMove(33, "Tackle", 0, 35, 0, 100, 0, true)
  local growl = stubMove(45, "Growl", 2, 0, 0, 100)
  local mimic = stubMove(102, "Mimic", 2, 0, 0, 0)
  local encore = stubMove(227, "Encore", 2, 0, 0, 100)
  local target = stubMon({name="Quilava", moves={tackle, growl, mimic}, pp={["33"]=35, ["45"]=40, ["102"]=10}})

  local _, noLast = Rules.attack(clef, target, encore, function() return 1 end)
  T.eq(noLast, 796, "Encore fails when target has no lastMove")
  target.volatile.lastMove = "102"
  local _, banMimic = Rules.attack(clef, target, encore, function() return 1 end)
  T.eq(banMimic, 796, "Encore fails on banned move Mimic (102)")
  target.volatile.lastMove = "33"
  target.pp["33"] = 0
  local _, noPP = Rules.attack(clef, target, encore, function() return 1 end)
  T.eq(noPP, 796, "Encore fails when lastMove has 0 PP")

  target.pp["33"] = 5
  local _, okE = Rules.attack(clef, target, encore, function() return 1 end) -- random(5)+3 = 4
  T.eq(okE, 372, "Encore succeeds with msg 372")
  T.eq(target.volatile.encore, "33", "Encore locks target to lastMove")
  T.eq(target.volatile.encoreTurns, 4, "Encore duration is random(5)+3 (4..8)")
  local _, dupE = Rules.attack(clef, target, encore, function() return 1 end)
  T.eq(dupE, 796, "Encore fails if target is already encored")

  local avail = Rules.available(target)
  T.eq(#avail, 1, "Encored battler has only 1 available move")
  T.eq(avail[1].id, 33, "Available move is the encored move")
  T.eq(Rules.moveBlocked(target, growl), 609, "Non-encored moves are blocked")

  -- Disable + Encore on same move -> Struggle.
  target.volatile.disabled = "33"
  local struggleAvail = Rules.available(target)
  T.eq(struggleAvail[1].name, "Struggle", "Disable + Encore on same move forces Struggle")
  target.volatile.disabled = nil

  -- Countdown to encore end (msg 375).
  T.eq(select(2, Rules.residual(target, function() return 1 end, clef)), nil, "Encore turn 1 residual")
  T.eq(select(2, Rules.residual(target, function() return 1 end, clef)), nil, "Encore turn 2 residual")
  T.eq(select(2, Rules.residual(target, function() return 1 end, clef)), nil, "Encore turn 3 residual")
  local _, endId = Rules.residual(target, function() return 1 end, clef)
  T.eq(endId, 375, "Encore ends on turn 4 with msg 375")
  T.eq(target.volatile.encore, nil, "Encore cleared after expiry")

  -- Early end when encored move hits 0 PP.
  target.volatile.encore, target.volatile.encoreTurns, target.pp["33"] = "33", 5, 0
  local _, endZero = Rules.residual(target, function() return 1 end, clef)
  T.eq(endZero, 375, "Encore ends early when encored move hits 0 PP")
  T.eq(target.volatile.encore, nil, "Encore cleared at 0 PP")
end

-- Stomp flinch (23), Shadow Ball Sp.Def drop (247), Sing (47) + Soundproof (43),
-- Spite (180) fails, Mean Look (212) repeat fail, Pay Day (6), Metronome banlist.
do
  local u = stubMon({name="User", level=20, pp={["23"]=20, ["247"]=15, ["47"]=15, ["180"]=10, ["212"]=5, ["6"]=20}})
  local t = stubMon({name="Target", hp=200, maxHp=200, pp={["33"]=4}})
  local stomp = stubMove(23, "Stomp", 0, 65, 0, 100, 30, true)
  Rules.attack(u, t, stomp, seqRng({1, 16, 1, 1}))
  T.check(t.volatile.flinch == true, "Stomp triggers 30% flinch on roll <= 30")

  local sball = stubMove(247, "Shadow Ball", 1, 80, 7, 100, 20, false)
  local _, sbEff, sbSubj, sbStat = Rules.attack(u, t, sball, seqRng({1, 16, 1, 1}))
  T.eq(sbEff, 762, "Shadow Ball lowers Sp.Def on roll <= 20")
  T.eq(sbSubj, t, "Shadow Ball drop targets defender")
  T.eq(sbStat, "specialDefense", "Shadow Ball lowers specialDefense")
  T.eq(t.stages.specialDefense, -1, "Shadow Ball applies -1 Sp.Def stage")

  local sing = stubMove(47, "Sing", 2, 0, 0, 55)
  t.ability = 43 -- Soundproof
  local _, spEff = Rules.attack(u, t, sing, function() return 1 end)
  T.eq(spEff, 689, "Soundproof blocks Sing with msg 689")
  T.eq(t.status, nil, "Soundproof target does not fall asleep from Sing")
  t.ability = 0
  local _, singOk = Rules.attack(u, t, sing, function() return 1 end)
  T.eq(singOk, 47, "Sing puts target to sleep (msg 47)")
  T.eq(t.status, "sleep", "Sing sets sleep status")

  -- Spite failure paths
  local spite = stubMove(180, "Spite", 2, 0, 7, 100)
  local _, spNoLast = Rules.attack(u, t, spite, function() return 1 end)
  T.eq(spNoLast, 796, "Spite fails with 796 when target has no lastMove")
  t.volatile.lastMove, t.pp["33"] = "33", 0
  local _, spZero = Rules.attack(u, t, spite, function() return 1 end)
  T.eq(spZero, 796, "Spite fails with 796 when lastMove has 0 PP")
  t.pp["33"] = 3
  local _, spOk, _, spAmt = Rules.attack(u, t, spite, function() return 1 end)
  T.eq(spOk, 398, "Spite succeeds with msg 398")
  T.eq(spAmt, 3, "Spite drains remaining PP up to 4")
  T.eq(t.pp["33"], 0, "Spite reduces PP to 0")

  -- Mean Look repeat failure
  local ml = stubMove(212, "Mean Look", 2, 0, 0, 0)
  local _, ml1 = Rules.attack(u, t, ml, function() return 1 end)
  T.eq(ml1, 408, "Mean Look traps on first use (msg 408)")
  local _, ml2 = Rules.attack(u, t, ml, function() return 1 end)
  T.eq(ml2, 796, "Mean Look fails with 796 on already-trapped target")

  -- Pay Day
  local payday = stubMove(6, "Pay Day", 0, 40, 0, 100, 0, false)
  local opts = {}
  local _, pdEff = Rules.attack(u, t, payday, seqRng({1, 16, 1}), opts)
  T.eq(pdEff, 818, "Pay Day returns scattered coins msg 818")
  T.eq(opts.payDay, 100, "Pay Day scatters 5 * level coins (100)")

  -- Metronome banlist & known-move skipping
  u.moves = {stubMove(118, "Metronome", 2, 0, 0, 0), stubMove(52, "Ember", 1, 40, 10, 100)}
  local picked = Rules.metronomeMove(u, seqRng({118, 102, 182, 165, 52, 85}))
  T.eq(picked, 85, "Metronome skips banned moves (118,102,182,165) and known move (52), picking Thunderbolt (85)")
  local fallbackPick = Rules.metronomeMove(u, function() return 118 end)
  T.eq(fallbackPick, 33, "Metronome has safe fallback if RNG only yields banned moves")
end

-- =========================================================================
-- 2. ROM-backed trainer, runtime, UI, switch/faint & full-battle tests
-- =========================================================================
local romPath = os.getenv("HEARTGOLD_ROM")
if romPath and romPath ~= "" then
  local f = assert(io.open(romPath, "rb"), "Could not open HEARTGOLD_ROM")
  local cart = Cart.open(f:read("*a"))
  f:close()

  local function advance(b, limit)
    for _ = 1, (limit or 80) do
      if b.phase == "choose" or b.phase == "done" then return end
      b:_advance()
    end
  end

  local function runActions(b, actions)
    b.actions = actions
    b:_advance()
    advance(b)
  end

  local function newPlayer(party, mapId)
    local p = {
      name = "ETHAN", rivalName = "Silver", sprite = 0, trainerId = 12345,
      map = mapId or 137, x = 5, z = 5, money = 1000, badges = 2,
      badgeSet = {["0"]=true, ["1"]=true},
      seen = {}, caught = {}, inventory = {}, settings = {1, 0, 1, 0, 0, 0},
      party = party, box = {},
    }
    Roster.prepare(cart, p)
    return p
  end

  -- 2A. Exact decoded rosters, genders, abilities, items & prizes for ALL 10 Gym trainers
  local expected = {
    -- Goldenrod Gym
    {id=30, prize=2280, bgm=1118, win=1131, items={26,26}, party={
      {35,17,56,0,1,{3,102,227,118}},
      {241,19,113,157,1,{205,213,23,208}},
    }},
    {id=71, prize=240, bgm=1117, win=1128, items={}, party={
      {39,15,56,nil,1,{47,111,1,50}},
      {39,15,56,nil,1,{47,111,1,50}},
      {39,15,56,nil,1,{47,111,1,50}},
    }},
    {id=22, prize=272, bgm=1117, win=1128, items={}, party={
      {209,17,22,nil,1,{184,204,44,122}},
    }},
    {id=5, prize=896, bgm=1117, win=1128, items={}, party={
      {161,9,51,nil,1,{10,193,111,98}},
      {161,13,51,nil,1,{193,111,98,154}},
      {161,16,51,nil,1,{111,98,154,270}},
    }},
    {id=70, prize=896, bgm=1117, win=1128, items={}, party={
      {52,16,101,nil,1,{10,45,44,6}},
      {52,16,101,nil,1,{10,45,44,163}},
    }},
    -- Ecruteak Gym
    {id=31, prize=2760, bgm=1118, win=1131, items={25,25}, party={
      {92,21,26,0,0,{122,180,212,174}},
      {93,21,26,0,0,{95,138,174,171}},
      {94,25,26,158,0,{95,247,212,389}},
      {93,23,26,0,0,{174,212,389,101}},
    }},
    {id=494, prize=768, bgm=1117, win=1128, items={}, party={
      {92,16,26,nil,1,{180,212,174,101}},
      {92,16,26,nil,1,{180,212,174,101}},
      {92,16,26,nil,1,{180,212,174,101}},
      {92,16,26,nil,1,{180,212,174,101}},
      {92,16,26,nil,1,{180,212,174,101}},
    }},
    {id=89, prize=960, bgm=1117, win=1128, items={}, party={
      {93,20,26,nil,1,{212,174,101,109}},
      {93,20,26,nil,1,{212,174,101,109}},
    }},
    {id=493, prize=1056, bgm=1117, win=1128, items={}, party={
      {93,22,26,nil,1,{174,101,109,389}},
    }},
    {id=46, prize=960, bgm=1117, win=1128, items={}, party={
      {92,18,26,nil,1,{180,212,174,101}},
      {93,20,26,nil,1,{212,174,101,109}},
      {92,20,26,nil,1,{212,174,101,109}},
    }},
  }
  for _, spec in ipairs(expected) do
    local tr = Trainer.load(cart, {name="ETHAN"}, spec.id)
    T.eq(tr.prize, spec.prize, "TR["..spec.id.."] prize")
    T.eq(tr.battleMusic, spec.bgm, "TR["..spec.id.."] battle BGM")
    T.eq(tr.victoryMusic, spec.win, "TR["..spec.id.."] victory BGM")
    T.same(tr.items, spec.items, "TR["..spec.id.."] AI items")
    T.eq(#tr.party, #spec.party, "TR["..spec.id.."] party size")
    for i, m in ipairs(spec.party) do
      local got = tr.party[i]
      T.eq(got.species, m[1], "TR["..spec.id.."]#"..i.." species")
      T.eq(got.level, m[2], "TR["..spec.id.."]#"..i.." level")
      T.eq(got.ability, m[3], "TR["..spec.id.."]#"..i.." ability")
      T.eq(got.item, m[4], "TR["..spec.id.."]#"..i.." item")
      T.eq(got.gender, m[5], "TR["..spec.id.."]#"..i.." tri-state gender")
      T.eq(got.female, m[5] == 1, "TR["..spec.id.."]#"..i.." female flag")
      local gotMoves = {}
      for _, mv in ipairs(got.moves) do gotMoves[#gotMoves+1] = mv.id end
      T.same(gotMoves, m[6], "TR["..spec.id.."]#"..i.." moves")
    end
  end

  -- Tri-state gender on Rules.mon for genderless / female-only / male-only species
  local mag = Rules.mon(cart, 81, 15)
  T.eq(mag.gender, 2, "Magnemite (ratio 255) has gender=2")
  T.eq(mag.female, false, "Magnemite female=false")
  local mil = Rules.mon(cart, 241, 19)
  T.eq(mil.gender, 1, "Miltank (ratio 254) has gender=1")
  local nidoM = Rules.mon(cart, 32, 10)
  T.eq(nidoM.gender, 0, "NidoranM (ratio 0) has gender=0")

  -- 2B. Lum Berry (157) cures confusion alone AND status+confusion on both Miltank and player
  do
    local p = newPlayer({
      {species=156, level=25, isStarter=true, gender=0, item=157, moves={109, 52}},
    }, 137)
    local b = Battle.trainer(cart, p, 30)
    b.random = function() return 1 end
    advance(b)
    -- Swap directly to Whitney's Miltank (index 2, holds Lum Berry 157)
    b.enemyIndex, b.foe = 2, b.trainer.party[2]
    T.eq(b.foe.item, 157, "Miltank holds Lum Berry (157)")
    b.foe.volatile.confused = 3
    local msgs = b:_checkBerries()
    T.eq(b.foe.volatile.confused, nil, "Miltank Lum Berry cures confusion alone")
    T.eq(b.foe.item, nil, "Miltank Lum Berry consumed on confusion cure")
    T.check(#msgs == 1 and msgs[1]:find("confusion", 1, true) ~= nil, "Lum Berry prints confusion snap message")

    -- Player holding Lum Berry with sleep + nightmare + confusion cures all three
    b.ally.status, b.ally.sleep, b.ally.volatile.nightmare, b.ally.volatile.confused = "sleep", 2, true, 3
    p.party[1].status, p.party[1].sleep = "sleep", 2
    local pMsgs = b:_checkBerries()
    T.eq(b.ally.status, nil, "Player Lum Berry cures sleep")
    T.eq(b.ally.volatile.nightmare, nil, "Player Lum Berry clears Nightmare when curing sleep")
    T.eq(b.ally.volatile.confused, nil, "Player Lum Berry also clears confusion alongside status")
    T.eq(p.party[1].item, nil, "Player Lum Berry consumed on record")
    T.check(#pMsgs == 1, "Player Lum Berry emits berry cure message")
  end

  -- 2C. Encore runtime: mid-turn override, Battle:_select Fight lock, and clear on switch
  do
    local p = newPlayer({
      {species=156, level=14, isStarter=true, gender=0, moves={52, 43, 33}},
      {species=16, level=15, gender=1, moves={33}},
    }, 137)
    local b = Battle.trainer(cart, p, 30)
    b.random = function() return 1 end
    advance(b)
    -- Make Clefairy faster than Quilava so Clefairy Encores Quilava mid-turn
    b.foe.speed = 200
    b.ally.volatile.lastMove = "43" -- Leer
    local ember = b.ally.moves[1]
    local encore = b.foe.moves[3]
    T.eq(encore.id, 227, "Clefairy slot 3 is Encore")
    b.actions = {{user=b.foe, move=encore}, {user=b.ally, move=ember}}
    b:_advance() -- Clefairy uses Encore
    T.eq(b.ally.volatile.encore, "43", "Clefairy encores Quilava into Leer")
    local defBefore = b.foe.stages.defense or 0
    advance(b) -- Quilava's queued Ember is overridden to Leer mid-turn!
    T.eq(b.foe.stages.defense, defBefore - 1, "Mid-turn Encore overrides queued Ember to Leer")
    T.eq(b.ally.pp["52"], ember.maxPP, "Overridden Ember did not spend PP")

    -- Next turn: pressing Fight in Battle:_select auto-commits Leer without needing move menu
    b.menu, b.cursor = "command", 1
    b.foe.moves = {Rules.move(cart, 3, {})} -- Clefairy uses DoubleSlap
    b.foe.pp["3"] = 10
    local leerPP = b.ally.pp["43"]
    b:_select()
    advance(b)
    T.eq(b.ally.pp["43"], leerPP - 1, "Pressing Fight while Encored automatically executes Leer")

    -- Switching clears Encore
    T.check(b:switch(2, false), "Encored player can still switch Pokémon")
    advance(b)
    T.eq(b.ally.volatile.encore, nil, "New active Pokémon is not encored")
  end

  -- 2D. Attract/Cute Charm cleared on switch-out and on source faint (singles + doubles)
  do
    local p = newPlayer({
      {species=156, level=25, isStarter=true, gender=0, moves={52, 33}},
      {species=158, level=25, gender=0, moves={55, 33}},
    }, 137)
    local b = Battle.trainer(cart, p, 30)
    b.random = function() return 1 end
    advance(b)
    b.enemyIndex, b.foe = 2, b.trainer.party[2] -- female Miltank
    b.ally.volatile.infatuated = b.foe
    -- Switching clears infatuation on the outgoing ally and runs residual on the incoming ally
    T.check(b:switch(2, false), "Infatuated ally can switch out")
    advance(b)
    T.eq(b.ally.volatile.infatuated, nil, "Switched-in ally is not infatuated")
    T.eq(b.ally.volatile.flinch, nil, "Switch-in Stomp flinch clears at turn end")
    -- Source faint clears infatuation
    b.ally.volatile.infatuated = b.foe
    b.foe.hp = 1
    b.random = function(n) return n == 2 and 2 or 1 end
    runActions(b, {{user=b.ally, move=b.ally.moves[1]}})
    T.eq(b.ally.volatile.infatuated, nil, "Source faint clears infatuation")
  end

  -- 2E. Mimic (102): copies lastMove with 5 PP, executes it, never leaks to save, restores on switch/end
  do
    local p = newPlayer({
      {species=185, level=20, isStarter=true, gender=0, moves={175, 67, 88, 102}}, -- Route 36 Sudowoodo!
      {species=16, level=20, gender=0, moves={33}},
    }, 137)
    local b = Battle.trainer(cart, p, 30)
    b.random = function() return 1 end
    advance(b)
    b.foe.volatile.lastMove = "3" -- DoubleSlap
    local mimicMove = b.ally.moves[4]
    T.eq(mimicMove.id, 102, "Sudowoodo slot 4 is Mimic")
    local origMimicPP = b.ally.pp["102"]
    runActions(b, {{user=b.ally, move=mimicMove}})
    T.eq(b.ally.moves[4].id, 3, "Mimic temporarily replaces slot 4 with DoubleSlap")
    T.eq(b.ally.pp["3"], 5, "Mimicked move starts with 5 PP")
    T.check(b.ally.volatile.mimic ~= nil, "mimic restore record stored")
    -- Mid-battle save must NOT leak DoubleSlap into persistent party record
    b:_save()
    T.eq(p.party[1].moves[4], 102, "Persistent party record keeps Mimic in slot 4")
    T.eq(p.party[1].pp["3"], nil, "Persistent party record does not leak mimicked move PP")
    T.eq(p.party[1].pp["102"], origMimicPP - 1, "Persistent party record keeps Mimic remaining PP")
    -- Use the mimicked move once, then switch out and verify restoration
    runActions(b, {{user=b.ally, move=b.ally.moves[4]}})
    T.eq(b.ally.pp["3"], 4, "Mimicked DoubleSlap spends its own temporary PP")
    T.check(b:switch(2, false), "Switch out after Mimic")
    advance(b)
    T.eq(p.party[1].moves[4], 102, "Original Mimic preserved after switch")
    T.eq(p.party[1].pp["3"], nil, "Temporary PP absent from record after switch")
  end

  -- 2F. Metronome (118): spends Metronome PP, immediately executes called move without Struggle recoil
  do
    local p = newPlayer({
      {species=35, level=20, isStarter=true, gender=1, moves={118, 3}},
    }, 137)
    local b = Battle.trainer(cart, p, 30)
    -- First roll inside Metronome picks move 52 (Ember)
    b.random = seqRng({52, 1, 16, 1, 99}, 1)
    advance(b)
    local metPP = b.ally.pp["118"]
    local allyHp = b.ally.hp
    local foeHp = b.foe.hp
    runActions(b, {{user=b.ally, move=b.ally.moves[1]}})
    T.eq(b.ally.pp["118"], metPP - 1, "Metronome spends 1 PP")
    T.check(b.foe.hp < foeHp, "Metronome executed called Ember and damaged foe")
    T.eq(b.ally.hp, allyHp, "Metronome called move did NOT trigger Struggle recoil")
  end

  -- 2G. Pay Day (6): player Pay Day pays 5*level on win; enemy Pay Day (Beauty Samantha) does not
  do
    local p = newPlayer({
      {species=52, level=20, isStarter=true, gender=0, moves={6}},
    }, 137)
    local startMoney = p.money
    local b = Battle.trainer(cart, p, 70) -- Beauty Samantha (prize 896)
    b.random = function(n) return math.ceil(n / 2) end
    advance(b)
    b.foe.hp = 1
    b.trainer.party[2].hp = 1
    -- Player uses Pay Day twice -> +100 +100 = +200 bonus on top of 896 prize
    b:_act(b.ally.moves[1])
    advance(b)
    b:_act(b.ally.moves[1])
    advance(b)
    T.eq(b.result, "won", "Won against Beauty Samantha")
    T.eq(p.money - startMoney, 896 + 200, "Player Pay Day adds 5*level per hit on top of prize")

    -- Enemy Pay Day must NOT add coins to player's payout
    local p2 = newPlayer({
      {species=156, level=30, isStarter=true, gender=0, moves={52}},
    }, 137)
    local m2 = p2.money
    local b2 = Battle.trainer(cart, p2, 70)
    b2.random = function(n) return math.ceil(n / 2) end
    advance(b2)
    runActions(b2, {{user=b2.foe, move=b2.foe.moves[4]}}) -- Meowth's Pay Day
    T.eq(b2.payDay, nil, "Enemy Pay Day does not credit player payDay pool")
    b2.foe.hp = 1
    b2.trainer.party[2].hp = 1
    b2:_act(b2.ally.moves[1]); advance(b2)
    b2:_act(b2.ally.moves[1]); advance(b2)
    T.eq(b2.result, "won", "Beat Samantha cleanly")
    T.eq(p2.money - m2, 896, "Enemy Pay Day does not inflate player's prize payout")
  end

  -- 2H. Full deterministic battles: Whitney (TR 30), Morty (TR 31), Gym trainers, and Loss
  local function playFullTrainer(trId, mapId, partySpec, wantResult)
    local p = newPlayer(partySpec, mapId)
    local money0 = p.money
    local b = Battle.trainer(cart, p, trId)
    b.random = function(n) return math.max(1, math.floor(n / 2)) end
    local turns = 0
    for _ = 1, 600 do
      advance(b, 80)
      if b.phase == "done" then break end
      if b.panel and b.panel.page == "party" then
        local switched
        for i, rec in ipairs(p.party) do
          if i ~= b.active and Roster.eligible(rec) then
            switched = b:switch(i, true)
            break
          end
        end
        if not switched then break end
      elseif b.options then
        b.options.answer(false)
      else
        turns = turns + 1
        local avail = Rules.available(b.ally)
        -- Pick highest base-power damaging move against current foe
        local best, bestScore = avail[1], -1
        for _, mv in ipairs(avail) do
          local mult = mv.category ~= 2 and Rules.multiplier(mv.type, b.foe, b.ally) or 0
          local sc = (mv.power or 0) * mult
          if sc > bestScore then best, bestScore = mv, sc end
        end
        b:_act(best)
      end
    end
    T.eq(b.result, wantResult, "TR["..trId.."] full battle ended with "..wantResult)
    return b, p, p.money - money0, turns
  end

  -- Full win vs Whitney (TR 30)
  do
    local b, _, delta = playFullTrainer(30, 137, {
      {species=156, level=26, isStarter=true, gender=1, moves={52, 98}},
      {species=159, level=24, gender=1, moves={55, 44}},
    }, "won")
    T.eq(delta, 2280, "Whitney full win awards exact 2280 prize")
    T.eq(b.trainer.prize, 2280, "Whitney prize constant")
  end

  -- Full win vs Lass Cathy (TR 71) exercising Sing/Cute Charm
  do
    local _, _, delta = playFullTrainer(71, 137, {
      {species=156, level=22, isStarter=true, gender=0, moves={52, 98}},
    }, "won")
    T.eq(delta, 240, "Lass Cathy full win awards exact 240 prize")
  end

  -- Full win vs Morty (TR 31) with real Haunter/Gengar team
  do
    local _, _, delta = playFullTrainer(31, 80, {
      {species=156, level=40, isStarter=true, gender=0, moves={52, 44}},
      {species=159, level=40, gender=0, moves={44, 55}},
    }, "won")
    T.eq(delta, 2760, "Morty full win awards exact 2760 prize")
  end

  -- Full win vs Ecruteak Mediums (TR 494, 89, 493, 46)
  for _, row in ipairs({{494,768},{89,960},{493,1056},{46,960}}) do
    local _, _, delta = playFullTrainer(row[1], 80, {
      {species=159, level=28, isStarter=true, gender=0, moves={44}},
    }, "won")
    T.eq(delta, row[2], "Ecruteak Medium TR["..row[1].."] awards exact "..row[2].." prize")
  end

  -- Real player loss vs Whitney awards 0 prize and cleanly ends "lost"
  do
    local _, _, delta = playFullTrainer(30, 137, {
      {species=16, level=5, isStarter=true, gender=0, moves={33}},
    }, "lost")
    T.eq(delta, 0, "Losing to Whitney awards 0 prize")
  end

  -- 2I. Doubles (Twins TR 10): Encore target selection + Metronome spread move + Attract faint cleanup
  do
    local p = newPlayer({
      {species=35, level=22, isStarter=true, gender=1, moves={118, 227, 213, 3}},
      {species=156, level=22, gender=0, moves={52, 43}},
    }, 180)
    local b = Battle.trainer(cart, p, 10)
    b.random = seqRng({1}, 1)
    advance(b)
    T.check(b.double == true, "Twins battle is 2v2 doubles")
    -- Infatuate foe 1 with ally 2, then faint ally 2 -> foe 1 infatuation clears
    b.foes[1].gender = 1
    b.foes[1].volatile.infatuated = b.allies[2]
    b.allies[2].hp = 0
    b:_advance()
    advance(b)
    T.eq(b.foes[1].volatile.infatuated, nil, "Doubles ally faint clears foe's infatuation")

    -- Encore on ally 1 in doubles goes on without asking whom the move is for
    b.allies[1].volatile.encore, b.allies[1].volatile.encoreTurns = "3", 3
    b.commandSlot = 1
    b:_syncActive()
    b.moves = b.ally.moves
    b.menu, b.cursor = "command", 1
    local queued
    b._queueDouble = function(_, command) queued = command end
    b:_select()
    b._queueDouble = nil
    T.check(b.menu ~= "target", "Doubles Encore Fight asks for no target")
    T.eq(queued and queued.move.id, 3, "Doubles Encore takes the encored move")
    b.allies[1].volatile.encore, b.allies[1].volatile.encoreTurns, b.pendingMove = nil, nil, nil

    -- Metronome calling Surf (57, target=8 spread) executes cleanly across all other battlers in doubles
    local f1hp, f2hp = b.foes[1].hp, b.foes[2].hp
    b.random = seqRng({57, 1, 16, 1, 16, 1, 16, 1}, 1) -- Metronome calls Surf (57, spread!)
    runActions(b, {{user=b.allies[1], move=b.allies[1].moves[1]}})
    T.check(b.foes[1].hp < f1hp and b.foes[2].hp < f2hp, "Doubles Metronome calling spread Surf hits both foes")
  end
end

T.finish("game4_whitney_morty")
