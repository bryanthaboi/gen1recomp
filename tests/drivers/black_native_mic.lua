-- Send a generated square wave to the cartridge visualizer inside a
-- disposable, muted guest. Never open a host recording device.
return function(game)
  local script=assert(os.getenv("POKEPORT_DRIVER"))
  local ui=assert(loadfile((script:gsub("[^/]+$","black_host.lua"))))()(game)
  local Single=require("src.core.game5.native.Single")
  local Mic=require("src.core.game5.native.Microphone")
  local f=ui.frame
  local function word(n) return string.char(n%256,math.floor(n/256)%256) end
  local function dword(n) return word(n)..word(math.floor(n/65536)) end
  local samples=(word(24000):rep(20)..word(-24000):rep(20)):rep(160)
  local wav="RIFF"..dword(36+#samples).."WAVEfmt "..dword(16)..word(1)..word(1)
           ..dword(16000)..dword(32000)..word(2)..word(16).."data"..dword(#samples)..samples
  local function drop(bytes)
    assert(love.filesystem.write("pulse.wav",bytes))
    local file=assert(love.filesystem.newFile("pulse.wav"))
    love.filedropped(file)
    assert(not file:isOpen())
  end
  ui.title()
  if game.dualScreen then ui.press("f6") end
  for _=1,8 do
    if f.title_rows[f.title_cursor]==6 then break end
    ui.press("down",31)
  end
  assert(f.title_rows[f.title_cursor]==6)
  ui.press("z",356)
  assert(f.root==168 and Mic.active(game) and game.native.input.mic_count==0)
  -- The musical notes rise above the middle of the stage in response
  -- to the full-buffer callback. Do not compare the idling actors.
  local function notes()
    game:draw()
    local v=Single.get(game)
    local sum=0
    for y=5,50 do
      for x=75,181 do
        local r,g,b=v:pixel(1,x,y)
        sum=sum+r+256*g+65536*b
      end
    end
    return sum
  end
  local idle=notes()
  drop(wav:sub(1,38))
  assert(not game.micClip and game.hint:match("PCM WAV"))
  game:focus(false)
  drop(wav)
  game:focus(true)
  assert(game.micClip and game.micClip.length==6400)
  ui.wait(20)
  assert(game.native.input.mic_count==268)
  local active=notes()
  ui.wait(154)
  local settled=notes()
  print("Mic stage",idle,active,settled)
  assert(not game.micClip and game.native.input.mic_count==0 and active~=idle)
  game:keypressed("m")
  ui.wait(20)
  assert(game.native.input.mic_count>0 and notes()~=settled)
  game:keyreleased("m")
  ui.wait(3)
  assert(game.native.input.mic_count==0 and not game.micHeld)
  ui.touch(217,174,false,210)
  assert(f.root==88 and not Mic.active(game))
  print("Black Native: Mic Test, invalid file, virtual WAV, hold, release and exit passed")
end
