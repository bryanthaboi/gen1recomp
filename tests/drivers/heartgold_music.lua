-- Exercise real LÖVE streaming and static sources in an isolated profile.
return function(game)
  assert((os.getenv("POKEPORT_IDENTITY") or ""):match("^heartgold%-test%-"))
  local audio = game.audio
  local source = assert(audio.source, "enable music in the test profile")
  assert(audio.id==1004 and source:isPlaying(),"opening music")
  while game.title.opening do game.title:skipOpening(game) coroutine.yield() end
  assert(audio.id == 1008 and source:getVolume() > 0 and source:isPlaying(), "title music")
  game.driverSpeed = 1
  audio:play(60)
  local field = assert(audio.song)
  local function waitFor(test, label)
    local deadline = love.timer.getTime() + 2
    repeat
      coroutine.yield()
      assert(love.timer.getTime() < deadline, label)
    until test()
  end
  waitFor(function() return field.clock > 1 and not audio.previous end, "music queue stalled")
  assert(audio.id == 1018 and source:isPlaying() and source:getFreeBufferCount() < 4)
  local clock = field.clock
  audio:fanfare(1189)
  local badge = assert(audio.jingle)
  assert(badge:getDuration() > 5 and badge:isPlaying() and not source:isPlaying())
  for _ = 1, 3 do coroutine.yield() end
  assert(field.clock == clock and audio:fanfarePlaying())
  audio:pause(true)
  assert(not badge:isPlaying())
  audio:pause(false)
  assert(badge:isPlaying() and not source:isPlaying())
  audio:update(audio.wait)
  waitFor(function() return field.clock > clock end, "music did not resume")
  assert(audio.song == field and source:isPlaying() and not badge:isPlaying())
  assert(audio:effect(1791) and audio:effectPlaying(1791), "escape effect")
  audio:stopEffect(1791)
  assert(not audio:effectPlaying(1791))
  assert(audio:cry(155) and audio:cryPlaying(), "Cyndaquil cry")
  local cry=audio.lastCry
  assert(cry:getVolume()>0 and cry:getDuration()>0)
  assert(audio:cry(74,"faint") and audio:cryPlaying(), "Geodude faint cry")
  assert(not cry:isPlaying() and audio.lastCry:getPitch()<1)
  waitFor(function() return not audio:cryPlaying() end, "cry did not finish")
  assert(source:isPlaying(), "effects and cries must not interrupt field music")

  -- The driver normally forces 1x and supplies a fixed dt per yield.
  -- Feed measured elapsed time through Game4 here, independently of FPS.
  local title=game.title
  game.title,game.speedOverride=nil,nil
  game.options.speedOverworld,game.options.speedMenu,game.options.speedBattle=1,2,4
  local panel={update=function() end}
  game:update(1/60)
  assert(audio:effect(1803),"experience effect")
  local cue=audio.effects[1803]
  local cueLength=cue:getDuration()
  local function measure(speed)
    local before=cue:tell("seconds")
    game:update(1/60)
    assert(game:logicSpeed()==speed and cue:getPitch()==1,"effect changed pitch")
    assert(cue==audio.effects[1803] and cue:getDuration()==cueLength,"effect was replaced")
    assert(cue:tell("seconds")>=before,"changing speed restarted the effect")
    assert(source:getPitch()==1 and source:isPlaying(),"music changed pitch")
    local offset,start=cue:tell("seconds"),love.timer.getTime()
    local firstTick,gameStart=field.clock,game.time
    local last=start
    repeat
      love.timer.sleep(0.005)
      local now=love.timer.getTime()
      game:update(now-last)
      last=now
    until last-start>=0.24
    -- Device cursors advance in mixer blocks, not on every game update.
    local heard=cue:tell("seconds")-offset
    local elapsed=love.timer.getTime()-start
    local musicTime=(field.clock-firstTick)*60/(field.tempo*48)
    assert(math.abs((game.time-gameStart)/speed-elapsed)<0.05,"game clock did not accelerate")
    assert(math.abs(musicTime-elapsed)<0.08,"music tempo changed with game speed")
    assert(math.abs(heard-elapsed)<0.08,
      ("%dx effect advanced %.3fs in %.3fs"):format(speed,heard,elapsed))
    print(("HeartGold %dx: %.3fs music, %.3fs EXP played in %.3fs at pitch %.2f")
      :format(speed,musicTime,heard,elapsed,cue:getPitch()))
  end
  measure(1)
  game.menu=panel
  measure(2)
  game.menu,game.battle=nil,panel
  measure(4)
  audio:advance(cueLength)
  assert(cue:isPlaying() and not audio:effectPlaying(1803),"script deadline clipped the effect")
  assert(audio:effect(1803),"repeat effect")
  assert(cue~=audio.effects[1803] and cue:isPlaying() and audio.effects[1803]:isPlaying(),
    "new effect cut off previous playback")
  audio:stopEffect(1803)
  assert(not audio.effects[1803]:isPlaying() and #audio.tails==0,"explicit stop left a voice playing")
  assert(audio:cry(74,"faint"))
  local faint=2^(-224/768)
  local cry4=audio.lastCry
  assert(math.abs(cry4:getPitch()-faint)<1e-5,"authored cry pitch lost")
  assert(math.abs(cry4:getDuration()-audio.durations.cry74)<0.001,"cry shortened at 4x")
  audio:fanfare(1189)
  assert(badge==audio.jingle and badge:isPlaying() and badge:getDuration()>5,"accelerated badge fanfare")
  -- The game can pass both deadlines before the 1x hardware voices finish.
  audio:advance(audio.wait)
  audio:update(0.01,true)
  assert(not audio:cryPlaying() and cry4:isPlaying(),"cry was clipped at its script deadline")
  assert(not audio:fanfarePlaying() and badge:isPlaying() and not source:isPlaying(),"jingle clipped")
  game.battle=nil
  game:update(1/60)
  assert(audio.jingle==badge and audio.lastCry==cry4 and math.abs(cry4:getPitch()-faint)<1e-5,
    "returning to the field disturbed active voices")
  assert(audio:cry(74) and audio.lastCry~=cry4 and cry4:isPlaying() and audio.lastCry:getPitch()==1,
    "normal cry cut off the faint cry")
  audio:update(audio.jingleLeft,true)
  assert(source:isPlaying() and not badge:isPlaying(),"map theme failed to resume")
  game.title=title
  print("HeartGold audio passed with title, field, badge, resume, escape, cries and 1x/2x/4x playback")
end
