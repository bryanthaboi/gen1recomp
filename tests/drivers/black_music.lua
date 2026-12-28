-- Use a clean cartridge import and real LÖVE playback. No save is written.
return function(game)
  assert((os.getenv("POKEPORT_IDENTITY") or ""):match("^black%-test%-"))
  assert(love.audio.getVolume() > 0, "LÖVE master volume is muted")
  local audio = game.audio
  local source = assert(audio.source, "Black music source missing or disabled")
  assert(audio.sfxGain > 0, "enable effects in the test profile")
  game.driverSpeed = 1
  print(("Black mixer  music %.3f  effects %.3f  master %.3f"):format(
    audio.musicGain, audio.sfxGain, love.audio.getVolume()))

  local function waitFor(test, label)
    local deadline = love.timer.getTime() + 4
    while not test() do
      assert(love.timer.getTime() < deadline, label)
      coroutine.yield()
    end
  end
  local function music(id)
    assert(audio.id == id and source:getVolume() > 0, "missing score "..id)
    local song = assert(audio.song)
    local start, tick, peak = love.timer.getTime(), song.clock, 0
    -- Require more data than fits in the initial four buffers. This
    -- detects a stalled device as well as a renderer producing silence.
    waitFor(function()
      assert(audio.song == song, "score ended too early")
      for i = 0, audio.buffer:getSampleCount()-1, 16 do
        peak = math.max(peak, math.abs(audio.buffer:getSample(i,1)),
          math.abs(audio.buffer:getSample(i,2)))
      end
      return source:isPlaying() and song.clock > tick and peak > 0.001
        and love.timer.getTime()-start > 0.6
    end, "silent or stalled score "..id)
    print(("Black track %d  streamed %d ticks  peak %.4f"):format(id, song.clock-tick, peak))
  end

  assert(game.mode == "opening")
  for _ = 1, 58 do game:update(0.1) end
  music(1173)
  game:press("a")
  music(1007)
  game:press("a")
  local cry = assert(audio.lastCry, "missing Reshiram cry")
  waitFor(function() return cry:isPlaying() and cry:tell("samples") > 0 end, "cry stalled")
  waitFor(function() return game.mode == "titlesave" end, "title did not advance")
  assert(not game.hasFile, "use a fresh test profile")
  game:press("a")
  local confirm = assert(audio.effects[1356], "missing menu sound")
  assert(confirm:getVolume() > 0 and confirm:isPlaying(), "menu sound did not play")
  waitFor(function() return game.background=="intro" end, "New Game wipe stalled")
  music(1009)
  print("Black music, Reshiram cry and menu sound passed")
end
