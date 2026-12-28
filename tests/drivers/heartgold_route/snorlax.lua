-- Phases: snorlax
-- Snorlax in front of Diglett's Cave. It sleeps through everything but the
-- Poké Flute, which only plays on Kanto's radio with the EXPN Card, and which
-- a door or the edge of a map ends. Starts anywhere the walker can reach
-- Lavender's Center from, once there is power, and comes from the east. Ends in
-- Vermilion's Center, on the side that Snorlax had closed.
local LAVENDER,VERMILION,ROUTE=434,358,19

return function(game,P)
  local p,walk,tap=P.player,P.walk,P.tap
  local function flag(id) return p.flags[tostring(id)]==true end
  local function snorlax()
    for _,o in ipairs(game.world:objects(ROUTE)) do if o.id==4 then return true end end
    return false
  end
  local function moment(name,found)
    P.observe=function() if found() then P.shot(name);P.observe=nil end end
  end
  -- From the first button's place to the top of the dial. Two pixels a tick.
  local function flute(gear)
    local radio=gear.radio
    for _=1,4 do
      tap("z")
      if radio.show=="music" then break end
    end
    assert(radio.show=="music" and radio.x==112 and radio.y==76,"Pokémon Music")
    P.shot("music")
    local function hold(key,done)
      game.input:keypressed(key)
      for _=1,60 do if done() then break end;P.tick() end
      game.input:keyreleased(key)
    end
    hold("right",function() return radio.x>=128 end)
    hold("up",function() return radio.y<=48 end)
    for _=1,20 do P.tick() end
    assert(radio.show=="flute" and radio.signal==2 and radio.title,"The Poké Flute at "..radio.x.."/"..radio.y)
    P.shot("flute")
  end
  return {snorlax={needs=function()
    assert(flag(0x118) and flag(0x11F) and p.radioCard,"Power and the EXPN Card")
    assert(not flag(0xF9) and not flag(0x261),"Snorlax sleeps on Route 11")
  end,run=function()
    walk(LAVENDER,8,13,"up")
    walk(ROUTE,1356,304)
    assert(snorlax(),"Snorlax")
    P.shot("asleep")
    P.talk("left")
    assert(snorlax() and not flag(0xF9),"Without the flute it sleeps on")
    local gear=assert(P.openMenu(4).panel)
    P.gearCard(gear,"radio")
    flute(gear)
    tap("x")
    P.closeMenu()
    assert(game.audio.radio==1102,"The flute plays on")
    local wins=p.wins
    moment("awake",function() return game.battle and game.battle.phase=="action" and not game.battle.anim end)
    P.talk("left")
    assert(not P.observe and P.pictured.foe.species==143 and P.pictured.foe.level==50,"Snorlax")
    assert(not P.lost,"Lost to Snorlax")
    assert(p.wins==wins+1 and not game.audio.radio,"Won, and the radio is off")
    P.shot("cave")
    walk(ROUTE,1354,303)
    walk(VERMILION,8,13,"up")
  end,after=function()
    assert(P.at(VERMILION,8,13) and p.hp==p.maxHp,"Vermilion Center")
    assert(flag(0xF9) and flag(0x998) and flag(0x261) and not flag(0x968),"The way to Diglett's Cave is free")
  end}}
end
