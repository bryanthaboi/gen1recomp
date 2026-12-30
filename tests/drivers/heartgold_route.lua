-- Plays the HeartGold or SoulSilver story by key presses, one checkpoint per process:
--   gym, south, return       New Bark Town to Route 33 and back to Violet City
--   azalea ... goldenrod     Azalea Town to Goldenrod City
--   radio ... bottle        Goldenrod quiz, Gym, Plain Badge and Flower Shop
--   park ... junction       National Park, Sudowoodo and the Violet gate
--   ecruteak, burned        Route 37, Bill and the Burned Tower rival
--   beasts, theater         roaming Pokémon, the Rocket and HM03
--   candles, fog, homeward  Morty's Gym and a round trip to Goldenrod
--   ride, dismount, tune    opt in after homeward to ride and tune the radio
--   smash, wooper           use HM06 in Violet and catch a Surf user at night
--   surf, ashore, coast     Continue on water, Route 32 and Union Cave
--   violet                  from back, get HM06 while the tree still stands
--   back, egg                home again, and Elm's present for the hatched Egg
-- heartgold_route/legs.lua lists the files these come from, and those to come.
-- HEARTGOLD_PHASE names the phase and is required after the first save. It is
-- never guessed from the save: the phase checks the story state it needs.
-- Each phase leaves a new save slot. scripts/heartgold-orb/route.sh runs them
-- in order inside OrbStack and checks that no earlier slot changed.
-- Controls the encounter and battle rolls, never the player or story state.
--   HEARTGOLD_STARTER 152, 155 or 158    HEARTGOLD_LYRA=1    HEARTGOLD_DUAL=1
--   HEARTGOLD_CLOCK=HH:MM                HEARTGOLD_KURT=cancel or none
--   HEARTGOLD_CAPTURES=<existing folder>  HEARTGOLD_OLDER_SAVE=1
return function(game)
  local SaveData=require("src.core.SaveData")
  local Checkpoints=require("tests.drivers.heartgold_route.checkpoints")
  local Legs=require("tests.drivers.heartgold_route.legs")
  local identity=os.getenv("POKEPORT_IDENTITY") or ""
  assert(identity:match("^heartgold%-test%-") and love.filesystem.getIdentity()==identity
      and not SaveData.isPortable(),
    "HeartGold route driver requires an isolated heartgold-test-* identity")
  local clock=os.getenv("HEARTGOLD_CLOCK")
  if clock then
    local hour,minute=clock:match("^(%d%d):(%d%d)$")
    assert(hour,"HEARTGOLD_CLOCK is HH:MM")
    local date,now=os.date,os.date("*t")
    local shift=(hour-now.hour)*3600+(minute-now.min)*60
    os.date=function(format,time) return date(format,(time or os.time())+shift) end
  end
  local Time=require("tests.drivers.heartgold_route.time")
  local captures=os.getenv("HEARTGOLD_CAPTURES")
  local opts={starter=tonumber(os.getenv("HEARTGOLD_STARTER") or "155"),
    lyra=os.getenv("HEARTGOLD_LYRA")=="1",kurt=os.getenv("HEARTGOLD_KURT"),
    captures=captures and captures~="" and captures or nil}
  local phase=os.getenv("HEARTGOLD_PHASE") or not game.hasSave and "gym" or nil
  assert(phase,"Set HEARTGOLD_PHASE to carry on from a save")
  opts.phase=phase
  assert((phase=="gym")==not game.hasSave,"Expected "..phase..", but the save says otherwise")
  -- Refuse a damaged or unregistered checkpoint before any inputs (even F6).
  opts.initial=Checkpoints.read(love.filesystem)
  Time.carryOn(opts.initial.slots[opts.initial.active])
  if os.getenv("HEARTGOLD_DUAL")=="1" then
    game.options.dualScreen=true
    game:applyOptions()
  end
  local starter,lyra=opts.starter,opts.lyra
  local P=require("tests.drivers.heartgold_route.pilot")(game,opts)
  local tap,shot=P.tap,P.shot
  game.strict=true
  assert(game.title, "Expected title screen")
  local restored
  for _=1,1500 do
    if game.namingScreen then P.naming()
    elseif game.title and game.title.mode=="trainer" and lyra then tap("right");tap("z")
    elseif game.title and game.title.mode=="menu" then shot("load");tap("z")
    elseif game.title and game.title.mode=="tutorial" then
      shot("intro");tap("down");tap("down");tap("z")
    elseif game.title and game.title.mode=="oak" and game.title.intro.id==6 then
      shot("oak");tap("z")
    elseif game.title and game.title.mode=="oak" and game.title.intro.id==40 then for _=1,60 do P.tick() end
    elseif game.title then tap("z")
    else break end
    if game.player and not restored then restored=P.restored(game.player,game.world,phase) end
  end
  local p=assert(game.player,"New game did not start")
  P.start(p)
  if phase~="gym" then
    assert(#restored==0,"Continue changed the save:\n  "..table.concat(restored,"\n  "))
    assert(p.starter==starter and p.sprite==(lyra and 97 or 0),"Not this run's save")
    print(game.label..": Continue restored everything on map "..p.map)
  end
  P.settle()
  local part=assert(Legs.find(phase,game,P,opts),"Unknown phase "..phase)
  part.needs()
  part.run()
  part.after()
  if not part.unsaved then P.save() end
  print(game.label..": phase "..phase.." passed; fights "..table.concat(P.log," ")
    .."; medicine used "..P.potions..(P.hatched and "; the Egg hatched" or ""))
end
