-- SOULSILVER_ROM=/path/to/ss.nds luajit tests/gen4/lugia_scene_test.lua
-- The Kimono Girls' dance in Whirl Islands B3F, the cavern waves, Lugia's eye
-- glimmer, Lugia's film (a/2/4/4), arrival descent, camera pan back, and the
-- Level 45 Lugia battle verified directly against Europe v10 SoulSilver (IPGE).
local T = require("tests.harness").suite("SoulSilver Lugia scene")
local Arrival = require("src.core.game4.field.Legend.Arrival")
local Bell = require("src.core.game4.field.Legend.Bell")
local Camera = require("src.core.game4.field.Legend.Camera")
local Dance = require("src.core.game4.field.Legend.Dance")
local Film = require("src.core.game4.field.Legend.Film")
local Model = require("src.core.game4.field.Legend.Model")
local Props = require("src.core.game4.Props")
local Lz = require("src.import.gen5.Lz")
local Nitro = require("src.core.game4.Nitro")
local check, eq, same = T.check, T.eq, T.same

-- Bell: SoulSilver uses 2 corner bells (OV2 0x2250D8E..0x2250DF0, 0x2251168).
do
  local bell = Bell.new(10, 20, 30, "soulsilver")
  bell:ring(false)
  bell:tick()
  local all = bell:models()
  eq(#all, 3, "SS rings central bell plus 2 corner bells")
  same({all[2].model, all[2].x, all[2].y, all[2].z}, {32, 138, 52, -150}, "SS east corner bell")
  same({all[3].model, all[3].x, all[3].y, all[3].z}, {32, -118, 52, -150}, "SS west corner bell")
end

-- Camera: SoulSilver points, glide durations (160/200), and 30-tick restore.
do
  local preset = {angle=0xE2E2, inv=1/666.922119, near=150, fov=0x5C1, x=0, y=10, z=-20, far=1700}
  local camera = Camera.new(preset, "soulsilver")
  camera:glide(0)
  eq(camera:left(), 160, "SS glide 0 takes 160 ticks")
  camera.path = nil
  camera:glide(1)
  eq(camera:left(), 200, "SS glide 1 takes 200 ticks")
  camera:tick(camera:left())
  same({camera.view.angle, camera.view.fov, camera.view.z}, {0xDEF2, 0x5C1, -433}, "SS glide 1 lands on point 3")
  camera:move(4)
  same({camera.view.angle, camera.view.fov, camera.view.x, camera.view.y, camera.view.z},
    {0xDEF2, 0x5C1, 0, 10, -245}, "SS point 4 offset from map preset")
  camera:restore(30)
  eq(camera:left(), 30, "SS arrival pan back takes 30 ticks")
  camera:tick(15)
  check(math.abs(camera.view.z - (-132.5)) < 1e-6, "halfway back to map preset")
  camera:tick(15)
  same({camera.view.angle, camera.view.y, camera.view.z, camera:left()},
    {preset.angle, preset.y, preset.z, 0}, "restores map preset cleanly")
end

-- Arrival: SoulSilver Lugia falls from 160, flaps at fall=18 every 24 ticks
-- with SE 2318, cries 249 at n=110, ring offset {0,0,-280}.
do
  local cries = {}
  local actor = {x=16, z=16, floor=0, unseen=true}
  local world = {height=function() return 32 end}
  local game = {cart={version="soulsilver"}, world=world, player={map=244, x=16, z=20, y=0},
    audio={cry=function(_, species) cries[#cries+1] = species end}}
  local s = {game=game, p=game.player, actor=function(_, id) return id == 5 and actor or nil end}
  local a = Arrival.new(s)
  local flaps, ringAt = {}, nil
  function game.effect(_, id) flaps[#flaps+1] = {id, a.n - 2} end
  local ticks = 0
  while not a:update(1/30) and ticks < 500 do
    ticks = ticks + 1
    if ticks == 2 then eq(actor.unseen, nil, "Lugia becomes visible at fall=0") end
    if ticks == 2 then eq(actor.y, 192, "Lugia starts 160 above ground (32+160)") end
    if world.effect and not ringAt then
      ringAt = {world.effect.x, world.effect.y, world.effect.z}
      check(world.effect.foreground, "water cannot cut off the flash")
    end
  end
  same(flaps, {{2318,18},{2318,42},{2318,66},{2318,90},{2318,114},{2318,138}}, "SS Lugia flap timings")
  same(cries, {249}, "SS Lugia cry")
  same(ringAt, {264, 32, 48}, "SS ring is 280 units north of player (328-280=48)")
  eq(actor.y, nil, "Lugia ends on the ground")
  eq(world.effect, nil, "ring clears when done")
end

-- Dance waves (SS) instead of autumn leaves (HG).
do
  local world = {camera=function() return 12 end, height=function() return 0 end}
  local game = {cart={version="soulsilver"}, world=world, player={map=244, x=16, z=20, y=0}}
  Dance.begin(game)
  local dance = world.legend
  dance:blow(true)
  eq(dance.leaves, nil, "SS does not spawn autumn leaves")
  local models = dance:models()
  local wave = models[#models]
  same({wave.model, wave.clips[1], wave.clips[2], wave.tick}, {38, 39, 40, 0}, "SS spawns cavern wave model 38")
  dance:update(5/30)
  eq(wave.tick, 5, "SS wave animation advances")
  dance:blow(false)
  eq(dance.waves, nil, "SS clears waves on end")
  Dance.arrive(game)
  eq(#world.legend:models(), 0, "arrive holds camera with no bell model")
  eq(world.legend.camera.view.angle, 0xDEF2, "arrive uses SS point 4 angle")
  local cam = Dance.panBack(game)
  eq(cam:left(), 30, "panBack glides 30 ticks")
  Dance.stop(game)
  eq(world.legend, nil, "stop clears legend state")
end

local rom = os.getenv("SOULSILVER_ROM")
if not rom or rom == "" then T.finish(); return end
local cart = require("tests.gen4.support.johto").open()
eq(cart.gameCode, "IPGE", "real SS ROM gameCode")

-- Verify Lugia film (a/2/4/4) and wave (a/1/7/4[38]) assets decode cleanly.
do
  local files = {member=function(_, path, member) return Lz.decode(cart:member(path, member)) end}
  for _, spec in ipairs({
    {"a/2/4/4", 0, {1, 2, 3, 4}, 30, 246},
    {"a/2/4/4", 5, {6}, 2, 246},
    {"a/1/7/4", 38, {39, 40}, 5, 720},
  }) do
    local bytes = files:member(spec[1], spec[2])
    eq(#Model.shapes(bytes), spec[4], spec[1].."["..spec[2].."] shape count")
    local prop = Props.new(files, Nitro.textures(bytes), bytes, spec[1])
    for _, cid in ipairs(spec[3]) do
      eq(prop:clip(cid).frames, spec[5], spec[1].."["..cid.."] frame count")
    end
  end
end

-- Whirl Islands B3F script 6 and the level 45 battle.
local Run = require("tests.gen4.support.field_run")
local goldenrod = require("tests.gen4.support.goldenrod_save")
local Profile = require("src.core.game4.Profile")
local BASIN, LUGIA = 244, 249

local order, sounds, cries, tick
local function start(sprite, map, x, z, dir)
  local p = goldenrod(sprite, 155)
  p.version = "soulsilver"
  for badge = 2, 7 do Profile.giveBadge(p, badge) end
  p.vars[tostring(0x410C)], p.vars[tostring(0x40FA)] = 6, 1
  p.inventory["503"] = 1
  for id, on in pairs({[0x103]=false,[0x104]=true,[0x94]=true,[578]=true,[579]=true,[580]=true,[581]=false,[572]=true}) do
    p.flags[tostring(id)] = on
  end
  p.map, p.x, p.z, p.dir = map, x, z, dir
  order, sounds, cries, tick = {}, {}, {}, 0
  local r = Run.new(cart, p, {onMessage=function(_, bank, id) order[#order+1] = bank.."/"..id end})
  function r.game.effect(_, id) sounds[#sounds+1] = {id, tick} end
  function r.game.audio.ambient(_, id, volume)
    if id == 2152 then sounds[#sounds+1] = {id, tick, volume} end
  end
  function r.game.audio.stopEffect(_, id)
    if id == 2152 then sounds[#sounds+1] = {"stop", tick, id} end
  end
  local origCry = r.game.audio.cry
  function r.game.audio.cry(_, species, ...) cries[#cries+1] = species; return origCry and origCry(_, species, ...) end
  r.dt = 1/30
  return r
end
local function count(id)
  local n = 0
  for _, s in ipairs(sounds) do if s[1] == id then n = n + 1 end end
  return n
end
local function countCry(sp)
  local n = 0
  for _, c in ipairs(cries) do if c == sp then n = n + 1 end end
  return n
end

-- Check the film standalone on SoulSilver.
do
  local r = start(0, BASIN, 16, 33, "up")
  local game, resumed = r.game, 0
  local resume = game.events.resume
  function game.events.resume(...) resumed = resumed + 1; return resume(...) end
  check(not Film.start(game, 0) and not game.pc, "SoulSilver does not play Ho-Oh's film")
  check(Film.start(game, 1) and game.pc ~= nil, "SS starts Lugia film scene 1")
  local film = game.pc
  eq(film.film.archive, "a/2/4/4", "uses a/2/4/4 archive")
  eq(#film.part.layers, 2, "loads cave + Lugia layers")
  check(film.part.layers[2].areaMaterial, "Lugia uses the field material")
  same(film.part.ink[2], {9,20,30}, "Lugia's blue edge color")
  eq(film.part.white, false, "uses black fades")
  sounds, cries = {}, {}
  for n = 1, 300 do
    tick = n
    film:update(1/30)
    if n == 153 then eq(film.blurAt, nil, "no motion blur before the cry") end
    if n == 154 then
      eq(film.blurAt, 154, "capture starts with the cry")
      same(film.part.blur.parts, {5, 13}, "new and previous frame weights")
    end
    if not game.pc then break end
  end
  same(sounds, {{2152, 9, 30}, {2353, 124}, {"stop", 248, 2152}}, "Lugia film sound timing")
  same(cries, {249}, "Lugia film cries 249")
  eq(resumed, 1, "field resumes after Lugia film")
end

-- The sisters wait on the platform until Lugia arrives.
do
  local r = start(0, BASIN, 16, 33, "up")
  local trigger
  for _, t in ipairs(r.ev.data.tiles) do
    if t.var == 0x40FA then trigger = t end
  end
  check(trigger, "Whirl Islands B3F has cutscene tile trigger")
  r:go(BASIN, trigger.x, trigger.z + 1)
  for id = 0, 4 do check(r:shown(id), "Kimono Girl "..id.." on the platform") end
  check(not r:shown(5), "Lugia is hidden before the dance")
  r:press("up")
  eq(table.concat(order, " "), "125/0 125/2 125/3", "SS cutscene messages")
  same({r:var(0x40FA), r:flag(579)}, {2, false}, "SS scene flags complete")
  check(r:shown(5) and r.game.pc == nil and not r.w.legend and not r.w.effect, "Lugia visible and scene cleaned up")
  eq(count(2315), 1, "Tidal Bell rises sound")
  eq(count(2316), 6, "Tidal Bell solo shimmers")
  eq(count(2327), 8, "Tidal Bell corner shimmers")
  eq(count(2317), 1, "Lugia eye glimmer sound")
  eq(count(2152), 1, "Lugia film waterfall SE")
  eq(count(2353), 1, "Lugia film emerge SE")
  eq(count(2318), 6, "Lugia arrival flaps")
  eq(countCry(LUGIA), 2, "Lugia cries in film and arrival")
  eq(r.sounds[1163] and r.sounds[1166] and true, true, "dance and Lugia music played")
end

-- The battle opens the way to the League unless the player loses.
for _, how in ipairs({"caught", "won", "fled", "lost"}) do
  local r = start(0, BASIN, 16, 20, "up")
  r.p.flags["579"] = false
  r:load(r.p)
  r.p.travel = "surf"
  check(r:shown(5), how..": Lugia visible")
  local met = {}
  function r.game.startBattle(_, species, level, after, _, _, what)
    met[#met+1] = {species, level, what and what.scripted}
    after(how)
  end
  order = {}
  check(r:press("up") and r:press("up"), how..": surf to Lugia")
  r:talk("up")
  same({order[1], met[1] and met[1][1], met[1] and met[1][2]}, {"125/4", LUGIA, 45}, how..": SS Lugia is Lv.45")
  same({r:flag(0x109), r:flag(0x117), r:flag(579), r.blackouts},
    {how~="lost", how=="caught", how~="lost", how=="lost" and 1 or 0}, how..": post-battle flags")
  eq(r:var(0x4081) == 3, how ~= "lost", how..": east road out of New Bark")
end

T.finish()
