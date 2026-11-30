local U = require("tests.drivers.util")

return function(game)
  local failures = 0
  local function check(ok, label)
    print((ok and "PASS " or "FAIL ") .. label)
    if not ok then failures = failures + 1 end
    return ok
  end

  local ok, err = xpcall(function()
    if not check(os.getenv("POKEPORT_SPEED") == "1" and os.getenv("POKEPORT_DRIVER_PACED") == "1",
      "paced_1x") then return end
    for _ = 1, 600 do
      if game.phase == "boot" and game.boot then break end
      U.wait(1)
    end
    if not check(game.phase == "boot" and game.boot, "boot_ready") then return end
    game:_handleBootAction({ action = "new_game", name = "RED" })
    U.wait(180)

    local Runtime = require("src.core.game3.runtime")
    local Party = require("src.core.game3.party")
    local Bridge = require("src.core.game3.battle_bridge")
    local Battle = require("src.core.game3.battle")
    local Ui = require("src.core.game3.battle.ui")
    local Anim = require("src.core.game3.battle.anim")
    local Audio = require("src.core.game3.audio")
    local Options = require("src.core.game3.options")
    local session = Runtime.getSession()
    if not check(session ~= nil, "field_session") then return end
    Options.ensure(session).sound = 1
    Audio.applyOptions(session)
    if not check(Audio.isReady() and not Audio._mono, "stereo_ready") then return end
    session.party = {}
    Party.giveMon(session, 6, 45)
    if not check(Bridge.startWild(Runtime._mod, game, { species = 9, level = 45 }, { fade = false }),
      "charizard_vs_blastoise") then return end
    for _ = 1, 600 do
      if Battle.isActive() and Battle._phase == "command" then break end
      if Ui.dialogPending() then U.tap(game, "a") end
      U.wait(1)
    end
    if not check(Battle.isActive() and Battle._phase == "command", "command_ready") then return end

    local cue = 139
    local now = love.timer.getTime
    local play, pan, update = Audio.playSe, Audio.setSePan, Anim._vm.update
    local newSoundData, newSource = love.sound.newSoundData, love.audio.newSource
    local stats, phase
    love.sound.newSoundData = function(...)
      if phase then stats[phase].builds = stats[phase].builds + 1 end
      return newSoundData(...)
    end
    love.audio.newSource = function(...)
      if phase then stats[phase].uploads = stats[phase].uploads + 1 end
      return newSource(...)
    end
    Audio.playSe = function(id, opts)
      if not stats or id ~= cue then return play(id, opts) end
      phase = "start"
      local start = now()
      local played = play(id, opts)
      phase = nil
      stats.start.ms = (now() - start) * 1000
      local src = Audio._seByPlayer[1]
      local meta = src and Audio._seMeta[src]
      if meta and meta.id == cue then
        stats.src, stats.right = src, meta.right
        stats.initialPan = meta.pan
        stats.samples = src:getDuration("samples")
        if meta.right then
          local gl, gr = Audio._seGains(meta.pan)
          stats.initialGains = math.abs(src:getVolume() - gl) < 1e-6
            and math.abs(meta.right:getVolume() - gr) < 1e-6
        end
      end
      return played
    end
    Audio.setSePan = function(value)
      if not stats then return pan(value) end
      phase = "pan"
      local start = now()
      local applied = pan(value)
      local times = stats.pan.times
      times[#times + 1] = (now() - start) * 1000
      stats.pan.values[#times] = applied
      phase = nil
      if stats.src and stats.right then
        local left, right = stats.src, stats.right
        local gl, gr = Audio._seGains(applied)
        local pos = left:tell("samples")
        stats.continuous = stats.continuous and Audio._seByPlayer[1] == left
          and left:isPlaying() and right:isPlaying() and pos >= stats.pos
          and math.abs(pos - right:tell("samples")) <= 735
          and math.abs(left:getVolume() - gl) < 1e-6 and math.abs(right:getVolume() - gr) < 1e-6
        stats.pos = pos
      end
      return applied
    end
    Anim._vm.update = function(vm, dt)
      if stats and vm.active then stats.ticks = stats.ticks + 1 end
      return update(vm, dt)
    end

    local dir = os.getenv("POKEPORT_SHOT_DIR")
    local moments = { [22] = "early_flames", [43] = "sustained_flames", [83] = "tail" }
    Audio._seRawClear()
    for _, side in ipairs(dir and { "player" } or { "player", "enemy" }) do
      Audio.stopSe()
      stats = {
        start = { builds = 0, uploads = 0, ms = 0 },
        pan = { builds = 0, uploads = 0, times = {}, values = {} },
        ticks = 0, pos = 0, continuous = true,
      }
      local player = side == "player"
      local ended = false
      Anim.launchMove(53, {
        attackerSide = side, targetSide = player and "enemy" or "player",
        attackerId = player and 0 or 1, targetId = player and 1 or 0,
        attackerSpecies = player and 6 or 9, targetSpecies = player and 9 or 6,
        onEnd = function() ended = true end,
      })
      local previous = now()
      local worstFrame = 0
      for _ = 1, 300 do
        if ended then break end
        if dir and moments[stats.ticks] then
          local name = moments[stats.ticks]
          check(U.still(game, dir .. "/3156_" .. name .. ".png"), name .. "_capture")
        end
        U.wait(1)
        local t = now()
        worstFrame = math.max(worstFrame, (t - previous) * 1000)
        previous = t
      end
      local times, values = stats.pan.times, stats.pan.values
      table.sort(times)
      if not dir then
        local n = #times
        print(string.format(
          "%s start PCM=%d uploads=%d ms=%.3f | pan PCM=%d uploads=%d p50=%.3f p95=%.3f max=%.3f ms | worst tick=%.3f ms",
          side, stats.start.builds, stats.start.uploads, stats.start.ms, stats.pan.builds, stats.pan.uploads,
          times[math.ceil(n * 0.50)] or 0, times[math.ceil(n * 0.95)] or 0, times[n] or 0, worstFrame))
        local raw = Audio._seRaw[cue]
        if raw then
          local peak = 0
          for i = 1, #raw.rawL do
            peak = math.max(peak, math.abs(raw.rawL[i]), math.abs(raw.rawR[i]))
          end
          print(string.format("%s raw PCM peak=%.6f", side, peak))
        end
      end
      check(ended and stats.ticks == 128, side .. "_128_vm_ticks (" .. stats.ticks .. ")")
      check(#values == (player and 64 or 63) and stats.initialPan == (player and -64 or 63)
        and values[1] == (player and -62 or 61) and values[#values] == (player and 63 or -63), side .. "_pan_endpoints")
      check(stats.samples == 189666, side .. "_full_cue (" .. tostring(stats.samples) .. ")")
      check(stats.pan.builds == 0 and stats.pan.uploads == 0, side .. "_sweep_zero_pcm_or_uploads")
      check(stats.initialGains and stats.pos > 0 and stats.continuous, side .. "_stable_playing_pair")
      check(stats.start.builds == (player and 2 or 0) and stats.start.uploads == (player and 2 or 0),
        side .. "_cold_or_cached_start")
    end
  end, debug.traceback)
  if not ok then check(false, err) end
  love.event.quit(failures == 0 and 0 or 1)
end
