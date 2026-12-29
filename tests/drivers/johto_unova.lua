-- Launcher round trip in one private profile. Run via johto-unova-test.sh.
return function(game)
  io.stdout:setvbuf("no")
  assert(os.getenv("POKEPORT_IDENTITY")=="black-test-johto-orb")
  assert(not love.audio or love.audio.getVolume()==0)
  local fs=love.filesystem
  local marker="combined-test.txt"
  local stage=fs.read(marker) or "heartgold"
  local target=stage=="black" and "black" or "heartgold"
  local android=os.getenv("JOHTO_TEST_PICKER")=="1"
  local function wait(n)
    for _=1,n do coroutine.yield() end
  end
  if game.launcher then
    local kit=require("src.ui.kit.Kit")
    if android then
      love.system.getOS=function() return "Android" end
      game.android,game.mobileFileBridge=true,true
      if stage=="heartgold" then
        assert(not game.ready.black and fs.getInfo("picked_rom.gb"))
        local sources=require("src.import.RomSources")
        local allow=sources.promptsAllowed
        sources.promptsAllowed=function() return true end
        game:_switchTab("black")
        game.pickerPendingKind,game.pickPending="rom",true
        game:focus(true)
        local untilTime=love.timer.getTime()+45
        while game.workState=="working" and love.timer.getTime()<untilTime do wait(1) end
        sources.promptsAllowed=allow
        assert(game.ready.black,game.detail or game.status)
        assert(not fs.getInfo("picked_rom.gb"))
        assert(game._modConfirm and game._modConfirm.kind=="keepRom")
        local deadline=love.timer.getTime()+4
        local picked=false
        repeat
          wait(1)
          for i=1,kit._navPrevN or 0 do
            local slot=kit._nav[i]
            if not picked and slot.id=="confirm-no" and love.timer.getTime()>(game._suppressClickUntil or 0) then
              local x,y=slot.x+slot.w/2,slot.y+slot.h/2
              game:touchpressed(1,x,y,0,0,1)
              wait(1)
              game:touchreleased(1,x,y,0,0,0)
              picked=true
              break
            end
          end
        until not game._modConfirm or love.timer.getTime()>deadline
        assert(picked,"Keep copy prompt never accepted input")
        assert(not game._modConfirm and not sources.get("black").kept)
        print("Android Black import, Keep copy declined, switching games before first boot")
      end
    end
    assert(game.ready.heartgold and game.ready.black,"both imports must survive a restart")
    if game.tab~=target then game:_switchTab(target) end
    local key="play-"..target
    local ready=math.max(love.timer.getTime()+0.4,game._suppressClickUntil or 0)
    repeat wait(1) until love.timer.getTime()>ready
    for frame=1,160 do
      wait(1)
      for i=1,kit._navPrevN or 0 do
        if kit._nav[i].id==key then
          local slot=kit._nav[i]
          local x,y=slot.x+slot.w/2,slot.y+slot.h/2
          game:touchpressed(1,x,y,0,0,1)
          wait(1)
          game:touchreleased(1,x,y,0,0,0)
          print("Activated launcher control",key)
          local limit=love.timer.getTime()+4
          repeat wait(1) until love.timer.getTime()>limit
          local fade=game._launchFade
          error(key.." never left the launcher, fade "..tostring(fade and fade.elapsed)
            ..", blocked "..tostring(game._inputBlocked)..", status "..tostring(game.workState)
            ..", action "..tostring(game._handedOff)..", modal "..tostring(game._modalKey))
        end
      end
    end
    error("Missing launcher control "..key.." on "..tostring(game.tab).." modal "..tostring(game._modalKey))
  end

  local versions=require("src.core.GameVersion")
  assert(versions.generation()==versions.generation(target))
  local journal
  if os.getenv("JOHTO_TEST_MODS")=="1" then
    journal=assert(game.mods and game.mods.exports.example_ds_journal,target.." journal missing")
    assert(journal.ready and journal.generation==versions.generation(target),target.." game.ready")
    assert(journal.entries==0 and journal.steps==0 and journal.draws==0,"journal leaked across games")
  else
    assert(not game.mods and not game.modStatus,target.." unexpectedly loaded a mod")
  end
  local function checkJournal(position,mapId)
    for _=1,90 do
      if journal.draws>0 then break end
      wait(1)
    end
    assert(mapId and journal.entries>0 and journal.mapId==mapId,target.." map.entered: "..tostring(journal.mapId))
    assert(journal.draws>0,target.." journal HUD did not draw")
    -- Keep the original HeartGold save point until after the round trip.
    if stage~="heartgold" then
      local axis=target=="black" and "y" or "z"
      local z,steps=position[axis],journal.steps
      if target=="black" then
        game:press("down")
      else
        game:keypressed("down")
        for _=1,60 do
          wait(1)
          if game.motion or position.z~=z then break end
        end
        game:keyreleased("down")
      end
      wait(36)
      assert(position[axis]==z+1,target.." expected one tile south, moved "..(position[axis]-z))
      assert(journal.steps==steps+1 and journal.mapId==mapId,target.." world.stepped count "..journal.steps)
    end
    print("DS Step Journal",stage,journal.mapId,journal.entries,journal.steps,journal.draws)
  end
  local save="saves/heartgold/slot1.lua"
  local black="saves/black/slot1.lua"
  if target=="heartgold" then
    assert(game.hasSave,tostring(game.refused or "missing HeartGold slot"))
    assert(game.title.opening and game.cart and game.world and game.audio)
    local function step(n)
      for _=1,n do game:step(1/60) end
    end
    wait(2)
    game.title:action(game,"z")
    step(85)
    game.title:action(game,"z")
    step(153)
    assert(game.title.mode=="menu",game.title.mode)
    game.title:action(game,"z")
    step(65)
    wait(2)
    local player=assert(game.player,"HeartGold did not continue")
    print("HeartGold field",player.name,player.map,player.badges,#player.party)
    assert(player.badges>=1 and #player.party>0)
    if journal then checkJournal(player,require("src.mods.gen4.Ids").map(player.map)) end
    local initial=game.dualScreen
    game:keypressed("f6")
    wait(2)
    assert(game.dualScreen~=initial)
    game:keypressed("f6")
    assert(game.dualScreen==initial)
    if stage=="reload" then
      assert(fs.read(save)==fs.read("johto.saved"),"Black changed HeartGold's save")
      assert(fs.read(black)==assert(fs.read("black.saved")),"HeartGold changed Black's save")
      assert(fs.write(marker,"complete"))
      return
    end
    assert(game:save())
    assert(fs.write("johto.saved",assert(fs.read(save))))
    assert(fs.write(marker,"black"))
    game.returnToLauncher()
  else
    assert(getmetatable(game)==require("src.core.Game5") and game.mode=="opening")
    assert(require("src.import.RomImporter").isReady("black"))
    game:press("a")
    game:press("a")
    for _=1,23 do game:update(0.1) end
    assert(game.mode=="titlesave" and game.continue and not game.recovered,"invalid Black slot")
    local continued=game.continue
    game:press("a")
    for _=1,50 do game:update(0.1) end
    assert(game.mode=="field" and game.player==continued and #continued.party>0,"Black did not continue")
    local zone=assert(game.field:zone(continued.map))
    print("Black field",zone.id,continued.x,continued.y)
    if journal then checkJournal(continued,"ZONE_"..zone.id) end
    local initial=game.dualScreen
    game:keypressed("f6")
    assert(game.dualScreen~=initial)
    game:keypressed("f6")
    assert(game.dualScreen==initial)
    assert(game:quickSaveAllowed())
    game:quickSave()
    local saved=assert(require("src.core.game5.Persistence").read(game))
    assert(saved.trainerId==continued.trainerId and saved.map==continued.map and
      saved.x==continued.x and saved.y==continued.y and tostring(saved.playtime)==tostring(continued.playtime),
      "Black quick save did not persist")
    assert(fs.write("black.saved",assert(fs.read(black))))
    assert(fs.read(save)==fs.read("johto.saved"))
    assert(fs.write(marker,"reload"))
    game:leave()
    assert(game.leaving)
  end
  wait(120)
  error("Did not return to launcher from "..target)
end
