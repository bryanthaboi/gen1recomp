local T = require("tests.harness")
local Animation = require("src.core.game4.battle.Animation")
local Battle = require("src.core.game4.battle.Battle")
local Portrait = require("src.core.game4.battle.Portrait")
local Profile = require("src.core.game4.Profile")
local Rules = require("src.core.game4.battle.Rules")
local Roster = require("src.core.game4.battle.Roster")
local SaveSerializer = require("src.core.SaveSerializer")

-- A deliberately synthetic cartridge exercises the turn loop on CI, where
-- no private data can be assumed. The optional block tests actual ROM files.
local fixture = {}
local function word(n) return string.char(n % 256, math.floor(n / 256)) end
function fixture:member(path, index)
  if path == "a/0/0/2" then
    local speed = index == 152 and 100 or 20
    return string.char(50, 50, 50, speed, 50, 50, 0, 0, 0, 70) .. string.rep("\0", 10)
  elseif path == "a/0/0/3" then
    local values = {}
    for level = 0, 100 do values[#values + 1] = word(20 * level) .. word(0) end
    return table.concat(values)
  elseif path == "a/0/3/4" then return string.rep("\0", 44)
  elseif path == "a/0/3/3" then
    return word(512 + 33) .. word(512 + 45) .. word(6 * 512 + 75) .. word(65535)
  elseif path == "a/0/1/1" then
    local status = index == 45
    return word(status and 18 or 0) .. string.char(status and 2 or 0, status and 0 or 60, 0, 100, 8, 0, 0, 0, 0)
  end
  error("unexpected archive " .. path)
end

local function first() return 1 end

-- The reward is saved with the gain line. The HUD stays at the old total
-- until then and traverses each level exactly once. The two pages of numbers
-- after a level wait for a button.
local function checkReward(start, foeLevel, goal, speed)
  local p = {starter=152,experience=start}
  local b = Battle.new(fixture,p,16,foeLevel)
  b.animated,b.foe.hp = true,0
  b.audio = {effect=function() end,stopEffect=function() end}
  b:_advance()
  T.eq(p.experience,start,"nothing yet during the faint message")
  local old,shown = Animation.expStatus(b)
  T.same({old.level,old.hp,shown},{5,20,start},"no early level, HP or EXP during the faint message")
  local previous,levels,pages = start,{},0
  for _ = 1,900 do
    if b.levelWindow and not b.timer then
      pages = pages+1
      b:keypressed("z")
    end
    b:update(speed/30)
    local mon,xp = Animation.expStatus(b)
    if xp<previous or xp>goal then error("displayed EXP rolled back or overshot") end
    if xp>mon.level*20 and xp<(mon.level+1)*20 then levels[mon.level]=true end
    previous=xp
    if b.phase=="done" then break end
  end
  T.same({b.phase,previous,p.experience},{"done",goal,goal},"EXP settles at the saved total")
  T.eq(pages,2*(math.floor(goal/20)-5),"two pages of numbers for each level")
  for level=5,math.ceil(goal/20)-1 do
    T.check(levels[level],"level "..level.." animates its EXP instead of jumping to the end")
  end
end
checkReward(104,1,114,1)
checkReward(100,2,120,1)
checkReward(100,3,130,4)
checkReward(100,5,150,1)

local function attackUntilEnd(battle)
  battle.random = first
  for _ = 1, 60 do
    if battle.phase == "done" then return battle.result end
    battle:keypressed("z")
  end
  error("battle did not end")
end

local player = { starter = 152 }
local callbacks = {}
local function finished(result) callbacks[#callbacks + 1] = result end
local battle = Battle.new(fixture, player, 16, 3, finished)
battle.random = first
local sounds = {}
battle.audio = {effect = function(_, name) sounds[#sounds + 1] = name end}
T.eq(player.hp, 20, "default starter HP")
T.eq(player.experience, 100, "initial EXP comes from growth table")
T.eq(#battle.moves, 2, "higher level moves are hidden")
T.eq(battle.menu, "field", "show both battlers first")
battle:keypressed("z")
T.eq(battle.menu, "command", "opening prompt reveals command screen")
battle:keypressed("left")
battle:keypressed("z")
T.eq(battle.panel.page, "bag", "Bag opens pockets")
battle:keypressed("right")
battle:keypressed("z")
T.eq(battle.panel.page, "pocket", "empty pockets can be viewed")
battle:keypressed("x")
battle:keypressed("x")
T.eq(battle.panel, nil, "return to command screen")
battle:mousepressed(432, 330, 1)
T.eq(battle.panel.page, "party", "tap on party")
battle:mousepressed(72, 32, 1)
T.eq(battle.panel.page, "shift", "tap on active starter")
battle:keypressed("down")
battle:keypressed("z")
T.eq(battle.panel.page, "summary", "look at its summary")
battle:keypressed("right")
battle:keypressed("right")
battle:keypressed("z")
T.eq(battle.panel.page, "moves", "inspect moves")
battle:keypressed("x")
T.same({battle.panel.page, battle.panel.cursor}, {"shift", 3}, "back to its menu")
battle:keypressed("x")
battle:keypressed("x")
T.eq(battle.turns, 0, "looking at the party does not consume a turn")
battle:mousepressed(256, 150, 1)
T.eq(battle.menu, "moves", "select Fight")
battle:mousepressed(64, 230, 1)
T.eq(battle.turns, 0, "blank move is not Run")
battle:mousepressed(256, 344, 1)
T.eq(battle.menu, "command", "cancel move selection")
battle:keypressed("z")
battle:keypressed("right")
battle:keypressed("z")
T.eq(battle.foe.stages.attack, -1, "Growl lowers attack")
T.eq(player.pp["45"], 7, "status move spends PP")
T.eq(#sounds, 0, "status moves do not play impact sounds")
battle:update(1.2)
T.eq(sounds[1], "hit", "damaging move plays impact sound")
T.check(player.hp < player.maxHp and player.hp > 0, "enemy action updates field HP")
battle:update(1.2)
T.eq(battle.phase, "choose", "timed actions return to choices")
battle:keypressed("z")
battle:keypressed("z")
battle:keypressed("left")
T.eq(attackUntilEnd(battle), "won", "fighting resolves the encounter")
T.eq(player.level, 6, "level increases on crossing threshold")
T.eq(player.experience, 130, "EXP keeps overflow into next level")
T.eq(battle.ally.moves[3].id, 75, "level-up move added")
T.eq(player.maxHp, 22, "level recalculates max HP")
T.eq(callbacks[1], "won", "field receives victory")
battle:update(5)
battle:keypressed("return")
T.eq(#callbacks, 1, "completion callback fires only once")

local priorHp = player.hp
battle = Battle.new(fixture, player, 19, 3, finished)
T.eq(battle.ally.hp, priorHp, "HP persists")
T.eq(battle.ally.pp["45"], 7, "PP persists")
battle:keypressed("x")
battle:keypressed("z")
battle:update(2)
T.eq(callbacks[2], "fled", "fast starter can run")
T.eq(player.experience, 130, "escape does not award EXP")
player.hp = 1
battle = Battle.new(fixture, player, 19, 12, finished)
battle.random = first
battle:mousepressed(30, 308, 1)
battle:mousepressed(256, 150, 1)
battle:mousepressed(64, 110, 1)
T.eq(battle.turns, 1, "tap through prompt, Fight and move")
T.eq(attackUntilEnd(battle), "lost", "low HP starter can faint")
T.eq(player.hp, 0, "HP does not become negative")
T.eq(callbacks[3], "lost", "field receives loss")
Battle.heal(fixture, player)
T.eq(player.hp, player.maxHp, "healing restores HP")
T.eq(player.pp["45"], 8, "healing replenishes PP")
player.pp["33"] = 0
battle = Battle.new(fixture, player, 16, 3)
for _ = 1, 3 do battle:keypressed("z") end
T.eq(battle.moves[1].id, 33, "an empty move retains its original slot")
T.eq(battle.turns, 0, "selecting a depleted move does not pass the turn")
T.check(battle.emptyPP, "a depleted move reports its condition")
battle:update(2)
T.eq(battle.emptyPP, nil, "PP warning returns to the move menu")
for key in pairs(player.pp) do player.pp[key] = 0 end
battle = Battle.new(fixture, player, 16, 3)
T.eq(battle.moves[1].name, "Struggle", "PP exhaustion cannot lock combat")

-- Traded Pokémon obedience (#363): synthetic CI checks (no ROM required).
do
  local function rolls(...)
    local list, i = {...}, 0
    return function(n)
      i = i + 1
      return assert(list[i], "unexpected roll of " .. n .. " at #" .. i)
    end
  end
  local function mkPlayer(badges, badgeSet)
    local p = {name="Ethan", trainerId=12345, sprite=0, starter=152, badges=badges or 0, badgeSet=badgeSet}
    return p
  end
  -- Badge/level thresholds from battle_controller_player.c:TryDisobedience.
  T.eq(Rules.obedienceLevel(mkPlayer(0, {})), 10, "0 badges obey up to Lv10")
  T.eq(Rules.obedienceLevel(mkPlayer(1, {["0"]=true})), 20, "1 badge (Zephyr) obeys up to Lv20")
  T.eq(Rules.obedienceLevel(mkPlayer(2, {["0"]=true, ["1"]=true})), 30, "2 badges (Zephyr+Hive) obey up to Lv30")
  T.eq(Rules.obedienceLevel(mkPlayer(1, {["3"]=true})), 50, "Fog badge obeys up to Lv50")
  T.eq(Rules.obedienceLevel(mkPlayer(1, {["5"]=true})), 70, "Mineral badge obeys up to Lv70")
  T.eq(Rules.obedienceLevel(mkPlayer(8, {["0"]=true,["1"]=true,["2"]=true,["3"]=true,["4"]=true,["5"]=true,["6"]=true,["7"]=true})), 100, "8 badges obey all levels")
  -- O1 malformed badge state: unknown keys, non-true values, negative/huge badgeSet keys must never inflate obedience cap.
  T.eq(Rules.obedienceLevel(mkPlayer(1, {["0"]=true, ["99"]=true, ["foo"]=true, ["-1"]=true, ["16"]=true})), 20, "unknown badgeSet keys ignored")
  T.eq(Rules.obedienceLevel(mkPlayer(0, {["0"]="yes", ["1"]=1, ["3"]="true", ["5"]=1})), 10, "non-boolean truthy badgeSet values ignored")
  T.eq(Rules.obedienceLevel(mkPlayer(0, {[0]=true, [1]=true})), 10, "numeric badgeSet keys ignored")
  T.eq(Rules.obedienceLevel({name="Ethan", trainerId=1, badges=-3}), 10, "negative legacy badge count falls back to Lv10")
  T.eq(Rules.obedienceLevel({name="Ethan", trainerId=1, badges="bad"}), 10, "non-numeric legacy badge count falls back to Lv10")
  T.eq(Rules.obedienceLevel({name="Ethan", trainerId=1, badges=2.5}), 10, "fractional legacy badge count falls back to Lv10")

  -- Day Care (#426) battle hooks: 6-IV list in Rules.mon, Day Care findStarter, Egg never marked isStarter, pid/gender/ivs on catch.
  local ivLow = Rules.mon(fixture, 152, 50, nil, nil, {0, 0, 0, 0, 0, 0})
  local ivHigh = Rules.mon(fixture, 152, 50, nil, nil, {31, 31, 31, 31, 31, 31})
  T.check(ivHigh.maxHp > ivLow.maxHp and ivHigh.attack > ivLow.attack and ivHigh.defense > ivLow.defense
    and ivHigh.speed > ivLow.speed and ivHigh.specialAttack > ivLow.specialAttack
    and ivHigh.specialDefense > ivLow.specialDefense, "6-IV list scales each stat individually")
  local ivMixed = Rules.mon(fixture, 152, 50, nil, nil, {31, 0, 15, 31, 0, 15})
  T.eq(ivMixed.maxHp, ivHigh.maxHp, "IV slot 1 sets HP")
  T.eq(ivMixed.attack, ivLow.attack, "IV slot 2 sets Attack")
  T.eq(ivMixed.speed, ivHigh.speed, "IV slot 4 sets Speed")
  T.eq(ivMixed.specialAttack, ivLow.specialAttack, "IV slot 5 sets Sp. Atk")
  local Roster = require("src.core.game4.battle.Roster")
  local dcPlayer = {starter=152, party={{species=152, level=1, egg=true}, {species=16, level=5}},
    box={}, daycare={mons={{species=152, level=12, isStarter=true}}}}
  Roster.prepare(fixture, dcPlayer)
  T.check(not dcPlayer.party[1].isStarter, "Egg is never marked as starter")
  T.eq(dcPlayer.level, 12, "findStarter locates starter boarded in Day Care")
  local wildFoe = Rules.mon(fixture, 16, 4, nil, nil, {1, 2, 3, 4, 5, 6})
  wildFoe.pid, wildFoe.gender, wildFoe.ivs = 12345, 1, {1, 2, 3, 4, 5, 6}
  local catchP = {starter=152, party={{species=152, level=5, isStarter=true}}, box={}, seen={}, caught={}}
  local caughtRec = Roster.catch(catchP, wildFoe, 4)
  T.eq(caughtRec.pid, 12345, "Roster.catch copies pid")
  T.eq(caughtRec.gender, 1, "Roster.catch copies gender")
  T.same(caughtRec.ivs, {1, 2, 3, 4, 5, 6}, "Roster.catch copies 6-IV list")

  -- Ownership checks (self-caught, matching OT, traded Rocky, gender mismatch).
  local ethan = mkPlayer(1, {["0"]=true})
  T.check(Rules.isPlayerOT(ethan, {species=16}), "self-caught mon with nil OT is player-owned")
  T.check(Rules.isPlayerOT(ethan, {species=16, ot="Ethan", otId=12345}), "matching OT name and ID is player-owned")
  T.check(not Rules.isPlayerOT(ethan, {species=95, ot="Rudy", otId=48926}), "Rocky with Rudy OT is traded")
  T.check(not Rules.isPlayerOT(ethan, {species=95, ot="Ethan", otId=48926}), "mismatched OT ID is traded")
  T.check(not Rules.isPlayerOT(ethan, {species=95, ot="Rudy", otId=12345}), "mismatched OT name is traded")
  T.check(not Rules.isPlayerOT({name="Rudy", trainerId=48926, sprite=97}, {species=95, ot="Rudy", otId=48926, otGender=0}), "mismatched OT gender is traded")

  -- Self-caught Lv50 mon with 0 badges always obeys without calling disobey RNG.
  local selfP = mkPlayer(0, {})
  selfP.party = {{species=152, level=50, isStarter=true}}
  local sb = Battle.new(fixture, selfP, 16, 5)
  sb.random = function(n) return n end
  sb:keypressed("z"); sb:keypressed("z"); sb:keypressed("z")
  T.eq(selfP.party[1].pp["33"], 7, "self-owned high-level mon obeys and spends 1 PP")
  T.check(sb.foe.hp == 0, "self-owned attack resolves normally")

  -- Traded Lv20 mon obeys with 1 badge (boundary <= 20), Lv21 disobeys before Hive Badge.
  local function tradedFight(level, badgeSet, rng)
    local p = mkPlayer(0, badgeSet)
    p.badges = 0
    for _, v in pairs(badgeSet) do if v then p.badges = p.badges + 1 end end
    p.party = {{species=152, level=level, isStarter=true, ot="Rudy", otId=48926}}
    local b = Battle.new(fixture, p, 16, 1)
    b.foe.maxHp, b.foe.hp = 500, 500
    b.random = rng
    return b, p
  end
  local b20, p20 = tradedFight(20, {["0"]=true}, function(n) return n end)
  b20:keypressed("z"); b20:keypressed("z"); b20:keypressed("z")
  T.eq(p20.party[1].pp["33"], 7, "traded Lv20 obeys with Zephyr Badge (<=20)")
  T.check(b20.foe.hp < 500, "traded Lv20 executes chosen attack")

  -- Helper: uses provided roll sequence for 256-sided disobedience rolls,
  -- while other battle rolls (enemy move choice, damage, sleep turns) stay valid.
  local function obeyRolls(seq, other)
    local i = 0
    return function(n)
      if n == 256 then
        i = i + 1
        return assert(seq[i], "unexpected 256-roll #" .. i)
      end
      return other and other(n) or 1
    end
  end
  -- Lv21 before Hive Badge: outcome 1 = loaf around (no PP spent).
  local bLoaf, pLoaf = tradedFight(21, {["0"]=true}, obeyRolls({256, 256, 256}))
  bLoaf:keypressed("z"); bLoaf:keypressed("z"); bLoaf:keypressed("z")
  T.eq(pLoaf.party[1].pp["33"], 8, "loafing consumes no PP")
  T.eq(bLoaf.foe.hp, 500, "loafing does not attack")
  bLoaf:update(2); bLoaf:update(2)
  T.eq(bLoaf.phase, "choose", "loafing returns cleanly to command prompt")

  -- Lv21 before Hive Badge: outcome 2 = take a nap (status=sleep, no PP spent).
  local bNap, pNap = tradedFight(21, {["0"]=true}, obeyRolls({256, 256, 1}))
  bNap:keypressed("z"); bNap:keypressed("z"); bNap:keypressed("z")
  T.eq(pNap.party[1].status, "sleep", "taking a nap inflicts sleep")
  T.eq(pNap.party[1].pp["33"], 8, "taking a nap consumes no PP")
  bNap:update(2); bNap:update(2)
  T.eq(bNap.phase, "choose", "nap returns cleanly to prompt")

  -- Lv21 before Hive Badge: outcome 3 = hurt self (takes damage, no PP spent).
  local bHurt, pHurt = tradedFight(21, {["0"]=true}, obeyRolls({256, 256, 2}))
  local startHp = bHurt.ally.hp
  bHurt:keypressed("z"); bHurt:keypressed("z"); bHurt:keypressed("z")
  T.check(pHurt.party[1].hp < startHp, "disobey self-hit deals damage to user")
  T.eq(pHurt.party[1].pp["33"], 8, "disobey self-hit consumes no PP")
  bHurt:update(2); bHurt:update(2); bHurt:update(2)
  T.eq(bHurt.phase, "choose", "self-hit returns cleanly to prompt")

  -- Lv21 before Hive Badge: outcome 4 = use another move (deducts ONLY alternate move PP, no double PP).
  local bOther, pOther = tradedFight(21, {["0"]=true}, obeyRolls({256, 1}))
  bOther:keypressed("z"); bOther:keypressed("z"); bOther:keypressed("z")
  T.eq(pOther.party[1].pp["33"], 8, "ignored original move spends 0 PP")
  bOther:update(2) -- executes replacement move (Growl, id 45)
  T.eq(pOther.party[1].pp["33"], 8, "original move still has full PP")
  T.eq(pOther.party[1].pp["45"], 7, "replacement move spends exactly 1 PP")
  T.eq(bOther.foe.stages.attack, -1, "replacement Growl took effect")
  bOther:update(2); bOther:update(2); bOther:update(2)
  T.eq(bOther.phase, "choose", "replacement move returns cleanly to prompt")

  -- Lv21 before Hive Badge: outcome 5 = ignore orders while asleep using Snore (173).
  local bAsleep, pAsleep = tradedFight(21, {["0"]=true}, obeyRolls({256}))
  bAsleep.ally.status, bAsleep.ally.sleep = "sleep", 3
  bAsleep.ally.moves[1] = {id=173, key="173", name="Snore", effect=92, category=1, power=40, type=0, accuracy=100, maxPP=15, priority=0}
  bAsleep.ally.pp["173"] = 15
  bAsleep.moves = bAsleep.ally.moves
  bAsleep:keypressed("z"); bAsleep:keypressed("z"); bAsleep:keypressed("z")
  T.eq(bAsleep.ally.pp["173"], 15, "ignoring orders while asleep spends no PP")

  -- Exemption: locked multi-turn Rollout continuation does not disobey.
  local bRoll = tradedFight(25, {["0"]=true}, function(n) return n end)
  bRoll.ally.volatile.rolling = {turn=1, move=bRoll.ally.moves[1]}
  bRoll:keypressed("z")
  T.check(bRoll.foe.hp < 500, "Rollout continuation is exempt from disobedience")

  -- After Hive Badge (Zephyr + Hive = 2 badges): Lv21..30 obey, Lv31 can disobey.
  local hiveSet = {["0"]=true, ["1"]=true}
  local b30, p30 = tradedFight(30, hiveSet, function(n) return n end)
  b30:keypressed("z"); b30:keypressed("z"); b30:keypressed("z")
  T.eq(p30.party[1].pp["33"], 7, "traded Lv30 obeys after Hive Badge")
  local b31, p31 = tradedFight(31, hiveSet, obeyRolls({256, 256, 256}))
  b31:keypressed("z"); b31:keypressed("z"); b31:keypressed("z")
  T.eq(p31.party[1].pp["33"], 8, "traded Lv31 can disobey after Hive Badge")

  -- Save/reload durability: badgeSet and OT fields survive JSON round-trip.
  local saved = Profile.new(0, "Ethan")
  Profile.prepare(saved)
  Profile.giveBadge(saved, 0)
  saved.party[1] = {species=152, level=25, isStarter=true, ot="Rudy", otId=48926}
  Roster.prepare(fixture, saved)
  local reloaded = assert(SaveSerializer.decode(SaveSerializer.encode(saved)))
  Profile.prepare(reloaded)
  Roster.prepare(fixture, reloaded)
  T.check(not Rules.isPlayerOT(reloaded, Roster.mon(fixture, reloaded.party[1])), "traded OT survives save reload")
  T.eq(Rules.obedienceLevel(reloaded), 20, "pre-Hive badge cap survives save reload")
  Profile.giveBadge(reloaded, 1)
  local reloaded2 = assert(SaveSerializer.decode(SaveSerializer.encode(reloaded)))
  Profile.prepare(reloaded2)
  T.eq(Rules.obedienceLevel(reloaded2), 30, "post-Hive badge cap survives save reload")
  local bReload = Battle.new(fixture, reloaded2, 16, 1)
  bReload.random = function(n) return n end
  bReload:keypressed("z"); bReload:keypressed("z"); bReload:keypressed("z")
  T.eq(reloaded2.party[1].pp["33"], 7, "reloaded Lv25 traded mon obeys after Hive Badge")
end

local path = os.getenv("HEARTGOLD_ROM")
if path and path ~= "" then
  local file = assert(io.open(path, "rb"))
  local data = file:read("*a")
  file:close()
  local cart = require("src.import.gen4.Cart").open(data)
  for _, species in ipairs({ 152, 155, 158, 16, 19, 161, 163 }) do
    for _, back in ipairs({ false, true }) do
      local a, b = Portrait.decode(cart, species, back)
      T.eq(#a, 80 * 80 * 4, "front/back frame size")
      T.neq(a, b, "two distinct animation frames")
      local last, visible = -1, 0
      for i = 0, 6399 do
        if a:byte(i * 4 + 4) == 255 then last, visible = math.floor(i / 80), visible + 1 end
      end
      local offset = cart:member("a/0/0/5", species * 4 + (back and 1 or 3)):byte()
      T.eq(last + offset, 79, "picture baseline matches independent height archive")
      T.check(visible > 200 and visible < 4000, "picture contains subject and transparency")
    end
  end
  for _, id in ipairs({ 152, 155, 158 }) do
    local p = { starter = id }
    for _, wild in ipairs({ 16, 19, 161, 163 }) do
      Battle.heal(cart, p)
      local encounter = Battle.new(cart, p, wild, 3)
      T.eq(attackUntilEnd(encounter), "won", "starter battle resolves with real moves")
    end
    T.check(p.level >= 6, "starter gains experience across battles")
  end

  -- Exercise the real NARC/NCGR/NCLR/NSCR readers with a headless target.
  -- Keep the graphics stub local to these checks.
  local oldLove, oldHud = love, package.loaded["src.core.game4.Hud"]
  package.loaded["src.core.game4.Hud"] = nil
  local function noop() end
  local backgrounds, sprites = 0, 0
  local function image(w, h, _, pixels)
    if pixels then assert(#pixels == 4*w*h) end
    return {w=w, h=h, release=noop, setFilter=noop, setPixel=noop, setWrap=noop}
  end
  love = {image={newImageData=image}, graphics={
    newImage=function(data) return data end, newQuad=function(...) return {...} end,
    push=noop, pop=noop, scale=noop, setColor=noop, rectangle=noop, setBlendMode=noop,
    getColor=function() return 1,1,1,1 end,
    draw=function(data)
      if data.w == 256 and data.h == 192 then backgrounds = backgrounds + 1 end
      if data.w == 80 and data.h == 80 then sprites = sprites + 1 end
    end,
  }}
  local encounter = Battle.new(cart, {starter=155,level=22}, 16, 3)
  local function screen(keys)
    for key in keys:gmatch("%S+") do encounter:keypressed(key) end
    backgrounds = 0
    encounter:draw()
    T.check(backgrounds > 0, "draw a native 256 by 192 tilemap")
  end
  screen("")
  T.eq(sprites, 2, "both portraits are visible in the field")
  local targets={}
  encounter.game={dualScreen=true,screen=function(_,id) targets[#targets+1]=id end}
  screen("")
  T.same(targets,{2,1},"dual prompt draws the lower menu and restores the top")
  T.check(backgrounds>=3,"field, command board and pale move slots share a frame")
  encounter.game=nil
  screen("z")
  screen("z")
  screen("x left z")
  screen("z")
  screen("x x right right z")
  screen("z")
  screen("z")
  screen("x x up z z")
  -- The second screen stays drawable during the opening and target
  -- selection, including both trainer backs and the pointing poses.
  for _,sprite in ipairs({0,97}) do
    local p={starter=155,level=5,sprite=sprite,settings={1,0,0}}
    local demo=Battle.new(cart,p,16,3)
    demo:start({player=p,dualScreen=true,screen=noop,
      world={tile=function() return 2 end},followerVisible=function() return true end})
    for frame=1,333 do
      demo:update(1/30)
      if frame==136 or frame==325 or frame==333 then demo:draw() end
    end
    T.eq(demo.playerPose.backID,sprite==0 and 15 or 16,"follower uses pointing trainer")
    T.check(demo.playerPose.frames[1] and demo.playerPose.frames[4],"native pose sequence progresses")
  end
  love, package.loaded["src.core.game4.Hud"] = oldLove, oldHud

  -- #455: level-up move learning must never overwrite an HM move (singles, doubles, and HM newMove).
  do
    local Roster = require("src.core.game4.battle.Roster")
    local Panels = require("src.core.game4.battle.Panels")
    local function nextStep(b)
      for _ = 1, 80 do
        if b.phase == "choose" or b.phase == "done" then return end
        b:update(2)
      end
    end
    local function bayleefRecord()
      local rec = {species=153, level=21, isStarter=true, moves={15, 45, 75, 77}}
      local mon = Rules.mon(cart, 153, 21)
      rec.experience = mon.growth.u32(22 * 4) - 1 -- 1 EXP shy of Lv22 (Magical Leaf 345)
      return rec
    end

    -- Direct Roster.replace defense-in-depth refuses HM slot.
    local guardRec = bayleefRecord()
    Roster.prepare(cart, {starter=152, party={guardRec}, box={}})
    T.eq(Roster.replace(cart, guardRec, 1, 345), false, "Roster.replace refuses overwriting HM Cut (15)")
    T.eq(guardRec.moves[1], 15, "Cut remains in slot 1 after refused Roster.replace")

    -- Singles repro: Lv21 Bayleef {15,45,75,77} wins to Lv22 -> Magical Leaf (345).
    local sp = {starter=152, party={bayleefRecord()}, box={}, settings={[3]=1}}
    Roster.prepare(cart, sp)
    local sb = Battle.new(cart, sp, 16, 10)
    sb.foe.hp = 1
    sb.random = function(n) return math.ceil(n / 2) end
    sb:keypressed("z"); sb:keypressed("z"); sb:keypressed("right"); sb:keypressed("down"); sb:keypressed("z") -- Razor Leaf (slot 3 -> Wait: slot 3 is down)
    -- Step to the "learn Magical Leaf?" options prompt.
    for _ = 1, 40 do
      if sb.options then break end
      sb:update(2)
    end
    if not sb.options then
      -- In case PoisonPowder (slot 4) was chosen, finish foe cleanly with Cut.
      sb.foe.hp = 1
      sb:keypressed("z"); sb:keypressed("z"); sb:keypressed("z")
      for _ = 1, 40 do if sb.options then break end; sb:update(2) end
    end
    T.check(sb.options ~= nil, "Bayleef Lv22 reaches learn-move prompt in singles")
    sb:keypressed("z") -- Yes, forget a move
    nextStep(sb)
    T.check(sb.panel and sb.panel.page == "learn", "learn move panel opens")
    sb:keypressed("z") -- pick slot 1 (Cut)
    T.eq(sb.panel.page, "forget", "slot 1 opens forget confirmation")
    sb:keypressed("z") -- try to forget Cut -> MUST BE REFUSED!
    T.eq(sb.panel.notice, 60, "forgetting Cut shows HM refusal notice (6/60)")
    T.eq(sb.panel.page, "forget", "HM refusal stays in forget screen")
    T.eq(sp.party[1].moves[1], 15, "Cut is NOT overwritten")
    sb:keypressed("z") -- dismiss notice
    T.eq(sb.panel.notice, nil, "notice clears on confirm")
    sb:keypressed("x") -- return to learn screen
    T.eq(sb.panel.page, "learn", "cancel returns from forget to learn screen")
    sb:keypressed("right"); sb:keypressed("z"); sb:keypressed("z") -- pick slot 2 (Growl) and forget
    nextStep(sb)
    T.same(sp.party[1].moves, {15, 345, 75, 77}, "Magical Leaf replaces Growl while Cut stays in slot 1")

    -- Doubles: Lv21 Bayleef + partner Totodile vs Twins (T10); Bayleef levels up mid-battle.
    local dp = {starter=152, party={bayleefRecord(), {species=158, level=25, moves={55, 10}}}, box={}, settings={[3]=1}}
    Roster.prepare(cart, dp)
    local db = Battle.trainer(cart, dp, 10)
    nextStep(db)
    db.foes[1].hp = 1
    db.foes[2].hp = 500
    db.random = function(n) return math.ceil(n / 2) end
    -- Slot 1 Bayleef uses Cut on foe 1; Slot 2 Totodile uses Water Gun on foe 2.
    db:keypressed("z"); db:keypressed("z"); db:keypressed("z"); db:keypressed("z")
    db:keypressed("z"); db:keypressed("z"); db:keypressed("z"); db:keypressed("right"); db:keypressed("z")
    for _ = 1, 60 do if db.options then break end; db:update(2) end
    T.check(db.options ~= nil, "Bayleef Lv22 reaches learn-move prompt in doubles")
    db:keypressed("z") -- Yes
    nextStep(db)
    T.check(db.panel and db.panel.page == "learn", "learn panel opens in doubles")
    db:keypressed("z"); db:keypressed("z") -- try to forget Cut -> refused
    T.eq(db.panel.notice, 60, "doubles learn panel refuses forgetting Cut with notice 60")
    T.eq(dp.party[1].moves[1], 15, "Cut preserved in doubles")
    db:keypressed("z"); db:keypressed("x"); db:keypressed("right"); db:keypressed("z"); db:keypressed("z")
    nextStep(db)
    T.same(dp.party[1].moves, {15, 345, 75, 77}, "doubles level-up replaces Growl and keeps Cut")
    T.eq(db.allies[1].moves[1].id, 15, "active doubles ally keeps Cut in slot 1")
    T.eq(db.allies[1].moves[2].id, 345, "active doubles ally gains Magical Leaf in slot 2")

    -- Trying to "forget" a new move that is itself an HM (e.g. Waterfall 127) also refuses per BattlePartyMenu_IsSelectedMoveHM,
    -- while backing out via Cancel ('x') still lets the player decline learning.
    local closedWith = "open"
    local pRec = {species=118, level=40, moves={64, 39, 48, 30}}
    Roster.prepare(cart, {starter=158, party={pRec}, box={}})
    local hmPanel = Panels.new(cart, pRec, "learn", function(slot) closedWith = slot end)
    hmPanel.newMove = Rules.move(cart, 127, {}) -- Waterfall (HM07)
    hmPanel.cursor = 5
    hmPanel:keypressed("z") -- open forget page on newMove (slot 5)
    hmPanel:keypressed("z") -- try to forget HM newMove -> refused!
    T.eq(hmPanel.notice, 60, "HM newMove itself refuses forget button with notice 60")
    T.eq(closedWith, "open", "panel stays open on HM newMove refusal")
    hmPanel:keypressed("z") -- dismiss notice
    hmPanel:keypressed("x") -- back to learn
    hmPanel:keypressed("x") -- cancel learn -> calls onClose(nil)
    T.eq(closedWith, nil, "Back from learn still lets player decline learning an HM move")
  end
end
T.finish("game4_battle")
