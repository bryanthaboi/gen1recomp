-- Disposable field save with Chatot in party slot four and Chatter in
-- its field menu. No audio device or recording is required.
return function(game)
  local script=assert(os.getenv("POKEPORT_DRIVER"))
  local ui=assert(loadfile((script:gsub("[^/]+$","black_host.lua"))))()(game)
  local Mic=require("src.core.game5.native.Microphone")
  local f=ui.frame
  ui.title()
  if game.dualScreen then ui.press("f6") end
  ui.continueSingle()
  assert(f.party>=4)
  ui.press("c",76)
  ui.touch(53,38,false,130)
  ui.touch(170,69,false,96)
  assert(f.overlay==91 and game:singleIndex()==2)
  ui.touch(200,111,false,240)
  assert(f.overlay==21 and game:singleIndex()==1)
  -- The game asks to overwrite an existing saying before the two
  -- timed prompts. M can already be held when
  -- the original script requests its first block from the microphone.
  assert(not Mic.active(game))
  game:keypressed("m")
  ui.wait(6)
  local frames=0
  for i=1,720 do
    local listening=Mic.active(game)
    if not listening and frames==0 and i%32==1 then game:keypressed("z") end
    if i%32==5 then game:keyreleased("z") end
    ui.wait(1)
    if listening then
      frames=frames+1
      assert(game.native.input.mic_count>0,"recorded silence")
    elseif frames>0 then break end
  end
  game:keyreleased("z")
  game:keyreleased("m")
  assert(frames>=55 and frames<=61 and game.native.input.mic_count==0,
    ("sampled %d ticks, frame %d, flags %x"):format(frames,f.frame,f.flags))
  ui.wait(162)
  for _=1,10 do
    if game:quickSaveAllowed() then break end
    ui.press("x",28)
  end
  assert(game:quickSaveAllowed(),"Chatter did not return to the field")
  ui.press("f1",225)
  ui.press("f2",405)
  assert(game:quickSaveAllowed() and f.party>=4 and not Mic.active(game))
  print("Black Native: Chatter held through prompt, recorded, saved and reloaded",frames)
end
