-- Phases: credits
-- Past Lance into the Hall of Fame: the machine, the registration, the game's
-- own save, the credits, the title and Continue in the bedroom. Starts in
-- Lance's room, from the save before the battle.
local SaveData=require("src.core.SaveData")
local Credits=require("src.core.game4.Credits")
local LANCE,HALL,BEDROOM=305,306,64

return function(game,P)
  local tap,tick,shot=P.tap,P.tick,P.shot
  local phases={}
  phases.credits={unsaved=true,needs=function()
    assert(P.player.map==LANCE and not P.player.flags["2404"],"Before Lance")
  end,run=function()
    local p=P.player
    local wins=p.hallOfFame and p.hallOfFame.total or 0
    -- The league's leg knows how to fight him. Behind his door nobody can save,
    -- so the battle is played again here.
    assert(P.champion,"The league's leg")()
    assert(p.map==HALL,"In the Hall of Fame")
    -- The game saves by itself. That becomes a slot of its own.
    assert(SaveData.activeSlot(game.version)==P.loaded,"Selected save changed")
    local slot=assert(SaveData.createSlot(game.version))
    assert(SaveData.setActiveSlot(game.version,slot)==slot)
    P.loaded=slot
    local seen={}
    local function once(name,when) if when and not seen[name] then seen[name]=true;shot(name) end end
    for _=1,60000 do
      if game.title then break end
      local pc=game.pc
      local scene=pc and pc.scene
      local credits=scene and getmetatable(scene)==Credits
      once("machine",game.world.heal and game.world.heal.balls>0)
      once("register",scene and type(scene.shown)=="table" and scene.shown.origin)
      once("saving",pc and pc.icon)
      once("credits",credits and scene.timer>900)
      if game.dialog then tap("z")
      elseif credits then
        if scene.state=="theEnd" and scene.wait>400 then once("theend",true);tap("z") else tick() end
      elseif scene and scene.mons and scene.shown and not scene.blend and scene.fade.done then
        once("party",true)
        tap("z")
      else tick() end
    end
    assert(game.title and not game.pc,"Back at the title")
    for _=1,600 do
      if not game.title then break end
      tap("z")
    end
    local q=assert(game.player,"Continue")
    assert(q~=p,"The save was read again")
    assert(q.map==BEDROOM and q.x==6 and q.z==6 and q.dir=="down","In the bedroom")
    P.start(q)
    P.settle()
    shot("bedroom")
    assert(q.hallOfFame.total==wins+1,"The team is in the Hall of Fame")
    -- The next leg carries on from here.
    P.openMenu(6)
    assert(game.menu.saving)
    tap("z")
    if game.menu and game.menu.saving.overwrite then tap("z") end
    assert(not game.menu and assert(SaveData.load(game.version)).map==BEDROOM,"The game did not finish saving")
    -- The second save of this slot keeps the first as a backup. A checkpoint
    -- has none.
    love.filesystem.remove("saves/"..game.version.."/"..slot..".lua.bak")
  end,after=function()
    local p=P.player
    assert(p.flags["2404"] and not p.flags["2406"],"The game is cleared")
    assert(p.vars[tostring(0x4106)]==3,"The present waits downstairs")
    assert(p.ropeExit.map==60 and p.records["74"]>=1,"A win that counts")
    for _,mon in ipairs(p.party) do assert(mon.egg or mon.hp==mon.maxHp,"The party is rested") end
  end}
  return phases
end
