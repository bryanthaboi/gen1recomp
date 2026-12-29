-- Focused regression suite for persistent roaming Pokémon (#2664):
-- Burned Tower B1F release (Raikou/Entei), save/Continue persistence without
-- regeneration, Johto route movement, Wild/Repel selection, battle flee/trap,
-- HP/status retention, capture, and KO. Suicune stays strictly on story scripts.
-- luajit tests/gen4/roamer_test.lua
-- HEARTGOLD_ROM=/path/to/your.nds luajit tests/gen4/roamer_test.lua
package.path = "./?.lua;./?/init.lua;" .. package.path

local T = require("tests.harness")
local Roamer = require("src.core.game4.field.Roamer")
local Wild = require("src.core.game4.battle.Wild")
local SaveSerializer = require("src.core.SaveSerializer")

local function seqRng(seq, fallback)
  local i = 0
  return function(a, b)
    i = i + 1
    local v = seq[i] or fallback or 1
    if b then
      if v < a then return a end
      if v > b then return b end
      return v
    end
    if v < 1 then return 1 end
    if v > a then return a end
    return v
  end
end

-- =========================================================================
-- 1. Synthetic unit tests (always run, no ROM required)
-- =========================================================================

local function makeSynthCart()
  local Binary = require("src.import.gen5.Binary")
  local _ = Binary
  -- Minimal personal record (44 bytes): HP=90(Raikou)/115(Entei), gender ratio=255 (genderless),
  -- growth=5, ability1=46 (Pressure), ability2=0.
  local function personal(species)
    local b = {}
    for i = 1, 44 do b[i] = 0 end
    local hp = species == 244 and 115 or species == 243 and 90 or 80
    local ratio = (species == 243 or species == 244) and 255 or species == 380 and 254 or 0
    b[1], b[2], b[3], b[4], b[5], b[6] = hp, 85, 75, 115, 115, 100
    b[7], b[8], b[9], b[10] = 13, 13, 3, 216
    b[17] = ratio
    b[20] = 0 -- growth table index 0
    b[23], b[24] = 46, 0
    return string.char(unpack(b))
  end
  local growth = string.rep("\0", 404)
  local learnset = string.char(0xFF, 0xFF)
  local moveRec = string.rep("\0", 16)
  return {
    member = function(_, path, id)
      if path == "a/0/0/2" then return personal(id) end
      if path == "a/0/0/3" then return growth end
      if path == "a/0/3/3" then return learnset end
      if path == "a/0/1/1" then return moveRec end
      error("unexpected cart path: " .. tostring(path))
    end,
  }
end

do
  local cart = makeSynthCart()
  local p = { map = 217, vars = {}, flags = {}, party = {} }
  local game = { cart = cart, player = p, world = { random = seqRng({100, 200, 10, 11, 12, 13, 14, 15, 7}, 1) } }

  -- Leaves saves without roamers untouched
  Roamer.prepare(cart, p)
  T.eq(p.roamers, nil, "Roamer.prepare leaves p.roamers nil when absent")
  T.eq(Roamer.active(p), false, "no roamers active before Burned Tower release")

  -- Create Raikou (0) & Entei (1); op 464 returns nil
  local ret0 = Roamer.create(game, 0)
  T.eq(ret0, nil, "Roamer.create returns nil (op 464 contract)")
  T.eq(Roamer.active(p), true, "roamer active after create(0)")
  local r0 = p.roamers["0"]
  T.eq(r0.species, 243, "id 0 creates Raikou (243)")
  T.eq(r0.level, 40, "Raikou is Lv 40")
  T.eq(r0.gender, 2, "Raikou is genderless (2)")
  T.eq(r0.hp, r0.maxHp, "Raikou starts at full HP")
  T.check(r0.loc >= 1 and r0.loc <= 16 and r0.map == Roamer.JOHTO_MAPS[r0.loc], "Raikou placed on a Johto route")
  T.same(p.roamers.history, {217}, "initial player history records Burned Tower B1F (217)")

  -- Calling create(0) again is a strict no-op (no regeneration!)
  local pid0, iv0, loc0 = r0.pid, r0.ivs[1], r0.loc
  game.world.random = seqRng({999, 888, 31, 31, 31, 31, 31, 31, 1}, 1)
  Roamer.create(game, 0)
  T.eq(p.roamers["0"].pid, pid0, "second create(0) does not regenerate Raikou PID")
  T.eq(p.roamers["0"].ivs[1], iv0, "second create(0) does not regenerate Raikou IVs")
  T.eq(p.roamers["0"].loc, loc0, "second create(0) does not relocate existing Raikou")

  -- Create Entei (1); invalid ids ignored; Suicune is never created
  Roamer.create(game, 1)
  local r1 = p.roamers["1"]
  T.eq(r1.species, 244, "id 1 creates Entei (244)")
  T.eq(r1.level, 40, "Entei is Lv 40")
  T.eq(r1.gender, 2, "Entei is genderless (2)")
  Roamer.create(game, 99)
  T.eq(p.roamers["99"], nil, "invalid roamer id is ignored")

  -- SaveSerializer + Roamer.prepare round-trip preserves state without regenerating
  r0.hp, r0.status, r0.sleep = 42, "sleep", 3
  local encoded = assert(SaveSerializer.encode(p))
  local loaded = assert(SaveSerializer.decode(encoded))
  Roamer.prepare(cart, loaded)
  T.eq(loaded.roamers["0"].pid, r0.pid, "Continue preserves Raikou PID")
  T.same(loaded.roamers["0"].ivs, r0.ivs, "Continue preserves Raikou IVs")
  T.eq(loaded.roamers["0"].hp, 42, "Continue preserves damaged Raikou HP")
  T.eq(loaded.roamers["0"].status, "sleep", "Continue preserves Raikou status")
  T.eq(loaded.roamers["0"].sleep, 3, "Continue preserves Raikou sleep turns")
  T.eq(loaded.roamers["0"].map, r0.map, "Continue preserves Raikou route")
  T.eq(loaded.roamers["1"].pid, r1.pid, "Continue preserves Entei PID")

  -- Sleep countdown reaching 0 before fleeing stays 0 across Roamer.prepare (not bumped to 1).
  loaded.roamers["0"].sleep = 0
  Roamer.prepare(cart, loaded)
  T.eq(loaded.roamers["0"].sleep, 0, "Roamer.prepare preserves sleep=0 without adding a turn")
  loaded.roamers["0"].sleep = -1
  Roamer.prepare(cart, loaded)
  T.eq(loaded.roamers["0"].sleep, 1, "Roamer.prepare normalizes out-of-range sleep to 1")
  loaded.roamers["0"].sleep = 3

  -- Movement rules: "warp" pushes history only, "step" moves adjacent (15/16) or random (1/16),
  -- avoiding history[2]; Route 39 dead-end jumps randomly when Route 38 is history[2]; "fly" randomizes all.
  local beforeMap0, beforeMap1 = loaded.roamers["0"].map, loaded.roamers["1"].map
  Roamer.move(loaded, 78, "warp", seqRng({1}, 1)) -- Ecruteak warp
  T.same(loaded.roamers.history, {78, 217}, "warp updates 2-step location history")
  T.eq(loaded.roamers["0"].map, beforeMap0, "door/stairs warp does not move Raikou")
  T.eq(loaded.roamers["1"].map, beforeMap1, "door/stairs warp does not move Entei")

  -- Place Raikou on Route 37 (loc 9, adj: R36=8, R38=10, R42=12) and Entei on Route 39 dead-end (loc 11, adj: R38=10)
  loaded.roamers["0"].loc, loaded.roamers["0"].map = 9, 41
  loaded.roamers["1"].loc, loaded.roamers["1"].map = 11, 43
  loaded.roamers.history = {42, 41} -- current=R38(42), prev=R37(41)
  -- Step onto map 40 -> history becomes {40, 42} (lastMap = R38 = 42!)
  -- Raikou (loc 9): roll 2 (~=1 -> adjacent), neighbors excluding 42(R38) are {8(R36), 12(R42)}; pick 1 -> loc 8 (Route 36 = 40)
  -- Entei (loc 11): roll 2 (~=1 -> adjacent), only neighbor is 10(R38 == lastMap!) -> random jump excluding 43 and 42!
  Roamer.move(loaded, 40, "step", seqRng({2, 1, 2, 1}, 1))
  T.eq(loaded.roamers["0"].map, 40, "step moves Raikou to adjacent Route 36 avoiding lastMap (Route 38)")
  T.check(loaded.roamers["1"].map ~= 43 and loaded.roamers["1"].map ~= 42,
    "Route 39 dead-end with Route 38 as lastMap jumps randomly elsewhere")

  -- 1/16 random jump during step & "fly" randomize
  local prev0 = loaded.roamers["0"].map
  Roamer.move(loaded, 41, "step", seqRng({1, 3, 1, 5}, 1))
  T.check(loaded.roamers["0"].map ~= prev0 and loaded.roamers["0"].map ~= 40,
    "1/16 step roll jumps Raikou randomly off current and lastMap")
  local flyPrev0, flyPrev1 = loaded.roamers["0"].map, loaded.roamers["1"].map
  Roamer.move(loaded, 78, "fly", seqRng({2, 4}, 1))
  T.check(loaded.roamers["0"].map ~= flyPrev0 and loaded.roamers["1"].map ~= flyPrev1,
    "fly/whiteout randomizes all active roamers")

  -- Wild.step + Wild.roll integration with Repel trick
  loaded.roamers["0"].loc, loaded.roamers["0"].map = 9, 41 -- Raikou on Route 37
  loaded.roamers["1"].loc, loaded.roamers["1"].map = 7, 39 -- Entei on Route 35
  local encTable = { u8 = function(at) return at == 0 and 25 or 14 end, u16 = function() return 16 end }
  local wGame = {
    cart = cart,
    world = { tile = function() return 2 end },
    wild = { steps = 4, turns = 0, dir = "up" },
    player = { map = 41, x = 5, z = 5, dir = "up", repel = 10, roamers = loaded.roamers,
      party = {{ species = 156, level = 39, hp = 90 }} },
  }
  local ctx = Wild.step(wGame, false)
  T.eq(#ctx.roamers, 1, "Wild.step attaches active roamers on current map")
  -- Repel Lv 39 allows Lv 40 Raikou on 50% coin flip (roll 2)!
  local sp, lv, rec, rid = Wild.roll(cart, encTable, seqRng({20, 25, 2}), 12, ctx)
  T.same({sp, lv, rid}, {243, 40, 0}, "Wild.roll selects Lv40 Raikou under Lv39 Repel")
  T.eq(rec, loaded.roamers["0"], "Wild.roll returns persistent roamer record")
  -- 50% coin flip miss (roll 1) falls through to normal wild (which Lv39 Repel suppresses)
  T.eq(Wild.roll(cart, encTable, seqRng({20, 25, 1, 1}), 12, ctx), nil, "Repel suppresses normal Lv14 fallback")
  -- Repel Lv 41 suppresses Lv 40 Raikou completely (no fallback!)
  ctx.repel = 41
  T.eq(Wild.roll(cart, encTable, seqRng({20, 25, 2}), 12, ctx), nil, "Repel Lv41 suppresses Lv40 Raikou completely")

  -- Roamer.afterBattle: flee keeps HP/status + relocates; catch clears + var=1; win KO clears + var=2;
  -- non-roamer battle relocates on <=30 roll.
  Roamer.afterBattle(loaded, 41, { roamerId = 0, foe = { hp = 17, maxHp = 128, status = "paralyze" } }, "fled", seqRng({1}, 1))
  T.eq(loaded.roamers["0"].hp, 17, "afterBattle flee saves damaged HP")
  T.eq(loaded.roamers["0"].status, "paralyze", "afterBattle flee saves status")
  Roamer.afterBattle(loaded, 41, { roamerId = 0, foe = { hp = 17, maxHp = 128, status = "toxic" } }, "fled", seqRng({1}, 1))
  T.eq(loaded.roamers["0"].status, "toxic", "and bad poison")
  loaded.roamers["0"].status = "paralyze"
  T.check(loaded.roamers["0"].map ~= 41, "afterBattle flee relocates Raikou off map 41")
  -- Non-roamer wild battle on Entei's map (39): roll 50 keeps it, roll 30 relocates it
  Roamer.afterBattle(loaded, 39, nil, "won", seqRng({50}, 50))
  T.eq(loaded.roamers["1"].map, 39, "non-roamer battle >30 keeps Entei on route")
  Roamer.afterBattle(loaded, 39, nil, "won", seqRng({30}, 1))
  T.check(loaded.roamers["1"].map ~= 39, "non-roamer battle <=30 relocates Entei off route")
  -- Catch Raikou -> cleared, var 0x4045 = 1
  Roamer.afterBattle(loaded, loaded.roamers["0"].map, { roamerId = 0, foe = { hp = 17 } }, "caught", seqRng({1}, 1))
  T.eq(loaded.roamers["0"], nil, "catching Raikou removes it from active roamers")
  T.eq(loaded.vars[tostring(0x4045)], 1, "catching Raikou sets VAR_ROAMER_RAIKOU_STATUS = 1")
  -- KO Entei -> cleared, var 0x4046 = 2
  Roamer.afterBattle(loaded, loaded.roamers["1"].map, { roamerId = 1, foe = { hp = 0 } }, "won", seqRng({1}, 1))
  T.eq(loaded.roamers["1"], nil, "defeating Entei removes it from active roamers")
  T.eq(loaded.vars[tostring(0x4046)], 2, "defeating Entei sets VAR_ROAMER_ENTEI_STATUS = 2")
  T.eq(Roamer.active(loaded), false, "no roamers active once both are caught/defeated")
end

-- =========================================================================
-- 2. ROM-backed end-to-end verification (release, Save/Continue, route walk,
--    real grass encounter, flee/trap/Roar, HP/status retention, catch & KO)
-- =========================================================================
local romPath = os.getenv("HEARTGOLD_ROM")
if romPath and romPath ~= "" then
  local Cart = require("src.import.gen4.Cart")
  local World = require("src.core.game4.World")
  local Profile = require("src.core.game4.Profile")
  local Battle = require("src.core.game4.battle.Battle")
  local Roster = require("src.core.game4.battle.Roster")
  local Rules = require("src.core.game4.battle.Rules")
  local Archive = require("src.core.game4.audio.Archive")
  local Sequence = require("src.core.game4.audio.Sequence")

  local fh = assert(io.open(romPath, "rb"))
  local cart = Cart.open(fh:read("*a"))
  fh:close()
  local world = World.new(cart)

  local function advance(b, limit)
    for _ = 1, (limit or 80) do
      if b.phase == "choose" or b.phase == "done" then return end
      b:_advance()
    end
  end

  -- 2A. Verify Raikou (1123) and Entei (1122) battle themes exist and render audio in ROM
  local archive = Archive.new(cart:readSound())
  for _, seqId in ipairs({1122, 1123}) do
    local seq, l, r, peak = Sequence.new(archive, seqId), {}, {}, 0
    for _ = 1, 6 do
      for i = 1, 4096 do l[i], r[i] = 0, 0 end
      seq:render(l, r, 4096)
      for i = 1, 4096 do peak = math.max(peak, math.abs(l[i]), math.abs(r[i])) end
    end
    T.check(peak > 0.001, "roamer battle sequence " .. seqId .. " is audible in ROM")
  end

  -- 2B. Release Raikou (0) & Entei (1) on Burned Tower B1F (map 217), save & Continue without regeneration
  local p = Profile.new(0, "ETHAN")
  p.map, p.x, p.z, p.starter = 217, 15, 16, 155
  p.party = {
    { species = 94, level = 55, isStarter = true, moves = {212, 86, 33, 247} }, -- Fast Gengar: Mean Look, T-Wave, Tackle, Shadow Ball
    { species = 50, level = 35, ability = 71, moves = {10} },                  -- Arena Trap Diglett
  }
  p.inventory = { ["1"] = 5, ["4"] = 10 } -- Master Balls + Poké Balls
  Profile.prepare(p)
  Roster.prepare(cart, p)

  local g = { cart = cart, world = world, player = p }
  world.random = seqRng({1000, 2000, 15, 15, 15, 15, 15, 15, 8, 3000, 4000, 20, 20, 20, 20, 20, 20, 6}, 1)
  Roamer.create(g, 0) -- Raikou -> loc 8 (Route 36 = 40)
  Roamer.create(g, 1) -- Entei  -> loc 6 (Route 34 = 38)
  T.eq(p.roamers["0"].species, 243, "ROM Burned Tower creates Raikou (243)")
  T.eq(p.roamers["0"].map, 40, "Raikou initially placed on reachable Route 36 (40)")
  T.eq(p.roamers["1"].species, 244, "ROM Burned Tower creates Entei (244)")
  T.eq(p.roamers["1"].map, 38, "Entei initially placed on reachable Route 34 (38)")

  -- Save -> decode -> Profile.refusal + Roamer.prepare -> identical beasts (no regeneration!)
  local savedText = assert(SaveSerializer.encode(p))
  local cont = assert(SaveSerializer.decode(savedText))
  T.eq(Profile.refusal(world, cont), nil, "Save with active roamers passes Profile.refusal")
  Profile.prepare(cont)
  Roamer.prepare(cart, cont)
  Roster.prepare(cart, cont)
  T.eq(cont.roamers["0"].pid, p.roamers["0"].pid, "Continue keeps exact Raikou PID")
  T.same(cont.roamers["0"].ivs, p.roamers["0"].ivs, "Continue keeps exact Raikou IVs")
  T.eq(cont.roamers["0"].hp, p.roamers["0"].hp, "Continue keeps exact Raikou HP")
  T.eq(cont.roamers["1"].pid, p.roamers["1"].pid, "Continue keeps exact Entei PID")

  -- 2C. Real movement from Burned Tower -> Ecruteak (warp) -> Route 37 (step connection),
  --     moving Raikou from Route 36 (loc 8) onto Route 37 (loc 9 = map 41), then real grass encounter!
  Roamer.move(cont, 78, "warp", seqRng({1}, 1))
  T.eq(cont.roamers["0"].map, 40, "leaving Burned Tower into Ecruteak does not move Raikou")
  -- Step from Ecruteak (78) onto Route 37 (41): Raikou at loc 8 (R36 adj: R31=3, R32=4, R37=9) picks index 3 -> loc 9 (map 41)!
  Roamer.move(cont, 41, "step", seqRng({2, 3, 2, 1}, 1))
  T.eq(cont.roamers["0"].map, 41, "stepping Ecruteak->Route 37 moves Raikou onto Route 37 (41)")

  -- Real Wild.step + World:encounter on Route 37 grass (389, 196)
  cont.map, cont.x, cont.z, cont.dir = 41, 389, 196, "up"
  world.random = seqRng({20, 25, 2}, 1) -- walk 20%, rate 25%, roamer coin flip 2 -> Raikou!
  local stepGame = { cart = cart, world = world, player = cont, wild = { steps = 4, turns = 0, dir = "up" } }
  local ctx = Wild.step(stepGame, false)
  local sp, lv, rec, rid = world:encounter(41, 389, 196, 12, ctx)
  T.same({sp, lv, rid}, {243, 40, 0}, "Route 37 grass yields real Raikou encounter")
  T.eq(rec, cont.roamers["0"], "encounter returns live persistent Raikou record")

  -- 2D. Battle 1: Faster Gengar uses Thunder Wave, then untrapped Raikou flees cleanly (msg 784),
  --     persisting paralysis & relocating off Route 37.
  local b1 = Battle.roamer(cart, cont, rec, rid)
  b1.random = function(n) return n == 16 and 16 or 1 end
  T.eq(b1.foe.pid, rec.pid, "Battle.roamer loads exact Raikou PID")
  T.eq(b1.foe.hp, rec.hp, "Battle.roamer loads exact Raikou HP")
  T.eq(b1.foe.ability, 46, "Raikou has Pressure (46)")
  b1:_act(b1.ally.moves[2]) -- Thunder Wave (86)
  advance(b1)
  T.eq(b1.result, "fled", "untrapped Raikou flees on turn 1 after player acts")
  T.eq(b1.foe.status, "paralyze", "faster Gengar paralyzed Raikou before it fled")
  T.check(b1.message:find("fled", 1, true) ~= nil, "roamer flee displays wild fled message (784)")
  Roamer.afterBattle(cont, 41, b1, b1.result, seqRng({1}, 1))
  T.eq(cont.roamers["0"].status, "paralyze", "paralysis persists on Raikou after flee")
  T.check(cont.roamers["0"].map ~= 41, "Raikou relocates away from Route 37 after fleeing")

  -- 2E. Battle 2: Re-encounter Raikou (still paralyzed!), trap with Mean Look -> Raikou stays & attacks
  --     (or uses Roar), then damage it and catch with Master Ball -> exact PID/IVs/status in party!
  local b2 = Battle.roamer(cart, cont, cont.roamers["0"], 0)
  T.eq(b2.foe.status, "paralyze", "re-encountered Raikou is still paralyzed")
  T.eq(b2.foe.pid, rec.pid, "re-encountered Raikou has identical PID")
  b2.random = function(n) return n == 4 and 2 or n == 16 and 16 or math.min(n, 100) end -- no full-para, no crit
  b2.foe.moves = { Rules.move(cart, 98, b2.foe.pp) } -- Quick Attack so trapped Raikou attacks cleanly instead of Roar
  b2:_act(b2.ally.moves[1]) -- Mean Look (212)
  advance(b2)
  T.eq(b2.phase, "choose", "Mean Look prevents Raikou from fleeing on turn 1")
  T.eq(b2.foe.volatile.trapped, true, "Raikou is trapped by Mean Look")
  -- Damage Raikou with Shadow Ball, then catch with Master Ball
  b2:_act(b2.ally.moves[4]) -- Shadow Ball
  advance(b2)
  T.check(b2.foe.hp < b2.foe.maxHp and b2.foe.hp > 0, "damaged trapped Raikou stays in battle")
  local hpAtCatch = b2.foe.hp
  T.check(b2:useItem(1), "throw Master Ball at weakened paralyzed Raikou")
  advance(b2)
  T.eq(b2.result, "caught", "Raikou caught cleanly")
  local caught = cont.party[3]
  T.eq(caught and caught.species, 243, "caught Raikou added to party")
  T.eq(caught.pid, rec.pid, "caught Raikou preserves exact roamer PID")
  T.same(caught.ivs, rec.ivs, "caught Raikou preserves exact roamer IVs")
  T.eq(caught.hp, hpAtCatch, "caught Raikou preserves battle HP")
  T.eq(caught.status, "paralyze", "caught Raikou preserves paralysis")
  Roamer.afterBattle(cont, cont.roamers["0"].map, b2, b2.result, seqRng({1}, 1))
  T.eq(cont.roamers["0"], nil, "caught Raikou removed from active roamers")
  T.eq(cont.vars[tostring(0x4045)], 1, "caught Raikou sets VAR_ROAMER_RAIKOU_STATUS = 1")
  T.check(cont.roamers["1"] ~= nil and cont.roamers["1"].active, "Entei remains active after Raikou is caught")

  -- 2F. Battle 3: Entei trapped by Arena Trap (Diglett slot 2) uses Fire Spin (vortex 242) / Roar (ends "fled"),
  --     then KO clears Entei with status var = 2.
  local enteiRec = cont.roamers["1"]
  -- Swap Diglett (Arena Trap ab 71) to lead
  cont.party[1], cont.party[2] = cont.party[2], cont.party[1]
  local b3 = Battle.roamer(cart, cont, enteiRec, 1)
  b3.foe.moves = { Rules.move(cart, 83, b3.foe.pp) } -- Fire Spin (83)
  b3.random = function(n) return n == 16 and 16 or 1 end
  b3:_act(b3.ally.moves[1]) -- Scratch
  advance(b3)
  T.eq(b3.phase, "choose", "Arena Trap prevents Entei from fleeing")
  T.check((b3.ally.volatile.wrap or 0) > 0, "trapped Entei uses Fire Spin vortex trap")
  -- Entei using Roar (46) ends battle as "fled" and preserves Entei's damaged HP
  local enteiHp = b3.foe.hp
  b3.foe.moves = { Rules.move(cart, 46, b3.foe.pp) }
  b3:_act(b3.ally.moves[1])
  advance(b3)
  T.eq(b3.result, "fled", "trapped Entei using Roar ends wild battle as fled")
  Roamer.afterBattle(cont, enteiRec.map, b3, b3.result, seqRng({1}, 1))
  T.check(cont.roamers["1"].hp <= enteiHp and cont.roamers["1"].hp > 0, "Entei preserves damaged HP after Roar flee")

  -- Final KO removes Entei and sets var 0x4046 = 2
  cont.party[1], cont.party[2] = cont.party[2], cont.party[1] -- Gengar back to lead
  local b4 = Battle.roamer(cart, cont, cont.roamers["1"], 1)
  b4.foe.hp = 1
  b4.random = function(n) return n == 16 and 16 or 1 end
  b4:_act(b4.ally.moves[4]) -- Shadow Ball KO
  advance(b4)
  T.eq(b4.result, "won", "KOing Entei ends battle with won")
  Roamer.afterBattle(cont, cont.roamers["1"].map, b4, b4.result, seqRng({1}, 1))
  T.eq(cont.roamers["1"], nil, "KO'd Entei removed from active roamers")
  T.eq(cont.vars[tostring(0x4046)], 2, "KO'd Entei sets VAR_ROAMER_ENTEI_STATUS = 2")
  T.eq(Roamer.active(cont), false, "all roamers cleared after Raikou catch and Entei KO")

  -- 2G. Full real Game4 end-to-end flow: Burned Tower B1F (map 217) cutscene -> op 464 release ->
  --     Save & Continue (via="boot") -> real Game4:walk across Ecruteak (78) -> Route 37 (41) ->
  --     4 real grass steps -> Game4:startBattle Raikou (BGM 1123) -> flee keeps paralysis & relocates ->
  --     re-encounter & Master Ball catch through Game4:capture!
  do
    local Game = require("src.core.Game4")
    local Dialogue = require("src.core.game4.Dialogue")
    local Font = require("src.core.game4.Font")
    local Hud = require("src.core.game4.Hud")
    local function noop() end
    local function makeGame(player)
      local g4 = Game.new()
      local cues = {}
      g4.cart, g4.world = cart, World.new(cart)
      g4.dialogue = Dialogue.new(cart)
      g4.hud = setmetatable({ font = Font.new(cart, 0) }, Hud)
      g4.audio = {
        play = function(_, id) cues[#cues + 1] = id end,
        stopMusic = noop,
        fadeMusic = function() return false end,
        effect = noop,
        effectPlaying = function() return false end,
        stopEffect = noop,
        cry = noop,
        cryPlaying = function() return false end,
        fanfare = noop,
        fanfarePlaying = function() return false end,
        ambient = noop,
      }
      g4.player = player
      g4.world:setPlayer(player)
      return g4, cues
    end
    local function stepDir(g4, dir)
      g4:walk(dir)
      if g4.motion and g4.motion.dest then g4:arrive() end
    end
    local function driveScene(g4, limit)
      for _ = 1, (limit or 600) do
        if not (g4.events and g4.events.thread) and not g4.dialog then break end
        if g4.dialog then g4:advance("z") end
        if g4.events and g4.events.thread then g4.events:update(0.2) end
      end
    end
    local function driveBattle(g4, limit)
      local b = g4.battle
      if not b then return end
      for _ = 1, (limit or 120) do
        if not g4.battle or b.phase == "choose" or b.phase == "done" or b.options then return end
        b.transition, b.anim, b.printer, b.waitFanfare = nil, nil, nil, nil
        b:_advance()
      end
    end

    -- Start on Burned Tower B1F (map 217) at (21, 16) just east of the (20, 16) cutscene trigger
    local p0 = Profile.new(0, "ETHAN")
    p0.map, p0.x, p0.z, p0.dir, p0.starter = 217, 21, 16, "left", 155
    p0.party = {
      { species = 94, level = 55, isStarter = true, moves = {212, 86, 33, 247} },
    }
    p0.inventory = { ["1"] = 5 }
    Profile.prepare(p0)
    Roster.prepare(cart, p0)
    local g1 = makeGame(p0)
    g1:place(true)
    T.eq(Roamer.active(p0), false, "Game4: no roamers active before Burned Tower B1F cutscene")
    stepDir(g1, "left") -- steps onto (20, 16), triggering real Burned Tower B1F script (op 523 + op 464)!
    driveScene(g1)
    T.eq(g1.events.thread, nil, "Burned Tower B1F beast-release cutscene finishes cleanly")
    T.check(p0.roamers and p0.roamers["0"] and p0.roamers["0"].species == 243,
      "Burned Tower B1F cutscene releases Raikou via op 464")
    T.check(p0.roamers and p0.roamers["1"] and p0.roamers["1"].species == 244,
      "Burned Tower B1F cutscene releases Entei via op 464")
    T.eq(p0.roamers["2"], nil, "Suicune stays on story scripts (not added to p.roamers)")
    T.eq(p0.roamers["3"], nil, "no extra roamers added by Burned Tower B1F")

    -- Save & Continue through real Game4:place() (via="boot"): exact beasts preserved (no regeneration),
    -- routes refreshed per field_warp_tasks.c:440
    local raikouPid, enteiPid = p0.roamers["0"].pid, p0.roamers["1"].pid
    local raikouIvs = { unpack(p0.roamers["0"].ivs) }
    local raikouBeforeCont = p0.roamers["0"].map
    local blob = assert(SaveSerializer.encode(p0))
    local p1 = assert(SaveSerializer.decode(blob))
    T.eq(Profile.refusal(world, p1), nil, "Game4 Burned Tower post-release save passes Profile.refusal")
    local g2, cues2 = makeGame(p1)
    g2.world.random = seqRng({1, 2}, 1)
    g2:place() -- boot/Continue!
    T.eq(p1.roamers["0"].pid, raikouPid, "Game4 Continue preserves Raikou PID without regenerating")
    T.same(p1.roamers["0"].ivs, raikouIvs, "Game4 Continue preserves Raikou IVs")
    T.eq(p1.roamers["1"].pid, enteiPid, "Game4 Continue preserves Entei PID")
    T.check(p1.roamers["0"].map ~= raikouBeforeCont, "Game4 Continue relocates Raikou per field_warp_tasks.c:440")

    -- Place Raikou on Route 36 (loc 8 = map 40) and player in Ecruteak (78) at (391, 191),
    -- then walk south via real Game4:walk + Game4:arrive across the Ecruteak -> Route 37 boundary!
    p1.roamers["0"].loc, p1.roamers["0"].map = 8, 40
    p1.roamers.history = {78}
    p1.map, p1.x, p1.z, p1.dir = 78, 391, 191, "down"
    g2.world.random = seqRng({2, 3, 2, 1}, 1) -- Raikou adj from R36 picks index 3 -> loc 9 (Route 37 = 41)!
    stepDir(g2, "down")
    T.eq(p1.map, 41, "Game4:walk crosses Ecruteak -> Route 37 boundary")
    T.eq(p1.roamers["0"].map, 41, "Game4:arrive moves Raikou onto Route 37 (41)")

    -- Walk 4 real steps in Route 37 grass (389..393, 196) -> Game4 starts real Battle.roamer with BGM 1123!
    p1.x, p1.z, p1.dir = 389, 196, "right"
    Wild.reset(g2)
    g2.world.random = seqRng({20, 25, 2}, 1) -- step 4 rolls encounter + Raikou coin flip!
    for _ = 1, 4 do stepDir(g2, "right") end
    T.check(g2.battle ~= nil and g2.battle.roamerId == 0 and g2.battle.foe.species == 243,
      "Game4:arrive starts real Raikou roamer battle on Route 37 grass")
    T.eq(cues2[#cues2], 1123, "Game4:startBattle plays SEQ_GS_VS_RAIKOU (1123)")

    -- Battle 1 through Game4: Gengar paralyzes Raikou -> Raikou flees -> Game4 done persists status & relocates
    g2.battle.random = function(n) return n == 16 and 16 or 1 end
    g2.world.random = seqRng({1}, 1)
    driveBattle(g2)
    g2.battle:_act(g2.battle.ally.moves[2]) -- Thunder Wave
    driveBattle(g2)
    T.eq(g2.battle, nil, "Game4 clears battle after Raikou flees")
    T.eq(cues2[#cues2], 41, "Game4 restores Route 37 music after Raikou flees")
    T.eq(p1.roamers["0"].status, "paralyze", "Game4 afterBattle persists Raikou paralysis")
    T.check(p1.roamers["0"].map ~= 41, "Game4 afterBattle relocates Raikou off Route 37")

    -- Battle 2 through Game4: re-encounter Raikou -> still paralyzed -> Mean Look + Master Ball capture!
    p1.roamers["0"].loc, p1.roamers["0"].map = 9, 41
    g2:startBattle(243, 40, nil, p1.roamers["0"], 0)
    T.eq(g2.battle.foe.status, "paralyze", "Game4 re-encounter loads persisted paralysis")
    T.eq(g2.battle.foe.pid, raikouPid, "Game4 re-encounter loads persisted PID")
    g2.battle.random = function(n) return n == 4 and 2 or n == 16 and 16 or math.min(n, 100) end
    g2.battle.foe.moves = { Rules.move(cart, 98, g2.battle.foe.pp) }
    driveBattle(g2)
    g2.battle:_act(g2.battle.ally.moves[1]) -- Mean Look
    driveBattle(g2)
    T.check(g2.battle ~= nil and g2.battle.foe.volatile.trapped, "Game4 Mean Look keeps Raikou from fleeing")
    T.check(g2.battle:useItem(1), "Game4 Master Ball throw catches Raikou")
    driveBattle(g2)
    -- Decline nickname prompt (Game4:capture)
    if g2.battle and g2.battle.options then
      g2.battle.options.answer(false)
      driveBattle(g2)
    end
    T.eq(g2.battle, nil, "Game4 capture flow completes cleanly back to field")
    T.eq(p1.roamers["0"], nil, "Game4 afterBattle removes caught Raikou")
    T.eq(p1.vars[tostring(0x4045)], 1, "Game4 sets VAR_ROAMER_RAIKOU_STATUS = 1")
    T.eq(p1.party[2] and p1.party[2].species, 243, "Caught Raikou joins player party")
    T.eq(p1.party[2] and p1.party[2].pid, raikouPid, "Caught Raikou keeps exact released PID")
    T.eq(p1.party[2] and p1.party[2].status, "paralyze", "Caught Raikou keeps battle paralysis")
    T.check(p1.roamers["1"] ~= nil and p1.roamers["1"].active, "Entei stays roaming after Raikou is caught")
  end
end

T.finish("game4_roamer")
